-- Migration 0002: Triggers, Security Helpers, Checkout RPC, Payment/Order RPCs, and Recommendations

-- ---------------------------------------------------------------------------
-- 1. GENERIC UPDATED_AT TRIGGER
-- ---------------------------------------------------------------------------
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

do $$
declare
  t text;
  tables text[] := array[
    'profiles', 'categories', 'products', 'product_images', 'addresses',
    'carts', 'cart_items', 'orders', 'order_items', 'payments',
    'reviews', 'wishlists', 'user_preferences', 'product_views', 'notifications'
  ];
begin
  foreach t in array tables loop
    execute format('drop trigger if exists trg_%s_updated_at on public.%I;', t, t);
    execute format(
      'create trigger trg_%s_updated_at before update on public.%I for each row execute function public.set_updated_at();',
      t, t
    );
  end loop;
end;
$$;

-- ---------------------------------------------------------------------------
-- 2. SECURE ADMIN CHECK & ROLE ESCALATION PROTECTION
-- ---------------------------------------------------------------------------
create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.profiles
    where id = auth.uid()
      and role = 'admin'
      and is_active = true
  );
$$;

revoke all on function public.is_admin() from public;
grant execute on function public.is_admin() to authenticated, anon;

create or replace function public.prevent_profile_privilege_escalation()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  -- Allow privileged database roles / service_role (SQL Editor, migrations, Edge Functions)
  if current_user in ('postgres', 'supabase_admin', 'service_role')
     or coalesce(auth.role(), '') = 'service_role' then
    return new;
  end if;

  if (new.role is distinct from old.role or new.is_active is distinct from old.is_active)
     and not public.is_admin() then
    raise exception 'Unauthorized attempt to modify account role or status.';
  end if;

  return new;
end;
$$;

drop trigger if exists trg_profiles_prevent_escalation on public.profiles;
create trigger trg_profiles_prevent_escalation
before update on public.profiles
for each row
execute function public.prevent_profile_privilege_escalation();

-- ---------------------------------------------------------------------------
-- 3. AUTOMATIC PROFILE, CART & PREFERENCES ON SIGNUP
-- ---------------------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_full_name text;
begin
  v_full_name := coalesce(
    nullif(trim(new.raw_user_meta_data ->> 'full_name'), ''),
    split_part(coalesce(new.email, 'Customer'), '@', 1)
  );

  insert into public.profiles (id, email, full_name, phone, role)
  values (
    new.id,
    coalesce(new.email, ''),
    v_full_name,
    nullif(trim(new.raw_user_meta_data ->> 'phone'), ''),
    'customer'
  )
  on conflict (id) do update
  set email = excluded.email;

  insert into public.carts (user_id)
  values (new.id)
  on conflict (user_id) do nothing;

  insert into public.user_preferences (user_id)
  values (new.id)
  on conflict (user_id) do nothing;

  insert into public.notifications (user_id, title, body, type)
  values (
    new.id,
    'Welcome to AuraStore',
    'Your account is ready. Explore curated products and set your style preferences anytime.',
    'system'
  );

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row
execute function public.handle_new_user();

-- ---------------------------------------------------------------------------
-- 4. SINGLE DEFAULT ADDRESS & SINGLE PRIMARY PRODUCT IMAGE
-- ---------------------------------------------------------------------------
create or replace function public.ensure_single_default_address()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.is_default then
    update public.addresses
    set is_default = false
    where user_id = new.user_id
      and id <> new.id
      and is_default = true;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_addresses_single_default on public.addresses;
create trigger trg_addresses_single_default
before insert or update on public.addresses
for each row
execute function public.ensure_single_default_address();

create or replace function public.ensure_single_primary_product_image()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.is_primary then
    update public.product_images
    set is_primary = false
    where product_id = new.product_id
      and id <> new.id
      and is_primary = true;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_product_images_single_primary on public.product_images;
create trigger trg_product_images_single_primary
before insert or update on public.product_images
for each row
execute function public.ensure_single_primary_product_image();

-- ---------------------------------------------------------------------------
-- 5. PRODUCT RATING STATS AGGREGATION
-- ---------------------------------------------------------------------------
create or replace function public.refresh_product_rating_stats()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_product_id uuid;
begin
  v_product_id := coalesce(new.product_id, old.product_id);

  update public.products p
  set
    rating_avg = coalesce((
      select round(avg(r.rating)::numeric, 2)
      from public.reviews r
      where r.product_id = v_product_id and r.is_approved = true
    ), 0),
    review_count = (
      select count(*)::integer
      from public.reviews r
      where r.product_id = v_product_id and r.is_approved = true
    )
  where p.id = v_product_id;

  return coalesce(new, old);
end;
$$;

drop trigger if exists trg_reviews_refresh_stats on public.reviews;
create trigger trg_reviews_refresh_stats
after insert or update or delete on public.reviews
for each row
execute function public.refresh_product_rating_stats();

-- ---------------------------------------------------------------------------
-- 6. RECORD PRODUCT VIEW RPC
-- ---------------------------------------------------------------------------
create or replace function public.record_product_view(
  p_product_id uuid,
  p_source text default 'catalog'
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not exists (select 1 from public.products where id = p_product_id and is_active = true) then
    return;
  end if;

  insert into public.product_views (user_id, product_id, source)
  values (auth.uid(), p_product_id, coalesce(nullif(trim(p_source), ''), 'catalog'));

  update public.products
  set view_count = view_count + 1
  where id = p_product_id;
end;
$$;

revoke all on function public.record_product_view(uuid, text) from public;
grant execute on function public.record_product_view(uuid, text) to authenticated, anon;

-- ---------------------------------------------------------------------------
-- 7. SERVER-SIDE ATOMIC CHECKOUT RPC
-- ---------------------------------------------------------------------------
create or replace function public.create_order_from_cart(
  p_address_id uuid,
  p_payment_method text,
  p_shipping_method text default 'standard',
  p_customer_notes text default null,
  p_idempotency_key uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid;
  v_cart_id uuid;
  v_address record;
  v_existing_order record;
  v_shipping_snapshot jsonb;
  v_item record;
  v_item_count integer := 0;
  v_subtotal numeric(12, 2) := 0;
  v_shipping_fee numeric(12, 2) := 0;
  v_total numeric(12, 2) := 0;
  v_order_id uuid;
  v_order_number text;
  v_payment_id uuid;
  v_payment_status text;
  v_payment_provider text;
  v_expires_at timestamptz;
  v_tx_ref text;
  v_qr_payload text;
  v_primary_img text;
begin
  v_user_id := auth.uid();
  if v_user_id is null then
    raise exception 'Authentication required to checkout.';
  end if;

  if not exists (select 1 from public.profiles where id = v_user_id and is_active = true) then
    raise exception 'User account is inactive.';
  end if;

  if p_payment_method not in ('cod', 'bakong_khqr', 'online_gateway') then
    raise exception 'Unsupported payment method: %', p_payment_method;
  end if;

  if p_shipping_method not in ('standard', 'express') then
    raise exception 'Unsupported shipping method: %', p_shipping_method;
  end if;

  -- Idempotency guard against double-submit / retries
  if p_idempotency_key is not null then
    select o.id, o.order_number, o.total_amount, o.subtotal, o.shipping_fee, o.status, o.payment_status, o.payment_method
    into v_existing_order
    from public.orders o
    where o.user_id = v_user_id and o.idempotency_key = p_idempotency_key;

    if found then
      select id into v_payment_id from public.payments where order_id = v_existing_order.id order by created_at desc limit 1;
      return jsonb_build_object(
        'order_id', v_existing_order.id,
        'order_number', v_existing_order.order_number,
        'payment_id', v_payment_id,
        'subtotal', v_existing_order.subtotal,
        'shipping_fee', v_existing_order.shipping_fee,
        'total_amount', v_existing_order.total_amount,
        'status', v_existing_order.status,
        'payment_status', v_existing_order.payment_status,
        'payment_method', v_existing_order.payment_method,
        'idempotent_replay', true
      );
    end if;
  end if;

  -- Verify delivery address ownership & create immutable snapshot
  select *
  into v_address
  from public.addresses
  where id = p_address_id and user_id = v_user_id;

  if not found then
    raise exception 'Delivery address not found or does not belong to current user.';
  end if;

  v_shipping_snapshot := jsonb_build_object(
    'label', v_address.label,
    'recipient_name', v_address.recipient_name,
    'phone', v_address.phone,
    'street_line_1', v_address.street_line_1,
    'street_line_2', v_address.street_line_2,
    'city', v_address.city,
    'state_province', v_address.state_province,
    'postal_code', v_address.postal_code,
    'country', v_address.country
  );

  -- Ensure cart exists
  select id into v_cart_id from public.carts where user_id = v_user_id;
  if v_cart_id is null then
    raise exception 'Shopping cart is empty.';
  end if;

  -- Lock product rows in deterministic order to validate stock & compute authoritative subtotal
  for v_item in
    select
      ci.id as cart_item_id,
      ci.quantity,
      p.id as product_id,
      p.name as product_name,
      p.sku as product_sku,
      p.price as unit_price,
      p.stock_quantity,
      p.is_active
    from public.cart_items ci
    join public.products p on p.id = ci.product_id
    where ci.cart_id = v_cart_id
    order by p.id
    for update of p
  loop
    v_item_count := v_item_count + 1;

    if not v_item.is_active then
      raise exception 'Product "%" is no longer available.', v_item.product_name;
    end if;

    if v_item.quantity <= 0 then
      raise exception 'Invalid quantity for product "%".', v_item.product_name;
    end if;

    if v_item.stock_quantity < v_item.quantity then
      raise exception 'Insufficient stock for "%". Available: %, requested: %.',
        v_item.product_name, v_item.stock_quantity, v_item.quantity;
    end if;

    v_subtotal := v_subtotal + (v_item.unit_price * v_item.quantity);
  end loop;

  if v_item_count = 0 then
    raise exception 'Shopping cart is empty.';
  end if;

  -- Authoritative server-side shipping fee calculation
  if p_shipping_method = 'express' then
    v_shipping_fee := 12.00;
  else
    v_shipping_fee := case when v_subtotal >= 100.00 then 0.00 else 5.00 end;
  end if;

  v_total := v_subtotal + v_shipping_fee;
  v_order_number := 'ORD-' || to_char(now() at time zone 'UTC', 'YYYYMMDD') || '-' ||
                    upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 6));

  if p_payment_method = 'cod' then
    v_payment_status := 'pending';
    v_payment_provider := 'manual_cod';
    v_expires_at := null;
    v_tx_ref := 'COD-' || v_order_number;
    v_qr_payload := null;
  elsif p_payment_method = 'bakong_khqr' then
    v_payment_status := 'awaiting_verification';
    v_payment_provider := 'bakong_khqr';
    v_expires_at := now() + interval '15 minutes';
    v_tx_ref := 'KHQR-' || v_order_number;
    v_qr_payload := 'PENDING_SERVER_KHQR:' || v_tx_ref;
  else
    v_payment_status := 'awaiting_verification';
    v_payment_provider := 'online_gateway';
    v_expires_at := now() + interval '30 minutes';
    v_tx_ref := 'GW-' || v_order_number;
    v_qr_payload := null;
  end if;

  insert into public.orders (
    order_number, user_id, idempotency_key, status, payment_status, payment_method,
    shipping_method, subtotal, shipping_fee, discount_amount, total_amount, currency,
    shipping_address, customer_notes, estimated_delivery_at
  )
  values (
    v_order_number,
    v_user_id,
    p_idempotency_key,
    'pending',
    v_payment_status,
    p_payment_method,
    p_shipping_method,
    v_subtotal,
    v_shipping_fee,
    0.00,
    v_total,
    'USD',
    v_shipping_snapshot,
    nullif(trim(coalesce(p_customer_notes, '')), ''),
    case when p_shipping_method = 'express' then now() + interval '2 days' else now() + interval '5 days' end
  )
  returning id into v_order_id;

  -- Snapshot order items & decrement stock
  for v_item in
    select
      ci.quantity,
      p.id as product_id,
      p.name as product_name,
      p.sku as product_sku,
      p.price as unit_price
    from public.cart_items ci
    join public.products p on p.id = ci.product_id
    where ci.cart_id = v_cart_id
    order by p.id
  loop
    select image_url into v_primary_img
    from public.product_images
    where product_id = v_item.product_id
    order by is_primary desc, sort_order asc
    limit 1;

    insert into public.order_items (
      order_id, product_id, product_name, product_sku, product_image_url,
      unit_price, quantity, line_total
    )
    values (
      v_order_id,
      v_item.product_id,
      v_item.product_name,
      v_item.product_sku,
      v_primary_img,
      v_item.unit_price,
      v_item.quantity,
      v_item.unit_price * v_item.quantity
    );

    update public.products
    set
      stock_quantity = stock_quantity - v_item.quantity,
      sales_count = sales_count + v_item.quantity
    where id = v_item.product_id;
  end loop;

  insert into public.payments (
    order_id, user_id, method, provider, status, amount, currency,
    transaction_reference, qr_payload, expires_at
  )
  values (
    v_order_id,
    v_user_id,
    p_payment_method,
    v_payment_provider,
    v_payment_status,
    v_total,
    'USD',
    v_tx_ref,
    v_qr_payload,
    v_expires_at
  )
  returning id into v_payment_id;

  -- Clear user's cart
  delete from public.cart_items where cart_id = v_cart_id;

  insert into public.notifications (user_id, title, body, type, related_order_id)
  values (
    v_user_id,
    'Order ' || v_order_number || ' Placed',
    'Total $' || to_char(v_total, 'FM999999990.00') || ' via ' || upper(replace(p_payment_method, '_', ' ')) || '.',
    'order',
    v_order_id
  );

  return jsonb_build_object(
    'order_id', v_order_id,
    'order_number', v_order_number,
    'payment_id', v_payment_id,
    'subtotal', v_subtotal,
    'shipping_fee', v_shipping_fee,
    'total_amount', v_total,
    'status', 'pending',
    'payment_status', v_payment_status,
    'payment_method', p_payment_method,
    'transaction_reference', v_tx_ref,
    'expires_at', v_expires_at,
    'idempotent_replay', false
  );
end;
$$;

revoke all on function public.create_order_from_cart(uuid, text, text, text, uuid) from public;
grant execute on function public.create_order_from_cart(uuid, text, text, text, uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- 8. CUSTOMER CANCEL OWN PENDING ORDER RPC
-- ---------------------------------------------------------------------------
create or replace function public.cancel_my_order(p_order_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid;
  v_order record;
  v_item record;
begin
  v_user_id := auth.uid();
  if v_user_id is null then
    raise exception 'Authentication required.';
  end if;

  select * into v_order
  from public.orders
  where id = p_order_id and user_id = v_user_id
  for update;

  if not found then
    raise exception 'Order not found.';
  end if;

  if v_order.status <> 'pending' then
    raise exception 'Only pending orders can be cancelled by customer.';
  end if;

  if v_order.payment_status = 'paid' then
    raise exception 'Paid orders require administrator refund review.';
  end if;

  update public.orders
  set status = 'cancelled', payment_status = 'cancelled', cancelled_at = now()
  where id = p_order_id;

  update public.payments
  set status = 'cancelled'
  where order_id = p_order_id and status in ('pending', 'awaiting_verification');

  for v_item in
    select product_id, quantity from public.order_items where order_id = p_order_id and product_id is not null
  loop
    update public.products
    set
      stock_quantity = stock_quantity + v_item.quantity,
      sales_count = greatest(0, sales_count - v_item.quantity)
    where id = v_item.product_id;
  end loop;

  insert into public.notifications (user_id, title, body, type, related_order_id)
  values (
    v_user_id,
    'Order ' || v_order.order_number || ' Cancelled',
    'Your pending order has been cancelled and reserved stock has been released.',
    'order',
    p_order_id
  );

  return jsonb_build_object('order_id', p_order_id, 'status', 'cancelled');
end;
$$;

revoke all on function public.cancel_my_order(uuid) from public;
grant execute on function public.cancel_my_order(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- 9. ADMIN ORDER & PAYMENT MANAGEMENT RPCS
-- ---------------------------------------------------------------------------
create or replace function public.admin_update_order_status(
  p_order_id uuid,
  p_status text,
  p_tracking_number text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_order record;
  v_item record;
begin
  if not public.is_admin() then
    raise exception 'Administrator privileges required.';
  end if;

  if p_status not in ('pending', 'confirmed', 'processing', 'shipped', 'delivered', 'cancelled', 'refunded') then
    raise exception 'Invalid order status: %', p_status;
  end if;

  select * into v_order from public.orders where id = p_order_id for update;
  if not found then
    raise exception 'Order not found.';
  end if;

  -- Restore stock if moving into cancelled from non-cancelled
  if p_status = 'cancelled' and v_order.status <> 'cancelled' then
    for v_item in
      select product_id, quantity from public.order_items where order_id = p_order_id and product_id is not null
    loop
      update public.products
      set
        stock_quantity = stock_quantity + v_item.quantity,
        sales_count = greatest(0, sales_count - v_item.quantity)
      where id = v_item.product_id;
    end loop;
  end if;

  update public.orders
  set
    status = p_status,
    tracking_number = coalesce(nullif(trim(p_tracking_number), ''), tracking_number),
    confirmed_at = case when p_status = 'confirmed' and confirmed_at is null then now() else confirmed_at end,
    shipped_at = case when p_status = 'shipped' and shipped_at is null then now() else shipped_at end,
    delivered_at = case when p_status = 'delivered' and delivered_at is null then now() else delivered_at end,
    cancelled_at = case when p_status = 'cancelled' and cancelled_at is null then now() else cancelled_at end
  where id = p_order_id;

  insert into public.notifications (user_id, title, body, type, related_order_id)
  values (
    v_order.user_id,
    'Order ' || v_order.order_number || ' Updated',
    'Your order status is now "' || upper(p_status) || '"' ||
      case when nullif(trim(coalesce(p_tracking_number, '')), '') is not null
           then ' (Tracking: ' || trim(p_tracking_number) || ').'
           else '.' end,
    'order',
    p_order_id
  );

  return jsonb_build_object('order_id', p_order_id, 'status', p_status);
end;
$$;

revoke all on function public.admin_update_order_status(uuid, text, text) from public;
grant execute on function public.admin_update_order_status(uuid, text, text) to authenticated;

create or replace function public.admin_verify_payment(
  p_payment_id uuid,
  p_status text,
  p_transaction_reference text default null,
  p_failure_reason text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_payment record;
  v_order record;
begin
  if not public.is_admin() then
    raise exception 'Administrator privileges required.';
  end if;

  if p_status not in ('pending', 'awaiting_verification', 'paid', 'failed', 'expired', 'refunded', 'cancelled') then
    raise exception 'Invalid payment status: %', p_status;
  end if;

  select * into v_payment from public.payments where id = p_payment_id for update;
  if not found then
    raise exception 'Payment record not found.';
  end if;

  select * into v_order from public.orders where id = v_payment.order_id for update;

  update public.payments
  set
    status = p_status,
    transaction_reference = coalesce(nullif(trim(p_transaction_reference), ''), transaction_reference),
    failure_reason = nullif(trim(coalesce(p_failure_reason, '')), ''),
    verified_at = case when p_status = 'paid' then now() else verified_at end,
    verified_by = case when p_status in ('paid', 'failed', 'refunded') then auth.uid() else verified_by end
  where id = p_payment_id;

  update public.orders
  set
    payment_status = p_status,
    status = case
      when p_status = 'paid' and status = 'pending' then 'confirmed'
      when p_status = 'refunded' then 'refunded'
      else status
    end,
    confirmed_at = case
      when p_status = 'paid' and confirmed_at is null then now()
      else confirmed_at
    end
  where id = v_payment.order_id;

  insert into public.notifications (user_id, title, body, type, related_order_id)
  values (
    v_payment.user_id,
    'Payment Update for ' || v_order.order_number,
    'Payment status updated to "' || upper(p_status) || '".',
    'payment',
    v_payment.order_id
  );

  return jsonb_build_object('payment_id', p_payment_id, 'order_id', v_payment.order_id, 'payment_status', p_status);
end;
$$;

revoke all on function public.admin_verify_payment(uuid, text, text, text) from public;
grant execute on function public.admin_verify_payment(uuid, text, text, text) to authenticated;

-- ---------------------------------------------------------------------------
-- 10. SAFE PRODUCT DELETION (ARCHIVE IF ORDERED)
-- ---------------------------------------------------------------------------
create or replace function public.safe_delete_product(p_product_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'Administrator privileges required.';
  end if;

  if exists (select 1 from public.order_items where product_id = p_product_id) then
    update public.products
    set is_active = false
    where id = p_product_id;

    return jsonb_build_object(
      'action', 'archived',
      'product_id', p_product_id,
      'message', 'Product has existing order history and was safely deactivated instead of deleted.'
    );
  else
    delete from public.products where id = p_product_id;
    return jsonb_build_object(
      'action', 'deleted',
      'product_id', p_product_id,
      'message', 'Product deleted permanently.'
    );
  end if;
end;
$$;

revoke all on function public.safe_delete_product(uuid) from public;
grant execute on function public.safe_delete_product(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- 11. SMART PRODUCT RECOMMENDATION ENGINE (TRANSPARENT RELEVANCE SCORE)
-- ---------------------------------------------------------------------------
create or replace function public.get_recommended_products(p_limit integer default 12)
returns table (
  id uuid,
  category_id uuid,
  category_name text,
  name text,
  slug text,
  brand text,
  description text,
  price numeric(12, 2),
  compare_at_price numeric(12, 2),
  stock_quantity integer,
  rating_avg numeric(3, 2),
  review_count integer,
  sales_count integer,
  view_count integer,
  primary_image_url text,
  relevance_score numeric(5, 2),
  score_breakdown jsonb
)
language sql
stable
security definer
set search_path = public
as $$
  with current_uid as (
    select auth.uid() as uid
  ),
  prefs as (
    select preferred_category_ids, preferred_brands, preferred_price_min, preferred_price_max
    from public.user_preferences
    where user_id = (select uid from current_uid)
  ),
  view_cats as (
    select p.category_id, count(*)::numeric as cnt
    from public.product_views pv
    join public.products p on p.id = pv.product_id
    where pv.user_id = (select uid from current_uid)
      and p.category_id is not null
    group by p.category_id
  ),
  wish_cats as (
    select p.category_id, count(*)::numeric as cnt
    from public.wishlists w
    join public.products p on p.id = w.product_id
    where w.user_id = (select uid from current_uid)
      and p.category_id is not null
    group by p.category_id
  ),
  purchase_cats as (
    select p.category_id, sum(oi.quantity)::numeric as cnt
    from public.orders o
    join public.order_items oi on oi.order_id = o.id
    join public.products p on p.id = oi.product_id
    where o.user_id = (select uid from current_uid)
      and o.status <> 'cancelled'
      and p.category_id is not null
    group by p.category_id
  ),
  max_pop as (
    select greatest(max(sales_count * 3 + view_count + rating_avg * 10), 1)::numeric as max_val
    from public.products
    where is_active = true
  ),
  scored as (
    select
      p.id,
      p.category_id,
      c.name as category_name,
      p.name,
      p.slug,
      p.brand,
      p.description,
      p.price,
      p.compare_at_price,
      p.stock_quantity,
      p.rating_avg,
      p.review_count,
      p.sales_count,
      p.view_count,
      (
        select pi.image_url
        from public.product_images pi
        where pi.product_id = p.id
        order by pi.is_primary desc, pi.sort_order asc
        limit 1
      ) as primary_image_url,
      -- 1) Preference match (max 30)
      (
        case
          when exists (select 1 from prefs pr where p.category_id = any(pr.preferred_category_ids)) then 22.0
          else 0.0
        end
        +
        case
          when p.brand is not null and exists (
            select 1 from prefs pr where lower(p.brand) = any(select lower(b) from unnest(pr.preferred_brands) b)
          ) then 8.0
          else 0.0
        end
      )::numeric as pref_pts,
      -- 2) View affinity (max 25)
      least(coalesce((select vc.cnt * 6.0 from view_cats vc where vc.category_id = p.category_id), 0.0), 25.0)::numeric as view_pts,
      -- 3) Wishlist affinity (max 20)
      least(
        coalesce((select wc.cnt * 8.0 from wish_cats wc where wc.category_id = p.category_id), 0.0)
        + case when exists (
            select 1 from public.wishlists w where w.user_id = (select uid from current_uid) and w.product_id = p.id
          ) then 6.0 else 0.0 end,
        20.0
      )::numeric as wish_pts,
      -- 4) Purchase history affinity (max 15)
      least(coalesce((select pc.cnt * 5.0 from purchase_cats pc where pc.category_id = p.category_id), 0.0), 15.0)::numeric as purchase_pts,
      -- 5) Popularity & rating (max 10)
      round(
        least(((p.sales_count * 3 + p.view_count + p.rating_avg * 10)::numeric / (select max_val from max_pop)) * 10.0, 10.0),
        2
      ) as popularity_pts
    from public.products p
    left join public.categories c on c.id = p.category_id
    where p.is_active = true
      and p.stock_quantity > 0
  )
  select
    s.id,
    s.category_id,
    s.category_name,
    s.name,
    s.slug,
    s.brand,
    s.description,
    s.price,
    s.compare_at_price,
    s.stock_quantity,
    s.rating_avg,
    s.review_count,
    s.sales_count,
    s.view_count,
    s.primary_image_url,
    round(least(s.pref_pts + s.view_pts + s.wish_pts + s.purchase_pts + s.popularity_pts, 100.0), 2) as relevance_score,
    jsonb_build_object(
      'preference_points', s.pref_pts,
      'view_affinity_points', s.view_pts,
      'wishlist_affinity_points', s.wish_pts,
      'purchase_affinity_points', s.purchase_pts,
      'popularity_points', s.popularity_pts,
      'note', 'Estimated weighted relevance score (0-100) from catalog signals; not a statistical purchase probability.'
    ) as score_breakdown
  from scored s
  order by relevance_score desc, s.sales_count desc, s.rating_avg desc
  limit greatest(coalesce(p_limit, 12), 1);
$$;

revoke all on function public.get_recommended_products(integer) from public;
grant execute on function public.get_recommended_products(integer) to authenticated, anon;

-- ---------------------------------------------------------------------------
-- 12. ADMIN DASHBOARD STATS RPC
-- ---------------------------------------------------------------------------
create or replace function public.get_admin_dashboard_stats()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_total_sales numeric(12, 2);
  v_total_orders integer;
  v_pending_orders integer;
  v_total_customers integer;
  v_total_products integer;
  v_low_stock integer;
  v_daily_sales jsonb;
  v_status_breakdown jsonb;
begin
  if not public.is_admin() then
    raise exception 'Administrator privileges required.';
  end if;

  select coalesce(sum(total_amount), 0)
  into v_total_sales
  from public.orders
  where status not in ('cancelled', 'refunded');

  select count(*) into v_total_orders from public.orders;
  select count(*) into v_pending_orders from public.orders where status in ('pending', 'confirmed', 'processing');
  select count(*) into v_total_customers from public.profiles where role = 'customer';
  select count(*) into v_total_products from public.products where is_active = true;
  select count(*) into v_low_stock from public.products where is_active = true and stock_quantity <= low_stock_threshold;

  select coalesce(jsonb_agg(row_to_json(d) order by d.day), '[]'::jsonb)
  into v_daily_sales
  from (
    select
      to_char(gs.day, 'YYYY-MM-DD') as day,
      coalesce(sum(o.total_amount) filter (where o.status not in ('cancelled', 'refunded')), 0)::numeric(12, 2) as revenue,
      count(o.id)::integer as orders
    from generate_series(current_date - interval '13 days', current_date, interval '1 day') as gs(day)
    left join public.orders o on date_trunc('day', o.created_at) = gs.day
    group by gs.day
  ) d;

  select coalesce(jsonb_object_agg(status, cnt), '{}'::jsonb)
  into v_status_breakdown
  from (
    select status, count(*)::integer as cnt
    from public.orders
    group by status
  ) s;

  return jsonb_build_object(
    'total_sales', v_total_sales,
    'total_orders', v_total_orders,
    'pending_orders', v_pending_orders,
    'total_customers', v_total_customers,
    'total_products', v_total_products,
    'low_stock_products', v_low_stock,
    'daily_sales', v_daily_sales,
    'status_breakdown', v_status_breakdown
  );
end;
$$;

revoke all on function public.get_admin_dashboard_stats() from public;
grant execute on function public.get_admin_dashboard_stats() to authenticated;
