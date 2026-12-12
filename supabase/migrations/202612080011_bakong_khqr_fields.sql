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
