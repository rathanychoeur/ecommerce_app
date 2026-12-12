-- Migration 0015: Customer Wallet (Server-Authoritative Ledger & PIN),
-- Global Flash Sales Timer, AI Search History, Store Settings & Staff Roles

create extension if not exists pgcrypto with schema extensions;

-- ---------------------------------------------------------------------------
-- 1. SEARCH HISTORY & AI RECOMMENDATIONS
-- ---------------------------------------------------------------------------
create table if not exists public.search_history (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  query text not null,
  results_count integer not null default 0,
  created_at timestamptz not null default now()
);

create index if not exists idx_search_history_user_created
  on public.search_history (user_id, created_at desc);

alter table public.search_history enable row level security;

drop policy if exists "search_history_owner_select" on public.search_history;
create policy "search_history_owner_select" on public.search_history
for select using (auth.uid() = user_id or public.is_admin());

drop policy if exists "search_history_owner_insert" on public.search_history;
create policy "search_history_owner_insert" on public.search_history
for insert with check (auth.uid() = user_id);

drop policy if exists "search_history_owner_delete" on public.search_history;
create policy "search_history_owner_delete" on public.search_history
for delete using (auth.uid() = user_id);

grant select, insert, delete on public.search_history to authenticated;
grant all privileges on public.search_history to service_role;

-- Upgrade AI recommendation function to include search_history signals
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
  recent_searches as (
    select lower(trim(query)) as q
    from public.search_history
    where user_id = (select uid from current_uid)
    order by created_at desc
    limit 10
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
      -- 1) Preference match (max 25)
      (
        case
          when exists (select 1 from prefs pr where p.category_id = any(pr.preferred_category_ids)) then 18.0
          else 0.0
        end
        +
        case
          when p.brand is not null and exists (
            select 1 from prefs pr where lower(p.brand) = any(select lower(b) from unnest(pr.preferred_brands) b)
          ) then 7.0
          else 0.0
        end
      )::numeric as pref_pts,
      -- 2) View affinity (max 20)
      least(coalesce((select vc.cnt * 5.0 from view_cats vc where vc.category_id = p.category_id), 0.0), 20.0)::numeric as view_pts,
      -- 3) Search history affinity (max 15)
      case
        when exists (
          select 1 from recent_searches rs
          where length(rs.q) >= 2
            and (
              lower(p.name) like '%' || rs.q || '%'
              or lower(coalesce(p.brand, '')) like '%' || rs.q || '%'
              or lower(coalesce(c.name, '')) like '%' || rs.q || '%'
            )
        ) then 15.0
        else 0.0
      end::numeric as search_pts,
      -- 4) Wishlist affinity (max 15)
      least(
        coalesce((select wc.cnt * 6.0 from wish_cats wc where wc.category_id = p.category_id), 0.0)
        + case when exists (
            select 1 from public.wishlists w where w.user_id = (select uid from current_uid) and w.product_id = p.id
          ) then 5.0 else 0.0 end,
        15.0
      )::numeric as wish_pts,
      -- 5) Purchase history affinity (max 15)
      least(coalesce((select pc.cnt * 5.0 from purchase_cats pc where pc.category_id = p.category_id), 0.0), 15.0)::numeric as purchase_pts,
      -- 6) Popularity & rating (max 10)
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
    round(least(s.pref_pts + s.view_pts + s.search_pts + s.wish_pts + s.purchase_pts + s.popularity_pts, 100.0), 2) as relevance_score,
    jsonb_build_object(
      'preference_points', s.pref_pts,
      'view_affinity_points', s.view_pts,
      'search_affinity_points', s.search_pts,
      'wishlist_affinity_points', s.wish_pts,
      'purchase_affinity_points', s.purchase_pts,
      'popularity_points', s.popularity_pts,
      'note', 'AI relevance score (0-100) from preferences, product_views, search_history, wishlist & popularity.'
    ) as score_breakdown
  from scored s
  order by relevance_score desc, s.sales_count desc, s.rating_avg desc
  limit greatest(coalesce(p_limit, 12), 1);
$$;

-- ---------------------------------------------------------------------------
-- 2. STORE SETTINGS (STORE INFO, PAYMENT CONFIG, GLOBAL FLASH SALE TIMER)
-- ---------------------------------------------------------------------------
alter table public.store_settings
  add column if not exists store_name text not null default 'AuraStore',
  add column if not exists store_email text not null default 'support@aurastore.kh',
  add column if not exists store_phone text not null default '+855 12 345 678',
  add column if not exists store_address text not null default 'Phnom Penh, Cambodia',
  add column if not exists bakong_account_id text not null default 'rathanychoeur@bkrt',
  add column if not exists bakong_merchant_name text not null default 'AuraStore',
  add column if not exists cod_enabled boolean not null default true,
  add column if not exists khqr_enabled boolean not null default true,
  add column if not exists wallet_enabled boolean not null default true,
  add column if not exists flash_sale_title text not null default 'FLASH DEALS',
  add column if not exists flash_sale_subtitle text not null default 'Limited-time discounts & coin drops',
  add column if not exists flash_sale_active boolean not null default true,
  add column if not exists flash_sale_ends_at timestamptz not null default (now() + interval '12 hours'),
  add column if not exists flash_sale_promo_badge text not null default 'MEGA PROMO';

-- ---------------------------------------------------------------------------
-- 3. STAFF ROLES & PERMISSIONS + ADMIN NOTIFICATION/ORDER RPCS
-- ---------------------------------------------------------------------------
alter table public.profiles
  add column if not exists staff_permissions text[] not null default '{}';

do $$
declare
  c_name text;
begin
  for c_name in
    select conname from pg_constraint
    where conrelid = 'public.profiles'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) ilike '%role%'
  loop
    execute format('alter table public.profiles drop constraint %I;', c_name);
  end loop;
end;
$$;

alter table public.profiles
  add constraint profiles_role_check check (role in ('customer', 'staff', 'manager', 'admin'));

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
declare
  v_clean_role text;
begin
  if not public.is_admin() then
    raise exception 'Administrator privileges required.';
  end if;

  v_clean_role := lower(trim(coalesce(p_role, 'customer')));
  if v_clean_role not in ('customer', 'staff', 'manager', 'admin') then
    raise exception 'Invalid role: %', p_role;
  end if;

  if p_user_id = auth.uid() and (v_clean_role <> 'admin' or not p_is_active) then
    raise exception 'Cannot demote or deactivate your own active admin account.';
  end if;

  update public.profiles
  set
    role = v_clean_role,
    staff_permissions = coalesce(p_permissions, '{}'),
    is_active = coalesce(p_is_active, true)
  where id = p_user_id;

  if not found then
    raise exception 'User not found.';
  end if;

  return jsonb_build_object('user_id', p_user_id, 'role', v_clean_role, 'is_active', p_is_active);
end;
$$;

create or replace function public.admin_send_notification(
  p_title text,
  p_body text,
  p_type text default 'promo',
  p_target_user_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_clean_type text;
  v_count integer := 0;
begin
  if not public.is_admin() then
    raise exception 'Administrator privileges required.';
  end if;

  v_clean_type := lower(trim(coalesce(p_type, 'promo')));
  if v_clean_type not in ('order', 'payment', 'promo', 'system') then
    v_clean_type := 'promo';
  end if;

  if p_target_user_id is not null then
    insert into public.notifications (user_id, title, body, type)
    values (p_target_user_id, trim(p_title), trim(p_body), v_clean_type);
    v_count := 1;
  else
    insert into public.notifications (user_id, title, body, type)
    select id, trim(p_title), trim(p_body), v_clean_type
    from public.profiles
    where is_active = true and role = 'customer';
    get diagnostics v_count = row_count;
  end if;

  return jsonb_build_object('sent_count', v_count);
end;
$$;

-- ---------------------------------------------------------------------------
-- 4. PAYMENT METHOD CONSTRAINT UPDATE (SUPPORT WALLET)
-- ---------------------------------------------------------------------------
do $$
declare
  c_name text;
begin
  for c_name in
    select conname from pg_constraint
    where conrelid = 'public.orders'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) ilike '%payment_method%'
  loop
    execute format('alter table public.orders drop constraint %I;', c_name);
  end loop;
  for c_name in
    select conname from pg_constraint
    where conrelid = 'public.payments'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) ilike '%method%'
  loop
    execute format('alter table public.payments drop constraint %I;', c_name);
  end loop;
end;
$$;

alter table public.orders
  add constraint orders_payment_method_check
  check (payment_method in ('cod', 'bakong_khqr', 'online_gateway', 'wallet'));

alter table public.payments
  add constraint payments_method_check
  check (method in ('cod', 'bakong_khqr', 'online_gateway', 'wallet'));

-- ---------------------------------------------------------------------------
-- 5. CUSTOMER WALLET TABLES (BANK-GRADE LEDGER & ISOLATED PIN SECRETS)
-- ---------------------------------------------------------------------------
create table if not exists public.wallets (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references public.profiles (id) on delete cascade,
  balance numeric(12, 2) not null default 0.00 check (balance >= 0),
  currency text not null default 'USD' check (currency in ('USD')),
  has_pin boolean not null default false,
  is_frozen boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

drop trigger if exists trg_wallets_updated_at on public.wallets;
create trigger trg_wallets_updated_at
before update on public.wallets
for each row execute function public.set_updated_at();

alter table public.wallets enable row level security;

drop policy if exists "wallets_owner_or_admin_select" on public.wallets;
create policy "wallets_owner_or_admin_select" on public.wallets
for select using (auth.uid() = user_id or public.is_admin());

-- Strict isolation: clients can NEVER insert/update/delete wallets directly
revoke insert, update, delete on public.wallets from anon, authenticated;
grant select on public.wallets to authenticated;
grant all privileges on public.wallets to service_role;

-- Separate table for salted bcrypt wallet PIN hashes (zero client access!)
create table if not exists public.wallet_secrets (
  wallet_id uuid primary key references public.wallets (id) on delete cascade,
  pin_hash text not null,
  failed_attempts integer not null default 0,
  locked_until timestamptz,
  updated_at timestamptz not null default now()
);

alter table public.wallet_secrets enable row level security;
revoke all on public.wallet_secrets from public, anon, authenticated;
grant all privileges on public.wallet_secrets to service_role;

-- Immutable append-only transaction ledger
create table if not exists public.wallet_transactions (
  id uuid primary key default gen_random_uuid(),
  wallet_id uuid not null references public.wallets (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  tx_type text not null check (tx_type in (
    'deposit', 'order_payment', 'withdrawal_hold', 'withdrawal_refund', 'order_refund', 'admin_adjustment'
  )),
  amount numeric(12, 2) not null,
  balance_after numeric(12, 2) not null check (balance_after >= 0),
  status text not null default 'completed' check (status in ('completed', 'pending', 'reversed')),
  title text not null,
  reference_type text,
  reference_id text,
  idempotency_key text unique,
  created_at timestamptz not null default now()
);

create index if not exists idx_wallet_transactions_user_created
  on public.wallet_transactions (user_id, created_at desc);

alter table public.wallet_transactions enable row level security;

drop policy if exists "wallet_tx_owner_or_admin_select" on public.wallet_transactions;
create policy "wallet_tx_owner_or_admin_select" on public.wallet_transactions
for select using (auth.uid() = user_id or public.is_admin());

revoke insert, update, delete on public.wallet_transactions from anon, authenticated;
grant select on public.wallet_transactions to authenticated;
grant all privileges on public.wallet_transactions to service_role;

create or replace function public.prevent_wallet_ledger_mutation()
returns trigger
language plpgsql
as $$
begin
  raise exception 'Wallet ledger records are immutable and cannot be updated or deleted.';
end;
$$;

drop trigger if exists trg_wallet_ledger_immutable on public.wallet_transactions;
create trigger trg_wallet_ledger_immutable
before update or delete on public.wallet_transactions
for each row execute function public.prevent_wallet_ledger_mutation();

-- Wallet Deposit Requests (Bakong KHQR + Admin-verified Bank Transfer)
create table if not exists public.wallet_deposits (
  id uuid primary key default gen_random_uuid(),
  wallet_id uuid not null references public.wallets (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  idempotency_key uuid not null,
  method text not null check (method in ('bakong_khqr', 'bank_transfer')),
  amount_usd numeric(12, 2) not null check (amount_usd > 0),
  pay_amount numeric(12, 2) not null check (pay_amount > 0),
  pay_currency text not null default 'USD' check (pay_currency in ('USD', 'KHR')),
  exchange_rate numeric(12, 2) not null default 4100.00,
  status text not null default 'pending' check (status in (
    'pending', 'awaiting_verification', 'pending_approval', 'completed', 'failed', 'expired', 'cancelled'
  )),
  qr_payload text,
  md5_hash text unique,
  bakong_transaction_hash text unique,
  receiver_account text,
  receiver_name text,
  from_account_id text,
  reference_note text,
  expires_at timestamptz,
  verified_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, idempotency_key)
);

drop trigger if exists trg_wallet_deposits_updated_at on public.wallet_deposits;
create trigger trg_wallet_deposits_updated_at
before update on public.wallet_deposits
for each row execute function public.set_updated_at();

alter table public.wallet_deposits enable row level security;

drop policy if exists "wallet_deposits_owner_or_admin_select" on public.wallet_deposits;
create policy "wallet_deposits_owner_or_admin_select" on public.wallet_deposits
for select using (auth.uid() = user_id or public.is_admin());

revoke insert, update, delete on public.wallet_deposits from anon, authenticated;
grant select on public.wallet_deposits to authenticated;
grant all privileges on public.wallet_deposits to service_role;

-- Wallet Withdrawal Requests (requires PIN + Admin Authorization)
create table if not exists public.wallet_withdrawals (
  id uuid primary key default gen_random_uuid(),
  wallet_id uuid not null references public.wallets (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  idempotency_key uuid not null,
  amount_usd numeric(12, 2) not null check (amount_usd > 0),
  destination_type text not null,
  destination_account text not null,
  destination_name text not null,
  status text not null default 'pending_approval' check (status in (
    'pending_approval', 'approved', 'rejected', 'cancelled'
  )),
  admin_note text,
  reviewed_by uuid references public.profiles (id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  unique (user_id, idempotency_key)
);

alter table public.wallet_withdrawals enable row level security;

drop policy if exists "wallet_withdrawals_owner_or_admin_select" on public.wallet_withdrawals;
create policy "wallet_withdrawals_owner_or_admin_select" on public.wallet_withdrawals
for select using (auth.uid() = user_id or public.is_admin());

revoke insert, update, delete on public.wallet_withdrawals from anon, authenticated;
grant select on public.wallet_withdrawals to authenticated;
grant all privileges on public.wallet_withdrawals to service_role;

-- ---------------------------------------------------------------------------
-- 6. WALLET SECURITY & ATOMIC TRANSACTION RPCS
-- ---------------------------------------------------------------------------
create or replace function public.get_or_create_my_wallet()
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid;
  v_wallet record;
  v_ledger_sum numeric(12, 2) := 0;
begin
  v_user_id := auth.uid();
  if v_user_id is null then
    raise exception 'Authentication required.';
  end if;

  insert into public.wallets (user_id)
  values (v_user_id)
  on conflict (user_id) do nothing;

  select * into v_wallet
  from public.wallets
  where user_id = v_user_id;

  select coalesce(sum(amount), 0)::numeric(12, 2)
  into v_ledger_sum
  from public.wallet_transactions
  where wallet_id = v_wallet.id;

  return jsonb_build_object(
    'id', v_wallet.id,
    'user_id', v_wallet.user_id,
    'balance', v_wallet.balance,
    'currency', v_wallet.currency,
    'has_pin', v_wallet.has_pin,
    'is_frozen', v_wallet.is_frozen,
    'ledger_balance', v_ledger_sum,
    'is_reconciled', (v_wallet.balance = v_ledger_sum),
    'created_at', v_wallet.created_at,
    'updated_at', v_wallet.updated_at
  );
end;
$$;

-- Private internal PIN verification helper (NOT granted to clients)
create or replace function public._verify_wallet_pin_internal(p_wallet_id uuid, p_pin text)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_sec record;
begin
  if p_pin is null or trim(p_pin) !~ '^[0-9]{4,6}$' then
    raise exception 'Valid 4 to 6 digit Wallet PIN is required.';
  end if;

  select * into v_sec
  from public.wallet_secrets
  where wallet_id = p_wallet_id
  for update;

  if not found then
    raise exception 'Wallet PIN has not been set up yet. Please set a Wallet PIN first.';
  end if;

  if v_sec.locked_until is not null and v_sec.locked_until > now() then
    raise exception 'Wallet PIN temporarily locked due to too many failed attempts. Try again later.';
  end if;

  if v_sec.pin_hash = extensions.crypt(trim(p_pin), v_sec.pin_hash) then
    update public.wallet_secrets
    set failed_attempts = 0, locked_until = null, updated_at = now()
    where wallet_id = p_wallet_id;
    return true;
  else
    update public.wallet_secrets
    set
      failed_attempts = failed_attempts + 1,
      locked_until = case when failed_attempts + 1 >= 5 then now() + interval '15 minutes' else null end,
      updated_at = now()
    where wallet_id = p_wallet_id;
    raise exception 'Incorrect Wallet PIN.';
  end if;
end;
$$;

revoke all on function public._verify_wallet_pin_internal(uuid, text) from public, anon, authenticated;

create or replace function public.set_wallet_pin(
  p_new_pin text,
  p_current_pin text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_user_id uuid;
  v_wallet record;
begin
  v_user_id := auth.uid();
  if v_user_id is null then
    raise exception 'Authentication required.';
  end if;

  if p_new_pin is null or trim(p_new_pin) !~ '^[0-9]{4,6}$' then
    raise exception 'Wallet PIN must be 4 to 6 numeric digits.';
  end if;

  insert into public.wallets (user_id) values (v_user_id) on conflict (user_id) do nothing;

  select * into v_wallet from public.wallets where user_id = v_user_id for update;

  if v_wallet.has_pin then
    perform public._verify_wallet_pin_internal(v_wallet.id, p_current_pin);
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

  return jsonb_build_object('has_pin', true);
end;
$$;

create or replace function public.create_wallet_deposit_request(
  p_amount_usd numeric,
  p_method text,
  p_currency text default 'USD',
  p_idempotency_key uuid default null,
  p_reference_note text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid;
  v_wallet record;
  v_existing record;
  v_settings record;
  v_rate numeric(12, 2) := 4100.00;
  v_clean_currency text;
  v_clean_method text;
  v_pay_amount numeric(12, 2);
  v_status text;
  v_expires_at timestamptz;
  v_idem uuid;
  v_dep record;
begin
  v_user_id := auth.uid();
  if v_user_id is null then
    raise exception 'Authentication required.';
  end if;

  if p_amount_usd is null or p_amount_usd < 0.10 or p_amount_usd > 5000.00 then
    raise exception 'Deposit amount must be between $0.10 and $5,000.00 USD.';
  end if;

  v_clean_method := lower(trim(coalesce(p_method, 'bakong_khqr')));
  if v_clean_method not in ('bakong_khqr', 'bank_transfer') then
    raise exception 'Unsupported deposit method: %', p_method;
  end if;

  v_clean_currency := upper(trim(coalesce(p_currency, 'USD')));
  if v_clean_currency not in ('USD', 'KHR') then
    raise exception 'Unsupported deposit currency: %', p_currency;
  end if;

  v_idem := coalesce(p_idempotency_key, gen_random_uuid());

  select * into v_existing
  from public.wallet_deposits
  where user_id = v_user_id and idempotency_key = v_idem;

  if found then
    return to_jsonb(v_existing);
  end if;

  insert into public.wallets (user_id) values (v_user_id) on conflict (user_id) do nothing;
  select * into v_wallet from public.wallets where user_id = v_user_id for update;
  if v_wallet.is_frozen then
    raise exception 'Wallet is currently frozen. Contact support.';
  end if;

  select * into v_settings from public.store_settings where id = 1;
  if found then
    v_rate := v_settings.usd_to_khr_rate;
  end if;

  if v_clean_currency = 'KHR' then
    v_pay_amount := round((p_amount_usd * v_rate)::numeric, 0);
  else
    v_pay_amount := round(p_amount_usd::numeric, 2);
  end if;

  if v_clean_method = 'bakong_khqr' then
    v_status := 'pending';
    v_expires_at := now() + interval '15 minutes';
  else
    v_status := 'pending_approval';
    v_expires_at := null;
  end if;

  insert into public.wallet_deposits (
    wallet_id, user_id, idempotency_key, method, amount_usd,
    pay_amount, pay_currency, exchange_rate, status,
    reference_note, expires_at
  )
  values (
    v_wallet.id, v_user_id, v_idem, v_clean_method, round(p_amount_usd::numeric, 2),
    v_pay_amount, v_clean_currency, v_rate, v_status,
    nullif(trim(coalesce(p_reference_note, '')), ''), v_expires_at
  )
  returning * into v_dep;

  return to_jsonb(v_dep);
end;
$$;

-- Server-only settlement for Bakong KHQR verified deposits (called by Edge Function service_role)
create or replace function public.settle_khqr_wallet_deposit(
  p_deposit_id uuid,
  p_tx_hash text,
  p_from_account text,
  p_paid_amount numeric,
  p_paid_currency text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_dep record;
  v_wallet record;
  v_new_balance numeric(12, 2);
begin
  if current_user not in ('postgres', 'supabase_admin', 'service_role')
     and coalesce(auth.role(), '') <> 'service_role' then
    raise exception 'Service role required.';
  end if;

  select * into v_dep
  from public.wallet_deposits
  where id = p_deposit_id
  for update;

  if not found then
    raise exception 'Wallet deposit not found.';
  end if;

  if v_dep.status = 'completed' then
    select balance into v_new_balance from public.wallets where id = v_dep.wallet_id;
    return jsonb_build_object('status', 'completed', 'already_settled', true, 'balance', v_new_balance);
  end if;

  if v_dep.status not in ('pending', 'awaiting_verification') then
    raise exception 'Deposit is in terminal state: %', v_dep.status;
  end if;

  if exists (
    select 1 from public.wallet_deposits
    where bakong_transaction_hash = p_tx_hash and id <> p_deposit_id
  ) or exists (
    select 1 from public.payments where bakong_transaction_hash = p_tx_hash
  ) then
    raise exception 'Duplicate Bakong transaction hash rejected.';
  end if;

  select * into v_wallet
  from public.wallets
  where id = v_dep.wallet_id
  for update;

  v_new_balance := v_wallet.balance + v_dep.amount_usd;

  update public.wallet_deposits
  set
    status = 'completed',
    bakong_transaction_hash = p_tx_hash,
    from_account_id = p_from_account,
    verified_at = now()
  where id = p_deposit_id;

  update public.wallets
  set balance = v_new_balance
  where id = v_wallet.id;

  insert into public.wallet_transactions (
    wallet_id, user_id, tx_type, amount, balance_after, status,
    title, reference_type, reference_id, idempotency_key
  ) values (
    v_wallet.id, v_dep.user_id, 'deposit', v_dep.amount_usd, v_new_balance, 'completed',
    'Bakong KHQR Top-Up (' || p_paid_amount || ' ' || p_paid_currency || ')',
    'wallet_deposit', p_deposit_id::text, 'dep:' || p_deposit_id::text
  );

  insert into public.notifications (user_id, title, body, type)
  values (
    v_dep.user_id,
    'Wallet Top-Up Verified',
    '$' || to_char(v_dep.amount_usd, 'FM999999990.00') || ' added to your Aura Wallet via Bakong KHQR.',
    'payment'
  );

  return jsonb_build_object('status', 'completed', 'balance', v_new_balance);
end;
$$;

revoke all on function public.settle_khqr_wallet_deposit(uuid, text, text, numeric, text) from public, anon, authenticated;
grant execute on function public.settle_khqr_wallet_deposit(uuid, text, text, numeric, text) to service_role;

create or replace function public.admin_review_wallet_deposit(
  p_deposit_id uuid,
  p_approve boolean,
  p_note text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_dep record;
  v_wallet record;
  v_new_balance numeric(12, 2);
begin
  if not public.is_admin() then
    raise exception 'Administrator privileges required.';
  end if;

  select * into v_dep
  from public.wallet_deposits
  where id = p_deposit_id
  for update;

  if not found then
    raise exception 'Deposit request not found.';
  end if;

  if v_dep.status = 'completed' then
    return jsonb_build_object('status', 'completed', 'already_settled', true);
  end if;

  if v_dep.status not in ('pending_approval', 'pending', 'awaiting_verification') then
    raise exception 'Deposit already processed (%).', v_dep.status;
  end if;

  if p_approve then
    select * into v_wallet from public.wallets where id = v_dep.wallet_id for update;
    v_new_balance := v_wallet.balance + v_dep.amount_usd;

    update public.wallet_deposits
    set
      status = 'completed',
      reference_note = coalesce(nullif(trim(p_note), ''), reference_note),
      verified_at = now()
    where id = p_deposit_id;

    update public.wallets set balance = v_new_balance where id = v_wallet.id;

    insert into public.wallet_transactions (
      wallet_id, user_id, tx_type, amount, balance_after, status,
      title, reference_type, reference_id, idempotency_key
    ) values (
      v_wallet.id, v_dep.user_id, 'deposit', v_dep.amount_usd, v_new_balance, 'completed',
      'Verified Bank Deposit Top-Up',
      'wallet_deposit', p_deposit_id::text, 'dep:' || p_deposit_id::text
    );

    insert into public.notifications (user_id, title, body, type)
    values (
      v_dep.user_id,
      'Wallet Deposit Approved',
      '$' || to_char(v_dep.amount_usd, 'FM999999990.00') || ' has been credited to your Aura Wallet.',
      'payment'
    );

    return jsonb_build_object('status', 'completed', 'balance', v_new_balance);
  else
    update public.wallet_deposits
    set status = 'failed', reference_note = coalesce(nullif(trim(p_note), ''), reference_note)
    where id = p_deposit_id;

    insert into public.notifications (user_id, title, body, type)
    values (
      v_dep.user_id,
      'Wallet Deposit Declined',
      coalesce(nullif(trim(p_note), ''), 'Your bank deposit request was declined by admin.'),
      'payment'
    );

    return jsonb_build_object('status', 'failed');
  end if;
end;
$$;

create or replace function public.request_wallet_withdrawal(
  p_amount_usd numeric,
  p_destination_type text,
  p_destination_account text,
  p_destination_name text,
  p_pin text,
  p_idempotency_key uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_user_id uuid;
  v_wallet record;
  v_existing record;
  v_idem uuid;
  v_new_balance numeric(12, 2);
  v_wd record;
begin
  v_user_id := auth.uid();
  if v_user_id is null then
    raise exception 'Authentication required.';
  end if;

  if p_amount_usd is null or p_amount_usd < 1.00 then
    raise exception 'Minimum withdrawal amount is $1.00 USD.';
  end if;

  if trim(coalesce(p_destination_account, '')) = '' or trim(coalesce(p_destination_name, '')) = '' then
    raise exception 'Recipient bank/Bakong account and name are required.';
  end if;

  v_idem := coalesce(p_idempotency_key, gen_random_uuid());

  select * into v_existing
  from public.wallet_withdrawals
  where user_id = v_user_id and idempotency_key = v_idem;

  if found then
    return to_jsonb(v_existing);
  end if;

  select * into v_wallet
  from public.wallets
  where user_id = v_user_id
  for update;

  if not found then
    raise exception 'Wallet not found.';
  end if;

  if v_wallet.is_frozen then
    raise exception 'Wallet is frozen. Withdrawals are disabled.';
  end if;

  perform public._verify_wallet_pin_internal(v_wallet.id, p_pin);

  if v_wallet.balance < p_amount_usd then
    raise exception 'Insufficient wallet balance.';
  end if;

  v_new_balance := v_wallet.balance - round(p_amount_usd::numeric, 2);

  update public.wallets
  set balance = v_new_balance
  where id = v_wallet.id;

  insert into public.wallet_withdrawals (
    wallet_id, user_id, idempotency_key, amount_usd,
    destination_type, destination_account, destination_name
  )
  values (
    v_wallet.id, v_user_id, v_idem, round(p_amount_usd::numeric, 2),
    upper(trim(coalesce(p_destination_type, 'BAKONG'))),
    trim(p_destination_account),
    trim(p_destination_name)
  )
  returning * into v_wd;

  insert into public.wallet_transactions (
    wallet_id, user_id, tx_type, amount, balance_after, status,
    title, reference_type, reference_id, idempotency_key
  ) values (
    v_wallet.id, v_user_id, 'withdrawal_hold', -round(p_amount_usd::numeric, 2), v_new_balance, 'pending',
    'Withdrawal to ' || upper(trim(coalesce(p_destination_type, 'BAKONG'))) || ' (' || trim(p_destination_account) || ')',
    'wallet_withdrawal', v_wd.id::text, 'wd:' || v_wd.id::text
  );

  insert into public.notifications (user_id, title, body, type)
  values (
    v_user_id,
    'Withdrawal Request Submitted',
    'Withdrawal of $' || to_char(round(p_amount_usd::numeric, 2), 'FM999999990.00') || ' is awaiting administrator authorization.',
    'payment'
  );

  return to_jsonb(v_wd);
end;
$$;

create or replace function public.admin_review_wallet_withdrawal(
  p_withdrawal_id uuid,
  p_approve boolean,
  p_note text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_wd record;
  v_wallet record;
  v_new_balance numeric(12, 2);
begin
  if not public.is_admin() then
    raise exception 'Administrator privileges required.';
  end if;

  select * into v_wd
  from public.wallet_withdrawals
  where id = p_withdrawal_id
  for update;

  if not found then
    raise exception 'Withdrawal request not found.';
  end if;

  if v_wd.status <> 'pending_approval' then
    raise exception 'Withdrawal already reviewed (%).', v_wd.status;
  end if;

  if p_approve then
    update public.wallet_withdrawals
    set
      status = 'approved',
      admin_note = nullif(trim(coalesce(p_note, '')), ''),
      reviewed_by = auth.uid(),
      reviewed_at = now()
    where id = p_withdrawal_id;

    insert into public.notifications (user_id, title, body, type)
    values (
      v_wd.user_id,
      'Withdrawal Approved & Sent',
      '$' || to_char(v_wd.amount_usd, 'FM999999990.00') || ' transferred to ' || v_wd.destination_account || '.',
      'payment'
    );

    return jsonb_build_object('status', 'approved');
  else
    select * into v_wallet from public.wallets where id = v_wd.wallet_id for update;
    v_new_balance := v_wallet.balance + v_wd.amount_usd;

    update public.wallet_withdrawals
    set
      status = 'rejected',
      admin_note = nullif(trim(coalesce(p_note, '')), ''),
      reviewed_by = auth.uid(),
      reviewed_at = now()
    where id = p_withdrawal_id;

    update public.wallets set balance = v_new_balance where id = v_wallet.id;

    insert into public.wallet_transactions (
      wallet_id, user_id, tx_type, amount, balance_after, status,
      title, reference_type, reference_id, idempotency_key
    ) values (
      v_wallet.id, v_wd.user_id, 'withdrawal_refund', v_wd.amount_usd, v_new_balance, 'completed',
      'Withdrawal Rejected & Refunded',
      'wallet_withdrawal', p_withdrawal_id::text, 'wd_ref:' || p_withdrawal_id::text
    );

    insert into public.notifications (user_id, title, body, type)
    values (
      v_wd.user_id,
      'Withdrawal Rejected & Refunded',
      'Your withdrawal of $' || to_char(v_wd.amount_usd, 'FM999999990.00') || ' was returned to your Aura Wallet. ' || coalesce(p_note, ''),
      'payment'
    );

    return jsonb_build_object('status', 'rejected', 'balance', v_new_balance);
  end if;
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
  v_wallet record;
  v_item record;
  v_new_balance numeric(12, 2);
begin
  if not public.is_admin() then
    raise exception 'Administrator privileges required.';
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

  insert into public.wallets (user_id) values (v_order.user_id) on conflict (user_id) do nothing;
  select * into v_wallet from public.wallets where user_id = v_order.user_id for update;

  v_new_balance := v_wallet.balance + v_order.total_amount;

  update public.orders
  set status = 'refunded', payment_status = 'refunded'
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
    update public.profiles
    set coin_balance = coin_balance + v_order.coins_used
    where id = v_order.user_id;
  end if;

  for v_item in
    select product_id, quantity from public.order_items where order_id = p_order_id and product_id is not null
  loop
    update public.products
    set stock_quantity = stock_quantity + v_item.quantity
    where id = v_item.product_id;
  end loop;

  insert into public.notifications (user_id, title, body, type, related_order_id)
  values (
    v_order.user_id,
    'Order ' || v_order.order_number || ' Refunded to Wallet',
    '$' || to_char(v_order.total_amount, 'FM999999990.00') || ' credited back to your Aura Wallet.',
    'payment',
    p_order_id
  );

  return jsonb_build_object('order_id', p_order_id, 'refunded_amount', v_order.total_amount, 'wallet_balance', v_new_balance);
end;
$$;

-- ---------------------------------------------------------------------------
-- 7. UPDATE CHECKOUT RPC TO SUPPORT WALLET + PIN PAYMENT ATOMICALLY
-- ---------------------------------------------------------------------------
drop function if exists public.create_order_from_cart(uuid, text, text, text, uuid, text, text, integer);

create or replace function public.create_order_from_cart(
  p_address_id uuid,
  p_payment_method text,
  p_shipping_method text default 'standard',
  p_customer_notes text default null,
  p_idempotency_key uuid default null,
  p_coupon_code text default null,
  p_currency text default 'USD',
  p_coins_to_use integer default 0,
  p_wallet_pin text default null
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

  if p_payment_method not in ('cod', 'bakong_khqr', 'online_gateway', 'wallet') then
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

-- ---------------------------------------------------------------------------
-- 8. GRANTS
-- ---------------------------------------------------------------------------
grant execute on function public.admin_update_user_role(uuid, text, text[], boolean) to authenticated;
grant execute on function public.admin_send_notification(text, text, text, uuid) to authenticated;
grant execute on function public.get_or_create_my_wallet() to authenticated;
grant execute on function public.set_wallet_pin(text, text) to authenticated;
grant execute on function public.create_wallet_deposit_request(numeric, text, text, uuid, text) to authenticated;
grant execute on function public.admin_review_wallet_deposit(uuid, boolean, text) to authenticated;
grant execute on function public.request_wallet_withdrawal(numeric, text, text, text, text, uuid) to authenticated;
grant execute on function public.admin_review_wallet_withdrawal(uuid, boolean, text) to authenticated;
grant execute on function public.admin_refund_order_to_wallet(uuid, text) to authenticated;
grant execute on function public.create_order_from_cart(uuid, text, text, text, uuid, text, text, integer, text) to authenticated;
