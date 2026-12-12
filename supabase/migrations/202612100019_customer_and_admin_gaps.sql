-- ============================================================================
-- Migration 0019: Complete Customer & Admin Missing Features
-- Covers:
-- 1. Account deletion FK safety (nullable orders/payments user_id on delete)
-- 2. Storage bucket 'user-uploads' for review photos, return proofs & tickets
-- 3. Coin loyalty loop: daily check-in streaks, order cashback, review rewards
-- 4. Verified-buyer review enforcement, review photos & helpfulness votes
-- 5. Customer return & refund requests + admin resolution workflow
-- 6. Customer support tickets & real-time messaging
-- 7. Push notification device tokens registry
-- 8. Coupon & Banner scheduling + partial cart checkout (p_cart_item_ids)
-- 9. Admin audit logs across products, orders, roles, PIN resets, returns, coupons
-- 10. Background expired KHQR/order stock cleanup + pg_cron scheduling
-- ============================================================================

create extension if not exists pg_cron;
create extension if not exists pg_net;

-- ----------------------------------------------------------------------------
-- 1. ACCOUNT DELETION FK SAFETY (preserve sales accounting if user deletes)
-- ----------------------------------------------------------------------------
do $$
declare
  v_fk text;
begin
  -- orders.user_id -> on delete set null
  alter table public.orders alter column user_id drop not null;
  select conname into v_fk
  from pg_constraint
  where conrelid = 'public.orders'::regclass
    and contype = 'f'
    and confrelid = 'public.profiles'::regclass
  limit 1;
  if v_fk is not null then
    execute format('alter table public.orders drop constraint %I', v_fk);
  end if;
  alter table public.orders
    add constraint orders_user_id_fkey
    foreign key (user_id) references public.profiles(id) on delete set null;

  -- payments.user_id -> on delete set null
  alter table public.payments alter column user_id drop not null;
  select conname into v_fk
  from pg_constraint
  where conrelid = 'public.payments'::regclass
    and contype = 'f'
    and confrelid = 'public.profiles'::regclass
  limit 1;
  if v_fk is not null then
    execute format('alter table public.payments drop constraint %I', v_fk);
  end if;
  alter table public.payments
    add constraint payments_user_id_fkey
    foreign key (user_id) references public.profiles(id) on delete set null;
end;
$$;

-- ----------------------------------------------------------------------------
-- 2. STORAGE BUCKET FOR CUSTOMER UPLOADS (reviews, returns, support)
-- ----------------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'user-uploads',
  'user-uploads',
  true,
  5242880,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do nothing;

drop policy if exists "user_uploads_public_read" on storage.objects;
create policy "user_uploads_public_read" on storage.objects
for select using (bucket_id = 'user-uploads');

drop policy if exists "user_uploads_own_insert" on storage.objects;
create policy "user_uploads_own_insert" on storage.objects
for insert with check (
  bucket_id = 'user-uploads'
  and auth.uid() is not null
  and (storage.foldername(name))[1] = auth.uid()::text
);

drop policy if exists "user_uploads_own_delete" on storage.objects;
create policy "user_uploads_own_delete" on storage.objects
for delete using (
  bucket_id = 'user-uploads'
  and auth.uid() is not null
  and ((storage.foldername(name))[1] = auth.uid()::text or public.is_admin())
);

-- ----------------------------------------------------------------------------
-- 3. COIN LOYALTY LOOP (DAILY CHECK-INS, PURCHASE CASHBACK, REVIEW REWARDS)
-- ----------------------------------------------------------------------------
alter table public.profiles
  add column if not exists last_checkin_date date,
  add column if not exists checkin_streak integer not null default 0;

do $$
declare
  v_con text;
begin
  for v_con in
    select conname
    from pg_constraint
    where conrelid = 'public.coin_transactions'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) ilike '%tx_type%'
  loop
    execute format('alter table public.coin_transactions drop constraint %I', v_con);
  end loop;
end;
$$;

alter table public.coin_transactions
  add constraint coin_transactions_tx_type_check check (
    tx_type in (
      'welcome_bonus',
      'festival_drop',
      'order_redeem',
      'admin_grant',
      'order_refund',
      'refund',
      'daily_checkin',
      'order_cashback',
      'review_reward'
    )
  );

create or replace function public.claim_daily_checkin()
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid;
  v_profile record;
  v_today date;
  v_streak integer;
  v_coins integer;
  v_new_balance integer;
begin
  v_user_id := auth.uid();
  if v_user_id is null then
    raise exception 'Authentication required for daily check-in.';
  end if;

  v_today := (now() at time zone 'Asia/Phnom_Penh')::date;

  select * into v_profile
  from public.profiles
  where id = v_user_id
  for update;

  if not found or not v_profile.is_active then
    raise exception 'User profile is inactive.';
  end if;

  if v_profile.last_checkin_date = v_today then
    raise exception 'You have already checked in today! Come back tomorrow.';
  end if;

  if v_profile.last_checkin_date = (v_today - 1) then
    v_streak := coalesce(v_profile.checkin_streak, 0) + 1;
  else
    v_streak := 1;
  end if;

  -- Day 1: 10 coins, Day 2: 15, ..., Day 7+: 40 coins
  v_coins := 10 + least(v_streak - 1, 6) * 5;
  v_new_balance := coalesce(v_profile.coin_balance, 0) + v_coins;

  update public.profiles
  set
    coin_balance = v_new_balance,
    last_checkin_date = v_today,
    checkin_streak = v_streak,
    updated_at = now()
  where id = v_user_id;

  insert into public.coin_transactions (
    user_id, amount, balance_after, tx_type, title, reference_id
  ) values (
    v_user_id,
    v_coins,
    v_new_balance,
    'daily_checkin',
    'Daily Check-In Streak • Day ' || v_streak,
    to_char(v_today, 'YYYY-MM-DD')
  );

  return jsonb_build_object(
    'coins_awarded', v_coins,
    'coin_balance', v_new_balance,
    'streak', v_streak,
    'checkin_date', v_today
  );
end;
$$;

revoke all on function public.claim_daily_checkin() from public;
grant execute on function public.claim_daily_checkin() to authenticated;

create or replace function public.trg_order_delivered_cashback()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_cashback integer;
  v_new_balance integer;
begin
  if NEW.user_id is null then
    return NEW;
  end if;

  if NEW.status = 'delivered'
     and NEW.payment_status = 'paid'
     and (OLD.status is distinct from 'delivered' or OLD.payment_status is distinct from 'paid') then
    if not exists (
      select 1 from public.coin_transactions
      where reference_id = NEW.id::text and tx_type = 'order_cashback'
    ) then
      -- 2 coins per $1.00 spent (minimum 1 coin on paid delivered orders > $0)
      v_cashback := greatest(1, floor(coalesce(NEW.total_amount, 0) * 2)::integer);

      update public.profiles
      set coin_balance = coin_balance + v_cashback
      where id = NEW.user_id
      returning coin_balance into v_new_balance;

      if found then
        insert into public.coin_transactions (
          user_id, amount, balance_after, tx_type, title, reference_id
        ) values (
          NEW.user_id,
          v_cashback,
          v_new_balance,
          'order_cashback',
          'Order Cashback (' || NEW.order_number || ')',
          NEW.id::text
        );

        insert into public.notifications (user_id, title, body, type, related_order_id)
        values (
          NEW.user_id,
          '+' || v_cashback || ' Aura Coins Earned!',
          'You earned ' || v_cashback || ' cashback coins from delivered Order ' || NEW.order_number || '.',
          'promo',
          NEW.id
        );
      end if;
    end if;
  end if;

  return NEW;
end;
$$;

drop trigger if exists trg_order_delivered_cashback on public.orders;
create trigger trg_order_delivered_cashback
after update on public.orders
for each row execute function public.trg_order_delivered_cashback();

-- ----------------------------------------------------------------------------
-- 4. VERIFIED-BUYER REVIEWS, PHOTOS, HELPFULNESS VOTES & REWARDS
-- ----------------------------------------------------------------------------
alter table public.reviews
  add column if not exists is_verified_purchase boolean not null default false,
  add column if not exists image_urls text[] not null default '{}'::text[],
  add column if not exists helpful_count integer not null default 0;

create table if not exists public.review_helpful_votes (
  review_id uuid not null references public.reviews (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (review_id, user_id)
);

alter table public.review_helpful_votes enable row level security;

drop policy if exists "review_votes_select_all" on public.review_helpful_votes;
create policy "review_votes_select_all" on public.review_helpful_votes
for select using (true);

drop policy if exists "review_votes_insert_own" on public.review_helpful_votes;
create policy "review_votes_insert_own" on public.review_helpful_votes
for insert with check (auth.uid() = user_id);

drop policy if exists "review_votes_delete_own" on public.review_helpful_votes;
create policy "review_votes_delete_own" on public.review_helpful_votes
for delete using (auth.uid() = user_id);

create or replace function public.sync_review_helpful_count()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_review_id uuid;
begin
  v_review_id := coalesce(NEW.review_id, OLD.review_id);
  update public.reviews
  set helpful_count = (
    select count(*)::integer
    from public.review_helpful_votes
    where review_id = v_review_id
  )
  where id = v_review_id;
  return coalesce(NEW, OLD);
end;
$$;

drop trigger if exists trg_sync_review_helpful_count on public.review_helpful_votes;
create trigger trg_sync_review_helpful_count
after insert or delete on public.review_helpful_votes
for each row execute function public.sync_review_helpful_count();

create or replace function public.has_purchased_product(p_user_id uuid, p_product_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.orders o
    join public.order_items oi on oi.order_id = o.id
    where o.user_id = p_user_id
      and oi.product_id = p_product_id
      and o.status = 'delivered'
      and o.payment_status = 'paid'
  );
$$;

create or replace function public.can_review_product(p_product_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select case
    when auth.uid() is null then false
    else public.has_purchased_product(auth.uid(), p_product_id)
  end;
$$;

grant execute on function public.can_review_product(uuid) to authenticated;

create or replace function public.trg_reviews_verify_buyer()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_verified boolean;
begin
  v_verified := public.has_purchased_product(NEW.user_id, NEW.product_id);

  if not public.is_admin() and not v_verified then
    raise exception 'Only verified buyers who have received a paid, delivered order for this product can review it.';
  end if;

  if TG_OP = 'INSERT' or v_verified then
    NEW.is_verified_purchase := v_verified;
  end if;
  return NEW;
end;
$$;

drop trigger if exists trg_reviews_verify_buyer on public.reviews;
create trigger trg_reviews_verify_buyer
before insert or update on public.reviews
for each row execute function public.trg_reviews_verify_buyer();

create or replace function public.trg_reviews_award_coins()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_reward integer := 25;
  v_new_balance integer;
begin
  if NEW.is_verified_purchase then
    if not exists (
      select 1 from public.coin_transactions
      where user_id = NEW.user_id
        and tx_type = 'review_reward'
        and reference_id = NEW.product_id::text
    ) then
      update public.profiles
      set coin_balance = coin_balance + v_reward
      where id = NEW.user_id
      returning coin_balance into v_new_balance;

      if found then
        insert into public.coin_transactions (
          user_id, amount, balance_after, tx_type, title, reference_id
        ) values (
          NEW.user_id,
          v_reward,
          v_new_balance,
          'review_reward',
          'Verified Review Reward',
          NEW.product_id::text
        );
      end if;
    end if;
  end if;
  return NEW;
end;
$$;

drop trigger if exists trg_reviews_award_coins on public.reviews;
create trigger trg_reviews_award_coins
after insert on public.reviews
for each row execute function public.trg_reviews_award_coins();

-- Backfill existing reviews verified status
update public.reviews r
set is_verified_purchase = true
where public.has_purchased_product(r.user_id, r.product_id);

-- ----------------------------------------------------------------------------
-- 5. RETURN, REFUND & DISPUTE REQUESTS
-- ----------------------------------------------------------------------------
create table if not exists public.return_requests (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null unique references public.orders (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  reason text not null,
  details text not null default '',
  photo_urls text[] not null default '{}'::text[],
  refund_destination text not null default 'wallet' check (refund_destination in ('wallet', 'original_method')),
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected', 'refunded')),
  admin_note text,
  reviewed_by uuid references public.profiles (id) on delete set null,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_return_requests_user on public.return_requests (user_id, created_at desc);
create index if not exists idx_return_requests_status on public.return_requests (status, created_at desc);

drop trigger if exists trg_return_requests_updated_at on public.return_requests;
create trigger trg_return_requests_updated_at
before update on public.return_requests
for each row execute function public.set_updated_at();

alter table public.return_requests enable row level security;

drop policy if exists "return_requests_select_own_or_admin" on public.return_requests;
create policy "return_requests_select_own_or_admin" on public.return_requests
for select using (user_id = auth.uid() or public.is_admin());

drop policy if exists "return_requests_admin_update" on public.return_requests;
create policy "return_requests_admin_update" on public.return_requests
for update using (public.has_admin_permission('orders') or public.has_admin_permission('payments'))
with check (public.has_admin_permission('orders') or public.has_admin_permission('payments'));

create or replace function public.submit_return_request(
  p_order_id uuid,
  p_reason text,
  p_details text default '',
  p_photo_urls text[] default '{}'::text[],
  p_refund_destination text default 'wallet'
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid;
  v_order record;
  v_req record;
begin
  v_user_id := auth.uid();
  if v_user_id is null then
    raise exception 'Authentication required.';
  end if;

  if nullif(trim(coalesce(p_reason, '')), '') is null then
    raise exception 'Please provide a return reason.';
  end if;

  if p_refund_destination not in ('wallet', 'original_method') then
    raise exception 'Invalid refund destination.';
  end if;

  select * into v_order
  from public.orders
  where id = p_order_id and user_id = v_user_id
  for update;

  if not found then
    raise exception 'Order not found.';
  end if;

  if v_order.status <> 'delivered' then
    raise exception 'Return requests can only be submitted for delivered orders.';
  end if;

  if exists (select 1 from public.return_requests where order_id = p_order_id) then
    raise exception 'A return request has already been submitted for this order.';
  end if;

  insert into public.return_requests (
    order_id, user_id, reason, details, photo_urls, refund_destination
  ) values (
    p_order_id,
    v_user_id,
    trim(p_reason),
    coalesce(trim(p_details), ''),
    coalesce(p_photo_urls, '{}'::text[]),
    p_refund_destination
  )
  returning * into v_req;

  insert into public.notifications (user_id, title, body, type, related_order_id)
  values (
    v_user_id,
    'Return Request Received',
    'We received your return request for Order ' || v_order.order_number || '. Our team will review it shortly.',
    'order',
    p_order_id
  );

  return to_jsonb(v_req);
end;
$$;

revoke all on function public.submit_return_request(uuid, text, text, text[], text) from public;
grant execute on function public.submit_return_request(uuid, text, text, text[], text) to authenticated;

-- ----------------------------------------------------------------------------
-- 6. ADMIN AUDIT LOGS TABLE (created early so RPCs can write directly)
-- ----------------------------------------------------------------------------
create table if not exists public.admin_audit_logs (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid references public.profiles (id) on delete set null,
  actor_email text,
  actor_role text,
  action text not null,
  entity_type text not null,
  entity_id text,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists idx_admin_audit_logs_created on public.admin_audit_logs (created_at desc);

alter table public.admin_audit_logs enable row level security;

drop policy if exists "admin_audit_logs_select_admin" on public.admin_audit_logs;
create policy "admin_audit_logs_select_admin" on public.admin_audit_logs
for select using (public.is_admin());

create or replace function public.write_admin_audit(
  p_action text,
  p_entity_type text,
  p_entity_id text default null,
  p_details jsonb default '{}'::jsonb
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid;
  v_email text;
  v_role text;
begin
  v_uid := auth.uid();
  if v_uid is not null then
    select email, role into v_email, v_role
    from public.profiles
    where id = v_uid;
  end if;

  insert into public.admin_audit_logs (
    actor_id, actor_email, actor_role, action, entity_type, entity_id, details
  ) values (
    v_uid, coalesce(v_email, 'system'), coalesce(v_role, 'system'),
    p_action, p_entity_type, p_entity_id, coalesce(p_details, '{}'::jsonb)
  );
end;
$$;

-- Trigger audit helpers for admin edits on products, coupons, store_settings
create or replace function public.trg_audit_admin_table()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_action text;
  v_entity_id text;
  v_details jsonb := '{}'::jsonb;
begin
  if auth.uid() is null or not public.is_admin() then
    return coalesce(NEW, OLD);
  end if;

  v_action := lower(TG_OP) || '_' || TG_TABLE_NAME;
  v_entity_id := coalesce(to_jsonb(NEW) ->> 'id', to_jsonb(OLD) ->> 'id');

  if TG_TABLE_NAME = 'products' and TG_OP = 'UPDATE' then
    if NEW.price is distinct from OLD.price or NEW.stock_quantity is distinct from OLD.stock_quantity or NEW.is_active is distinct from OLD.is_active then
      v_details := jsonb_build_object(
        'name', NEW.name,
        'old_price', OLD.price,
        'new_price', NEW.price,
        'old_stock', OLD.stock_quantity,
        'new_stock', NEW.stock_quantity,
        'is_active', NEW.is_active
      );
      perform public.write_admin_audit('product_updated', 'product', v_entity_id, v_details);
    end if;
    return NEW;
  elsif TG_TABLE_NAME = 'coupons' then
    perform public.write_admin_audit(v_action, 'coupon', v_entity_id, jsonb_build_object('code', coalesce(NEW.code, OLD.code)));
    return coalesce(NEW, OLD);
  elsif TG_TABLE_NAME = 'store_settings' and TG_OP = 'UPDATE' then
    perform public.write_admin_audit('store_settings_updated', 'store_settings', v_entity_id, '{}'::jsonb);
    return NEW;
  end if;

  return coalesce(NEW, OLD);
end;
$$;

drop trigger if exists trg_audit_products on public.products;
create trigger trg_audit_products
after update on public.products
for each row execute function public.trg_audit_admin_table();

drop trigger if exists trg_audit_coupons on public.coupons;
create trigger trg_audit_coupons
after insert or update or delete on public.coupons
for each row execute function public.trg_audit_admin_table();

drop trigger if exists trg_audit_store_settings on public.store_settings;
create trigger trg_audit_store_settings
after update on public.store_settings
for each row execute function public.trg_audit_admin_table();

-- Admin resolve return request RPC (with optional wallet refund + audit log)
create or replace function public.admin_resolve_return_request(
  p_request_id uuid,
  p_action text,
  p_admin_note text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_req record;
  v_order record;
  v_refund_res jsonb;
begin
  if not (public.has_admin_permission('orders') or public.has_admin_permission('payments')) then
    raise exception 'Permission required to resolve return requests.';
  end if;

  if p_action not in ('approved', 'rejected', 'refunded') then
    raise exception 'Invalid return resolution action: %', p_action;
  end if;

  select * into v_req
  from public.return_requests
  where id = p_request_id
  for update;

  if not found then
    raise exception 'Return request not found.';
  end if;

  select * into v_order from public.orders where id = v_req.order_id;

  if p_action = 'refunded' and v_req.status <> 'refunded' then
    if v_order.status <> 'refunded' and v_order.payment_status = 'paid' then
      v_refund_res := public.admin_refund_order_to_wallet(
        v_req.order_id,
        coalesce(nullif(trim(p_admin_note), ''), 'Return request approved & refunded')
      );
    end if;
  end if;

  update public.return_requests
  set
    status = p_action,
    admin_note = coalesce(nullif(trim(p_admin_note), ''), admin_note),
    reviewed_by = auth.uid(),
    reviewed_at = now()
  where id = p_request_id
  returning * into v_req;

  insert into public.notifications (user_id, title, body, type, related_order_id)
  values (
    v_req.user_id,
    'Return Request ' || upper(p_action),
    'Your return request for Order ' || coalesce(v_order.order_number, '') || ' is now ' || p_action ||
    case when p_admin_note is not null and trim(p_admin_note) <> '' then '. Note: ' || trim(p_admin_note) else '.' end,
    'order',
    v_req.order_id
  );

  perform public.write_admin_audit(
    'return_' || p_action,
    'return_request',
    p_request_id::text,
    jsonb_build_object('order_id', v_req.order_id, 'order_number', v_order.order_number, 'note', p_admin_note)
  );

  return jsonb_build_object('request', to_jsonb(v_req), 'refund', v_refund_res);
end;
$$;

revoke all on function public.admin_resolve_return_request(uuid, text, text) from public;
grant execute on function public.admin_resolve_return_request(uuid, text, text) to authenticated;

-- Re-instrument admin_update_order_status, admin_refund_order_to_wallet, admin_update_user_role, admin_reset_wallet_pin with audit log writes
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
  v_order public.orders;
  v_old_status text;
  v_item record;
begin
  if not public.has_admin_permission('orders') then
    raise exception 'Permission "orders" is required to update orders.';
  end if;

  if p_status not in ('pending', 'confirmed', 'processing', 'shipped', 'delivered', 'cancelled', 'refunded') then
    raise exception 'Invalid order status: %', p_status;
  end if;

  select * into v_order from public.orders where id = p_order_id for update;
  if not found then
    raise exception 'Order not found.';
  end if;
  v_old_status := v_order.status;

  if p_status in ('cancelled', 'refunded') and v_old_status not in ('cancelled', 'refunded') then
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
  where id = p_order_id
  returning * into v_order;

  if v_order.user_id is not null then
    insert into public.notifications (user_id, title, body, type, related_order_id)
    values (
      v_order.user_id,
      'Order ' || v_order.order_number || ' Updated',
      'Your order status is now "' || upper(p_status) || '"' ||
        case when nullif(trim(coalesce(p_tracking_number, '')), '') is not null
             then ' (Tracking: ' || trim(p_tracking_number) || ').'
             else '.' end,
      'order',
      v_order.id
    );
  end if;

  perform public.write_admin_audit(
    'order_status_changed',
    'order',
    p_order_id::text,
    jsonb_build_object(
      'order_number', v_order.order_number,
      'from_status', v_old_status,
      'to_status', p_status,
      'tracking_number', p_tracking_number
    )
  );

  return jsonb_build_object('order_id', p_order_id, 'status', p_status);
end;
$$;

create or replace function public.admin_refund_order_to_wallet(
  p_order_id uuid,
  p_reason text default 'Order refunded to customer wallet'
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_order record;
  v_wallet_id uuid;
  v_new_balance numeric(12, 2);
  v_new_coins integer;
  v_cust_profile record;
  v_item record;
  v_already_restored boolean := false;
begin
  if not public.has_admin_permission('payments') then
    raise exception 'Permission "payments" is required to issue wallet refunds.';
  end if;

  select * into v_order from public.orders where id = p_order_id for update;
  if not found then
    raise exception 'Order not found.';
  end if;

  if v_order.status = 'refunded' then
    raise exception 'Order has already been refunded.';
  end if;

  if v_order.payment_status <> 'paid' then
    raise exception 'Only paid orders can be refunded to wallet.';
  end if;

  if v_order.user_id is null then
    raise exception 'Cannot refund order whose account was deleted.';
  end if;

  v_already_restored := v_order.status in ('cancelled', 'refunded');

  insert into public.wallets (user_id, balance)
  values (v_order.user_id, 0.00)
  on conflict (user_id) do nothing;

  select id, balance into v_wallet_id, v_new_balance
  from public.wallets
  where user_id = v_order.user_id
  for update;

  if coalesce(v_order.total_amount, 0) > 0 then
    v_new_balance := v_new_balance + v_order.total_amount;

    update public.wallets
    set balance = v_new_balance
    where id = v_wallet_id;

    insert into public.wallet_transactions (
      wallet_id, user_id, tx_type, amount, balance_after, status,
      title, note, reference_id, processed_by
    ) values (
      v_wallet_id, v_order.user_id, 'refund', v_order.total_amount, v_new_balance, 'completed',
      'Refund: Order ' || v_order.order_number, p_reason, p_order_id::text, auth.uid()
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
      'order_refund',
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

  update public.orders
  set status = 'refunded', payment_status = 'refunded'
  where id = p_order_id;

  update public.payments
  set status = 'refunded'
  where order_id = p_order_id;

  insert into public.notifications (user_id, title, body, type, related_order_id)
  values (
    v_order.user_id,
    'Order ' || v_order.order_number || ' Refunded to Wallet',
    '$' || to_char(v_order.total_amount, 'FM999999990.00') || ' has been credited to your Aura Wallet.',
    'payment',
    p_order_id
  );

  perform public.write_admin_audit(
    'order_refunded_to_wallet',
    'order',
    p_order_id::text,
    jsonb_build_object(
      'order_number', v_order.order_number,
      'amount', v_order.total_amount,
      'coins_restored', coalesce(v_order.coins_used, 0),
      'reason', p_reason
    )
  );

  return jsonb_build_object(
    'success', true,
    'order_id', p_order_id,
    'refunded_amount', v_order.total_amount,
    'wallet_balance', v_new_balance
  );
end;
$$;

-- Also wrap admin_update_user_role & admin_reset_wallet_pin with audit log calls
create or replace function public.admin_update_user_role(
  p_user_id uuid,
  p_role text,
  p_permissions text[] default null,
  p_is_active boolean default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_profile record;
begin
  if not public.is_super_admin() then
    raise exception 'Only Admin or Manager accounts can modify staff roles.';
  end if;

  if p_role not in ('customer', 'staff', 'manager', 'admin') then
    raise exception 'Invalid role: %', p_role;
  end if;

  update public.profiles
  set
    role = p_role,
    staff_permissions = coalesce(p_permissions, staff_permissions),
    is_active = coalesce(p_is_active, is_active)
  where id = p_user_id
  returning * into v_profile;

  if not found then
    raise exception 'User profile not found.';
  end if;

  perform public.write_admin_audit(
    'user_role_updated',
    'profile',
    p_user_id::text,
    jsonb_build_object('email', v_profile.email, 'role', p_role, 'permissions', p_permissions, 'is_active', p_is_active)
  );

  return to_jsonb(v_profile);
end;
$$;

create or replace function public.admin_reset_wallet_pin(
  p_user_id uuid,
  p_new_pin text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_clean_pin text;
  v_pin_hash text;
  v_mode text;
begin
  if not public.is_super_admin() then
    raise exception 'Only Admin or Manager accounts can reset user wallet PINs.';
  end if;

  v_clean_pin := nullif(trim(coalesce(p_new_pin, '')), '');

  if v_clean_pin is not null then
    if length(v_clean_pin) <> 6 or v_clean_pin !~ '^\d{6}$' then
      raise exception 'New Wallet PIN must be exactly 6 numeric digits.';
    end if;
    v_pin_hash := extensions.crypt(v_clean_pin, extensions.gen_salt('bf'));
    v_mode := 'set_by_admin';
  else
    v_pin_hash := null;
    v_mode := 'cleared';
  end if;

  insert into public.wallets (user_id, balance, pin_hash)
  values (p_user_id, 0.00, v_pin_hash)
  on conflict (user_id)
  do update set
    pin_hash = excluded.pin_hash,
    updated_at = now();

  insert into public.notifications (user_id, title, body, type)
  values (
    p_user_id,
    'Wallet PIN Updated by Admin',
    case
      when v_mode = 'set_by_admin'
        then 'An administrator has set a temporary 6-digit Wallet PIN for your Aura Wallet. You can change it anytime in Aura Wallet > Set / Change PIN.'
      else 'An administrator has cleared your forgotten Wallet PIN. Please open Aura Wallet and set a new 6-digit PIN.'
    end,
    'system'
  );

  perform public.write_admin_audit(
    'wallet_pin_' || v_mode,
    'wallet',
    p_user_id::text,
    jsonb_build_object('mode', v_mode)
  );

  return jsonb_build_object(
    'success', true,
    'user_id', p_user_id,
    'mode', v_mode,
    'has_pin', v_pin_hash is not null
  );
end;
$$;

-- ----------------------------------------------------------------------------
-- 7. SUPPORT TICKETS & REAL-TIME CUSTOMER/STAFF CHAT
-- ----------------------------------------------------------------------------
create table if not exists public.support_tickets (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  order_id uuid references public.orders (id) on delete set null,
  subject text not null,
  category text not null default 'order_help',
  status text not null default 'open' check (status in ('open', 'in_progress', 'resolved', 'closed')),
  last_message_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.support_messages (
  id uuid primary key default gen_random_uuid(),
  ticket_id uuid not null references public.support_tickets (id) on delete cascade,
  sender_id uuid not null references public.profiles (id) on delete cascade,
  is_staff boolean not null default false,
  message text not null,
  attachment_url text,
  created_at timestamptz not null default now()
);

create index if not exists idx_support_tickets_user on public.support_tickets (user_id, last_message_at desc);
create index if not exists idx_support_messages_ticket on public.support_messages (ticket_id, created_at asc);

drop trigger if exists trg_support_tickets_updated_at on public.support_tickets;
create trigger trg_support_tickets_updated_at
before update on public.support_tickets
for each row execute function public.set_updated_at();

alter table public.support_tickets enable row level security;
alter table public.support_messages enable row level security;

drop policy if exists "support_tickets_select_own_or_staff" on public.support_tickets;
create policy "support_tickets_select_own_or_staff" on public.support_tickets
for select using (user_id = auth.uid() or public.is_admin());

drop policy if exists "support_tickets_insert_own" on public.support_tickets;
create policy "support_tickets_insert_own" on public.support_tickets
for insert with check (user_id = auth.uid() or public.is_admin());

drop policy if exists "support_tickets_update_own_or_staff" on public.support_tickets;
create policy "support_tickets_update_own_or_staff" on public.support_tickets
for update using (user_id = auth.uid() or public.is_admin())
with check (user_id = auth.uid() or public.is_admin());

drop policy if exists "support_messages_select_own_or_staff" on public.support_messages;
create policy "support_messages_select_own_or_staff" on public.support_messages
for select using (
  public.is_admin()
  or exists (
    select 1 from public.support_tickets t
    where t.id = support_messages.ticket_id and t.user_id = auth.uid()
  )
);

drop policy if exists "support_messages_insert_own_or_staff" on public.support_messages;
create policy "support_messages_insert_own_or_staff" on public.support_messages
for insert with check (
  sender_id = auth.uid()
  and (
    public.is_admin()
    or (
      is_staff = false
      and exists (
        select 1 from public.support_tickets t
        where t.id = support_messages.ticket_id and t.user_id = auth.uid()
      )
    )
  )
);

create or replace function public.trg_support_message_sync()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ticket record;
begin
  select * into v_ticket from public.support_tickets where id = NEW.ticket_id;
  if found then
    update public.support_tickets
    set
      last_message_at = now(),
      status = case
        when NEW.is_staff and status = 'open' then 'in_progress'
        when not NEW.is_staff and status = 'resolved' then 'open'
        else status
      end
    where id = NEW.ticket_id;

    if NEW.is_staff and v_ticket.user_id <> NEW.sender_id then
      insert into public.notifications (user_id, title, body, type, related_order_id)
      values (
        v_ticket.user_id,
        'Support Reply: ' || v_ticket.subject,
        left(NEW.message, 120),
        'system',
        v_ticket.order_id
      );
    end if;
  end if;
  return NEW;
end;
$$;

drop trigger if exists trg_support_message_sync on public.support_messages;
create trigger trg_support_message_sync
after insert on public.support_messages
for each row execute function public.trg_support_message_sync();

-- ----------------------------------------------------------------------------
-- 8. PUSH NOTIFICATION DEVICE TOKENS
-- ----------------------------------------------------------------------------
create table if not exists public.user_device_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  token text not null,
  platform text not null default 'android',
  updated_at timestamptz not null default now(),
  unique (user_id, token)
);

alter table public.user_device_tokens enable row level security;

drop policy if exists "device_tokens_own_all" on public.user_device_tokens;
create policy "device_tokens_own_all" on public.user_device_tokens
for all using (auth.uid() = user_id or public.is_admin())
with check (auth.uid() = user_id);

-- ----------------------------------------------------------------------------
-- 9. COUPON & BANNER SCHEDULING + PARTIAL CART CHECKOUT (p_cart_item_ids)
-- ----------------------------------------------------------------------------
alter table public.coupons add column if not exists starts_at timestamptz;
alter table public.store_banners
  add column if not exists starts_at timestamptz,
  add column if not exists ends_at timestamptz;

drop function if exists public.create_order_from_cart(uuid, text, text, text, uuid, text, text, integer, text, jsonb);

create or replace function public.create_order_from_cart(
  p_address_id uuid,
  p_payment_method text default 'cod',
  p_shipping_method text default 'standard',
  p_customer_notes text default null,
  p_idempotency_key uuid default null,
  p_coupon_code text default null,
  p_currency text default 'USD',
  p_coins_to_use integer default 0,
  p_wallet_pin text default null,
  p_buy_now_item jsonb default null,
  p_cart_item_ids uuid[] default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid;
  v_profile record;
  v_wallet record;
  v_cart_id uuid;
  v_address record;
  v_ship record;
  v_country_rate numeric(12, 2);
  v_existing_order record;
  v_existing_payment record;
  v_item record;
  v_variant record;
  v_total_prod_qty integer;
  v_subtotal numeric(12, 2) := 0;
  v_shipping_fee numeric(12, 2) := 0;
  v_coupon record;
  v_coupon_discount numeric(12, 2) := 0;
  v_coins_per_usd integer := 100;
  v_actual_coins integer := 0;
  v_coin_discount numeric(12, 2) := 0;
  v_total_discount numeric(12, 2) := 0;
  v_after_coupon numeric(12, 2) := 0;
  v_total_usd numeric(12, 2) := 0;
  v_exchange_rate numeric(12, 2) := 4100.0;
  v_pay_currency text := 'USD';
  v_pay_amount numeric(12, 2) := 0;
  v_order_id uuid;
  v_order_number text;
  v_payment_id uuid;
  v_tx_ref text;
  v_shipping_snapshot jsonb;
  v_payment_status text := 'pending';
  v_order_status text := 'pending';
  v_payment_provider text := 'manual_cod';
  v_expires_at timestamptz := null;
  v_item_count integer := 0;
  v_primary_img text;
  v_settings record;
  v_clean_coupon text;
  v_clean_ship_code text;
  v_new_coin_balance integer;
  v_new_wallet_balance numeric(12, 2);
  v_buy_now_pid uuid;
  v_buy_now_qty integer;
  v_buy_now_size text;
  v_buy_now_color text;
  v_effective_price numeric(12, 2);
  v_filter_cart_ids boolean := false;
begin
  v_user_id := auth.uid();
  if v_user_id is null then
    raise exception 'Authentication required';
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

  create temp table _checkout_items (
    cart_item_id uuid,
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
      null, v_item.id, v_item.name, coalesce(v_variant.sku, v_item.sku), v_effective_price,
      v_buy_now_qty, v_buy_now_size, v_buy_now_color, v_variant.id
    );
    v_subtotal := v_effective_price * v_buy_now_qty;
    v_item_count := 1;
  else
    select id into v_cart_id from public.carts where user_id = v_user_id;
    if v_cart_id is null then
      raise exception 'Shopping cart is empty.';
    end if;

    v_filter_cart_ids := p_cart_item_ids is not null and coalesce(array_length(p_cart_item_ids, 1), 0) > 0;

    for v_item in
      select
        ci.id as cart_item_id,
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
        and (not v_filter_cart_ids or ci.id = any(p_cart_item_ids))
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
      where ci.cart_id = v_cart_id
        and ci.product_id = v_item.product_id
        and (not v_filter_cart_ids or ci.id = any(p_cart_item_ids));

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
        v_item.cart_item_id, v_item.product_id, v_item.product_name,
        coalesce(v_variant.sku, v_item.product_sku), v_effective_price,
        v_item.quantity, coalesce(v_item.selected_size, ''),
        coalesce(v_item.selected_color, ''), v_variant.id
      );

      v_subtotal := v_subtotal + (v_effective_price * v_item.quantity);
    end loop;

    if v_item_count = 0 then
      raise exception 'No selected items in shopping cart.';
    end if;
  end if;

  -- Validate optional promo coupon (now enforces starts_at & expires_at)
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

    if v_coupon.starts_at is not null and v_coupon.starts_at > now() then
      raise exception 'Coupon code "%" is not active yet.', v_clean_coupon;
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
  elsif v_country_rate is not null then
    if v_clean_ship_code = 'standard' then
      v_shipping_fee := v_country_rate;
    else
      v_shipping_fee := greatest(v_ship.price, v_country_rate);
    end if;
  else
    v_shipping_fee := v_ship.price;
  end if;

  v_after_coupon := greatest(0, v_subtotal + v_shipping_fee - v_coupon_discount);

  if coalesce(p_coins_to_use, 0) > 0 and v_after_coupon > 0 then
    if v_profile.coin_balance <= 0 then
      raise exception 'You do not have any Aura Coins available.';
    end if;

    v_actual_coins := least(
      p_coins_to_use,
      v_profile.coin_balance,
      ceil(v_after_coupon * v_coins_per_usd)::integer
    );
    v_coin_discount := least(
      v_after_coupon,
      round((v_actual_coins::numeric / v_coins_per_usd::numeric), 2)
    );
    v_actual_coins := least(
      v_actual_coins,
      round(v_coin_discount * v_coins_per_usd)::integer
    );

    if v_actual_coins > 0 then
      v_new_coin_balance := v_profile.coin_balance - v_actual_coins;
      update public.profiles
      set coin_balance = v_new_coin_balance
      where id = v_user_id;

      insert into public.coin_transactions (
        user_id, amount, balance_after, tx_type, title, reference_id
      ) values (
        v_user_id,
        -v_actual_coins,
        v_new_coin_balance,
        'order_redeem',
        'Redeemed Coins on Checkout',
        null
      );
    end if;
  end if;

  v_total_discount := v_coupon_discount + v_coin_discount;
  v_total_usd := greatest(0, round((v_subtotal + v_shipping_fee - v_total_discount)::numeric, 2));

  if v_pay_currency = 'KHR' then
    v_pay_amount := round(v_total_usd * v_exchange_rate);
  else
    v_pay_amount := v_total_usd;
  end if;

  v_order_number := 'ORD-' || to_char(now(), 'YYYYMMDD') || '-' || upper(substring(replace(gen_random_uuid()::text, '-', ''), 1, 6));
  v_tx_ref := upper(replace(p_payment_method, '_', '')) || '-' || upper(substring(replace(gen_random_uuid()::text, '-', ''), 1, 10));

  if v_total_usd = 0 then
    v_payment_provider := 'coins_coupon_full';
    v_payment_status := 'paid';
    v_order_status := 'confirmed';
  elsif p_payment_method = 'wallet' then
    v_payment_provider := 'aura_wallet';
    v_payment_status := 'paid';
    v_order_status := 'confirmed';

    select * into v_wallet
    from public.wallets
    where user_id = v_user_id
    for update;

    if not found then
      raise exception 'Aura Wallet not initialized. Please deposit funds or choose another method.';
    end if;

    if v_wallet.pin_hash is null then
      raise exception 'Please set your 6-digit Wallet PIN before paying with Aura Wallet.';
    end if;

    if nullif(trim(coalesce(p_wallet_pin, '')), '') is null
       or v_wallet.pin_hash <> extensions.crypt(trim(p_wallet_pin), v_wallet.pin_hash) then
      raise exception 'Invalid Wallet PIN.';
    end if;

    if v_wallet.balance < v_total_usd then
      raise exception 'Insufficient Aura Wallet balance ($%).', v_wallet.balance;
    end if;

    v_new_wallet_balance := v_wallet.balance - v_total_usd;
    update public.wallets set balance = v_new_wallet_balance where id = v_wallet.id;
  elsif p_payment_method = 'bakong_khqr' then
    v_payment_provider := 'bakong_nbc';
    v_payment_status := 'awaiting_verification';
    v_expires_at := now() + interval '15 minutes';
  end if;

  insert into public.orders (
    order_number, user_id, idempotency_key, status, payment_status,
    payment_method, shipping_method, subtotal, shipping_fee, discount_amount,
    total_amount, currency, shipping_address, customer_notes,
    coins_used, coin_discount_amount, confirmed_at
  )
  values (
    v_order_number, v_user_id, p_idempotency_key, v_order_status, v_payment_status,
    p_payment_method, v_clean_ship_code, v_subtotal, v_shipping_fee, v_total_discount,
    v_total_usd, v_pay_currency, v_shipping_snapshot, p_customer_notes,
    v_actual_coins, v_coin_discount,
    case when v_order_status = 'confirmed' then now() else null end
  )
  returning id into v_order_id;

  if p_payment_method = 'wallet' and v_total_usd > 0 then
    insert into public.wallet_transactions (
      wallet_id, user_id, tx_type, amount, balance_after, status,
      title, note, reference_id, processed_by
    ) values (
      v_wallet.id, v_user_id, 'payment', v_total_usd, v_new_wallet_balance, 'completed',
      'Order ' || v_order_number, 'Paid via Aura Wallet', v_order_id::text, v_user_id
    );
  end if;

  for v_item in select * from _checkout_items loop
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
      v_order_id, v_item.product_id, v_item.product_name, v_item.product_sku,
      v_primary_img, v_item.unit_price, v_item.quantity,
      v_item.unit_price * v_item.quantity, v_item.selected_size, v_item.selected_color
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
    v_order_id, v_user_id, p_payment_method, v_payment_provider, v_payment_status,
    v_pay_amount, v_pay_currency, v_exchange_rate, v_tx_ref, v_expires_at,
    case when v_payment_status = 'paid' then v_pay_amount else null end,
    case when v_payment_status = 'paid' then v_pay_currency else null end,
    case when v_payment_status = 'paid' then now() else null end
  )
  returning id into v_payment_id;

  -- Clear only checked-out items (Buy Now leaves cart untouched; partial checkout removes selected IDs)
  if p_buy_now_item is null and v_cart_id is not null then
    if v_filter_cart_ids then
      delete from public.cart_items
      where cart_id = v_cart_id and id = any(p_cart_item_ids);
    else
      delete from public.cart_items where cart_id = v_cart_id;
    end if;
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

revoke all on function public.create_order_from_cart(uuid, text, text, text, uuid, text, text, integer, text, jsonb, uuid[]) from public;
grant execute on function public.create_order_from_cart(uuid, text, text, text, uuid, text, text, integer, text, jsonb, uuid[]) to authenticated;

-- ----------------------------------------------------------------------------
-- 10. BACKGROUND KHQR / UNPAID ORDER EXPIRY CLEANUP + CRON
-- ----------------------------------------------------------------------------
create or replace function public.cleanup_expired_khqr_and_orders()
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_pay record;
  v_item record;
  v_expired_payments integer := 0;
  v_expired_orders integer := 0;
  v_expired_deposits integer := 0;
begin
  for v_pay in
    select p.id as payment_id, p.order_id, p.user_id, o.order_number, o.status as order_status
    from public.payments p
    join public.orders o on o.id = p.order_id
    where p.method = 'bakong_khqr'
      and p.status in ('pending', 'awaiting_verification')
      and p.expires_at is not null
      and p.expires_at < now()
    for update of p, o
  loop
    v_expired_payments := v_expired_payments + 1;

    update public.payments
    set status = 'expired',
        failure_reason = 'KHQR payment window expired automatically.'
    where id = v_pay.payment_id;

    if v_pay.order_status = 'pending' then
      v_expired_orders := v_expired_orders + 1;

      update public.orders
      set status = 'cancelled',
          payment_status = 'expired',
          cancelled_at = now()
      where id = v_pay.order_id;

      for v_item in
        select product_id, quantity, selected_size, selected_color
        from public.order_items
        where order_id = v_pay.order_id and product_id is not null
      loop
        update public.products
        set stock_quantity = stock_quantity + v_item.quantity,
            sales_count = greatest(0, sales_count - v_item.quantity)
        where id = v_item.product_id;

        update public.product_variants
        set stock_quantity = stock_quantity + v_item.quantity
        where product_id = v_item.product_id
          and size_name = coalesce(v_item.selected_size, '')
          and color_name = coalesce(v_item.selected_color, '');
      end loop;

      if v_pay.user_id is not null then
        insert into public.notifications (user_id, title, body, type, related_order_id)
        values (
          v_pay.user_id,
          'Order ' || v_pay.order_number || ' Expired',
          'The KHQR payment window expired and reserved stock was released.',
          'payment',
          v_pay.order_id
        );
      end if;
    end if;
  end loop;

  update public.wallet_deposits
  set status = 'expired'
  where status in ('pending', 'awaiting_verification')
    and expires_at is not null
    and expires_at < now();
  get diagnostics v_expired_deposits = row_count;

  return jsonb_build_object(
    'expired_payments', v_expired_payments,
    'expired_orders', v_expired_orders,
    'expired_deposits', v_expired_deposits
  );
end;
$$;

-- Schedule expired KHQR + stock cleanup every 5 minutes
do $$
begin
  perform cron.unschedule('cleanup-expired-khqr-orders');
exception
  when others then null;
end;
$$;

select cron.schedule(
  'cleanup-expired-khqr-orders',
  '*/5 * * * *',
  $$select public.cleanup_expired_khqr_and_orders();$$
);

-- Enable realtime on support tickets, messages, and return requests
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'support_tickets'
  ) then
    alter publication supabase_realtime add table public.support_tickets;
  end if;

  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'support_messages'
  ) then
    alter publication supabase_realtime add table public.support_messages;
  end if;

  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'return_requests'
  ) then
    alter publication supabase_realtime add table public.return_requests;
  end if;
end;
$$;

grant select, insert, update, delete on public.review_helpful_votes, public.return_requests, public.support_tickets, public.support_messages, public.user_device_tokens to authenticated;
grant select on public.admin_audit_logs to authenticated;
grant all privileges on public.review_helpful_votes, public.return_requests, public.support_tickets, public.support_messages, public.user_device_tokens, public.admin_audit_logs to service_role;
