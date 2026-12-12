-- Migration 0018: Complete Audit Fixes
-- 1. Staff & Manager role permissions (is_admin + is_super_admin + has_admin_permission)
-- 2. Store Settings payment toggle enforcement in create_order_from_cart
-- 3. Country-based shipping_rates integration in create_order_from_cart
-- 4. Product Variants table (per size/color stock & price overrides) + checkout validation
-- 5. Single-item Direct Buy Now support in create_order_from_cart (p_buy_now_item)
-- 6. Refund audit coin_transactions ledger + stock restoration for refunded status

-- ---------------------------------------------------------------------------
-- 1. ROLE & GRANULAR PERMISSION HELPERS
-- ---------------------------------------------------------------------------
create or replace function public.is_super_admin()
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

revoke all on function public.is_super_admin() from public;
grant execute on function public.is_super_admin() to authenticated, anon;

create or replace function public.has_admin_permission(p_perm text)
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
      and is_active = true
      and (
        role in ('admin', 'manager')
        or (
          role = 'staff'
          and (
            p_perm is null
            or coalesce(p_perm = any(staff_permissions), false)
          )
        )
      )
  );
$$;

revoke all on function public.has_admin_permission(text) from public;
grant execute on function public.has_admin_permission(text) to authenticated, anon;

-- Unlock Admin Dashboard & RLS access for active admin, manager, and staff users.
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
      and role in ('admin', 'manager', 'staff')
      and is_active = true
  );
$$;

revoke all on function public.is_admin() from public;
grant execute on function public.is_admin() to authenticated, anon;

-- Keep privilege-sensitive role changes & Wallet PIN resets restricted to super-admins
create or replace function public.admin_update_user_role(
  p_user_id uuid,
  p_role text,
  p_permissions text[] default '{}',
  p_is_active boolean default true
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_super_admin() then
    raise exception 'Full Administrator privileges required to change roles.';
  end if;

  if p_role not in ('customer', 'staff', 'manager', 'admin') then
    raise exception 'Invalid role: %', p_role;
  end if;

  if p_user_id = auth.uid() and p_role <> 'admin' then
    raise exception 'You cannot remove your own admin role.';
  end if;

  update public.profiles
  set
    role = p_role,
    staff_permissions = coalesce(p_permissions, '{}'),
    is_active = coalesce(p_is_active, true)
  where id = p_user_id;

  return jsonb_build_object('user_id', p_user_id, 'role', p_role);
end;
$$;

create or replace function public.admin_reset_wallet_pin(
  p_user_id uuid,
  p_new_pin text default null,
  p_clear_pin boolean default false,
  p_note text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_wallet record;
begin
  if not public.is_super_admin() then
    raise exception 'Full Administrator authorization required to reset Wallet PIN.';
  end if;

  if p_user_id is null or not exists (
    select 1 from public.profiles where id = p_user_id
  ) then
    raise exception 'Target customer account not found.';
  end if;

  insert into public.wallets (user_id)
  values (p_user_id)
  on conflict (user_id) do nothing;

  select * into v_wallet
  from public.wallets
  where user_id = p_user_id
  for update;

  if coalesce(p_clear_pin, false) then
    delete from public.wallet_secrets where wallet_id = v_wallet.id;
    update public.wallets set has_pin = false where id = v_wallet.id;

    insert into public.notifications (user_id, title, body, type)
    values (
      p_user_id,
      'Wallet PIN Cleared',
      coalesce(nullif(trim(p_note), ''), 'Your forgotten Wallet PIN was cleared by Admin. Open Aura Wallet and tap Set Wallet PIN to choose a new PIN.'),
      'system'
    );

    return jsonb_build_object('user_id', p_user_id, 'wallet_id', v_wallet.id, 'has_pin', false, 'action', 'cleared');
  end if;

  if p_new_pin is null or trim(p_new_pin) !~ '^[0-9]{4,6}$' then
    raise exception 'New Wallet PIN must be 4 to 6 numeric digits.';
  end if;

  insert into public.wallet_secrets (wallet_id, pin_hash, failed_attempts, locked_until, updated_at)
  values (
    v_wallet.id,
    extensions.crypt(trim(p_new_pin), extensions.gen_salt('bf')),
    0,
    null,
    now()
  )
  on conflict (wallet_id) do update
  set
    pin_hash = excluded.pin_hash,
    failed_attempts = 0,
    locked_until = null,
    updated_at = now();

  update public.wallets set has_pin = true where id = v_wallet.id;

  insert into public.notifications (user_id, title, body, type)
  values (
    p_user_id,
    'Wallet PIN Reset by Admin',
    coalesce(nullif(trim(p_note), ''), 'Your Wallet PIN was reset and unlocked by Admin. You can change it anytime in Aura Wallet -> Change PIN.'),
    'system'
  );

  return jsonb_build_object('user_id', p_user_id, 'wallet_id', v_wallet.id, 'has_pin', true, 'action', 'reset');
end;
$$;

-- ---------------------------------------------------------------------------
-- 2. PRODUCT VARIANTS TABLE (PER SIZE/COLOR STOCK & PRICE OVERRIDES)
-- ---------------------------------------------------------------------------
create table if not exists public.product_variants (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products (id) on delete cascade,
  size_name text not null default '',
  color_name text not null default '',
  stock_quantity integer not null default 0 check (stock_quantity >= 0),
  price_override numeric(12, 2) check (price_override is null or price_override >= 0),
  sku text,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (product_id, size_name, color_name)
);

create index if not exists idx_product_variants_product on public.product_variants (product_id);

drop trigger if exists trg_product_variants_updated_at on public.product_variants;
create trigger trg_product_variants_updated_at
before update on public.product_variants
for each row execute function public.set_updated_at();

alter table public.product_variants enable row level security;
drop policy if exists "product_variants_public_read" on public.product_variants;
create policy "product_variants_public_read" on public.product_variants
for select using (is_active = true or public.is_admin());
drop policy if exists "product_variants_admin_all" on public.product_variants;
create policy "product_variants_admin_all" on public.product_variants
for all using (public.has_admin_permission('products'))
with check (public.has_admin_permission('products'));

grant select on public.product_variants to anon, authenticated;
grant all on public.product_variants to service_role;

-- ---------------------------------------------------------------------------
-- 3. FIX ORDER STATUS & WALLET REFUND STOCK + COIN LEDGER AUDIT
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
  if not public.has_admin_permission('orders') then
    raise exception 'Orders permission required.';
  end if;

  if p_status not in ('pending', 'confirmed', 'processing', 'shipped', 'delivered', 'cancelled', 'refunded') then
    raise exception 'Invalid order status: %', p_status;
  end if;

  select * into v_order from public.orders where id = p_order_id for update;
  if not found then
    raise exception 'Order not found.';
  end if;

  -- Restore stock if moving into cancelled or refunded from an active/non-restored status
  if p_status in ('cancelled', 'refunded')
     and v_order.status not in ('cancelled', 'refunded') then
    for v_item in
      select product_id, quantity, selected_size, selected_color
      from public.order_items
      where order_id = p_order_id and product_id is not null
    loop
      update public.products
      set
        stock_quantity = stock_quantity + v_item.quantity,
        sales_count = greatest(0, sales_count - v_item.quantity)
      where id = v_item.product_id;

      update public.product_variants
      set stock_quantity = stock_quantity + v_item.quantity
      where product_id = v_item.product_id
        and size_name = coalesce(v_item.selected_size, '')
        and color_name = coalesce(v_item.selected_color, '');
    end loop;
  end if;

  update public.orders
  set
    status = p_status,
    tracking_number = coalesce(nullif(trim(p_tracking_number), ''), tracking_number),
    confirmed_at = case when p_status = 'confirmed' and confirmed_at is null then now() else confirmed_at end,
    shipped_at = case when p_status = 'shipped' and shipped_at is null then now() else shipped_at end,
    delivered_at = case when p_status = 'delivered' and delivered_at is null then now() else delivered_at end,
    cancelled_at = case when p_status in ('cancelled', 'refunded') and cancelled_at is null then now() else cancelled_at end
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

create or replace function public.admin_refund_order_to_wallet(
  p_order_id uuid,
  p_reason text default 'Refunded to customer Aura Wallet'
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_order record;
  v_cust_profile record;
  v_wallet record;
  v_item record;
  v_new_balance numeric(12, 2);
  v_new_coins integer;
  v_already_restored boolean := false;
begin
  if not public.has_admin_permission('payments') then
    raise exception 'Payments permission required.';
  end if;

  select * into v_order
  from public.orders
  where id = p_order_id
  for update;

  if not found then
    raise exception 'Order not found.';
  end if;

  if v_order.status = 'refunded' or v_order.payment_status = 'refunded' then
    raise exception 'Order has already been refunded.';
  end if;

  if v_order.payment_status <> 'paid' then
    raise exception 'Only paid orders can be refunded to wallet.';
  end if;

  v_already_restored := v_order.status in ('cancelled', 'refunded');

  insert into public.wallets (user_id) values (v_order.user_id) on conflict (user_id) do nothing;
  select * into v_wallet from public.wallets where user_id = v_order.user_id for update;

  v_new_balance := v_wallet.balance + v_order.total_amount;

  update public.orders
  set
    status = 'refunded',
    payment_status = 'refunded',
    cancelled_at = coalesce(cancelled_at, now())
  where id = p_order_id;

  update public.payments
  set status = 'refunded', failure_reason = coalesce(nullif(trim(p_reason), ''), 'Refunded to wallet')
  where order_id = p_order_id and status = 'paid';

  if v_order.total_amount > 0 then
    update public.wallets set balance = v_new_balance where id = v_wallet.id;

    insert into public.wallet_transactions (
      wallet_id, user_id, tx_type, amount, balance_after, status,
      title, reference_type, reference_id, idempotency_key
    ) values (
      v_wallet.id, v_order.user_id, 'order_refund', v_order.total_amount, v_new_balance, 'completed',
      'Order Refund (' || v_order.order_number || ')',
      'order', p_order_id::text, 'ord_ref:' || p_order_id::text
    );
  end if;

  if coalesce(v_order.coins_used, 0) > 0 then
    select * into v_cust_profile from public.profiles where id = v_order.user_id for update;
    v_new_coins := v_cust_profile.coin_balance + v_order.coins_used;

    update public.profiles
    set coin_balance = v_new_coins
    where id = v_order.user_id;

    insert into public.coin_transactions (
      user_id, amount, balance_after, tx_type, title, reference_id
    ) values (
      v_order.user_id,
      v_order.coins_used,
      v_new_coins,
      'refund',
      'Coins refunded on Order ' || v_order.order_number,
      p_order_id::text
    );
  end if;

  if not v_already_restored then
    for v_item in
      select product_id, quantity, selected_size, selected_color
      from public.order_items
      where order_id = p_order_id and product_id is not null
    loop
      update public.products
      set
        stock_quantity = stock_quantity + v_item.quantity,
        sales_count = greatest(0, sales_count - v_item.quantity)
      where id = v_item.product_id;

      update public.product_variants
      set stock_quantity = stock_quantity + v_item.quantity
      where product_id = v_item.product_id
        and size_name = coalesce(v_item.selected_size, '')
        and color_name = coalesce(v_item.selected_color, '');
    end loop;
  end if;

  insert into public.notifications (user_id, title, body, type, related_order_id)
  values (
    v_order.user_id,
    'Order ' || v_order.order_number || ' Refunded to Wallet',
    '$' || to_char(v_order.total_amount, 'FM999999990.00') || ' credited back to your Aura Wallet.',
    'payment',
    p_order_id
  );

  return jsonb_build_object(
    'order_id', p_order_id,
    'refunded_amount', v_order.total_amount,
    'wallet_balance', v_new_balance,
    'coins_refunded', coalesce(v_order.coins_used, 0)
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- 4. COMPLETE CHECKOUT RPC (STORE SETTINGS + COUNTRY SHIPPING + VARIANTS + BUY NOW)
-- ---------------------------------------------------------------------------
drop function if exists public.create_order_from_cart(uuid, text, text, text, uuid, text, text, integer, text);

create or replace function public.create_order_from_cart(
  p_address_id uuid,
  p_payment_method text,
  p_shipping_method text default 'standard',
  p_customer_notes text default null,
  p_idempotency_key uuid default null,
  p_coupon_code text default null,
  p_currency text default 'USD',
  p_coins_to_use integer default 0,
  p_wallet_pin text default null,
  p_buy_now_item jsonb default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_user_id uuid;
  v_profile record;
  v_settings record;
  v_wallet record;
  v_new_wallet_balance numeric(12, 2);
  v_cart_id uuid;
  v_address record;
  v_existing_order record;
  v_existing_payment record;
  v_ship record;
  v_country_rate numeric(12, 2);
  v_shipping_snapshot jsonb;
  v_item record;
  v_variant record;
  v_effective_price numeric(12, 2);
  v_total_prod_qty integer;
  v_item_count integer := 0;
  v_subtotal numeric(12, 2) := 0;
  v_shipping_fee numeric(12, 2) := 0;
  v_coupon_discount numeric(12, 2) := 0;
  v_coin_discount numeric(12, 2) := 0;
  v_total_discount numeric(12, 2) := 0;
  v_coins_per_usd integer := 100;
  v_requested_coins integer := 0;
  v_actual_coins integer := 0;
  v_remaining_before_coins numeric(12, 2) := 0;
  v_coupon record;
  v_clean_coupon text;
  v_clean_ship_code text;
  v_total_usd numeric(12, 2) := 0;
  v_pay_currency text;
  v_pay_amount numeric(12, 2) := 0;
  v_exchange_rate numeric(12, 2) := 4100.00;
  v_order_id uuid;
  v_order_number text;
  v_order_status text := 'pending';
  v_payment_id uuid;
  v_payment_status text;
  v_payment_provider text;
  v_expires_at timestamptz;
  v_tx_ref text;
  v_primary_img text;
  v_buy_now_pid uuid;
  v_buy_now_qty integer;
  v_buy_now_size text;
  v_buy_now_color text;
begin
  v_user_id := auth.uid();
  if v_user_id is null then
    raise exception 'Authentication required to checkout.';
  end if;

  select * into v_profile
  from public.profiles
  where id = v_user_id and is_active = true
  for update;

  if not found then
    raise exception 'User account is inactive.';
  end if;

  select * into v_settings from public.store_settings where id = 1;
  if found then
    v_exchange_rate := v_settings.usd_to_khr_rate;
    v_coins_per_usd := v_settings.coins_per_usd;
  end if;

  if p_payment_method not in ('cod', 'bakong_khqr', 'wallet') then
    if p_payment_method = 'online_gateway' then
      raise exception 'Online Card / Gateway is not configured on this store yet.';
    end if;
    raise exception 'Unsupported payment method: %', p_payment_method;
  end if;

  if found then
    if p_payment_method = 'cod' and not coalesce(v_settings.cod_enabled, true) then
      raise exception 'Cash on Delivery is currently disabled in Store Settings.';
    end if;
    if p_payment_method = 'bakong_khqr' and not coalesce(v_settings.khqr_enabled, true) then
      raise exception 'Bakong KHQR payment is currently disabled in Store Settings.';
    end if;
    if p_payment_method = 'wallet' and not coalesce(v_settings.wallet_enabled, true) then
      raise exception 'Aura Wallet payment is currently disabled in Store Settings.';
    end if;
  end if;

  v_clean_ship_code := lower(coalesce(nullif(trim(p_shipping_method), ''), 'standard'));
  select *
  into v_ship
  from public.shipping_methods
  where lower(code) = v_clean_ship_code
    and is_active = true;

  if not found then
    raise exception 'Selected shipping method "%" is unavailable.', p_shipping_method;
  end if;

  v_pay_currency := upper(coalesce(nullif(trim(p_currency), ''), 'USD'));
  if v_pay_currency not in ('USD', 'KHR') then
    raise exception 'Unsupported payment currency: %', v_pay_currency;
  end if;

  if p_idempotency_key is not null then
    select o.id, o.order_number, o.total_amount, o.subtotal, o.shipping_fee, o.discount_amount, o.status, o.payment_status, o.payment_method, o.coins_used, o.coin_discount_amount
    into v_existing_order
    from public.orders o
    where o.user_id = v_user_id and o.idempotency_key = p_idempotency_key;

    if found then
      select id, amount, currency, transaction_reference, expires_at
      into v_existing_payment
      from public.payments
      where order_id = v_existing_order.id
      order by created_at desc
      limit 1;

      return jsonb_build_object(
        'order_id', v_existing_order.id,
        'order_number', v_existing_order.order_number,
        'payment_id', v_existing_payment.id,
        'subtotal', v_existing_order.subtotal,
        'shipping_fee', v_existing_order.shipping_fee,
        'discount_amount', v_existing_order.discount_amount,
        'coins_used', v_existing_order.coins_used,
        'coin_discount_amount', v_existing_order.coin_discount_amount,
        'total_amount', v_existing_order.total_amount,
        'payment_amount', v_existing_payment.amount,
        'payment_currency', v_existing_payment.currency,
        'status', v_existing_order.status,
        'payment_status', v_existing_order.payment_status,
        'payment_method', v_existing_order.payment_method,
        'transaction_reference', v_existing_payment.transaction_reference,
        'expires_at', v_existing_payment.expires_at,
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
    'country', v_address.country,
    'shipping_method_name', v_ship.name
  );

  -- Build validated items list (either Direct Buy Now single item OR regular cart_items)
  create temp table _checkout_items (
    product_id uuid,
    product_name text,
    product_sku text,
    unit_price numeric(12, 2),
    quantity integer,
    selected_size text,
    selected_color text,
    variant_id uuid
  ) on commit drop;

  if p_buy_now_item is not null then
    v_buy_now_pid := (p_buy_now_item ->> 'product_id')::uuid;
    v_buy_now_qty := coalesce((p_buy_now_item ->> 'quantity')::integer, 1);
    v_buy_now_size := coalesce(p_buy_now_item ->> 'selected_size', '');
    v_buy_now_color := coalesce(p_buy_now_item ->> 'selected_color', '');

    if v_buy_now_pid is null or v_buy_now_qty <= 0 then
      raise exception 'Invalid Buy Now item.';
    end if;

    select * into v_item
    from public.products
    where id = v_buy_now_pid
    for update;

    if not found or not v_item.is_active then
      raise exception 'Selected product is unavailable.';
    end if;

    if v_item.stock_quantity < v_buy_now_qty then
      raise exception 'Insufficient stock for "%". Available: %, requested: %.',
        v_item.name, v_item.stock_quantity, v_buy_now_qty;
    end if;

    select * into v_variant
    from public.product_variants
    where product_id = v_buy_now_pid
      and size_name = v_buy_now_size
      and color_name = v_buy_now_color
      and is_active = true
    for update;

    if found then
      if v_variant.stock_quantity < v_buy_now_qty then
        raise exception 'Insufficient stock for selected variant (% / %). Available: %, requested: %.',
          coalesce(nullif(v_buy_now_size, ''), '-'),
          coalesce(nullif(v_buy_now_color, ''), '-'),
          v_variant.stock_quantity,
          v_buy_now_qty;
      end if;
      v_effective_price := coalesce(v_variant.price_override, v_item.price);
    else
      v_effective_price := v_item.price;
    end if;

    insert into _checkout_items values (
      v_item.id, v_item.name, coalesce(v_variant.sku, v_item.sku), v_effective_price,
      v_buy_now_qty, v_buy_now_size, v_buy_now_color, v_variant.id
    );
    v_subtotal := v_effective_price * v_buy_now_qty;
    v_item_count := 1;
  else
    select id into v_cart_id from public.carts where user_id = v_user_id;
    if v_cart_id is null then
      raise exception 'Shopping cart is empty.';
    end if;

    -- Lock product rows first & validate aggregate + per-variant stock
    for v_item in
      select
        ci.quantity,
        ci.selected_size,
        ci.selected_color,
        p.id as product_id,
        p.name as product_name,
        p.sku as product_sku,
        p.price as base_price,
        p.stock_quantity,
        p.is_active
      from public.cart_items ci
      join public.products p on p.id = ci.product_id
      where ci.cart_id = v_cart_id
      order by p.id, ci.created_at
      for update of p
    loop
      v_item_count := v_item_count + 1;

      if not v_item.is_active then
        raise exception 'Product "%" is no longer available.', v_item.product_name;
      end if;

      if v_item.quantity <= 0 then
        raise exception 'Invalid quantity for product "%".', v_item.product_name;
      end if;

      select coalesce(sum(ci.quantity), 0)::integer
      into v_total_prod_qty
      from public.cart_items ci
      where ci.cart_id = v_cart_id and ci.product_id = v_item.product_id;

      if v_item.stock_quantity < v_total_prod_qty then
        raise exception 'Insufficient stock for "%". Available: %, requested: %.',
          v_item.product_name, v_item.stock_quantity, v_total_prod_qty;
      end if;

      select * into v_variant
      from public.product_variants
      where product_id = v_item.product_id
        and size_name = coalesce(v_item.selected_size, '')
        and color_name = coalesce(v_item.selected_color, '')
        and is_active = true
      for update;

      if found then
        if v_variant.stock_quantity < v_item.quantity then
          raise exception 'Insufficient stock for "%" (% / %). Available: %, requested: %.',
            v_item.product_name,
            coalesce(nullif(v_item.selected_size, ''), '-'),
            coalesce(nullif(v_item.selected_color, ''), '-'),
            v_variant.stock_quantity,
            v_item.quantity;
        end if;
        v_effective_price := coalesce(v_variant.price_override, v_item.base_price);
      else
        v_effective_price := v_item.base_price;
      end if;

      insert into _checkout_items values (
        v_item.product_id, v_item.product_name, coalesce(v_variant.sku, v_item.product_sku),
        v_effective_price, v_item.quantity, coalesce(v_item.selected_size, ''),
        coalesce(v_item.selected_color, ''), v_variant.id
      );

      v_subtotal := v_subtotal + (v_effective_price * v_item.quantity);
    end loop;

    if v_item_count = 0 then
      raise exception 'Shopping cart is empty.';
    end if;
  end if;

  -- Validate optional promo coupon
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
      v_coupon_discount := round((v_subtotal * v_coupon.discount_value / 100.0)::numeric, 2);
    else
      v_coupon_discount := v_coupon.discount_value;
    end if;
    v_coupon_discount := least(v_coupon_discount, v_subtotal);

    update public.coupons set used_count = used_count + 1 where id = v_coupon.id;
  end if;

  -- Country-based shipping rate + shipping_methods fee
  select amount into v_country_rate
  from public.shipping_rates
  where lower(trim(country_name)) = lower(trim(coalesce(v_address.country, '')))
  limit 1;

  if not found then
    select amount into v_country_rate
    from public.shipping_rates
    where is_default_fallback = true
    limit 1;
  end if;

  if v_ship.free_over_amount is not null and v_subtotal >= v_ship.free_over_amount then
    v_shipping_fee := 0.00;
  elsif v_ship.price = 0 then
    v_shipping_fee := 0.00;
  elsif v_ship.code = 'standard' and v_country_rate is not null then
    v_shipping_fee := v_country_rate;
  elsif v_country_rate is not null then
    v_shipping_fee := greatest(v_ship.price, v_country_rate);
  else
    v_shipping_fee := v_ship.price;
  end if;

  v_remaining_before_coins := greatest(0, (v_subtotal - v_coupon_discount) + v_shipping_fee);

  v_requested_coins := greatest(0, coalesce(p_coins_to_use, 0));
  if v_requested_coins > 0 then
    if v_requested_coins > v_profile.coin_balance then
      raise exception 'Insufficient coin balance (available: %, requested: %).',
        v_profile.coin_balance, v_requested_coins;
    end if;

    v_actual_coins := least(
      v_requested_coins,
      ceil(v_remaining_before_coins * v_coins_per_usd)::integer
    );
    v_coin_discount := least(
      v_remaining_before_coins,
      round((v_actual_coins::numeric / v_coins_per_usd)::numeric, 2)
    );
    v_actual_coins := least(
      v_actual_coins,
      round((v_coin_discount * v_coins_per_usd)::numeric, 0)::integer
    );
  end if;

  v_total_discount := v_coupon_discount + v_coin_discount;
  v_total_usd := greatest(0, v_remaining_before_coins - v_coin_discount);

  if p_payment_method = 'wallet' and v_total_usd > 0 then
    select * into v_wallet
    from public.wallets
    where user_id = v_user_id
    for update;

    if not found then
      raise exception 'Wallet not found. Please open your Wallet first.';
    end if;

    if v_wallet.is_frozen then
      raise exception 'Wallet is frozen. Choose another payment method.';
    end if;

    perform public._verify_wallet_pin_internal(v_wallet.id, p_wallet_pin);

    if v_wallet.balance < v_total_usd then
      raise exception 'Insufficient wallet balance (available: $%, required: $%).',
        v_wallet.balance, v_total_usd;
    end if;
  end if;

  if v_pay_currency = 'KHR' then
    v_pay_amount := round((v_total_usd * v_exchange_rate)::numeric, 0);
  else
    v_pay_amount := v_total_usd;
  end if;

  v_order_number := 'ORD-' || to_char(now() at time zone 'UTC', 'YYYYMMDD') || '-' ||
                    upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 6));

  if v_total_usd = 0 then
    v_order_status := 'confirmed';
    v_payment_status := 'paid';
    v_payment_provider := 'aura_coins';
    v_expires_at := null;
    v_tx_ref := 'COIN-' || v_order_number;
  elsif p_payment_method = 'wallet' then
    v_order_status := 'confirmed';
    v_payment_status := 'paid';
    v_payment_provider := 'aura_wallet';
    v_expires_at := null;
    v_tx_ref := 'WAL-' || v_order_number;
  elsif p_payment_method = 'cod' then
    v_payment_status := 'pending';
    v_payment_provider := 'manual_cod';
    v_expires_at := null;
    v_tx_ref := 'COD-' || v_order_number;
  else
    v_payment_status := 'pending';
    v_payment_provider := 'bakong_khqr';
    v_expires_at := now() + interval '15 minutes';
    v_tx_ref := 'KHQR-' || v_order_number;
  end if;

  insert into public.orders (
    order_number, user_id, idempotency_key, status, payment_status, payment_method,
    shipping_method, subtotal, shipping_fee, discount_amount, total_amount, currency,
    shipping_address, customer_notes, estimated_delivery_at, coupon_code,
    coins_used, coin_discount_amount, confirmed_at
  )
  values (
    v_order_number,
    v_user_id,
    p_idempotency_key,
    v_order_status,
    v_payment_status,
    p_payment_method,
    v_ship.code,
    v_subtotal,
    v_shipping_fee,
    v_total_discount,
    v_total_usd,
    'USD',
    v_shipping_snapshot,
    nullif(trim(coalesce(p_customer_notes, '')), ''),
    now() + make_interval(days => greatest(v_ship.estimated_days_max, 0)),
    v_clean_coupon,
    v_actual_coins,
    v_coin_discount,
    case when v_order_status = 'confirmed' then now() else null end
  )
  returning id into v_order_id;

  if p_payment_method = 'wallet' and v_total_usd > 0 then
    v_new_wallet_balance := v_wallet.balance - v_total_usd;
    update public.wallets set balance = v_new_wallet_balance where id = v_wallet.id;

    insert into public.wallet_transactions (
      wallet_id, user_id, tx_type, amount, balance_after, status,
      title, reference_type, reference_id, idempotency_key
    ) values (
      v_wallet.id, v_user_id, 'order_payment', -v_total_usd, v_new_wallet_balance, 'completed',
      'Paid Order ' || v_order_number,
      'order', v_order_id::text, 'ord:' || v_order_id::text
    );
  end if;

  if v_actual_coins > 0 then
    update public.profiles
    set coin_balance = coin_balance - v_actual_coins
    where id = v_user_id;

    insert into public.coin_transactions (
      user_id, amount, balance_after, tx_type, title, reference_id
    ) values (
      v_user_id,
      -v_actual_coins,
      v_profile.coin_balance - v_actual_coins,
      'order_redeem',
      'Redeemed on Order ' || v_order_number,
      v_order_id::text
    );
  end if;

  for v_item in select * from _checkout_items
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

    if v_item.variant_id is not null then
      update public.product_variants
      set stock_quantity = stock_quantity - v_item.quantity
      where id = v_item.variant_id;
    end if;
  end loop;

  insert into public.payments (
    order_id, user_id, method, provider, status, amount, currency,
    exchange_rate, transaction_reference, expires_at,
    paid_amount, paid_currency, verified_at
  )
  values (
    v_order_id,
    v_user_id,
    p_payment_method,
    v_payment_provider,
    v_payment_status,
    v_pay_amount,
    v_pay_currency,
    v_exchange_rate,
    v_tx_ref,
    v_expires_at,
    case when v_payment_status = 'paid' then v_pay_amount else null end,
    case when v_payment_status = 'paid' then v_pay_currency else null end,
    case when v_payment_status = 'paid' then now() else null end
  )
  returning id into v_payment_id;

  -- Only clear regular cart when checking out from cart (Buy Now leaves cart untouched)
  if p_buy_now_item is null and v_cart_id is not null then
    delete from public.cart_items where cart_id = v_cart_id;
  end if;

  insert into public.notifications (user_id, title, body, type, related_order_id)
  values (
    v_user_id,
    'Order ' || v_order_number || ' Placed',
    case
      when v_total_usd = 0 then 'Fully covered by Aura Coins / Coupons! Order confirmed.'
      when p_payment_method = 'wallet' then 'Paid $' || to_char(v_total_usd, 'FM999999990.00') || ' using Aura Wallet.'
      else 'Total $' || to_char(v_total_usd, 'FM999999990.00') || ' via ' || upper(replace(p_payment_method, '_', ' ')) || '.'
    end,
    'order',
    v_order_id
  );

  return jsonb_build_object(
    'order_id', v_order_id,
    'order_number', v_order_number,
    'payment_id', v_payment_id,
    'subtotal', v_subtotal,
    'shipping_fee', v_shipping_fee,
    'discount_amount', v_total_discount,
    'coins_used', v_actual_coins,
    'coin_discount_amount', v_coin_discount,
    'total_amount', v_total_usd,
    'payment_amount', v_pay_amount,
    'payment_currency', v_pay_currency,
    'status', v_order_status,
    'payment_status', v_payment_status,
    'payment_method', p_payment_method,
    'transaction_reference', v_tx_ref,
    'expires_at', v_expires_at,
    'idempotent_replay', false
  );
end;
$$;

revoke all on function public.create_order_from_cart(uuid, text, text, text, uuid, text, text, integer, text, jsonb) from public;
grant execute on function public.create_order_from_cart(uuid, text, text, text, uuid, text, text, integer, text, jsonb) to authenticated;
