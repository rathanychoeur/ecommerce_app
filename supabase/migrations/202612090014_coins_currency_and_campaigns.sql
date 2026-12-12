-- Migration 0014: Aura Coins Rewards, Festival/Anniversary Drops, Currency Exchange Rate, & Coin Checkout
-- 1. Profile coin balance & welcome claim tracking
-- 2. Store settings (USD->KHR rate, coins_per_usd, welcome bonus config)
-- 3. Coin campaigns (anniversary, Khmer New Year, festival free coin drops)
-- 4. Coin claims & coin transaction ledger
-- 5. Atomic server-side coin claiming, admin coin drops, and coin redemption/refunds in checkout & cancel RPCs

-- ---------------------------------------------------------------------------
-- 1. PROFILES & ORDERS COLUMNS
-- ---------------------------------------------------------------------------
alter table public.profiles
  add column if not exists coin_balance integer not null default 0 check (coin_balance >= 0),
  add column if not exists welcome_coin_claimed boolean not null default false,
  add column if not exists preferred_currency text not null default 'USD';

alter table public.orders
  add column if not exists coins_used integer not null default 0 check (coins_used >= 0),
  add column if not exists coin_discount_amount numeric(12, 2) not null default 0 check (coin_discount_amount >= 0);

-- ---------------------------------------------------------------------------
-- 2. STORE SETTINGS SINGLETON TABLE
-- ---------------------------------------------------------------------------
create table if not exists public.store_settings (
  id integer primary key default 1 check (id = 1),
  usd_to_khr_rate numeric(12, 2) not null default 4100.00 check (usd_to_khr_rate > 0),
  coins_per_usd integer not null default 100 check (coins_per_usd >= 1),
  welcome_bonus_enabled boolean not null default true,
  welcome_bonus_coins integer not null default 500 check (welcome_bonus_coins >= 0),
  welcome_bonus_title text not null default 'Welcome Gift! Claim Free Aura Coins',
  updated_at timestamptz not null default now()
);

drop trigger if exists trg_store_settings_updated_at on public.store_settings;
create trigger trg_store_settings_updated_at
before update on public.store_settings
for each row execute function public.set_updated_at();

alter table public.store_settings enable row level security;

drop policy if exists "store_settings_public_read" on public.store_settings;
create policy "store_settings_public_read" on public.store_settings
for select using (true);

drop policy if exists "store_settings_admin_all" on public.store_settings;
create policy "store_settings_admin_all" on public.store_settings
for all using (public.is_admin()) with check (public.is_admin());

insert into public.store_settings (
  id, usd_to_khr_rate, coins_per_usd, welcome_bonus_enabled, welcome_bonus_coins, welcome_bonus_title
)
values (
  1, 4100.00, 100, true, 500, 'Welcome Gift! Claim 500 Free Aura Coins'
)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- 3. COIN CAMPAIGNS (FESTIVAL / ANNIVERSARY DROPS)
-- ---------------------------------------------------------------------------
create table if not exists public.coin_campaigns (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  description text not null default '',
  campaign_type text not null default 'festival' check (campaign_type in ('festival', 'anniversary', 'flash', 'reward')),
  coin_amount integer not null check (coin_amount > 0),
  badge_text text not null default 'FREE COINS',
  starts_at timestamptz not null default now(),
  ends_at timestamptz,
  max_claims integer check (max_claims is null or max_claims > 0),
  claimed_count integer not null default 0 check (claimed_count >= 0),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

drop trigger if exists trg_coin_campaigns_updated_at on public.coin_campaigns;
create trigger trg_coin_campaigns_updated_at
before update on public.coin_campaigns
for each row execute function public.set_updated_at();

alter table public.coin_campaigns enable row level security;

drop policy if exists "coin_campaigns_public_read" on public.coin_campaigns;
create policy "coin_campaigns_public_read" on public.coin_campaigns
for select using (is_active = true or public.is_admin());

drop policy if exists "coin_campaigns_admin_all" on public.coin_campaigns;
create policy "coin_campaigns_admin_all" on public.coin_campaigns
for all using (public.is_admin()) with check (public.is_admin());

-- ---------------------------------------------------------------------------
-- 4. COIN CLAIMS & TRANSACTIONS LEDGER
-- ---------------------------------------------------------------------------
create table if not exists public.coin_claims (
  id uuid primary key default gen_random_uuid(),
  campaign_id uuid not null references public.coin_campaigns (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  coins_awarded integer not null check (coins_awarded > 0),
  claimed_at timestamptz not null default now(),
  unique (campaign_id, user_id)
);

alter table public.coin_claims enable row level security;

drop policy if exists "coin_claims_owner_or_admin_read" on public.coin_claims;
create policy "coin_claims_owner_or_admin_read" on public.coin_claims
for select using (auth.uid() = user_id or public.is_admin());

create table if not exists public.coin_transactions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  amount integer not null,
  balance_after integer not null check (balance_after >= 0),
  tx_type text not null check (tx_type in ('welcome_bonus', 'festival_drop', 'order_redeem', 'admin_grant', 'order_refund')),
  title text not null,
  reference_id text,
  created_at timestamptz not null default now()
);

create index if not exists idx_coin_transactions_user_created on public.coin_transactions (user_id, created_at desc);

alter table public.coin_transactions enable row level security;

drop policy if exists "coin_tx_owner_or_admin_read" on public.coin_transactions;
create policy "coin_tx_owner_or_admin_read" on public.coin_transactions
for select using (auth.uid() = user_id or public.is_admin());

-- Seed initial festival & anniversary campaigns (safe if empty)
insert into public.coin_campaigns (
  title, description, campaign_type, coin_amount, badge_text, is_active
)
select
  'AuraStore Anniversary Mega Drop',
  'Celebrate with us! Claim free Aura Coins to spend on any product or discount.',
  'anniversary',
  300,
  'ANNIVERSARY DROP',
  true
where not exists (select 1 from public.coin_campaigns);

insert into public.coin_campaigns (
  title, description, campaign_type, coin_amount, badge_text, is_active
)
select
  'Khmer Festival Bonus Coins',
  'Special holiday coin gift from AuraStore! Tap Claim before the festival ends.',
  'festival',
  200,
  'FESTIVAL GIFT',
  false
where (select count(*) from public.coin_campaigns) < 2;

-- ---------------------------------------------------------------------------
-- 5. SERVER-SIDE COIN CLAIM & ADMIN DROP RPCS
-- ---------------------------------------------------------------------------
create or replace function public.claim_welcome_coins()
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid;
  v_profile record;
  v_settings record;
  v_new_balance integer;
begin
  v_user_id := auth.uid();
  if v_user_id is null then
    raise exception 'Authentication required to claim welcome coins.';
  end if;

  select * into v_settings from public.store_settings where id = 1;
  if not found or not v_settings.welcome_bonus_enabled or v_settings.welcome_bonus_coins <= 0 then
    raise exception 'Welcome coin bonus is currently disabled.';
  end if;

  select * into v_profile
  from public.profiles
  where id = v_user_id and is_active = true
  for update;

  if not found then
    raise exception 'User profile not found or inactive.';
  end if;

  if v_profile.welcome_coin_claimed then
    raise exception 'Welcome coins have already been claimed.';
  end if;

  v_new_balance := v_profile.coin_balance + v_settings.welcome_bonus_coins;

  update public.profiles
  set
    coin_balance = v_new_balance,
    welcome_coin_claimed = true
  where id = v_user_id;

  insert into public.coin_transactions (
    user_id, amount, balance_after, tx_type, title, reference_id
  ) values (
    v_user_id,
    v_settings.welcome_bonus_coins,
    v_new_balance,
    'welcome_bonus',
    v_settings.welcome_bonus_title,
    'welcome'
  );

  insert into public.notifications (user_id, title, body, type)
  values (
    v_user_id,
    'Welcome Bonus Claimed!',
    'You received ' || v_settings.welcome_bonus_coins || ' Aura Coins. Use them at checkout for instant discounts!',
    'promo'
  );

  return jsonb_build_object(
    'coins_awarded', v_settings.welcome_bonus_coins,
    'coin_balance', v_new_balance
  );
end;
$$;

create or replace function public.claim_coin_campaign(p_campaign_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid;
  v_campaign record;
  v_profile record;
  v_new_balance integer;
begin
  v_user_id := auth.uid();
  if v_user_id is null then
    raise exception 'Authentication required to claim coins.';
  end if;

  select * into v_campaign
  from public.coin_campaigns
  where id = p_campaign_id
  for update;

  if not found or not v_campaign.is_active then
    raise exception 'This coin drop is no longer active.';
  end if;

  if v_campaign.starts_at > now() then
    raise exception 'This coin drop has not started yet.';
  end if;

  if v_campaign.ends_at is not null and v_campaign.ends_at < now() then
    raise exception 'This coin drop has expired.';
  end if;

  if v_campaign.max_claims is not null and v_campaign.claimed_count >= v_campaign.max_claims then
    raise exception 'All coins in this drop have been claimed.';
  end if;

  if exists (
    select 1 from public.coin_claims
    where campaign_id = p_campaign_id and user_id = v_user_id
  ) then
    raise exception 'You have already claimed this coin drop.';
  end if;

  select * into v_profile
  from public.profiles
  where id = v_user_id and is_active = true
  for update;

  if not found then
    raise exception 'User profile not found or inactive.';
  end if;

  v_new_balance := v_profile.coin_balance + v_campaign.coin_amount;

  insert into public.coin_claims (campaign_id, user_id, coins_awarded)
  values (p_campaign_id, v_user_id, v_campaign.coin_amount);

  update public.coin_campaigns
  set claimed_count = claimed_count + 1
  where id = p_campaign_id;

  update public.profiles
  set coin_balance = v_new_balance
  where id = v_user_id;

  insert into public.coin_transactions (
    user_id, amount, balance_after, tx_type, title, reference_id
  ) values (
    v_user_id,
    v_campaign.coin_amount,
    v_new_balance,
    'festival_drop',
    v_campaign.title,
    p_campaign_id::text
  );

  insert into public.notifications (user_id, title, body, type)
  values (
    v_user_id,
    v_campaign.badge_text || ' Claimed!',
    'You received ' || v_campaign.coin_amount || ' free Aura Coins from "' || v_campaign.title || '".',
    'promo'
  );

  return jsonb_build_object(
    'campaign_id', p_campaign_id,
    'coins_awarded', v_campaign.coin_amount,
    'coin_balance', v_new_balance
  );
end;
$$;

create or replace function public.admin_grant_coins(
  p_user_id uuid,
  p_coins integer,
  p_reason text default 'Festival / Admin Coin Gift'
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_profile record;
  v_new_balance integer;
  v_clean_reason text;
begin
  if not public.is_admin() then
    raise exception 'Administrator privileges required.';
  end if;

  if p_coins = 0 then
    raise exception 'Coin adjustment cannot be zero.';
  end if;

  select * into v_profile
  from public.profiles
  where id = p_user_id
  for update;

  if not found then
    raise exception 'Customer profile not found.';
  end if;

  v_new_balance := v_profile.coin_balance + p_coins;
  if v_new_balance < 0 then
    raise exception 'Coin balance cannot go below 0.';
  end if;

  v_clean_reason := coalesce(nullif(trim(p_reason), ''), 'Admin Coin Drop');

  update public.profiles
  set coin_balance = v_new_balance
  where id = p_user_id;

  insert into public.coin_transactions (
    user_id, amount, balance_after, tx_type, title, reference_id
  ) values (
    p_user_id,
    p_coins,
    v_new_balance,
    'admin_grant',
    v_clean_reason,
    'admin'
  );

  if p_coins > 0 then
    insert into public.notifications (user_id, title, body, type)
    values (
      p_user_id,
      'You Received ' || p_coins || ' Free Coins!',
      v_clean_reason,
      'promo'
    );
  end if;

  return jsonb_build_object(
    'user_id', p_user_id,
    'coins_changed', p_coins,
    'coin_balance', v_new_balance
  );
end;
$$;

create or replace function public.admin_drop_coins_to_all(
  p_coins integer,
  p_title text default 'Special Celebration Free Coin Drop'
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_cust record;
  v_count integer := 0;
  v_new_balance integer;
  v_clean_title text;
begin
  if not public.is_admin() then
    raise exception 'Administrator privileges required.';
  end if;

  if p_coins <= 0 then
    raise exception 'Coin drop amount must be greater than zero.';
  end if;

  v_clean_title := coalesce(nullif(trim(p_title), ''), 'Special Celebration Coin Drop');

  for v_cust in
    select id, coin_balance
    from public.profiles
    where is_active = true
    for update
  loop
    v_new_balance := v_cust.coin_balance + p_coins;

    update public.profiles
    set coin_balance = v_new_balance
    where id = v_cust.id;

    insert into public.coin_transactions (
      user_id, amount, balance_after, tx_type, title, reference_id
    ) values (
      v_cust.id,
      p_coins,
      v_new_balance,
      'festival_drop',
      v_clean_title,
      'broadcast'
    );

    insert into public.notifications (user_id, title, body, type)
    values (
      v_cust.id,
      'Free Coin Drop: +' || p_coins || ' Coins!',
      v_clean_title || ' — Spend them on products or discounts at checkout.',
      'promo'
    );

    v_count := v_count + 1;
  end loop;

  return jsonb_build_object(
    'users_rewarded', v_count,
    'coins_each', p_coins
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- 6. UPDATE CHECKOUT RPC TO SUPPORT AUTHORITATIVE COIN REDEMPTION & SETTINGS RATE
-- ---------------------------------------------------------------------------
drop function if exists public.create_order_from_cart(uuid, text, text, text, uuid, text, text);

create or replace function public.create_order_from_cart(
  p_address_id uuid,
  p_payment_method text,
  p_shipping_method text default 'standard',
  p_customer_notes text default null,
  p_idempotency_key uuid default null,
  p_coupon_code text default null,
  p_currency text default 'USD',
  p_coins_to_use integer default 0
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid;
  v_profile record;
  v_settings record;
  v_cart_id uuid;
  v_address record;
  v_existing_order record;
  v_existing_payment record;
  v_ship record;
  v_shipping_snapshot jsonb;
  v_item record;
  v_req_qty integer;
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

  if p_payment_method not in ('cod', 'bakong_khqr', 'online_gateway') then
    raise exception 'Unsupported payment method: %', p_payment_method;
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

  if v_ship.free_over_amount is not null and v_subtotal >= v_ship.free_over_amount then
    v_shipping_fee := 0.00;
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
  elsif p_payment_method = 'cod' then
    v_payment_status := 'pending';
    v_payment_provider := 'manual_cod';
    v_expires_at := null;
    v_tx_ref := 'COD-' || v_order_number;
  elsif p_payment_method = 'bakong_khqr' then
    v_payment_status := 'pending';
    v_payment_provider := 'bakong_khqr';
    v_expires_at := now() + interval '15 minutes';
    v_tx_ref := 'KHQR-' || v_order_number;
  else
    v_payment_status := 'awaiting_verification';
    v_payment_provider := 'online_gateway';
    v_expires_at := now() + interval '30 minutes';
    v_tx_ref := 'GW-' || v_order_number;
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

  delete from public.cart_items where cart_id = v_cart_id;

  insert into public.notifications (user_id, title, body, type, related_order_id)
  values (
    v_user_id,
    'Order ' || v_order_number || ' Placed',
    case
      when v_total_usd = 0 then 'Fully covered by Aura Coins / Coupons! Order confirmed.'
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

-- Refund used coins if an unpaid pending order is cancelled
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
  v_new_balance integer;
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

  if coalesce(v_order.coins_used, 0) > 0 then
    update public.profiles
    set coin_balance = coin_balance + v_order.coins_used
    where id = v_user_id
    returning coin_balance into v_new_balance;

    insert into public.coin_transactions (
      user_id, amount, balance_after, tx_type, title, reference_id
    ) values (
      v_user_id,
      v_order.coins_used,
      v_new_balance,
      'order_refund',
      'Refunded from Cancelled ' || v_order.order_number,
      p_order_id::text
    );
  end if;

  insert into public.notifications (user_id, title, body, type, related_order_id)
  values (
    v_user_id,
    'Order ' || v_order.order_number || ' Cancelled',
    'Your pending order has been cancelled and reserved stock/coins have been released.',
    'order',
    p_order_id
  );

  return jsonb_build_object('order_id', p_order_id, 'status', 'cancelled');
end;
$$;

-- ---------------------------------------------------------------------------
-- 7. GRANTS
-- ---------------------------------------------------------------------------
grant select on public.store_settings, public.coin_campaigns to anon, authenticated;
grant select on public.coin_claims, public.coin_transactions to authenticated;
grant insert, update, delete on public.store_settings, public.coin_campaigns to authenticated;
grant all privileges on public.store_settings, public.coin_campaigns, public.coin_claims, public.coin_transactions to service_role;

grant execute on function public.claim_welcome_coins() to authenticated;
grant execute on function public.claim_coin_campaign(uuid) to authenticated;
grant execute on function public.admin_grant_coins(uuid, integer, text) to authenticated;
grant execute on function public.admin_drop_coins_to_all(integer, text) to authenticated;
grant execute on function public.create_order_from_cart(uuid, text, text, text, uuid, text, text, integer) to authenticated;
grant execute on function public.cancel_my_order(uuid) to authenticated;
