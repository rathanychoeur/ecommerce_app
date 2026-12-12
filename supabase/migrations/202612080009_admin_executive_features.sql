-- Migration 0009: Executive Admin Dashboard Features
-- Adds coupons, subscribers, shipping_rates, enhanced dashboard stats RPC
-- (low stock items, most viewed products, subscriber/coupon/review counts),
-- and server-side coupon validation inside create_order_from_cart.

-- ---------------------------------------------------------------------------
-- 1. COUPONS & DISCOUNTS
-- ---------------------------------------------------------------------------
create table if not exists public.coupons (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  description text not null default '',
  discount_type text not null check (discount_type in ('percent', 'fixed')),
  discount_value numeric(12, 2) not null check (discount_value > 0),
  min_order_amount numeric(12, 2) not null default 0 check (min_order_amount >= 0),
  max_uses integer check (max_uses is null or max_uses > 0),
  used_count integer not null default 0 check (used_count >= 0),
  expires_at timestamptz,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

drop trigger if exists trg_coupons_updated_at on public.coupons;
create trigger trg_coupons_updated_at
before update on public.coupons
for each row execute function public.set_updated_at();

alter table public.coupons enable row level security;
drop policy if exists "coupons_public_active_read" on public.coupons;
create policy "coupons_public_active_read" on public.coupons
for select using (is_active = true or public.is_admin());
drop policy if exists "coupons_admin_all" on public.coupons;
create policy "coupons_admin_all" on public.coupons
for all using (public.is_admin()) with check (public.is_admin());

-- ---------------------------------------------------------------------------
-- 2. NEWSLETTER SUBSCRIBERS
-- ---------------------------------------------------------------------------
create table if not exists public.subscribers (
  id uuid primary key default gen_random_uuid(),
  email text not null unique,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

drop trigger if exists trg_subscribers_updated_at on public.subscribers;
create trigger trg_subscribers_updated_at
before update on public.subscribers
for each row execute function public.set_updated_at();

alter table public.subscribers enable row level security;
drop policy if exists "subscribers_public_insert" on public.subscribers;
create policy "subscribers_public_insert" on public.subscribers
for insert with check (true);
drop policy if exists "subscribers_admin_all" on public.subscribers;
create policy "subscribers_admin_all" on public.subscribers
for all using (public.is_admin()) with check (public.is_admin());

-- ---------------------------------------------------------------------------
-- 3. COUNTRY SHIPPING RATES
-- ---------------------------------------------------------------------------
create table if not exists public.shipping_rates (
  id uuid primary key default gen_random_uuid(),
  country_id integer references public.countries (id) on delete cascade,
  country_name text not null,
  amount numeric(12, 2) not null check (amount >= 0),
  is_default_fallback boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (country_name)
);

drop trigger if exists trg_shipping_rates_updated_at on public.shipping_rates;
create trigger trg_shipping_rates_updated_at
before update on public.shipping_rates
for each row execute function public.set_updated_at();

alter table public.shipping_rates enable row level security;
drop policy if exists "shipping_rates_public_read" on public.shipping_rates;
create policy "shipping_rates_public_read" on public.shipping_rates
for select using (true);
drop policy if exists "shipping_rates_admin_all" on public.shipping_rates;
create policy "shipping_rates_admin_all" on public.shipping_rates
for all using (public.is_admin()) with check (public.is_admin());

-- ---------------------------------------------------------------------------
-- 4. GRANTS FOR NEW TABLES
-- ---------------------------------------------------------------------------
grant select on public.coupons, public.shipping_rates to anon, authenticated;
grant insert on public.subscribers to anon, authenticated;
grant insert, update, delete on public.coupons, public.shipping_rates to authenticated;
grant select, update, delete on public.subscribers to authenticated;

-- ---------------------------------------------------------------------------
-- 5. SEED STARTER COUPONS, SUBSCRIBERS (from ecommerceweb), SHIPPING RATES
-- ---------------------------------------------------------------------------
insert into public.coupons (code, description, discount_type, discount_value, min_order_amount, max_uses, is_active)
values
  ('WELCOME10', '10% off your order over $20', 'percent', 10.00, 20.00, 500, true),
  ('AURA15', '$15 off orders over $100', 'fixed', 15.00, 100.00, 200, true),
  ('FREESHIP5', '$5 off standard shipping', 'fixed', 5.00, 30.00, 300, true)
on conflict (code) do nothing;

insert into public.subscribers (email, is_active)
values
  ('ruth@mail.com', true),
  ('kimberly@mail.com', true),
  ('gregobn@mail.com', true),
  ('morgan.sarahh5@mail.com', true),
  ('greenwd1154@mail.com', true),
  ('awsm785@mail.com', true)
on conflict (email) do nothing;

insert into public.shipping_rates (country_id, country_name, amount, is_default_fallback)
values
  (228, 'United Arab Emirates', 11.00, false),
  (167, 'Pakistan', 10.00, false),
  (13, 'Australia', 8.00, false),
  (230, 'United States', 0.00, false),
  (36, 'Cambodia', 2.50, false),
  (null, 'Rest of World (Default)', 15.00, true)
on conflict (country_name) do nothing;

-- ---------------------------------------------------------------------------
-- 6. SERVER-SIDE COUPON-AWARE CHECKOUT RPC
-- ---------------------------------------------------------------------------
alter table public.orders add column if not exists coupon_code text;

drop function if exists public.create_order_from_cart(uuid, text, text, text, uuid);

create or replace function public.create_order_from_cart(
  p_address_id uuid,
  p_payment_method text,
  p_shipping_method text default 'standard',
  p_customer_notes text default null,
  p_idempotency_key uuid default null,
  p_coupon_code text default null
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
  v_req_qty integer;
  v_item_count integer := 0;
  v_subtotal numeric(12, 2) := 0;
  v_shipping_fee numeric(12, 2) := 0;
  v_discount numeric(12, 2) := 0;
  v_coupon record;
  v_clean_coupon text;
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

  if p_idempotency_key is not null then
    select o.id, o.order_number, o.total_amount, o.subtotal, o.shipping_fee, o.discount_amount, o.status, o.payment_status, o.payment_method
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
        'discount_amount', v_existing_order.discount_amount,
        'total_amount', v_existing_order.total_amount,
        'status', v_existing_order.status,
        'payment_status', v_existing_order.payment_status,
        'payment_method', v_existing_order.payment_method,
        'idempotent_replay', true
      );
    end if;
  end if;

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

  select id into v_cart_id from public.carts where user_id = v_user_id;
  if v_cart_id is null then
    raise exception 'Shopping cart is empty.';
  end if;

  for v_item in
    select p.id as product_id, p.name as product_name, p.price as unit_price, p.stock_quantity, p.is_active
    from public.products p
    where p.id in (select ci.product_id from public.cart_items ci where ci.cart_id = v_cart_id)
    order by p.id
    for update of p
  loop
    v_item_count := v_item_count + 1;

    select coalesce(sum(ci.quantity), 0)::integer
    into v_req_qty
    from public.cart_items ci
    where ci.cart_id = v_cart_id and ci.product_id = v_item.product_id;

    if not v_item.is_active then
      raise exception 'Product "%" is no longer available.', v_item.product_name;
    end if;

    if v_req_qty <= 0 then
      raise exception 'Invalid quantity for product "%".', v_item.product_name;
    end if;

    if v_item.stock_quantity < v_req_qty then
      raise exception 'Insufficient stock for "%". Available: %, requested: %.',
        v_item.product_name, v_item.stock_quantity, v_req_qty;
    end if;

    v_subtotal := v_subtotal + (v_item.unit_price * v_req_qty);
  end loop;

  if v_item_count = 0 then
    raise exception 'Shopping cart is empty.';
  end if;

  -- Server-side coupon validation & discount calculation
  v_clean_coupon := upper(nullif(trim(coalesce(p_coupon_code, '')), ''));
  if v_clean_coupon is not null then
    select * into v_coupon
    from public.coupons
    where upper(code) = v_clean_coupon
      and is_active = true
    for update;

    if not found then
      raise exception 'Coupon code "%" is invalid or inactive.', v_clean_coupon;
    end if;

    if v_coupon.expires_at is not null and v_coupon.expires_at < now() then
      raise exception 'Coupon code "%" has expired.', v_clean_coupon;
    end if;

    if v_coupon.max_uses is not null and v_coupon.used_count >= v_coupon.max_uses then
      raise exception 'Coupon code "%" has reached its redemption limit.', v_clean_coupon;
    end if;

    if v_subtotal < v_coupon.min_order_amount then
      raise exception 'Coupon "%" requires a minimum subtotal of $%.', v_clean_coupon, v_coupon.min_order_amount;
    end if;

    if v_coupon.discount_type = 'percent' then
      v_discount := round((v_subtotal * v_coupon.discount_value / 100.0)::numeric, 2);
    else
      v_discount := v_coupon.discount_value;
    end if;
    v_discount := least(v_discount, v_subtotal);

    update public.coupons set used_count = used_count + 1 where id = v_coupon.id;
  end if;

  if p_shipping_method = 'express' then
    v_shipping_fee := 12.00;
  else
    v_shipping_fee := case when v_subtotal >= 100.00 then 0.00 else 5.00 end;
  end if;

  v_total := greatest(0, (v_subtotal - v_discount) + v_shipping_fee);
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
    shipping_address, customer_notes, estimated_delivery_at, coupon_code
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
    v_discount,
    v_total,
    'USD',
    v_shipping_snapshot,
    nullif(trim(coalesce(p_customer_notes, '')), ''),
    case when p_shipping_method = 'express' then now() + interval '2 days' else now() + interval '5 days' end,
    v_clean_coupon
  )
  returning id into v_order_id;

  for v_item in
    select
      ci.quantity,
      ci.selected_size,
      ci.selected_color,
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
      unit_price, quantity, line_total, selected_size, selected_color
    )
    values (
      v_order_id,
      v_item.product_id,
      v_item.product_name,
      v_item.product_sku,
      v_primary_img,
      v_item.unit_price,
      v_item.quantity,
      v_item.unit_price * v_item.quantity,
      v_item.selected_size,
      v_item.selected_color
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
    'discount_amount', v_discount,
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

revoke all on function public.create_order_from_cart(uuid, text, text, text, uuid, text) from public;
grant execute on function public.create_order_from_cart(uuid, text, text, text, uuid, text) to authenticated;

-- ---------------------------------------------------------------------------
-- 7. EXECUTIVE DASHBOARD STATS RPC (ENHANCED FOR NEW UI PANELS)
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
  v_paid_transactions integer;
  v_total_orders integer;
  v_completed_orders integer;
  v_pending_orders integer;
  v_total_customers integer;
  v_total_subscribers integer;
  v_total_products integer;
  v_low_stock integer;
  v_total_coupons integer;
  v_total_reviews integer;
  v_daily_sales jsonb;
  v_status_breakdown jsonb;
  v_low_stock_items jsonb;
  v_most_viewed_items jsonb;
begin
  if not public.is_admin() then
    raise exception 'Administrator privileges required.';
  end if;

  select coalesce(sum(total_amount), 0)
  into v_total_sales
  from public.orders
  where status not in ('cancelled', 'refunded');

  select count(*) into v_paid_transactions from public.payments where status = 'paid';
  select count(*) into v_total_orders from public.orders;
  select count(*) into v_completed_orders from public.orders where status = 'delivered';
  select count(*) into v_pending_orders from public.orders where status in ('pending', 'confirmed', 'processing');
  select count(*) into v_total_customers from public.profiles where role = 'customer';
  select count(*) into v_total_subscribers from public.subscribers where is_active = true;
  select count(*) into v_total_products from public.products where is_active = true;
  select count(*) into v_low_stock from public.products where is_active = true and stock_quantity <= low_stock_threshold;
  select count(*) into v_total_coupons from public.coupons;
  select count(*) into v_total_reviews from public.reviews;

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

  select coalesce(jsonb_agg(row_to_json(ls)), '[]'::jsonb)
  into v_low_stock_items
  from (
    select
      p.id,
      p.name,
      p.price,
      p.stock_quantity,
      p.low_stock_threshold,
      (
        select pi.image_url
        from public.product_images pi
        where pi.product_id = p.id
        order by pi.is_primary desc, pi.sort_order asc
        limit 1
      ) as primary_image_url
    from public.products p
    where p.is_active = true and p.stock_quantity <= p.low_stock_threshold
    order by p.stock_quantity asc, p.name asc
    limit 6
  ) ls;

  select coalesce(jsonb_agg(row_to_json(mv)), '[]'::jsonb)
  into v_most_viewed_items
  from (
    select
      p.id,
      p.name,
      p.price,
      p.view_count,
      p.sales_count,
      (
        select pi.image_url
        from public.product_images pi
        where pi.product_id = p.id
        order by pi.is_primary desc, pi.sort_order asc
        limit 1
      ) as primary_image_url
    from public.products p
    where p.is_active = true
    order by p.view_count desc, p.sales_count desc
    limit 5
  ) mv;

  return jsonb_build_object(
    'total_sales', v_total_sales,
    'paid_transactions', v_paid_transactions,
    'total_orders', v_total_orders,
    'completed_orders', v_completed_orders,
    'pending_orders', v_pending_orders,
    'total_customers', v_total_customers,
    'total_subscribers', v_total_subscribers,
    'total_products', v_total_products,
    'low_stock_products', v_low_stock,
    'total_coupons', v_total_coupons,
    'total_reviews', v_total_reviews,
    'daily_sales', v_daily_sales,
    'status_breakdown', v_status_breakdown,
    'low_stock_items', v_low_stock_items,
    'most_viewed_items', v_most_viewed_items
  );
end;
$$;
