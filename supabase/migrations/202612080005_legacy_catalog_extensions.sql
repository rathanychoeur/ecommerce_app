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
