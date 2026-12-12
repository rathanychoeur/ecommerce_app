-- ===========================================================================
-- FILE: 202612080001_initial_schema.sql
-- ===========================================================================
-- Migration 0001: Initial E-Commerce Database Schema
-- Covers all core tables, foreign keys, money numeric types, constraints, and indexes.

create extension if not exists "pgcrypto";

-- ---------------------------------------------------------------------------
-- 1. PROFILES (extends auth.users)
-- ---------------------------------------------------------------------------
create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  email text not null,
  full_name text not null default '',
  phone text,
  avatar_url text,
  role text not null default 'customer' check (role in ('customer', 'admin')),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_profiles_role on public.profiles (role);
create index if not exists idx_profiles_email on public.profiles (lower(email));

-- ---------------------------------------------------------------------------
-- 2. CATEGORIES
-- ---------------------------------------------------------------------------
create table if not exists public.categories (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  slug text not null unique,
  description text,
  image_url text,
  icon_name text,
  parent_id uuid references public.categories (id) on delete set null,
  sort_order integer not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_categories_active_sort on public.categories (is_active, sort_order);
create index if not exists idx_categories_parent on public.categories (parent_id);

-- ---------------------------------------------------------------------------
-- 3. PRODUCTS
-- ---------------------------------------------------------------------------
create table if not exists public.products (
  id uuid primary key default gen_random_uuid(),
  category_id uuid references public.categories (id) on delete set null,
  name text not null,
  slug text not null unique,
  sku text unique,
  brand text,
  description text not null default '',
  price numeric(12, 2) not null check (price >= 0),
  compare_at_price numeric(12, 2) check (compare_at_price is null or compare_at_price >= 0),
  stock_quantity integer not null default 0 check (stock_quantity >= 0),
  low_stock_threshold integer not null default 5 check (low_stock_threshold >= 0),
  is_active boolean not null default true,
  is_featured boolean not null default false,
  rating_avg numeric(3, 2) not null default 0 check (rating_avg >= 0 and rating_avg <= 5),
  review_count integer not null default 0 check (review_count >= 0),
  sales_count integer not null default 0 check (sales_count >= 0),
  view_count integer not null default 0 check (view_count >= 0),
  tags text[] not null default '{}',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_products_category on public.products (category_id);
create index if not exists idx_products_active_featured on public.products (is_active, is_featured, created_at desc);
create index if not exists idx_products_price on public.products (price);
create index if not exists idx_products_popularity on public.products (sales_count desc, view_count desc);
create index if not exists idx_products_name_search on public.products using gin (to_tsvector('english', coalesce(name, '') || ' ' || coalesce(description, '') || ' ' || coalesce(brand, '')));

-- ---------------------------------------------------------------------------
-- 4. PRODUCT IMAGES
-- ---------------------------------------------------------------------------
create table if not exists public.product_images (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products (id) on delete cascade,
  storage_path text,
  image_url text not null,
  alt_text text,
  is_primary boolean not null default false,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_product_images_product on public.product_images (product_id, sort_order);

-- ---------------------------------------------------------------------------
-- 5. ADDRESSES
-- ---------------------------------------------------------------------------
create table if not exists public.addresses (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  label text not null default 'Home',
  recipient_name text not null,
  phone text not null,
  street_line_1 text not null,
  street_line_2 text,
  city text not null,
  state_province text not null default '',
  postal_code text not null default '',
  country text not null default 'Cambodia',
  is_default boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_addresses_user on public.addresses (user_id, is_default desc);

-- ---------------------------------------------------------------------------
-- 6. CARTS
-- ---------------------------------------------------------------------------
create table if not exists public.carts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- 7. CART ITEMS
-- ---------------------------------------------------------------------------
create table if not exists public.cart_items (
  id uuid primary key default gen_random_uuid(),
  cart_id uuid not null references public.carts (id) on delete cascade,
  product_id uuid not null references public.products (id) on delete cascade,
  quantity integer not null check (quantity > 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (cart_id, product_id)
);

create index if not exists idx_cart_items_cart on public.cart_items (cart_id);
create index if not exists idx_cart_items_product on public.cart_items (product_id);

-- ---------------------------------------------------------------------------
-- 8. ORDERS
-- ---------------------------------------------------------------------------
create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  order_number text not null unique,
  user_id uuid not null references public.profiles (id) on delete restrict,
  idempotency_key uuid,
  status text not null default 'pending' check (
    status in ('pending', 'confirmed', 'processing', 'shipped', 'delivered', 'cancelled', 'refunded')
  ),
  payment_status text not null default 'pending' check (
    payment_status in ('pending', 'awaiting_verification', 'paid', 'failed', 'expired', 'refunded', 'cancelled')
  ),
  payment_method text not null default 'cod' check (
    payment_method in ('cod', 'bakong_khqr', 'online_gateway')
  ),
  shipping_method text not null default 'standard' check (
    shipping_method in ('standard', 'express')
  ),
  subtotal numeric(12, 2) not null check (subtotal >= 0),
  shipping_fee numeric(12, 2) not null default 0 check (shipping_fee >= 0),
  discount_amount numeric(12, 2) not null default 0 check (discount_amount >= 0),
  total_amount numeric(12, 2) not null check (total_amount >= 0),
  currency text not null default 'USD',
  shipping_address jsonb not null,
  customer_notes text,
  tracking_number text,
  estimated_delivery_at timestamptz,
  confirmed_at timestamptz,
  shipped_at timestamptz,
  delivered_at timestamptz,
  cancelled_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, idempotency_key)
);

create index if not exists idx_orders_user_created on public.orders (user_id, created_at desc);
create index if not exists idx_orders_status on public.orders (status, created_at desc);
create index if not exists idx_orders_payment_status on public.orders (payment_status);

-- ---------------------------------------------------------------------------
-- 9. ORDER ITEMS (immutable product & price snapshots)
-- ---------------------------------------------------------------------------
create table if not exists public.order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders (id) on delete cascade,
  product_id uuid references public.products (id) on delete set null,
  product_name text not null,
  product_sku text,
  product_image_url text,
  unit_price numeric(12, 2) not null check (unit_price >= 0),
  quantity integer not null check (quantity > 0),
  line_total numeric(12, 2) not null check (line_total >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_order_items_order on public.order_items (order_id);
create index if not exists idx_order_items_product on public.order_items (product_id);

-- ---------------------------------------------------------------------------
-- 10. PAYMENTS
-- ---------------------------------------------------------------------------
create table if not exists public.payments (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete restrict,
  method text not null check (method in ('cod', 'bakong_khqr', 'online_gateway')),
  provider text not null default 'manual_cod',
  status text not null default 'pending' check (
    status in ('pending', 'awaiting_verification', 'paid', 'failed', 'expired', 'refunded', 'cancelled')
  ),
  amount numeric(12, 2) not null check (amount >= 0),
  currency text not null default 'USD',
  transaction_reference text unique,
  gateway_payload jsonb not null default '{}'::jsonb,
  qr_payload text,
  expires_at timestamptz,
  verified_at timestamptz,
  verified_by uuid references public.profiles (id) on delete set null,
  failure_reason text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_payments_order on public.payments (order_id);
create index if not exists idx_payments_user on public.payments (user_id, created_at desc);
create index if not exists idx_payments_status on public.payments (status, expires_at);

-- ---------------------------------------------------------------------------
-- 11. REVIEWS
-- ---------------------------------------------------------------------------
create table if not exists public.reviews (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  order_id uuid references public.orders (id) on delete set null,
  rating integer not null check (rating between 1 and 5),
  title text,
  comment text not null default '',
  is_approved boolean not null default true,
  admin_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (product_id, user_id)
);

create index if not exists idx_reviews_product_approved on public.reviews (product_id, is_approved, created_at desc);
create index if not exists idx_reviews_user on public.reviews (user_id);

-- ---------------------------------------------------------------------------
-- 12. WISHLISTS
-- ---------------------------------------------------------------------------
create table if not exists public.wishlists (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  product_id uuid not null references public.products (id) on delete cascade,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, product_id)
);

create index if not exists idx_wishlists_user on public.wishlists (user_id, created_at desc);
create index if not exists idx_wishlists_product on public.wishlists (product_id);

-- ---------------------------------------------------------------------------
-- 13. USER PREFERENCES
-- ---------------------------------------------------------------------------
create table if not exists public.user_preferences (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references public.profiles (id) on delete cascade,
  preferred_category_ids uuid[] not null default '{}',
  preferred_brands text[] not null default '{}',
  preferred_price_min numeric(12, 2) check (preferred_price_min is null or preferred_price_min >= 0),
  preferred_price_max numeric(12, 2) check (preferred_price_max is null or preferred_price_max >= 0),
  email_notifications boolean not null default true,
  push_notifications boolean not null default true,
  order_updates_notifications boolean not null default true,
  promo_notifications boolean not null default true,
  preferred_currency text not null default 'USD',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- 14. PRODUCT VIEWS
-- ---------------------------------------------------------------------------
create table if not exists public.product_views (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references public.profiles (id) on delete cascade,
  product_id uuid not null references public.products (id) on delete cascade,
  session_id text,
  source text not null default 'catalog',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_product_views_user_created on public.product_views (user_id, created_at desc);
create index if not exists idx_product_views_product on public.product_views (product_id, created_at desc);

-- ---------------------------------------------------------------------------
-- 15. NOTIFICATIONS (for customer realtime & order status alerts)
-- ---------------------------------------------------------------------------
create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  title text not null,
  body text not null,
  type text not null default 'order' check (type in ('order', 'payment', 'promo', 'system')),
  related_order_id uuid references public.orders (id) on delete set null,
  is_read boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_notifications_user_unread on public.notifications (user_id, is_read, created_at desc);

-- ===========================================================================
-- FILE: 202612080002_triggers_and_functions.sql
-- ===========================================================================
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

-- ===========================================================================
-- FILE: 202612080003_rls_and_storage.sql
-- ===========================================================================
-- Migration 0003: Row Level Security Policies, Storage Buckets & Policies, and Realtime

-- ---------------------------------------------------------------------------
-- 1. ENABLE RLS ON EVERY EXPOSED TABLE
-- ---------------------------------------------------------------------------
alter table public.profiles enable row level security;
alter table public.categories enable row level security;
alter table public.products enable row level security;
alter table public.product_images enable row level security;
alter table public.addresses enable row level security;
alter table public.carts enable row level security;
alter table public.cart_items enable row level security;
alter table public.orders enable row level security;
alter table public.order_items enable row level security;
alter table public.payments enable row level security;
alter table public.reviews enable row level security;
alter table public.wishlists enable row level security;
alter table public.user_preferences enable row level security;
alter table public.product_views enable row level security;
alter table public.notifications enable row level security;

-- ---------------------------------------------------------------------------
-- 2. PROFILES POLICIES
-- ---------------------------------------------------------------------------
drop policy if exists "profiles_select_own_or_admin" on public.profiles;
create policy "profiles_select_own_or_admin" on public.profiles
for select using (id = auth.uid() or public.is_admin());

drop policy if exists "profiles_update_own_safe_or_admin" on public.profiles;
create policy "profiles_update_own_safe_or_admin" on public.profiles
for update using (id = auth.uid() or public.is_admin())
with check (
  public.is_admin()
  or (
    id = auth.uid()
    and role = (select p.role from public.profiles p where p.id = auth.uid())
    and is_active = (select p.is_active from public.profiles p where p.id = auth.uid())
  )
);

-- ---------------------------------------------------------------------------
-- 3. CATEGORIES, PRODUCTS, PRODUCT IMAGES POLICIES
-- ---------------------------------------------------------------------------
drop policy if exists "categories_select_public_or_admin" on public.categories;
create policy "categories_select_public_or_admin" on public.categories
for select using (is_active = true or public.is_admin());

drop policy if exists "categories_admin_all" on public.categories;
create policy "categories_admin_all" on public.categories
for all using (public.is_admin()) with check (public.is_admin());

drop policy if exists "products_select_public_or_admin" on public.products;
create policy "products_select_public_or_admin" on public.products
for select using (is_active = true or public.is_admin());

drop policy if exists "products_admin_all" on public.products;
create policy "products_admin_all" on public.products
for all using (public.is_admin()) with check (public.is_admin());

drop policy if exists "product_images_select_public_or_admin" on public.product_images;
create policy "product_images_select_public_or_admin" on public.product_images
for select using (
  public.is_admin()
  or exists (
    select 1 from public.products p
    where p.id = product_images.product_id and p.is_active = true
  )
);

drop policy if exists "product_images_admin_all" on public.product_images;
create policy "product_images_admin_all" on public.product_images
for all using (public.is_admin()) with check (public.is_admin());

-- ---------------------------------------------------------------------------
-- 4. ADDRESSES POLICIES
-- ---------------------------------------------------------------------------
drop policy if exists "addresses_own_all" on public.addresses;
create policy "addresses_own_all" on public.addresses
for all using (user_id = auth.uid() or public.is_admin())
with check (user_id = auth.uid() or public.is_admin());

-- ---------------------------------------------------------------------------
-- 5. CARTS & CART ITEMS POLICIES
-- ---------------------------------------------------------------------------
drop policy if exists "carts_own_all" on public.carts;
create policy "carts_own_all" on public.carts
for all using (user_id = auth.uid() or public.is_admin())
with check (user_id = auth.uid() or public.is_admin());

drop policy if exists "cart_items_own_all" on public.cart_items;
create policy "cart_items_own_all" on public.cart_items
for all using (
  public.is_admin()
  or exists (
    select 1 from public.carts c
    where c.id = cart_items.cart_id and c.user_id = auth.uid()
  )
)
with check (
  public.is_admin()
  or exists (
    select 1 from public.carts c
    where c.id = cart_items.cart_id and c.user_id = auth.uid()
  )
);

-- ---------------------------------------------------------------------------
-- 6. ORDERS, ORDER ITEMS & PAYMENTS POLICIES
-- Customers can READ their own records; creation/status/payment verification
-- happens strictly via server-side RPCs / Edge Functions / Admins.
-- ---------------------------------------------------------------------------
drop policy if exists "orders_select_own_or_admin" on public.orders;
create policy "orders_select_own_or_admin" on public.orders
for select using (user_id = auth.uid() or public.is_admin());

drop policy if exists "orders_admin_manage" on public.orders;
create policy "orders_admin_manage" on public.orders
for all using (public.is_admin()) with check (public.is_admin());

drop policy if exists "order_items_select_own_or_admin" on public.order_items;
create policy "order_items_select_own_or_admin" on public.order_items
for select using (
  public.is_admin()
  or exists (
    select 1 from public.orders o
    where o.id = order_items.order_id and o.user_id = auth.uid()
  )
);

drop policy if exists "order_items_admin_manage" on public.order_items;
create policy "order_items_admin_manage" on public.order_items
for all using (public.is_admin()) with check (public.is_admin());

drop policy if exists "payments_select_own_or_admin" on public.payments;
create policy "payments_select_own_or_admin" on public.payments
for select using (user_id = auth.uid() or public.is_admin());

drop policy if exists "payments_admin_manage" on public.payments;
create policy "payments_admin_manage" on public.payments
for all using (public.is_admin()) with check (public.is_admin());

-- ---------------------------------------------------------------------------
-- 7. REVIEWS, WISHLISTS, USER PREFERENCES, PRODUCT VIEWS, NOTIFICATIONS
-- ---------------------------------------------------------------------------
drop policy if exists "reviews_select_approved_own_or_admin" on public.reviews;
create policy "reviews_select_approved_own_or_admin" on public.reviews
for select using (is_approved = true or user_id = auth.uid() or public.is_admin());

drop policy if exists "reviews_insert_own" on public.reviews;
create policy "reviews_insert_own" on public.reviews
for insert with check (user_id = auth.uid());

drop policy if exists "reviews_update_own_or_admin" on public.reviews;
create policy "reviews_update_own_or_admin" on public.reviews
for update using (user_id = auth.uid() or public.is_admin())
with check (user_id = auth.uid() or public.is_admin());

drop policy if exists "reviews_delete_own_or_admin" on public.reviews;
create policy "reviews_delete_own_or_admin" on public.reviews
for delete using (user_id = auth.uid() or public.is_admin());

drop policy if exists "wishlists_own_all" on public.wishlists;
create policy "wishlists_own_all" on public.wishlists
for all using (user_id = auth.uid() or public.is_admin())
with check (user_id = auth.uid() or public.is_admin());

drop policy if exists "user_preferences_own_all" on public.user_preferences;
create policy "user_preferences_own_all" on public.user_preferences
for all using (user_id = auth.uid() or public.is_admin())
with check (user_id = auth.uid() or public.is_admin());

drop policy if exists "product_views_select_own_or_admin" on public.product_views;
create policy "product_views_select_own_or_admin" on public.product_views
for select using (user_id = auth.uid() or public.is_admin());

drop policy if exists "product_views_insert_own" on public.product_views;
create policy "product_views_insert_own" on public.product_views
for insert with check (user_id is null or user_id = auth.uid());

drop policy if exists "notifications_select_update_own_or_admin" on public.notifications;
create policy "notifications_select_update_own_or_admin" on public.notifications
for select using (user_id = auth.uid() or public.is_admin());

drop policy if exists "notifications_update_own" on public.notifications;
create policy "notifications_update_own" on public.notifications
for update using (user_id = auth.uid() or public.is_admin())
with check (user_id = auth.uid() or public.is_admin());

drop policy if exists "notifications_admin_insert_delete" on public.notifications;
create policy "notifications_admin_insert_delete" on public.notifications
for insert with check (public.is_admin());

-- ---------------------------------------------------------------------------
-- 8. STORAGE BUCKETS & POLICIES
-- ---------------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('product-images', 'product-images', true, 5242880, array['image/jpeg', 'image/png', 'image/webp']),
  ('avatars', 'avatars', true, 2097152, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

drop policy if exists "product_images_public_read" on storage.objects;
create policy "product_images_public_read" on storage.objects
for select using (bucket_id = 'product-images');

drop policy if exists "product_images_admin_write" on storage.objects;
create policy "product_images_admin_write" on storage.objects
for insert with check (bucket_id = 'product-images' and public.is_admin());

drop policy if exists "product_images_admin_update" on storage.objects;
create policy "product_images_admin_update" on storage.objects
for update using (bucket_id = 'product-images' and public.is_admin());

drop policy if exists "product_images_admin_delete" on storage.objects;
create policy "product_images_admin_delete" on storage.objects
for delete using (bucket_id = 'product-images' and public.is_admin());

drop policy if exists "avatars_public_read" on storage.objects;
create policy "avatars_public_read" on storage.objects
for select using (bucket_id = 'avatars');

drop policy if exists "avatars_own_write" on storage.objects;
create policy "avatars_own_write" on storage.objects
for insert with check (
  bucket_id = 'avatars'
  and auth.uid() is not null
  and (storage.foldername(name))[1] = auth.uid()::text
);

drop policy if exists "avatars_own_update" on storage.objects;
create policy "avatars_own_update" on storage.objects
for update using (
  bucket_id = 'avatars'
  and auth.uid() is not null
  and (storage.foldername(name))[1] = auth.uid()::text
);

drop policy if exists "avatars_own_delete" on storage.objects;
create policy "avatars_own_delete" on storage.objects
for delete using (
  bucket_id = 'avatars'
  and auth.uid() is not null
  and (storage.foldername(name))[1] = auth.uid()::text
);

-- ---------------------------------------------------------------------------
-- 9. REALTIME PUBLICATION FOR ORDERS, PAYMENTS & NOTIFICATIONS
-- ---------------------------------------------------------------------------
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'orders'
  ) then
    alter publication supabase_realtime add table public.orders;
  end if;

  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'payments'
  ) then
    alter publication supabase_realtime add table public.payments;
  end if;

  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'notifications'
  ) then
    alter publication supabase_realtime add table public.notifications;
  end if;
end;
$$;

-- ===========================================================================
-- FILE: 202612080004_seed_catalog.sql
-- ===========================================================================
-- Migration 0004: Idempotent Starter Catalog (Categories, Products, Product Images)
-- Safe to re-run; uses ON CONFLICT DO NOTHING so existing admin edits are preserved.

insert into public.categories (id, name, slug, description, icon_name, sort_order, is_active)
values
  ('11111111-1111-4111-8111-111111111101', 'Electronics', 'electronics', 'Smart devices, audio gear, and everyday tech.', 'devices', 1, true),
  ('11111111-1111-4111-8111-111111111102', 'Fashion', 'fashion', 'Apparel, footwear, and modern essentials.', 'checkroom', 2, true),
  ('11111111-1111-4111-8111-111111111103', 'Home & Living', 'home-living', 'Minimalist lighting, kitchenware, and decor.', 'weekend', 3, true),
  ('11111111-1111-4111-8111-111111111104', 'Accessories', 'accessories', 'Bags, watches, and daily carry items.', 'watch', 4, true),
  ('11111111-1111-4111-8111-111111111105', 'Sports & Outdoors', 'sports-outdoors', 'Training gear, bottles, and outdoor equipment.', 'fitness_center', 5, true)
on conflict (slug) do nothing;

insert into public.products (
  id, category_id, name, slug, sku, brand, description, price, compare_at_price,
  stock_quantity, low_stock_threshold, is_active, is_featured, tags
)
values
  (
    '22222222-2222-4222-8222-222222222101',
    '11111111-1111-4111-8111-111111111101',
    'Aura ANC Wireless Headphones',
    'aura-anc-wireless-headphones',
    'ELEC-ANC-001',
    'AuraAudio',
    'Studio-tuned 40mm drivers with hybrid active noise cancellation, 38-hour battery life, and multipoint Bluetooth 5.3 connectivity.',
    149.00, 189.00, 28, 5, true, true, array['audio', 'wireless', 'anc']
  ),
  (
    '22222222-2222-4222-8222-222222222102',
    '11111111-1111-4111-8111-111111111101',
    'Krono Mechanical Keyboard 75%',
    'krono-mechanical-keyboard-75',
    'ELEC-KEY-002',
    'KronoTech',
    'Gasket-mounted 75% wireless mechanical keyboard with hot-swappable tactile switches, PBT keycaps, and aluminum frame.',
    119.00, 139.00, 18, 4, true, true, array['keyboard', 'desk', 'wireless']
  ),
  (
    '22222222-2222-4222-8222-222222222103',
    '11111111-1111-4111-8111-111111111102',
    'Essential Merino Crewneck',
    'essential-merino-crewneck',
    'FASH-MER-003',
    'NordThread',
    'Breathable extra-fine merino wool knit sweater engineered for year-round comfort and clean silhouette.',
    78.00, 95.00, 42, 6, true, true, array['knitwear', 'merino', 'minimal']
  ),
  (
    '22222222-2222-4222-8222-222222222104',
    '11111111-1111-4111-8111-111111111102',
    'AeroStride Everyday Sneakers',
    'aerostride-everyday-sneakers',
    'FASH-SNK-004',
    'AeroStride',
    'Lightweight breathable mesh upper paired with responsive dual-density cushioning for all-day city walking.',
    96.00, 120.00, 35, 5, true, false, array['footwear', 'sneakers']
  ),
  (
    '22222222-2222-4222-8222-222222222105',
    '11111111-1111-4111-8111-111111111103',
    'Lumen Smart Desk Lamp',
    'lumen-smart-desk-lamp',
    'HOME-LMP-005',
    'LumenCraft',
    'Stepless dimming warm-to-daylight LED architectural lamp with memory preset and integrated USB-C charging port.',
    64.00, 79.00, 22, 5, true, true, array['lighting', 'workspace', 'home']
  ),
  (
    '22222222-2222-4222-8222-222222222106',
    '11111111-1111-4111-8111-111111111103',
    'Kyoto Ceramic Pour-Over Set',
    'kyoto-ceramic-pour-over-set',
    'HOME-COF-006',
    'KintoLiving',
    'Hand-glazed stoneware dripper and carafe crafted for clean thermal retention and balanced coffee extraction.',
    52.00, null, 30, 5, true, false, array['coffee', 'ceramic', 'kitchen']
  ),
  (
    '22222222-2222-4222-8222-222222222107',
    '11111111-1111-4111-8111-111111111104',
    'Nomad Weatherproof Sling 6L',
    'nomad-weatherproof-sling-6l',
    'ACC-SLG-007',
    'NomadCarry',
    'Water-repellent ballistic nylon sling bag with magnetic buckle, padded tablet sleeve, and quick-access organizer.',
    68.00, 85.00, 25, 5, true, true, array['bag', 'travel', 'carry']
  ),
  (
    '22222222-2222-4222-8222-222222222108',
    '11111111-1111-4111-8111-111111111105',
    'HydroCore Insulated Flask 1L',
    'hydrocore-insulated-flask-1l',
    'SPRT-FLK-008',
    'HydroCore',
    'Double-wall vacuum-insulated 18/8 stainless steel flask keeping beverages cold 24h or hot 12h.',
    34.00, 42.00, 60, 10, true, false, array['hydration', 'fitness', 'outdoor']
  )
on conflict (slug) do nothing;

insert into public.product_images (id, product_id, image_url, alt_text, is_primary, sort_order)
values
  ('33333333-3333-4333-8333-333333333101', '22222222-2222-4222-8222-222222222101', 'https://images.unsplash.com/photo-1505740420928-5e560c06d30e?auto=format&fit=crop&w=900&q=80', 'Aura ANC Wireless Headphones', true, 0),
  ('33333333-3333-4333-8333-333333333102', '22222222-2222-4222-8222-222222222101', 'https://images.unsplash.com/photo-1484704849700-f032a568e944?auto=format&fit=crop&w=900&q=80', 'Aura ANC Headphones Side View', false, 1),
  ('33333333-3333-4333-8333-333333333103', '22222222-2222-4222-8222-222222222102', 'https://images.unsplash.com/photo-1587829741301-dc798b83add3?auto=format&fit=crop&w=900&q=80', 'Krono Mechanical Keyboard', true, 0),
  ('33333333-3333-4333-8333-333333333104', '22222222-2222-4222-8222-222222222103', 'https://images.unsplash.com/photo-1576566588028-4147f3842f27?auto=format&fit=crop&w=900&q=80', 'Essential Merino Crewneck', true, 0),
  ('33333333-3333-4333-8333-333333333105', '22222222-2222-4222-8222-222222222104', 'https://images.unsplash.com/photo-1542291026-7eec264c27ff?auto=format&fit=crop&w=900&q=80', 'AeroStride Sneakers', true, 0),
  ('33333333-3333-4333-8333-333333333106', '22222222-2222-4222-8222-222222222105', 'https://images.unsplash.com/photo-1507473885765-e6ed057f782c?auto=format&fit=crop&w=900&q=80', 'Lumen Smart Desk Lamp', true, 0),
  ('33333333-3333-4333-8333-333333333107', '22222222-2222-4222-8222-222222222106', 'https://images.unsplash.com/photo-1514432324607-a09d9b4aefdd?auto=format&fit=crop&w=900&q=80', 'Kyoto Ceramic Pour-Over Set', true, 0),
  ('33333333-3333-4333-8333-333333333108', '22222222-2222-4222-8222-222222222107', 'https://images.unsplash.com/photo-1553062407-98eeb64c6a62?auto=format&fit=crop&w=900&q=80', 'Nomad Weatherproof Sling', true, 0),
  ('33333333-3333-4333-8333-333333333109', '22222222-2222-4222-8222-222222222108', 'https://images.unsplash.com/photo-1602143407151-7111542de6e8?auto=format&fit=crop&w=900&q=80', 'HydroCore Insulated Flask', true, 0)
on conflict (id) do nothing;

-- ===========================================================================
-- FILE: 202612080005_legacy_catalog_extensions.sql
-- ===========================================================================
-- Migration 0005: Legacy Catalog Extensions (Variants, Countries, FAQs, Services, Banners)
-- Extends the core schema to support product colors, sizes, 245 countries, FAQs,
-- service highlights, and hero banners from the imported ecommerceweb dataset.

-- ---------------------------------------------------------------------------
-- 1. COLORS & SIZES + PRODUCT VARIANTS
-- ---------------------------------------------------------------------------
create table if not exists public.colors (
  id integer primary key,
  name text not null unique,
  created_at timestamptz not null default now()
);

create table if not exists public.sizes (
  id integer primary key,
  name text not null unique,
  created_at timestamptz not null default now()
);

create table if not exists public.product_colors (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products (id) on delete cascade,
  color_id integer not null references public.colors (id) on delete cascade,
  unique (product_id, color_id)
);

create index if not exists idx_product_colors_product on public.product_colors (product_id);

create table if not exists public.product_sizes (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products (id) on delete cascade,
  size_id integer not null references public.sizes (id) on delete cascade,
  unique (product_id, size_id)
);

create index if not exists idx_product_sizes_product on public.product_sizes (product_id);

-- ---------------------------------------------------------------------------
-- 2. COUNTRIES, FAQS, STORE SERVICES & BANNERS
-- ---------------------------------------------------------------------------
create table if not exists public.countries (
  id integer primary key,
  name text not null unique
);

create table if not exists public.faqs (
  id integer primary key,
  title text not null,
  content text not null,
  sort_order integer not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.store_services (
  id integer primary key,
  title text not null,
  content text not null,
  icon_name text not null default 'verified',
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.store_banners (
  id integer primary key,
  heading text not null,
  content text not null,
  button_text text not null default 'Explore',
  button_url text not null default '/products',
  image_url text,
  position text not null default 'Center',
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- 3. ADD SELECTED VARIANT COLUMNS TO CART_ITEMS & ORDER_ITEMS
-- ---------------------------------------------------------------------------
alter table public.cart_items
  add column if not exists selected_size text not null default '',
  add column if not exists selected_color text not null default '';

alter table public.cart_items
  drop constraint if exists cart_items_cart_id_product_id_key;

do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'cart_items_unique_variant'
  ) then
    alter table public.cart_items
      add constraint cart_items_unique_variant
      unique (cart_id, product_id, selected_size, selected_color);
  end if;
end;
$$;

alter table public.order_items
  add column if not exists selected_size text not null default '',
  add column if not exists selected_color text not null default '';

-- Update checkout RPC so selected_size and selected_color are preserved in order_items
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

-- ---------------------------------------------------------------------------
-- 4. ROW LEVEL SECURITY FOR NEW PUBLIC READ / ADMIN WRITE TABLES
-- ---------------------------------------------------------------------------
alter table public.colors enable row level security;
alter table public.sizes enable row level security;
alter table public.product_colors enable row level security;
alter table public.product_sizes enable row level security;
alter table public.countries enable row level security;
alter table public.faqs enable row level security;
alter table public.store_services enable row level security;
alter table public.store_banners enable row level security;

drop policy if exists "colors_public_read" on public.colors;
create policy "colors_public_read" on public.colors for select using (true);
drop policy if exists "colors_admin_all" on public.colors;
create policy "colors_admin_all" on public.colors for all using (public.is_admin()) with check (public.is_admin());

drop policy if exists "sizes_public_read" on public.sizes;
create policy "sizes_public_read" on public.sizes for select using (true);
drop policy if exists "sizes_admin_all" on public.sizes;
create policy "sizes_admin_all" on public.sizes for all using (public.is_admin()) with check (public.is_admin());

drop policy if exists "product_colors_public_read" on public.product_colors;
create policy "product_colors_public_read" on public.product_colors for select using (true);
drop policy if exists "product_colors_admin_all" on public.product_colors;
create policy "product_colors_admin_all" on public.product_colors for all using (public.is_admin()) with check (public.is_admin());

drop policy if exists "product_sizes_public_read" on public.product_sizes;
create policy "product_sizes_public_read" on public.product_sizes for select using (true);
drop policy if exists "product_sizes_admin_all" on public.product_sizes;
create policy "product_sizes_admin_all" on public.product_sizes for all using (public.is_admin()) with check (public.is_admin());

drop policy if exists "countries_public_read" on public.countries;
create policy "countries_public_read" on public.countries for select using (true);
drop policy if exists "countries_admin_all" on public.countries;
create policy "countries_admin_all" on public.countries for all using (public.is_admin()) with check (public.is_admin());

drop policy if exists "faqs_public_read" on public.faqs;
create policy "faqs_public_read" on public.faqs for select using (is_active = true or public.is_admin());
drop policy if exists "faqs_admin_all" on public.faqs;
create policy "faqs_admin_all" on public.faqs for all using (public.is_admin()) with check (public.is_admin());

drop policy if exists "store_services_public_read" on public.store_services;
create policy "store_services_public_read" on public.store_services for select using (is_active = true or public.is_admin());
drop policy if exists "store_services_admin_all" on public.store_services;
create policy "store_services_admin_all" on public.store_services for all using (public.is_admin()) with check (public.is_admin());

drop policy if exists "store_banners_public_read" on public.store_banners;
create policy "store_banners_public_read" on public.store_banners for select using (is_active = true or public.is_admin());
drop policy if exists "store_banners_admin_all" on public.store_banners;
create policy "store_banners_admin_all" on public.store_banners for all using (public.is_admin()) with check (public.is_admin());

-- ===========================================================================
-- FILE: 202612080006_import_ecommerceweb_data.sql
-- ===========================================================================
-- Migration 0006: Full Import of ecommerceweb SQL Dataset (Converted to PostgreSQL)
-- Imports: 29 colors, 47 sizes, 245 countries, 3-level category tree (top/mid/end),
-- 20 products (p_id 83..102), product colors, product sizes, product images,
-- 5 FAQs, 6 store services, and 3 home banners.
-- Note: Legacy MD5 password tables (tbl_customer, tbl_user) and test secret keys are
-- intentionally excluded for security; accounts are managed by Supabase Auth.

-- ---------------------------------------------------------------------------
-- 1. COLORS (29 rows)
-- ---------------------------------------------------------------------------
insert into public.colors (id, name) values
  (1, 'Red'), (2, 'Black'), (3, 'Blue'), (4, 'Yellow'), (5, 'Green'),
  (6, 'White'), (7, 'Orange'), (8, 'Brown'), (9, 'Tan'), (10, 'Pink'),
  (11, 'Mixed'), (12, 'Lightblue'), (13, 'Violet'), (14, 'Light Purple'), (15, 'Salmon'),
  (16, 'Gold'), (17, 'Gray'), (18, 'Ash'), (19, 'Maroon'), (20, 'Silver'),
  (21, 'Dark Clay'), (22, 'Cognac'), (23, 'Coffee'), (24, 'Charcoal'), (25, 'Navy'),
  (26, 'Fuchsia'), (27, 'Olive'), (28, 'Burgundy'), (29, 'Midnight Blue')
on conflict (id) do update set name = excluded.name;

-- ---------------------------------------------------------------------------
-- 2. SIZES (47 rows)
-- ---------------------------------------------------------------------------
insert into public.sizes (id, name) values
  (1, 'XS'), (2, 'S'), (3, 'M'), (4, 'L'), (5, 'XL'),
  (6, 'XXL'), (7, '3XL'), (8, '31'), (9, '32'), (10, '33'),
  (11, '34'), (12, '35'), (13, '36'), (14, '37'), (15, '38'),
  (16, '39'), (17, '40'), (18, '41'), (19, '42'), (20, '43'),
  (21, '44'), (22, '45'), (23, '46'), (24, '47'), (25, '48'),
  (26, 'Free Size'), (27, 'One Size for All'), (28, '10'), (29, '12 Months'), (30, '2T'),
  (31, '3T'), (32, '4T'), (33, '5T'), (34, '6 Years'), (35, '7 Years'),
  (36, '8 Years'), (37, '10 Years'), (38, '12 Years'), (39, '14 Years'), (40, '256 GB'),
  (41, '128 GB'), (42, '14 Plus'), (43, '16 Plus'), (44, '18 Plus'), (45, '20 Plus'),
  (46, '22 Plus'), (47, '24 Plus')
on conflict (id) do update set name = excluded.name;

-- ---------------------------------------------------------------------------
-- 3. COUNTRIES (245 rows)
-- ---------------------------------------------------------------------------
insert into public.countries (id, name) values
  (1, 'Afghanistan'), (2, 'Albania'), (3, 'Algeria'), (4, 'American Samoa'), (5, 'Andorra'),
  (6, 'Angola'), (7, 'Anguilla'), (8, 'Antarctica'), (9, 'Antigua and Barbuda'), (10, 'Argentina'),
  (11, 'Armenia'), (12, 'Aruba'), (13, 'Australia'), (14, 'Austria'), (15, 'Azerbaijan'),
  (16, 'Bahamas'), (17, 'Bahrain'), (18, 'Bangladesh'), (19, 'Barbados'), (20, 'Belarus'),
  (21, 'Belgium'), (22, 'Belize'), (23, 'Benin'), (24, 'Bermuda'), (25, 'Bhutan'),
  (26, 'Bolivia'), (27, 'Bosnia and Herzegovina'), (28, 'Botswana'), (29, 'Bouvet Island'), (30, 'Brazil'),
  (31, 'British Indian Ocean Territory'), (32, 'Brunei Darussalam'), (33, 'Bulgaria'), (34, 'Burkina Faso'), (35, 'Burundi'),
  (36, 'Cambodia'), (37, 'Cameroon'), (38, 'Canada'), (39, 'Cape Verde'), (40, 'Cayman Islands'),
  (41, 'Central African Republic'), (42, 'Chad'), (43, 'Chile'), (44, 'China'), (45, 'Christmas Island'),
  (46, 'Cocos (Keeling) Islands'), (47, 'Colombia'), (48, 'Comoros'), (49, 'Congo'), (50, 'Cook Islands'),
  (51, 'Costa Rica'), (52, 'Croatia (Hrvatska)'), (53, 'Cuba'), (54, 'Cyprus'), (55, 'Czech Republic'),
  (56, 'Denmark'), (57, 'Djibouti'), (58, 'Dominica'), (59, 'Dominican Republic'), (60, 'East Timor'),
  (61, 'Ecuador'), (62, 'Egypt'), (63, 'El Salvador'), (64, 'Equatorial Guinea'), (65, 'Eritrea'),
  (66, 'Estonia'), (67, 'Ethiopia'), (68, 'Falkland Islands (Malvinas)'), (69, 'Faroe Islands'), (70, 'Fiji'),
  (71, 'Finland'), (72, 'France'), (73, 'France, Metropolitan'), (74, 'French Guiana'), (75, 'French Polynesia'),
  (76, 'French Southern Territories'), (77, 'Gabon'), (78, 'Gambia'), (79, 'Georgia'), (80, 'Germany'),
  (81, 'Ghana'), (82, 'Gibraltar'), (83, 'Guernsey'), (84, 'Greece'), (85, 'Greenland'),
  (86, 'Grenada'), (87, 'Guadeloupe'), (88, 'Guam'), (89, 'Guatemala'), (90, 'Guinea'),
  (91, 'Guinea-Bissau'), (92, 'Guyana'), (93, 'Haiti'), (94, 'Heard and Mc Donald Islands'), (95, 'Honduras'),
  (96, 'Hong Kong'), (97, 'Hungary'), (98, 'Iceland'), (99, 'India'), (100, 'Isle of Man'),
  (101, 'Indonesia'), (102, 'Iran (Islamic Republic of)'), (103, 'Iraq'), (104, 'Ireland'), (105, 'Israel'),
  (106, 'Italy'), (107, 'Ivory Coast'), (108, 'Jersey'), (109, 'Jamaica'), (110, 'Japan'),
  (111, 'Jordan'), (112, 'Kazakhstan'), (113, 'Kenya'), (114, 'Kiribati'), (115, 'Korea, Democratic People''s Republic of'),
  (116, 'Korea, Republic of'), (117, 'Kosovo'), (118, 'Kuwait'), (119, 'Kyrgyzstan'), (120, 'Lao People''s Democratic Republic'),
  (121, 'Latvia'), (122, 'Lebanon'), (123, 'Lesotho'), (124, 'Liberia'), (125, 'Libyan Arab Jamahiriya'),
  (126, 'Liechtenstein'), (127, 'Lithuania'), (128, 'Luxembourg'), (129, 'Macau'), (130, 'Macedonia'),
  (131, 'Madagascar'), (132, 'Malawi'), (133, 'Malaysia'), (134, 'Maldives'), (135, 'Mali'),
  (136, 'Malta'), (137, 'Marshall Islands'), (138, 'Martinique'), (139, 'Mauritania'), (140, 'Mauritius'),
  (141, 'Mayotte'), (142, 'Mexico'), (143, 'Micronesia, Federated States of'), (144, 'Moldova, Republic of'), (145, 'Monaco'),
  (146, 'Mongolia'), (147, 'Montenegro'), (148, 'Montserrat'), (149, 'Morocco'), (150, 'Mozambique'),
  (151, 'Myanmar'), (152, 'Namibia'), (153, 'Nauru'), (154, 'Nepal'), (155, 'Netherlands'),
  (156, 'Netherlands Antilles'), (157, 'New Caledonia'), (158, 'New Zealand'), (159, 'Nicaragua'), (160, 'Niger'),
  (161, 'Nigeria'), (162, 'Niue'), (163, 'Norfolk Island'), (164, 'Northern Mariana Islands'), (165, 'Norway'),
  (166, 'Oman'), (167, 'Pakistan'), (168, 'Palau'), (169, 'Palestine'), (170, 'Panama'),
  (171, 'Papua New Guinea'), (172, 'Paraguay'), (173, 'Peru'), (174, 'Philippines'), (175, 'Pitcairn'),
  (176, 'Poland'), (177, 'Portugal'), (178, 'Puerto Rico'), (179, 'Qatar'), (180, 'Reunion'),
  (181, 'Romania'), (182, 'Russian Federation'), (183, 'Rwanda'), (184, 'Saint Kitts and Nevis'), (185, 'Saint Lucia'),
  (186, 'Saint Vincent and the Grenadines'), (187, 'Samoa'), (188, 'San Marino'), (189, 'Sao Tome and Principe'), (190, 'Saudi Arabia'),
  (191, 'Senegal'), (192, 'Serbia'), (193, 'Seychelles'), (194, 'Sierra Leone'), (195, 'Singapore'),
  (196, 'Slovakia'), (197, 'Slovenia'), (198, 'Solomon Islands'), (199, 'Somalia'), (200, 'South Africa'),
  (201, 'South Georgia South Sandwich Islands'), (202, 'Spain'), (203, 'Sri Lanka'), (204, 'St. Helena'), (205, 'St. Pierre and Miquelon'),
  (206, 'Sudan'), (207, 'Suriname'), (208, 'Svalbard and Jan Mayen Islands'), (209, 'Swaziland'), (210, 'Sweden'),
  (211, 'Switzerland'), (212, 'Syrian Arab Republic'), (213, 'Taiwan'), (214, 'Tajikistan'), (215, 'Tanzania, United Republic of'),
  (216, 'Thailand'), (217, 'Togo'), (218, 'Tokelau'), (219, 'Tonga'), (220, 'Trinidad and Tobago'),
  (221, 'Tunisia'), (222, 'Turkey'), (223, 'Turkmenistan'), (224, 'Turks and Caicos Islands'), (225, 'Tuvalu'),
  (226, 'Uganda'), (227, 'Ukraine'), (228, 'United Arab Emirates'), (229, 'United Kingdom'), (230, 'United States'),
  (231, 'United States minor outlying islands'), (232, 'Uruguay'), (233, 'Uzbekistan'), (234, 'Vanuatu'), (235, 'Vatican City State'),
  (236, 'Venezuela'), (237, 'Vietnam'), (238, 'Virgin Islands (British)'), (239, 'Virgin Islands (U.S.)'), (240, 'Wallis and Futuna Islands'),
  (241, 'Western Sahara'), (242, 'Yemen'), (243, 'Zaire'), (244, 'Zambia'), (245, 'Zimbabwe')
on conflict (id) do update set name = excluded.name;

-- ---------------------------------------------------------------------------
-- 4. CATEGORIES (Top -> Mid -> End Category Tree)
-- ---------------------------------------------------------------------------
-- Top Categories (tcat_id 1..5)
insert into public.categories (id, name, slug, description, icon_name, parent_id, sort_order, is_active) values
  ('10000000-0000-4000-8000-000000000001', 'Men', 'legacy-men', 'Men clothing, shoes, and accessories', 'checkroom', null, 1, true),
  ('10000000-0000-4000-8000-000000000002', 'Women', 'legacy-women', 'Women clothing, beauty, shoes, and accessories', 'checkroom', null, 2, true),
  ('10000000-0000-4000-8000-000000000003', 'Kids', 'legacy-kids', 'Kids apparel, footwear, and accessories', 'child_care', null, 3, true),
  ('10000000-0000-4000-8000-000000000004', 'Electronics & Tech', 'legacy-electronics', 'Electronic devices, audio, computers, and VR', 'devices', null, 4, true),
  ('10000000-0000-4000-8000-000000000005', 'Health and Household', 'legacy-health-household', 'Medical supplies, household, and daily care', 'health_and_safety', null, 5, true)
on conflict (id) do nothing;

-- Mid Categories (mcat_id)
insert into public.categories (id, name, slug, parent_id, sort_order, is_active) values
  ('10000000-0000-4000-8000-000000000101', 'Men Accessories', 'mcat-1-men-accessories', '10000000-0000-4000-8000-000000000001', 10, true),
  ('10000000-0000-4000-8000-000000000102', 'Men''s Shoes', 'mcat-2-mens-shoes', '10000000-0000-4000-8000-000000000001', 11, true),
  ('10000000-0000-4000-8000-000000000103', 'Beauty Products', 'mcat-3-beauty-products', '10000000-0000-4000-8000-000000000002', 12, true),
  ('10000000-0000-4000-8000-000000000104', 'Women Accessories', 'mcat-4-women-accessories', '10000000-0000-4000-8000-000000000002', 13, true),
  ('10000000-0000-4000-8000-000000000106', 'Women Shoes', 'mcat-6-women-shoes', '10000000-0000-4000-8000-000000000002', 14, true),
  ('10000000-0000-4000-8000-000000000107', 'Women Clothing', 'mcat-7-women-clothing', '10000000-0000-4000-8000-000000000002', 15, true),
  ('10000000-0000-4000-8000-000000000108', 'Men Bottoms', 'mcat-8-men-bottoms', '10000000-0000-4000-8000-000000000001', 16, true),
  ('10000000-0000-4000-8000-000000000109', 'Men T-shirts & Shirts', 'mcat-9-men-tshirts-shirts', '10000000-0000-4000-8000-000000000001', 17, true),
  ('10000000-0000-4000-8000-000000000110', 'Kids Clothing', 'mcat-10-kids-clothing', '10000000-0000-4000-8000-000000000003', 18, true),
  ('10000000-0000-4000-8000-000000000111', 'Kids Shoes', 'mcat-11-kids-shoes', '10000000-0000-4000-8000-000000000003', 19, true),
  ('10000000-0000-4000-8000-000000000112', 'Kids Accessories', 'mcat-12-kids-accessories', '10000000-0000-4000-8000-000000000003', 20, true),
  ('10000000-0000-4000-8000-000000000114', 'Electronic Items', 'mcat-14-electronic-items', '10000000-0000-4000-8000-000000000004', 21, true),
  ('10000000-0000-4000-8000-000000000115', 'Computers', 'mcat-15-computers', '10000000-0000-4000-8000-000000000004', 22, true),
  ('10000000-0000-4000-8000-000000000116', 'Health', 'mcat-16-health', '10000000-0000-4000-8000-000000000005', 23, true),
  ('10000000-0000-4000-8000-000000000117', 'Household', 'mcat-17-household', '10000000-0000-4000-8000-000000000005', 24, true)
on conflict (id) do nothing;

-- Key End Categories referenced by products (plus full end category tree)
insert into public.categories (id, name, slug, parent_id, sort_order, is_active) values
  ('10000000-0000-4000-8000-000000001003', 'Men Watches', 'ecat-3-watches', '10000000-0000-4000-8000-000000000101', 30, true),
  ('10000000-0000-4000-8000-000000001014', 'Hoodies', 'ecat-14-hoodies', '10000000-0000-4000-8000-000000000107', 31, true),
  ('10000000-0000-4000-8000-000000001015', 'Coats & Jackets', 'ecat-15-coats-jackets', '10000000-0000-4000-8000-000000000107', 32, true),
  ('10000000-0000-4000-8000-000000001018', 'Joggers', 'ecat-18-joggers', '10000000-0000-4000-8000-000000000108', 33, true),
  ('10000000-0000-4000-8000-000000001020', 'Men T-shirts', 'ecat-20-tshirts', '10000000-0000-4000-8000-000000000109', 34, true),
  ('10000000-0000-4000-8000-000000001021', 'Casual Shirts', 'ecat-21-casual-shirts', '10000000-0000-4000-8000-000000000109', 35, true),
  ('10000000-0000-4000-8000-000000001025', 'Casual Shoes', 'ecat-25-casual-shoes', '10000000-0000-4000-8000-000000000102', 36, true),
  ('10000000-0000-4000-8000-000000001026', 'Kids Boys Clothing', 'ecat-26-boys', '10000000-0000-4000-8000-000000000110', 37, true),
  ('10000000-0000-4000-8000-000000001032', 'Dresses', 'ecat-32-dresses', '10000000-0000-4000-8000-000000000107', 38, true),
  ('10000000-0000-4000-8000-000000001042', 'Jewellery', 'ecat-42-jewellery', '10000000-0000-4000-8000-000000000104', 39, true),
  ('10000000-0000-4000-8000-000000001060', 'Bags', 'ecat-60-bags', '10000000-0000-4000-8000-000000000104', 40, true),
  ('10000000-0000-4000-8000-000000001061', 'Cell Phone and Accessories', 'ecat-61-cell-phone-accessories', '10000000-0000-4000-8000-000000000114', 41, true),
  ('10000000-0000-4000-8000-000000001062', 'Headphones', 'ecat-62-headphones', '10000000-0000-4000-8000-000000000114', 42, true),
  ('10000000-0000-4000-8000-000000001071', 'External Components', 'ecat-71-external-components', '10000000-0000-4000-8000-000000000115', 43, true),
  ('10000000-0000-4000-8000-000000001073', 'Medical Supplies and Equipment', 'ecat-73-medical-supplies', '10000000-0000-4000-8000-000000000116', 44, true)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- 5. ALL 20 PRODUCTS FROM tbl_product (p_id 83..102)
-- ---------------------------------------------------------------------------
insert into public.products (
  id, category_id, name, slug, sku, brand, description, price, compare_at_price,
  stock_quantity, low_stock_threshold, is_active, is_featured, view_count, sales_count, tags
) values
  (
    '20000000-0000-4000-8000-000000000083',
    '10000000-0000-4000-8000-000000001021',
    'Men''s Ultra Cotton T-Shirt, Multipack',
    'mens-ultra-cotton-t-shirt-multipack',
    'LEGACY-83',
    'Gildan',
    'Style 20020-Multipack. Solids: 100% Cotton; Sport Grey & Antique Heather: 90% Cotton, 10% Polyester. Pull-on closure, machine wash, double-stitched hems, and tear-away tag. 15 to 30-day return window.',
    19.00, 26.00, 77, 10, true, false, 3, 1, array['men', 'tshirt', 'cotton']
  ),
  (
    '20000000-0000-4000-8000-000000000084',
    '10000000-0000-4000-8000-000000001032',
    'Loose-fit One-Shoulder Cutout Rib Knit Maxi Dress',
    'loose-fit-one-shoulder-cutout-rib-knit-maxi-dress',
    'LEGACY-84',
    'The Drop',
    '86% Tencel, 14% Elastane. This maxi dress measures 48"/122 cm long with a loose-fit silhouette designed for comfort and a subtle twist cutout.',
    39.00, 51.00, 26, 5, true, true, 13, 0, array['women', 'dress', 'maxi']
  ),
  (
    '20000000-0000-4000-8000-000000000085',
    '10000000-0000-4000-8000-000000001025',
    'Men''s Soft Classic Sneaker',
    'mens-soft-classic-sneaker',
    'LEGACY-85',
    'ECCO',
    'Brings a formal leather finish to a laidback silhouette with textile lining, molded removable insole, and lightweight cushioned sole.',
    91.00, 110.00, 32, 5, true, false, 5, 0, array['men', 'sneakers', 'shoes']
  ),
  (
    '20000000-0000-4000-8000-000000000086',
    '10000000-0000-4000-8000-000000001003',
    'Amazfit GTS 3 Smart Watch for Android iPhone',
    'amazfit-gts-3-smart-watch',
    'LEGACY-86',
    'Amazfit',
    'Alexa built-in GPS fitness smartwatch with 150+ sports modes, 1.75" Ultra HD AMOLED display, 12-day battery life, 5 ATM water resistance, and BioTracker PPG 3.0 heart-rate & blood-oxygen monitoring.',
    179.00, 199.00, 32, 5, true, true, 9, 0, array['smartwatch', 'fitness', 'watch']
  ),
  (
    '20000000-0000-4000-8000-000000000087',
    '10000000-0000-4000-8000-000000001026',
    'Truck Boys Pajamas Toddler Sleepwear Clothes',
    'truck-boys-pajamas-toddler-sleepwear',
    'LEGACY-87',
    'KidsCo',
    '100% natural cotton T-shirt and pants pajama set for kids sizes 1Y-14Y. Breathable, soft, and easy machine wash.',
    37.00, 59.00, 68, 8, true, false, 2, 0, array['kids', 'pajamas', 'cotton']
  ),
  (
    '20000000-0000-4000-8000-000000000088',
    '10000000-0000-4000-8000-000000001021',
    'Under Armour Men''s Sportstyle Left Chest Short Sleeve T-shirt',
    'under-armour-mens-sportstyle-tshirt',
    'LEGACY-88',
    'Under Armour',
    'Loose fuller cut for complete comfort. Super-soft cotton-blend fabric provides all-day comfort for training or casual wear.',
    83.00, 108.00, 59, 8, true, false, 4, 0, array['men', 'sportswear', 'under armour']
  ),
  (
    '20000000-0000-4000-8000-000000000089',
    '10000000-0000-4000-8000-000000001018',
    'Men''s Fleece Jogger Pant',
    'mens-fleece-jogger-pant',
    'LEGACY-89',
    'Amazon Essentials',
    'Relaxed leg, elastic drawstring waistband, elastic cuffs at ankle, and on-seam side pockets for lounge-ready comfort.',
    37.00, 58.00, 110, 10, true, false, 1, 0, array['men', 'joggers', 'fleece']
  ),
  (
    '20000000-0000-4000-8000-000000000090',
    '10000000-0000-4000-8000-000000001014',
    'Women''s Thin Cotton Zip Up Hoodie Jacket',
    'womens-thin-cotton-zip-up-hoodie-jacket',
    'LEGACY-90',
    'ActiveFit',
    'Casual & comfy thin cotton full zip-up hoodie with pockets, uniquely lightweight design ideal for year-round layering.',
    32.00, 43.00, 64, 8, true, false, 4, 0, array['women', 'hoodie', 'cotton']
  ),
  (
    '20000000-0000-4000-8000-000000000091',
    '10000000-0000-4000-8000-000000001014',
    'Women''s Oversized Fleece Hoodie',
    'womens-oversized-fleece-hoodie',
    'LEGACY-91',
    'NordStyle',
    'Oversized silhouette for maximum comfort and quality layering. Soft and warm fleece for everyday wearability.',
    56.00, 68.00, 41, 6, true, false, 3, 0, array['women', 'hoodie', 'fleece']
  ),
  (
    '20000000-0000-4000-8000-000000000092',
    '10000000-0000-4000-8000-000000001060',
    'Travelpro Laptop Carry-on Travel Tote Bag',
    'travelpro-laptop-carry-on-travel-tote-bag',
    'LEGACY-92',
    'Travelpro',
    'Padded laptop (up to 14") and tablet sleeves, DuraGuard water-resistant polyester, magnetic quick-access front pocket, and rear luggage strap.',
    91.00, 110.00, 29, 5, true, false, 13, 1, array['bag', 'travel', 'laptop']
  ),
  (
    '20000000-0000-4000-8000-000000000093',
    '10000000-0000-4000-8000-000000001042',
    'Gold Plated Leopard Print Crystal Big Round Hoop Earrings',
    'gold-plated-crystal-hoop-earrings',
    'LEGACY-93',
    'LuxeGem',
    '18k gold-filled hoop earrings (2-inch diameter, 6mm width) accented with sparkling cubic zirconia stones.',
    25.00, 32.00, 165, 10, true, false, 1, 0, array['jewellery', 'earrings', 'gold']
  ),
  (
    '20000000-0000-4000-8000-000000000094',
    '10000000-0000-4000-8000-000000001071',
    'WD 5TB Elements Portable External Hard Drive HDD',
    'wd-5tb-elements-portable-external-hard-drive',
    'LEGACY-94',
    'Western Digital',
    '5TB high-capacity portable storage with fast USB 3.0 and USB 2.0 compatibility for PC, Mac, PS4, and Xbox.',
    149.00, 160.00, 46, 6, true, false, 6, 1, array['storage', 'hdd', 'usb3']
  ),
  (
    '20000000-0000-4000-8000-000000000095',
    '10000000-0000-4000-8000-000000001062',
    'Bose QuietComfort 45 Bluetooth Wireless Headphones',
    'bose-quietcomfort-45-bluetooth-headphones',
    'LEGACY-95',
    'Bose',
    'Iconic noise-cancelling Bluetooth headphones with Quiet and Aware modes, TriPort acoustic architecture, USB-C charging, and up to 24-hour battery life.',
    279.00, 329.00, 52, 6, true, true, 12, 1, array['audio', 'headphones', 'bose', 'anc']
  ),
  (
    '20000000-0000-4000-8000-000000000096',
    '10000000-0000-4000-8000-000000001020',
    'Men''s Loose Fit Heavyweight Long-Sleeve Pocket T-Shirt',
    'carhartt-mens-heavyweight-long-sleeve-pocket-tshirt',
    'LEGACY-96',
    'Carhartt',
    'Heavyweight 100% cotton jersey long-sleeve t-shirt with rib-knit crewneck and cuffs, left-chest pocket, and roomy loose fit.',
    23.00, 29.00, 102, 10, true, true, 12, 0, array['men', 'carhartt', 'longsleeve']
  ),
  (
    '20000000-0000-4000-8000-000000000097',
    '10000000-0000-4000-8000-000000001032',
    'Women''s Tea Length Dress with Rosette Detail (Petite & Regular)',
    'womens-tea-length-dress-rosette-detail',
    'LEGACY-97',
    'Joanna Chen',
    'Short-sleeve v-neck midi dress featuring solid stretch top, soutache sequin skirt, tie belt, and center back zip.',
    67.00, 87.00, 53, 6, true, true, 13, 0, array['women', 'dress', 'evening']
  ),
  (
    '20000000-0000-4000-8000-000000000098',
    '10000000-0000-4000-8000-000000001015',
    'Women''s Fuzzy Fleece Lapel Open Front Long Cardigan Coat',
    'womens-fuzzy-fleece-lapel-cardigan-coat',
    'LEGACY-98',
    'WarmWear',
    '85% Polyester, 15% Spandex. Knee-length open-front fuzzy faux-fur lapel coat suitable for casual or formal autumn and winter layering.',
    43.00, 52.00, 41, 6, true, true, 2, 0, array['women', 'coat', 'fleece']
  ),
  (
    '20000000-0000-4000-8000-000000000099',
    '10000000-0000-4000-8000-000000001061',
    'Oculus Quest 2 - Advanced All-In-One Virtual Reality Headset',
    'oculus-quest-2-all-in-one-vr-headset',
    'LEGACY-99',
    'Meta Oculus',
    'All-in-one wireless VR headset with blazing-fast processor, high-resolution display, Touch controllers, 3D positional audio, and optional PC VR Link support.',
    495.00, 512.00, 46, 5, true, true, 8, 0, array['vr', 'gaming', 'electronics']
  ),
  (
    '20000000-0000-4000-8000-000000000100',
    '10000000-0000-4000-8000-000000001018',
    'Men''s Long Cuffed Jogger Yoga Sweat Pant',
    'mens-long-cuffed-jogger-yoga-sweat-pant',
    'LEGACY-100',
    '4-rth',
    'Custom MODAL French-Terry fabric from sustainable Birch wood, 6.5" deep side pockets, and flexible rib-cuffed fit for yoga, gym, or lounging.',
    95.00, 105.00, 78, 8, true, false, 3, 0, array['men', 'yoga', 'joggers']
  ),
  (
    '20000000-0000-4000-8000-000000000101',
    '10000000-0000-4000-8000-000000001073',
    'Digital Infrared Thermometer for Adults and Kids',
    'digital-infrared-thermometer-adults-kids',
    'LEGACY-101',
    'iHealth',
    'No-touch PT3 infrared forehead thermometer with tri-point sensor accuracy, 1-second reading, quiet vibration alert, and extra-large LED screen.',
    70.00, 79.00, 289, 15, true, true, 4, 1, array['health', 'thermometer', 'medical']
  ),
  (
    '20000000-0000-4000-8000-000000000102',
    '10000000-0000-4000-8000-000000001032',
    'Women''s Plus-Size Shirt Dress with Gold Hardware',
    'womens-plus-size-shirt-dress-gold-hardware',
    'LEGACY-102',
    'Calvin Klein',
    'Cap-sleeve shirt dress featuring belted waist with gold-tone hardware accents, split v-neckline, comfortable stretch, and exposed center back zipper.',
    169.00, 190.00, 112, 10, true, true, 11, 0, array['women', 'dress', 'calvin klein']
  )
on conflict (slug) do update set
  name = excluded.name,
  price = excluded.price,
  compare_at_price = excluded.compare_at_price,
  stock_quantity = excluded.stock_quantity,
  is_featured = excluded.is_featured,
  category_id = excluded.category_id;

-- ---------------------------------------------------------------------------
-- 6. PRODUCT IMAGES FOR ALL 20 PRODUCTS
-- ---------------------------------------------------------------------------
insert into public.product_images (id, product_id, storage_path, image_url, alt_text, is_primary, sort_order) values
  ('30000000-0000-4000-8000-000000000083', '20000000-0000-4000-8000-000000000083', 'legacy/product-featured-83.jpg', 'https://images.unsplash.com/photo-1521572163474-6864f9cf17ab?auto=format&fit=crop&w=900&q=80', 'Men Ultra Cotton T-Shirt', true, 0),
  ('30000000-0000-4000-8000-000000000084', '20000000-0000-4000-8000-000000000084', 'legacy/product-featured-84.jpg', 'https://images.unsplash.com/photo-1595777457583-95e059d581b8?auto=format&fit=crop&w=900&q=80', 'One-Shoulder Rib Knit Maxi Dress', true, 0),
  ('30000000-0000-4000-8000-000000000085', '20000000-0000-4000-8000-000000000085', 'legacy/product-featured-85.jpg', 'https://images.unsplash.com/photo-1549298916-b41d501d3772?auto=format&fit=crop&w=900&q=80', 'Men Soft Classic Sneaker', true, 0),
  ('30000000-0000-4000-8000-000000000086', '20000000-0000-4000-8000-000000000086', 'legacy/product-featured-86.jpg', 'https://images.unsplash.com/photo-1523275335684-37898b6baf30?auto=format&fit=crop&w=900&q=80', 'Amazfit GTS 3 Smart Watch', true, 0),
  ('30000000-0000-4000-8000-000000000087', '20000000-0000-4000-8000-000000000087', 'legacy/product-featured-87.jpg', 'https://images.unsplash.com/photo-1519238263530-99bdd11df2ea?auto=format&fit=crop&w=900&q=80', 'Kids Sleepwear Set', true, 0),
  ('30000000-0000-4000-8000-000000000088', '20000000-0000-4000-8000-000000000088', 'legacy/product-featured-88.jpg', 'https://images.unsplash.com/photo-1583743814966-8936f5b7be1a?auto=format&fit=crop&w=900&q=80', 'Under Armour Sportstyle T-Shirt', true, 0),
  ('30000000-0000-4000-8000-000000000089', '20000000-0000-4000-8000-000000000089', 'legacy/product-featured-89.jpg', 'https://images.unsplash.com/photo-1552902865-b72c031ac5ea?auto=format&fit=crop&w=900&q=80', 'Men Fleece Jogger Pant', true, 0),
  ('30000000-0000-4000-8000-000000000090', '20000000-0000-4000-8000-000000000090', 'legacy/product-featured-90.jpg', 'https://images.unsplash.com/photo-1556821840-3a63f95609a7?auto=format&fit=crop&w=900&q=80', 'Women Zip Up Hoodie Jacket', true, 0),
  ('30000000-0000-4000-8000-000000000091', '20000000-0000-4000-8000-000000000091', 'legacy/product-featured-91.jpg', 'https://images.unsplash.com/photo-1515886657613-9f3515b0c78f?auto=format&fit=crop&w=900&q=80', 'Women Oversized Fleece Hoodie', true, 0),
  ('30000000-0000-4000-8000-000000000092', '20000000-0000-4000-8000-000000000092', 'legacy/product-featured-92.jpg', 'https://images.unsplash.com/photo-1548036328-c9fa89d128fa?auto=format&fit=crop&w=900&q=80', 'Travelpro Laptop Carry-on Tote', true, 0),
  ('30000000-0000-4000-8000-000000000093', '20000000-0000-4000-8000-000000000093', 'legacy/product-featured-93.jpg', 'https://images.unsplash.com/photo-1535632066927-ab7c9ab60908?auto=format&fit=crop&w=900&q=80', 'Gold Plated Hoop Earrings', true, 0),
  ('30000000-0000-4000-8000-000000000094', '20000000-0000-4000-8000-000000000094', 'legacy/product-featured-94.jpg', 'https://images.unsplash.com/photo-1531492746076-161ca9bcad58?auto=format&fit=crop&w=900&q=80', 'WD 5TB Portable Hard Drive', true, 0),
  ('30000000-0000-4000-8000-000000000095', '20000000-0000-4000-8000-000000000095', 'legacy/product-featured-95.jpg', 'https://images.unsplash.com/photo-1546435770-a3e426bf472b?auto=format&fit=crop&w=900&q=80', 'Bose QuietComfort 45 Headphones', true, 0),
  ('30000000-0000-4000-8000-000000000096', '20000000-0000-4000-8000-000000000096', 'legacy/product-featured-96.jpg', 'https://images.unsplash.com/photo-1618354691373-d851c5c3a990?auto=format&fit=crop&w=900&q=80', 'Heavyweight Long-Sleeve Pocket T-Shirt', true, 0),
  ('30000000-0000-4000-8000-000000000097', '20000000-0000-4000-8000-000000000097', 'legacy/product-featured-97.jpg', 'https://images.unsplash.com/photo-1572804013309-59a88b7e92f1?auto=format&fit=crop&w=900&q=80', 'Tea Length Dress with Rosette Detail', true, 0),
  ('30000000-0000-4000-8000-000000000098', '20000000-0000-4000-8000-000000000098', 'legacy/product-featured-98.jpg', 'https://images.unsplash.com/photo-1539533018447-63fcce2678e3?auto=format&fit=crop&w=900&q=80', 'Fuzzy Fleece Lapel Cardigan Coat', true, 0),
  ('30000000-0000-4000-8000-000000000099', '20000000-0000-4000-8000-000000000099', 'legacy/product-featured-99.jpg', 'https://images.unsplash.com/photo-1622979135225-d2ba269cf1ac?auto=format&fit=crop&w=900&q=80', 'Oculus Quest 2 VR Headset', true, 0),
  ('30000000-0000-4000-8000-000000000100', '20000000-0000-4000-8000-000000000100', 'legacy/product-featured-100.jpg', 'https://images.unsplash.com/photo-1506629082955-511b1aa562c8?auto=format&fit=crop&w=900&q=80', 'Long Cuffed Jogger Yoga Pant', true, 0),
  ('30000000-0000-4000-8000-000000000101', '20000000-0000-4000-8000-000000000101', 'legacy/product-featured-101.jpg', 'https://images.unsplash.com/photo-1584036561566-baf8f5f1b144?auto=format&fit=crop&w=900&q=80', 'Digital Infrared Thermometer', true, 0),
  ('30000000-0000-4000-8000-000000000102', '20000000-0000-4000-8000-000000000102', 'legacy/product-featured-102.jpg', 'https://images.unsplash.com/photo-1539008835657-9e8e9680c956?auto=format&fit=crop&w=900&q=80', 'Plus-Size Shirt Dress with Gold Hardware', true, 0)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- 7. PRODUCT COLORS & SIZES MAPPING (from tbl_product_color & tbl_product_size)
-- ---------------------------------------------------------------------------
insert into public.product_colors (product_id, color_id) values
  ('20000000-0000-4000-8000-000000000083', 1), ('20000000-0000-4000-8000-000000000083', 2),
  ('20000000-0000-4000-8000-000000000083', 3), ('20000000-0000-4000-8000-000000000083', 4),
  ('20000000-0000-4000-8000-000000000083', 5), ('20000000-0000-4000-8000-000000000083', 6),
  ('20000000-0000-4000-8000-000000000083', 8), ('20000000-0000-4000-8000-000000000083', 14),
  ('20000000-0000-4000-8000-000000000083', 17), ('20000000-0000-4000-8000-000000000083', 18),
  ('20000000-0000-4000-8000-000000000084', 2),
  ('20000000-0000-4000-8000-000000000085', 21), ('20000000-0000-4000-8000-000000000085', 22), ('20000000-0000-4000-8000-000000000085', 23),
  ('20000000-0000-4000-8000-000000000086', 2), ('20000000-0000-4000-8000-000000000086', 6), ('20000000-0000-4000-8000-000000000086', 17),
  ('20000000-0000-4000-8000-000000000087', 3), ('20000000-0000-4000-8000-000000000087', 17),
  ('20000000-0000-4000-8000-000000000088', 2), ('20000000-0000-4000-8000-000000000088', 8), ('20000000-0000-4000-8000-000000000088', 17),
  ('20000000-0000-4000-8000-000000000089', 12),
  ('20000000-0000-4000-8000-000000000090', 2), ('20000000-0000-4000-8000-000000000090', 6), ('20000000-0000-4000-8000-000000000090', 25), ('20000000-0000-4000-8000-000000000090', 27), ('20000000-0000-4000-8000-000000000090', 28),
  ('20000000-0000-4000-8000-000000000091', 27),
  ('20000000-0000-4000-8000-000000000092', 2), ('20000000-0000-4000-8000-000000000092', 29),
  ('20000000-0000-4000-8000-000000000093', 16),
  ('20000000-0000-4000-8000-000000000094', 2),
  ('20000000-0000-4000-8000-000000000095', 2), ('20000000-0000-4000-8000-000000000095', 6),
  ('20000000-0000-4000-8000-000000000096', 5), ('20000000-0000-4000-8000-000000000096', 24),
  ('20000000-0000-4000-8000-000000000097', 25),
  ('20000000-0000-4000-8000-000000000098', 5),
  ('20000000-0000-4000-8000-000000000099', 6),
  ('20000000-0000-4000-8000-000000000100', 14),
  ('20000000-0000-4000-8000-000000000101', 6),
  ('20000000-0000-4000-8000-000000000102', 2)
on conflict (product_id, color_id) do nothing;

insert into public.product_sizes (product_id, size_id) values
  ('20000000-0000-4000-8000-000000000083', 1), ('20000000-0000-4000-8000-000000000083', 2), ('20000000-0000-4000-8000-000000000083', 3), ('20000000-0000-4000-8000-000000000083', 4), ('20000000-0000-4000-8000-000000000083', 5), ('20000000-0000-4000-8000-000000000083', 6), ('20000000-0000-4000-8000-000000000083', 7),
  ('20000000-0000-4000-8000-000000000084', 2), ('20000000-0000-4000-8000-000000000084', 3), ('20000000-0000-4000-8000-000000000084', 4), ('20000000-0000-4000-8000-000000000084', 5), ('20000000-0000-4000-8000-000000000084', 6),
  ('20000000-0000-4000-8000-000000000085', 15), ('20000000-0000-4000-8000-000000000085', 16), ('20000000-0000-4000-8000-000000000085', 17), ('20000000-0000-4000-8000-000000000085', 18), ('20000000-0000-4000-8000-000000000085', 19), ('20000000-0000-4000-8000-000000000085', 20), ('20000000-0000-4000-8000-000000000085', 21), ('20000000-0000-4000-8000-000000000085', 22), ('20000000-0000-4000-8000-000000000085', 23), ('20000000-0000-4000-8000-000000000085', 24), ('20000000-0000-4000-8000-000000000085', 25),
  ('20000000-0000-4000-8000-000000000086', 26),
  ('20000000-0000-4000-8000-000000000087', 29), ('20000000-0000-4000-8000-000000000087', 30), ('20000000-0000-4000-8000-000000000087', 31), ('20000000-0000-4000-8000-000000000087', 32), ('20000000-0000-4000-8000-000000000087', 33), ('20000000-0000-4000-8000-000000000087', 34), ('20000000-0000-4000-8000-000000000087', 35), ('20000000-0000-4000-8000-000000000087', 36), ('20000000-0000-4000-8000-000000000087', 37), ('20000000-0000-4000-8000-000000000087', 38), ('20000000-0000-4000-8000-000000000087', 39),
  ('20000000-0000-4000-8000-000000000088', 3), ('20000000-0000-4000-8000-000000000088', 4), ('20000000-0000-4000-8000-000000000088', 5), ('20000000-0000-4000-8000-000000000088', 6), ('20000000-0000-4000-8000-000000000088', 7),
  ('20000000-0000-4000-8000-000000000089', 3), ('20000000-0000-4000-8000-000000000089', 4), ('20000000-0000-4000-8000-000000000089', 5), ('20000000-0000-4000-8000-000000000089', 6), ('20000000-0000-4000-8000-000000000089', 7),
  ('20000000-0000-4000-8000-000000000090', 1), ('20000000-0000-4000-8000-000000000090', 2), ('20000000-0000-4000-8000-000000000090', 3), ('20000000-0000-4000-8000-000000000090', 4),
  ('20000000-0000-4000-8000-000000000091', 2), ('20000000-0000-4000-8000-000000000091', 3), ('20000000-0000-4000-8000-000000000091', 4), ('20000000-0000-4000-8000-000000000091', 5), ('20000000-0000-4000-8000-000000000091', 6),
  ('20000000-0000-4000-8000-000000000092', 27),
  ('20000000-0000-4000-8000-000000000093', 27),
  ('20000000-0000-4000-8000-000000000094', 33),
  ('20000000-0000-4000-8000-000000000095', 27),
  ('20000000-0000-4000-8000-000000000096', 3), ('20000000-0000-4000-8000-000000000096', 4), ('20000000-0000-4000-8000-000000000096', 5), ('20000000-0000-4000-8000-000000000096', 6), ('20000000-0000-4000-8000-000000000096', 7),
  ('20000000-0000-4000-8000-000000000097', 8), ('20000000-0000-4000-8000-000000000097', 9), ('20000000-0000-4000-8000-000000000097', 10), ('20000000-0000-4000-8000-000000000097', 11), ('20000000-0000-4000-8000-000000000097', 12), ('20000000-0000-4000-8000-000000000097', 13), ('20000000-0000-4000-8000-000000000097', 14), ('20000000-0000-4000-8000-000000000097', 15), ('20000000-0000-4000-8000-000000000097', 16), ('20000000-0000-4000-8000-000000000097', 17), ('20000000-0000-4000-8000-000000000097', 18), ('20000000-0000-4000-8000-000000000097', 19),
  ('20000000-0000-4000-8000-000000000098', 4), ('20000000-0000-4000-8000-000000000098', 5), ('20000000-0000-4000-8000-000000000098', 6), ('20000000-0000-4000-8000-000000000098', 7),
  ('20000000-0000-4000-8000-000000000099', 40), ('20000000-0000-4000-8000-000000000099', 41),
  ('20000000-0000-4000-8000-000000000100', 3), ('20000000-0000-4000-8000-000000000100', 4), ('20000000-0000-4000-8000-000000000100', 5), ('20000000-0000-4000-8000-000000000100', 6),
  ('20000000-0000-4000-8000-000000000101', 27),
  ('20000000-0000-4000-8000-000000000102', 42), ('20000000-0000-4000-8000-000000000102', 43), ('20000000-0000-4000-8000-000000000102', 44), ('20000000-0000-4000-8000-000000000102', 45), ('20000000-0000-4000-8000-000000000102', 46), ('20000000-0000-4000-8000-000000000102', 47)
on conflict (product_id, size_id) do nothing;

-- ---------------------------------------------------------------------------
-- 8. FAQS (5 rows), STORE SERVICES (6 rows) & STORE BANNERS (3 rows)
-- ---------------------------------------------------------------------------
insert into public.faqs (id, title, content, sort_order, is_active) values
  (1, 'How to find an item?', 'Use the keyword search bar at the top of the app, or browse Shop Categories to explore Men, Women, Kids, Electronics, and Health & Household collections.', 1, true),
  (2, 'What is your return policy?', 'You have 15 days to make a return or refund request after your order has been delivered.', 2, true),
  (3, 'I received a defective/damaged item, can I get a refund?', 'Yes. Return the item in its original condition with original packaging intact. Once inspected and verified as defective or damaged, we process a full refund including shipping fees.', 3, true),
  (4, 'When are returns not possible?', 'Returns are not eligible outside the 15-day window, on used or damaged items, missing serial numbers/tags/accessories, or fragile/hygiene items.', 4, true),
  (5, 'What items cannot be returned?', 'Clearance items marked No-Return, underwear, lingerie, socks, swimwear, beauty & fragrances, software, books, and opened consumable items cannot be returned.', 5, true)
on conflict (id) do update set title = excluded.title, content = excluded.content;

insert into public.store_services (id, title, content, icon_name, is_active) values
  (5, 'Easy Returns', 'Return any eligible item within 15 days!', 'assignment_return', true),
  (6, 'Free Shipping', 'Enjoy free standard shipping on orders $100+.', 'local_shipping', true),
  (7, 'Fast Shipping', 'Orders are prepared and shipped within 24 hours.', 'bolt', true),
  (8, 'Satisfaction Guarantee', 'Verified quality across all curated products.', 'verified', true),
  (9, 'Secure Checkout', 'Server-verified totals and protected transactions.', 'lock', true),
  (10, 'Money Back Guarantee', '15-day refund protection on eligible orders.', 'payments', true)
on conflict (id) do update set title = excluded.title, content = excluded.content;

insert into public.store_banners (id, heading, content, button_text, button_url, position, is_active) values
  (1, 'Welcome to AuraStore', 'Shop Online for Latest Men, Women, Kids & Electronics Collections', 'Explore Catalog', '/products', 'Center', true),
  (2, 'Special Seasonal Deals', 'Save on featured headphones, smartwatches, fashion, and travel essentials.', 'Shop Featured', '/products', 'Center', true),
  (3, '24 Hours Customer Support', 'Track every order live and get instant delivery updates.', 'Track Orders', '/orders', 'Right', true)
on conflict (id) do update set heading = excluded.heading, content = excluded.content;

-- ===========================================================================
-- FILE: 202612080007_grant_api_roles.sql
-- ===========================================================================
-- Migration 0007: Grant PostgreSQL Schema & Table Privileges to Supabase API Roles
-- Required so PostgREST (anon / authenticated) can evaluate Row Level Security policies.
-- Security remains strictly enforced by RLS policies on every table.

grant usage on schema public to anon, authenticated;

-- Public catalog & storefront tables (readable by anon & authenticated)
grant select on
  public.categories,
  public.products,
  public.product_images,
  public.colors,
  public.sizes,
  public.product_colors,
  public.product_sizes,
  public.countries,
  public.faqs,
  public.store_services,
  public.store_banners,
  public.reviews
to anon, authenticated;

-- Catalog & storefront admin management (enforced by RLS is_admin())
grant insert, update, delete on
  public.categories,
  public.products,
  public.product_images,
  public.colors,
  public.sizes,
  public.product_colors,
  public.product_sizes,
  public.faqs,
  public.store_services,
  public.store_banners
to authenticated;

-- Profiles (trigger handles insert; RLS + trigger protect role/is_active)
grant select, update on public.profiles to authenticated;

-- Customer-owned tables (enforced by RLS user_id = auth.uid() or is_admin())
grant select, insert, update, delete on
  public.addresses,
  public.carts,
  public.cart_items,
  public.reviews,
  public.wishlists,
  public.user_preferences
to authenticated;

-- Orders, order_items, payments (customers can only SELECT via RLS; admins & RPCs manage writes)
grant select, insert, update, delete on
  public.orders,
  public.order_items,
  public.payments
to authenticated;

-- Product views & notifications
grant select, insert on public.product_views to anon, authenticated;
grant select, insert, update on public.notifications to authenticated;

grant usage, select on all sequences in schema public to anon, authenticated;

-- ===========================================================================
-- FILE: 202612080008_fix_variant_stock_check.sql
-- ===========================================================================
-- Migration 0008: Aggregate Stock Validation Across Variants in create_order_from_cart
-- Ensures checking out multiple sizes/colors of the same product validates total
-- requested quantity against products.stock_quantity while locking product rows.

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
  v_req_qty integer;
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

  -- Lock distinct products deterministically and validate aggregated variant quantities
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

-- ===========================================================================
-- FILE: 202612080009_admin_executive_features.sql
-- ===========================================================================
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

-- ===========================================================================
-- FILE: 202612080010_enhance_store_banners.sql
-- ===========================================================================
-- Migration 0010: Enhance store_banners with images, sort_order, storage_path & 4 starter slides

alter table public.store_banners
  add column if not exists storage_path text,
  add column if not exists sort_order integer not null default 0;

-- Ensure existing 3 banners get crisp images + sort_order, and add a 4th banner
insert into public.store_banners (
  id, heading, content, button_text, button_url, image_url, sort_order, position, is_active
)
values
  (
    1,
    'Welcome to AuraStore',
    'Shop Online for Latest Men, Women, Kids & Electronics Collections',
    'Explore Catalog',
    '/products',
    'https://images.unsplash.com/photo-1441986300917-64674bd600d8?auto=format&fit=crop&w=1400&q=80',
    1,
    'Center',
    true
  ),
  (
    2,
    'Special Seasonal Deals',
    'Save on featured headphones, smartwatches, fashion, and travel essentials.',
    'Shop Featured',
    '/products',
    'https://images.unsplash.com/photo-1505740420928-5e560c06d30e?auto=format&fit=crop&w=1400&q=80',
    2,
    'Center',
    true
  ),
  (
    3,
    'Explore All Categories',
    'Discover Men, Women, Kids, Tech Accessories, and Health essentials.',
    'Browse Categories',
    '/categories',
    'https://images.unsplash.com/photo-1483985988635-f6777144b081?auto=format&fit=crop&w=1400&q=80',
    3,
    'Center',
    true
  ),
  (
    4,
    '24 Hours Customer Support & Tracking',
    'Track every order live and get instant delivery notifications.',
    'Track Orders',
    '/orders',
    'https://images.unsplash.com/photo-1556742049-0cfed4f6a45d?auto=format&fit=crop&w=1400&q=80',
    4,
    'Right',
    true
  )
on conflict (id) do update set
  image_url = coalesce(public.store_banners.image_url, excluded.image_url),
  sort_order = case when public.store_banners.sort_order = 0 then excluded.sort_order else public.store_banners.sort_order end;

-- ===========================================================================
-- FILE: 202612080011_bakong_khqr_fields.sql
-- ===========================================================================
-- Migration 0011: Official NBC Bakong KHQR Payment Fields & Multi-Currency Checkout
-- Adds MD5 hash, unique Bakong transaction hash (replay/duplicate protection),
-- receiver metadata, and USD/KHR payment currency support to create_order_from_cart.

alter table public.payments
  add column if not exists md5_hash text unique,
  add column if not exists bakong_transaction_hash text unique,
  add column if not exists receiver_account text,
  add column if not exists receiver_name text,
  add column if not exists from_account_id text,
  add column if not exists paid_amount numeric(12, 2),
  add column if not exists paid_currency text,
  add column if not exists exchange_rate numeric(12, 2) not null default 4100.00;

create index if not exists idx_payments_md5_hash on public.payments (md5_hash);
create index if not exists idx_payments_bakong_tx_hash on public.payments (bakong_transaction_hash);

drop function if exists public.create_order_from_cart(uuid, text, text, text, uuid, text);

create or replace function public.create_order_from_cart(
  p_address_id uuid,
  p_payment_method text,
  p_shipping_method text default 'standard',
  p_customer_notes text default null,
  p_idempotency_key uuid default null,
  p_coupon_code text default null,
  p_currency text default 'USD'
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
  v_existing_payment record;
  v_shipping_snapshot jsonb;
  v_item record;
  v_req_qty integer;
  v_item_count integer := 0;
  v_subtotal numeric(12, 2) := 0;
  v_shipping_fee numeric(12, 2) := 0;
  v_discount numeric(12, 2) := 0;
  v_coupon record;
  v_clean_coupon text;
  v_total_usd numeric(12, 2) := 0;
  v_pay_currency text;
  v_pay_amount numeric(12, 2) := 0;
  v_exchange_rate numeric(12, 2) := 4100.00;
  v_order_id uuid;
  v_order_number text;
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

  if not exists (select 1 from public.profiles where id = v_user_id and is_active = true) then
    raise exception 'User account is inactive.';
  end if;

  if p_payment_method not in ('cod', 'bakong_khqr', 'online_gateway') then
    raise exception 'Unsupported payment method: %', p_payment_method;
  end if;

  if p_shipping_method not in ('standard', 'express') then
    raise exception 'Unsupported shipping method: %', p_shipping_method;
  end if;

  v_pay_currency := upper(coalesce(nullif(trim(p_currency), ''), 'USD'));
  if v_pay_currency not in ('USD', 'KHR') then
    raise exception 'Unsupported payment currency: %', v_pay_currency;
  end if;

  -- Idempotency check (prevents duplicate order/payment creation)
  if p_idempotency_key is not null then
    select o.id, o.order_number, o.total_amount, o.subtotal, o.shipping_fee, o.discount_amount, o.status, o.payment_status, o.payment_method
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

  v_total_usd := greatest(0, (v_subtotal - v_discount) + v_shipping_fee);

  if v_pay_currency = 'KHR' then
    v_pay_amount := round((v_total_usd * v_exchange_rate)::numeric, 0);
  else
    v_pay_amount := v_total_usd;
  end if;

  v_order_number := 'ORD-' || to_char(now() at time zone 'UTC', 'YYYYMMDD') || '-' ||
                    upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 6));

  if p_payment_method = 'cod' then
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
    v_total_usd,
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
    exchange_rate, transaction_reference, expires_at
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
    v_expires_at
  )
  returning id into v_payment_id;

  delete from public.cart_items where cart_id = v_cart_id;

  insert into public.notifications (user_id, title, body, type, related_order_id)
  values (
    v_user_id,
    'Order ' || v_order_number || ' Placed',
    'Total $' || to_char(v_total_usd, 'FM999999990.00') || ' via ' || upper(replace(p_payment_method, '_', ' ')) || '.',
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
    'total_amount', v_total_usd,
    'payment_amount', v_pay_amount,
    'payment_currency', v_pay_currency,
    'status', 'pending',
    'payment_status', v_payment_status,
    'payment_method', p_payment_method,
    'transaction_reference', v_tx_ref,
    'expires_at', v_expires_at,
    'idempotent_replay', false
  );
end;
$$;

revoke all on function public.create_order_from_cart(uuid, text, text, text, uuid, text, text) from public;
grant execute on function public.create_order_from_cart(uuid, text, text, text, uuid, text, text) to authenticated;

-- ===========================================================================
-- FILE: 202612080012_grant_service_role.sql
-- ===========================================================================
-- Migration 0012: Grant Full Schema, Table & Sequence Privileges to service_role
-- Fixes Edge Functions (create-khqr, verify-payment) using SUPABASE_SERVICE_ROLE_KEY
-- failing with 42501 permission denied on public tables.

grant usage on schema public to service_role;
grant all privileges on all tables in schema public to service_role;
grant all privileges on all sequences in schema public to service_role;
grant all privileges on all routines in schema public to service_role;

alter default privileges in schema public
  grant all privileges on tables to service_role;
alter default privileges in schema public
  grant all privileges on sequences to service_role;

-- ===========================================================================
-- FILE: 202612080013_dynamic_shipping_methods.sql
-- ===========================================================================
-- Migration 0013: Dynamic Admin-Configurable Shipping Methods
-- Allows admins to create, edit prices, set free-shipping thresholds,
-- and activate/deactivate checkout shipping methods dynamically.

-- ---------------------------------------------------------------------------
-- 1. SHIPPING METHODS TABLE
-- ---------------------------------------------------------------------------
create table if not exists public.shipping_methods (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  name text not null,
  description text not null default '',
  price numeric(12, 2) not null check (price >= 0),
  free_over_amount numeric(12, 2) check (free_over_amount is null or free_over_amount >= 0),
  estimated_days_min integer not null default 1 check (estimated_days_min >= 0),
  estimated_days_max integer not null default 3 check (estimated_days_max >= 0),
  sort_order integer not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

drop trigger if exists trg_shipping_methods_updated_at on public.shipping_methods;
create trigger trg_shipping_methods_updated_at
before update on public.shipping_methods
for each row execute function public.set_updated_at();

alter table public.shipping_methods enable row level security;

drop policy if exists "shipping_methods_public_read" on public.shipping_methods;
create policy "shipping_methods_public_read" on public.shipping_methods
for select using (is_active = true or public.is_admin());

drop policy if exists "shipping_methods_admin_all" on public.shipping_methods;
create policy "shipping_methods_admin_all" on public.shipping_methods
for all using (public.is_admin()) with check (public.is_admin());

grant select on public.shipping_methods to anon, authenticated;
grant insert, update, delete on public.shipping_methods to authenticated;
grant all privileges on public.shipping_methods to service_role;

-- ---------------------------------------------------------------------------
-- 2. REMOVE HARDCODED ('standard', 'express') CHECK ON ORDERS.SHIPPING_METHOD
-- ---------------------------------------------------------------------------
do $$
declare
  c_name text;
begin
  for c_name in
    select conname
    from pg_constraint
    where conrelid = 'public.orders'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) ilike '%shipping_method%'
  loop
    execute format('alter table public.orders drop constraint %I;', c_name);
  end loop;
end;
$$;

-- ---------------------------------------------------------------------------
-- 3. SEED DEFAULT SHIPPING METHODS
-- ---------------------------------------------------------------------------
insert into public.shipping_methods (
  code, name, description, price, free_over_amount, estimated_days_min, estimated_days_max, sort_order, is_active
) values
  (
    'standard',
    'Standard Delivery (3-5 days)',
    'Reliable standard courier delivery',
    5.00,
    100.00,
    3,
    5,
    1,
    true
  ),
  (
    'express',
    'Express Delivery (1-2 days)',
    'Priority next-day or 2-day delivery',
    12.00,
    null,
    1,
    2,
    2,
    true
  ),
  (
    'pickup',
    'In-Store Pickup (Same Day)',
    'Collect directly from our Phnom Penh store',
    0.00,
    0.00,
    0,
    1,
    3,
    true
  )
on conflict (code) do nothing;

-- ---------------------------------------------------------------------------
-- 4. UPDATE CHECKOUT RPC TO READ AUTHORITATIVE SHIPPING PRICE FROM DB
-- ---------------------------------------------------------------------------
create or replace function public.create_order_from_cart(
  p_address_id uuid,
  p_payment_method text,
  p_shipping_method text default 'standard',
  p_customer_notes text default null,
  p_idempotency_key uuid default null,
  p_coupon_code text default null,
  p_currency text default 'USD'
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
  v_existing_payment record;
  v_ship record;
  v_shipping_snapshot jsonb;
  v_item record;
  v_req_qty integer;
  v_item_count integer := 0;
  v_subtotal numeric(12, 2) := 0;
  v_shipping_fee numeric(12, 2) := 0;
  v_discount numeric(12, 2) := 0;
  v_coupon record;
  v_clean_coupon text;
  v_clean_ship_code text;
  v_total_usd numeric(12, 2) := 0;
  v_pay_currency text;
  v_pay_amount numeric(12, 2) := 0;
  v_exchange_rate numeric(12, 2) := 4100.00;
  v_order_id uuid;
  v_order_number text;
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

  if not exists (select 1 from public.profiles where id = v_user_id and is_active = true) then
    raise exception 'User account is inactive.';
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
    select o.id, o.order_number, o.total_amount, o.subtotal, o.shipping_fee, o.discount_amount, o.status, o.payment_status, o.payment_method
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
      v_discount := round((v_subtotal * v_coupon.discount_value / 100.0)::numeric, 2);
    else
      v_discount := v_coupon.discount_value;
    end if;
    v_discount := least(v_discount, v_subtotal);

    update public.coupons set used_count = used_count + 1 where id = v_coupon.id;
  end if;

  -- Authoritative server-side shipping calculation from public.shipping_methods
  if v_ship.free_over_amount is not null and v_subtotal >= v_ship.free_over_amount then
    v_shipping_fee := 0.00;
  else
    v_shipping_fee := v_ship.price;
  end if;

  v_total_usd := greatest(0, (v_subtotal - v_discount) + v_shipping_fee);

  if v_pay_currency = 'KHR' then
    v_pay_amount := round((v_total_usd * v_exchange_rate)::numeric, 0);
  else
    v_pay_amount := v_total_usd;
  end if;

  v_order_number := 'ORD-' || to_char(now() at time zone 'UTC', 'YYYYMMDD') || '-' ||
                    upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 6));

  if p_payment_method = 'cod' then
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
    shipping_address, customer_notes, estimated_delivery_at, coupon_code
  )
  values (
    v_order_number,
    v_user_id,
    p_idempotency_key,
    'pending',
    v_payment_status,
    p_payment_method,
    v_ship.code,
    v_subtotal,
    v_shipping_fee,
    v_discount,
    v_total_usd,
    'USD',
    v_shipping_snapshot,
    nullif(trim(coalesce(p_customer_notes, '')), ''),
    now() + make_interval(days => greatest(v_ship.estimated_days_max, 0)),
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
    exchange_rate, transaction_reference, expires_at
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
    v_expires_at
  )
  returning id into v_payment_id;

  delete from public.cart_items where cart_id = v_cart_id;

  insert into public.notifications (user_id, title, body, type, related_order_id)
  values (
    v_user_id,
    'Order ' || v_order_number || ' Placed',
    'Total $' || to_char(v_total_usd, 'FM999999990.00') || ' via ' || upper(replace(p_payment_method, '_', ' ')) || '.',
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
    'total_amount', v_total_usd,
    'payment_amount', v_pay_amount,
    'payment_currency', v_pay_currency,
    'status', 'pending',
    'payment_status', v_payment_status,
    'payment_method', p_payment_method,
    'transaction_reference', v_tx_ref,
    'expires_at', v_expires_at,
    'idempotent_replay', false
  );
end;
$$;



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
