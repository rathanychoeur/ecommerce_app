-- ============================================================================
-- Migration 0021: Complete E-Wallet Suite
-- Covers:
-- 1. Expanded wallet_transactions.tx_type ('transfer_out', 'transfer_in', 'voucher_purchase')
-- 2. P2P Wallet Transfers (transfer_wallet_funds RPC with PIN + atomic dual ledger)
-- 3. Money Requests (wallet_requests table + create_wallet_money_request + respond_wallet_money_request)
-- 4. Pay Existing Unpaid Order with Wallet (pay_order_with_wallet RPC)
-- 5. E-Vouchers (wallet_vouchers table + purchase_wallet_evoucher creating single-use coupon)
-- 6. Linked Cards metadata (wallet_cards table + set_default_wallet_card + RLS)
-- ============================================================================

-- 1. Expand wallet_transactions.tx_type
do $$
declare
  v_con text;
begin
  for v_con in
    select conname
    from pg_constraint
    where conrelid = 'public.wallet_transactions'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) ilike '%tx_type%'
  loop
    execute format('alter table public.wallet_transactions drop constraint %I', v_con);
  end loop;
end;
$$;

alter table public.wallet_transactions
  add constraint wallet_transactions_tx_type_check check (
    tx_type in (
      'deposit',
      'order_payment',
      'withdrawal_hold',
      'withdrawal_refund',
      'order_refund',
      'admin_adjustment',
      'transfer_out',
      'transfer_in',
      'voucher_purchase'
    )
  );

-- 2. Wallet Money Requests table
create table if not exists public.wallet_requests (
  id uuid primary key default gen_random_uuid(),
  requester_id uuid not null references public.profiles (id) on delete cascade,
  payer_id uuid not null references public.profiles (id) on delete cascade,
  amount_usd numeric(12, 2) not null check (amount_usd >= 0.10),
  note text,
  status text not null default 'pending' check (status in ('pending', 'paid', 'declined', 'cancelled')),
  responded_at timestamptz,
  created_at timestamptz not null default now(),
  check (requester_id <> payer_id)
);

create index if not exists idx_wallet_requests_requester on public.wallet_requests (requester_id, created_at desc);
create index if not exists idx_wallet_requests_payer on public.wallet_requests (payer_id, created_at desc);

alter table public.wallet_requests enable row level security;

drop policy if exists "wallet_requests_participants_select" on public.wallet_requests;
create policy "wallet_requests_participants_select" on public.wallet_requests
for select using (
  auth.uid() = requester_id
  or auth.uid() = payer_id
  or public.is_admin()
);

grant select on public.wallet_requests to authenticated;
grant all privileges on public.wallet_requests to service_role;

-- 3. Wallet E-Vouchers table
create table if not exists public.wallet_vouchers (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  coupon_id uuid references public.coupons (id) on delete set null,
  code text not null unique,
  amount_usd numeric(12, 2) not null check (amount_usd >= 1.00),
  status text not null default 'active' check (status in ('active', 'redeemed', 'expired')),
  expires_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists idx_wallet_vouchers_user on public.wallet_vouchers (user_id, created_at desc);

alter table public.wallet_vouchers enable row level security;

drop policy if exists "wallet_vouchers_owner_select" on public.wallet_vouchers;
create policy "wallet_vouchers_owner_select" on public.wallet_vouchers
for select using (auth.uid() = user_id or public.is_admin());

grant select on public.wallet_vouchers to authenticated;
grant all privileges on public.wallet_vouchers to service_role;

-- 4. Linked Payment Cards (tokenized/masked metadata only — no PAN or CVV stored)
create table if not exists public.wallet_cards (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  card_brand text not null default 'Visa',
  last4 text not null check (last4 ~ '^\d{4}$'),
  holder_name text not null,
  expiry_month integer not null check (expiry_month between 1 and 12),
  expiry_year integer not null check (expiry_year >= 2024),
  bank_name text,
  is_default boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists idx_wallet_cards_user on public.wallet_cards (user_id, created_at desc);

alter table public.wallet_cards enable row level security;

drop policy if exists "wallet_cards_own_all" on public.wallet_cards;
create policy "wallet_cards_own_all" on public.wallet_cards
for all using (auth.uid() = user_id or public.is_admin())
with check (auth.uid() = user_id);

grant select, insert, update, delete on public.wallet_cards to authenticated;
grant all privileges on public.wallet_cards to service_role;

-- ----------------------------------------------------------------------------
-- Helper: Find active user by Email, Phone, or Wallet QR / UUID
-- ----------------------------------------------------------------------------
create or replace function public._find_wallet_peer(p_identifier text)
returns public.profiles
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_clean text;
  v_uid uuid;
  v_peer public.profiles;
begin
  v_clean := trim(coalesce(p_identifier, ''));
  if v_clean = '' then
    raise exception 'Please enter recipient email, phone number, or scan their Wallet QR.';
  end if;

  -- Strip optional prefix 'aurawallet:' from QR scans
  if v_clean ilike 'aurawallet:%' then
    v_clean := trim(substr(v_clean, 12));
  end if;

  begin
    v_uid := v_clean::uuid;
    select * into v_peer
    from public.profiles
    where id = v_uid and is_active = true
    limit 1;
    if found then
      return v_peer;
    end if;
  exception when others then
    v_uid := null;
  end;

  select * into v_peer
  from public.profiles
  where is_active = true
    and (
      lower(trim(email)) = lower(v_clean)
      or trim(coalesce(phone, '')) = v_clean
    )
  limit 1;

  if not found then
    raise exception 'No active AuraStore account found matching "%".', p_identifier;
  end if;

  return v_peer;
end;
$$;

-- ----------------------------------------------------------------------------
-- RPC: transfer_wallet_funds (Atomic P2P Transfer with PIN + Idempotency)
-- ----------------------------------------------------------------------------
create or replace function public.transfer_wallet_funds(
  p_recipient_identifier text,
  p_amount_usd numeric,
  p_pin text,
  p_note text default null,
  p_idempotency_key text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_sender_id uuid;
  v_sender_profile public.profiles;
  v_recipient public.profiles;
  v_sender_wallet public.wallets;
  v_recipient_wallet public.wallets;
  v_amt numeric(12, 2);
  v_idem text;
  v_existing_tx record;
  v_sender_new_bal numeric(12, 2);
  v_recipient_new_bal numeric(12, 2);
begin
  v_sender_id := auth.uid();
  if v_sender_id is null then
    raise exception 'Authentication required.';
  end if;

  v_amt := round(coalesce(p_amount_usd, 0)::numeric, 2);
  if v_amt < 0.10 then
    raise exception 'Minimum transfer amount is $0.10.';
  end if;

  v_idem := nullif(trim(coalesce(p_idempotency_key, '')), '');
  if v_idem is not null then
    select * into v_existing_tx
    from public.wallet_transactions
    where idempotency_key = 'trf_out:' || v_idem;
    if found then
      select * into v_sender_wallet from public.wallets where user_id = v_sender_id;
      return jsonb_build_object(
        'success', true,
        'idempotent_replay', true,
        'balance', v_sender_wallet.balance,
        'amount_usd', v_amt
      );
    end if;
  end if;

  select * into v_sender_profile from public.profiles where id = v_sender_id and is_active = true;
  if not found then
    raise exception 'Sender account is inactive.';
  end if;

  v_recipient := public._find_wallet_peer(p_recipient_identifier);
  if v_recipient.id = v_sender_id then
    raise exception 'Cannot transfer money to your own wallet.';
  end if;

  -- Ensure both wallets exist
  insert into public.wallets (user_id) values (v_sender_id) on conflict (user_id) do nothing;
  insert into public.wallets (user_id) values (v_recipient.id) on conflict (user_id) do nothing;

  -- Lock wallets in deterministic UUID order to prevent deadlocks
  if v_sender_id < v_recipient.id then
    select * into v_sender_wallet from public.wallets where user_id = v_sender_id for update;
    select * into v_recipient_wallet from public.wallets where user_id = v_recipient.id for update;
  else
    select * into v_recipient_wallet from public.wallets where user_id = v_recipient.id for update;
    select * into v_sender_wallet from public.wallets where user_id = v_sender_id for update;
  end if;

  if v_sender_wallet.is_frozen then
    raise exception 'Your wallet is currently frozen.';
  end if;

  perform public._verify_wallet_pin_internal(v_sender_wallet.id, p_pin);

  if v_sender_wallet.balance < v_amt then
    raise exception 'Insufficient wallet balance ($%).', v_sender_wallet.balance;
  end if;

  v_sender_new_bal := v_sender_wallet.balance - v_amt;
  v_recipient_new_bal := v_recipient_wallet.balance + v_amt;

  update public.wallets set balance = v_sender_new_bal where id = v_sender_wallet.id;
  update public.wallets set balance = v_recipient_new_bal where id = v_recipient_wallet.id;

  v_idem := coalesce(v_idem, gen_random_uuid()::text);

  insert into public.wallet_transactions (
    wallet_id, user_id, tx_type, amount, balance_after, status,
    title, reference_type, reference_id, idempotency_key
  ) values (
    v_sender_wallet.id,
    v_sender_id,
    'transfer_out',
    -v_amt,
    v_sender_new_bal,
    'completed',
    'Sent to ' || coalesce(nullif(trim(v_recipient.full_name), ''), v_recipient.email) ||
      case when nullif(trim(coalesce(p_note, '')), '') is not null then ' (' || trim(p_note) || ')' else '' end,
    'wallet_transfer',
    v_recipient.id::text,
    'trf_out:' || v_idem
  );

  insert into public.wallet_transactions (
    wallet_id, user_id, tx_type, amount, balance_after, status,
    title, reference_type, reference_id, idempotency_key
  ) values (
    v_recipient_wallet.id,
    v_recipient.id,
    'transfer_in',
    v_amt,
    v_recipient_new_bal,
    'completed',
    'Received from ' || coalesce(nullif(trim(v_sender_profile.full_name), ''), v_sender_profile.email) ||
      case when nullif(trim(coalesce(p_note, '')), '') is not null then ' (' || trim(p_note) || ')' else '' end,
    'wallet_transfer',
    v_sender_id::text,
    'trf_in:' || v_idem
  );

  insert into public.notifications (user_id, title, body, type)
  values (
    v_recipient.id,
    'Money Received (+$' || to_char(v_amt, 'FM999999990.00') || ')',
    coalesce(nullif(trim(v_sender_profile.full_name), ''), v_sender_profile.email) || ' sent $' || to_char(v_amt, 'FM999999990.00') || ' to your Aura Wallet.',
    'payment'
  );

  return jsonb_build_object(
    'success', true,
    'amount_usd', v_amt,
    'balance', v_sender_new_bal,
    'recipient_name', coalesce(nullif(trim(v_recipient.full_name), ''), v_recipient.email)
  );
end;
$$;

revoke all on function public.transfer_wallet_funds(text, numeric, text, text, text) from public, anon;
grant execute on function public.transfer_wallet_funds(text, numeric, text, text, text) to authenticated;

-- ----------------------------------------------------------------------------
-- RPCs: Money Requests (create_wallet_money_request & respond_wallet_money_request)
-- ----------------------------------------------------------------------------
create or replace function public.create_wallet_money_request(
  p_payer_identifier text,
  p_amount_usd numeric,
  p_note text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_requester_id uuid;
  v_requester public.profiles;
  v_payer public.profiles;
  v_amt numeric(12, 2);
  v_req record;
begin
  v_requester_id := auth.uid();
  if v_requester_id is null then
    raise exception 'Authentication required.';
  end if;

  v_amt := round(coalesce(p_amount_usd, 0)::numeric, 2);
  if v_amt < 0.10 then
    raise exception 'Minimum request amount is $0.10.';
  end if;

  select * into v_requester from public.profiles where id = v_requester_id and is_active = true;
  if not found then
    raise exception 'User account is inactive.';
  end if;

  v_payer := public._find_wallet_peer(p_payer_identifier);
  if v_payer.id = v_requester_id then
    raise exception 'Cannot request money from yourself.';
  end if;

  insert into public.wallet_requests (requester_id, payer_id, amount_usd, note)
  values (v_requester_id, v_payer.id, v_amt, nullif(trim(coalesce(p_note, '')), ''))
  returning * into v_req;

  insert into public.notifications (user_id, title, body, type)
  values (
    v_payer.id,
    'Payment Request ($' || to_char(v_amt, 'FM999999990.00') || ')',
    coalesce(nullif(trim(v_requester.full_name), ''), v_requester.email) || ' requested $' || to_char(v_amt, 'FM999999990.00') || ' via Aura Wallet.',
    'payment'
  );

  return to_jsonb(v_req);
end;
$$;

revoke all on function public.create_wallet_money_request(text, numeric, text) from public, anon;
grant execute on function public.create_wallet_money_request(text, numeric, text) to authenticated;

create or replace function public.respond_wallet_money_request(
  p_request_id uuid,
  p_action text,
  p_pin text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid;
  v_req record;
  v_requester public.profiles;
  v_payer public.profiles;
  v_payer_wallet public.wallets;
  v_requester_wallet public.wallets;
  v_payer_bal numeric(12, 2);
  v_requester_bal numeric(12, 2);
begin
  v_uid := auth.uid();
  if v_uid is null then
    raise exception 'Authentication required.';
  end if;

  if p_action not in ('pay', 'decline', 'cancel') then
    raise exception 'Invalid request action: %', p_action;
  end if;

  select * into v_req from public.wallet_requests where id = p_request_id for update;
  if not found then
    raise exception 'Money request not found.';
  end if;

  if v_req.status <> 'pending' then
    raise exception 'This request is already %.', v_req.status;
  end if;

  if p_action = 'cancel' then
    if v_req.requester_id <> v_uid then
      raise exception 'Only the requester can cancel this request.';
    end if;
    update public.wallet_requests set status = 'cancelled', responded_at = now() where id = p_request_id;
    return jsonb_build_object('status', 'cancelled');
  end if;

  if v_req.payer_id <> v_uid then
    raise exception 'Only the target payer can respond to this request.';
  end if;

  if p_action = 'decline' then
    update public.wallet_requests set status = 'declined', responded_at = now() where id = p_request_id;
    insert into public.notifications (user_id, title, body, type)
    values (
      v_req.requester_id,
      'Money Request Declined',
      'Your request for $' || to_char(v_req.amount_usd, 'FM999999990.00') || ' was declined.',
      'payment'
    );
    return jsonb_build_object('status', 'declined');
  end if;

  -- p_action = 'pay'
  select * into v_requester from public.profiles where id = v_req.requester_id;
  select * into v_payer from public.profiles where id = v_req.payer_id;

  insert into public.wallets (user_id) values (v_req.payer_id) on conflict (user_id) do nothing;
  insert into public.wallets (user_id) values (v_req.requester_id) on conflict (user_id) do nothing;

  if v_req.payer_id < v_req.requester_id then
    select * into v_payer_wallet from public.wallets where user_id = v_req.payer_id for update;
    select * into v_requester_wallet from public.wallets where user_id = v_req.requester_id for update;
  else
    select * into v_requester_wallet from public.wallets where user_id = v_req.requester_id for update;
    select * into v_payer_wallet from public.wallets where user_id = v_req.payer_id for update;
  end if;

  if v_payer_wallet.is_frozen then
    raise exception 'Your wallet is currently frozen.';
  end if;

  perform public._verify_wallet_pin_internal(v_payer_wallet.id, p_pin);

  if v_payer_wallet.balance < v_req.amount_usd then
    raise exception 'Insufficient Aura Wallet balance ($%).', v_payer_wallet.balance;
  end if;

  v_payer_bal := v_payer_wallet.balance - v_req.amount_usd;
  v_requester_bal := v_requester_wallet.balance + v_req.amount_usd;

  update public.wallets set balance = v_payer_bal where id = v_payer_wallet.id;
  update public.wallets set balance = v_requester_bal where id = v_requester_wallet.id;

  insert into public.wallet_transactions (
    wallet_id, user_id, tx_type, amount, balance_after, status,
    title, reference_type, reference_id, idempotency_key
  ) values (
    v_payer_wallet.id,
    v_req.payer_id,
    'transfer_out',
    -v_req.amount_usd,
    v_payer_bal,
    'completed',
    'Paid Request to ' || coalesce(nullif(trim(v_requester.full_name), ''), v_requester.email),
    'wallet_request',
    p_request_id::text,
    'req_out:' || p_request_id::text
  );

  insert into public.wallet_transactions (
    wallet_id, user_id, tx_type, amount, balance_after, status,
    title, reference_type, reference_id, idempotency_key
  ) values (
    v_requester_wallet.id,
    v_req.requester_id,
    'transfer_in',
    v_req.amount_usd,
    v_requester_bal,
    'completed',
    'Request Paid by ' || coalesce(nullif(trim(v_payer.full_name), ''), v_payer.email),
    'wallet_request',
    p_request_id::text,
    'req_in:' || p_request_id::text
  );

  update public.wallet_requests set status = 'paid', responded_at = now() where id = p_request_id;

  insert into public.notifications (user_id, title, body, type)
  values (
    v_req.requester_id,
    'Money Request Paid (+$' || to_char(v_req.amount_usd, 'FM999999990.00') || ')',
    coalesce(nullif(trim(v_payer.full_name), ''), v_payer.email) || ' paid your wallet request.',
    'payment'
  );

  return jsonb_build_object('status', 'paid', 'balance', v_payer_bal);
end;
$$;

revoke all on function public.respond_wallet_money_request(uuid, text, text) from public, anon;
grant execute on function public.respond_wallet_money_request(uuid, text, text) to authenticated;

-- ----------------------------------------------------------------------------
-- RPC: pay_order_with_wallet (Pay an unpaid order directly from Aura Wallet)
-- ----------------------------------------------------------------------------
create or replace function public.pay_order_with_wallet(
  p_order_id uuid,
  p_pin text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid;
  v_order record;
  v_wallet public.wallets;
  v_new_bal numeric(12, 2);
begin
  v_uid := auth.uid();
  if v_uid is null then
    raise exception 'Authentication required.';
  end if;

  select * into v_order
  from public.orders
  where id = p_order_id and user_id = v_uid
  for update;

  if not found then
    raise exception 'Order not found.';
  end if;

  if v_order.status in ('cancelled', 'refunded') then
    raise exception 'Cannot pay a % order.', v_order.status;
  end if;

  if v_order.payment_status = 'paid' then
    raise exception 'Order % is already paid.', v_order.order_number;
  end if;

  select * into v_wallet from public.wallets where user_id = v_uid for update;
  if not found then
    raise exception 'Aura Wallet not initialized.';
  end if;

  if v_wallet.is_frozen then
    raise exception 'Your wallet is currently frozen.';
  end if;

  perform public._verify_wallet_pin_internal(v_wallet.id, p_pin);

  if v_wallet.balance < v_order.total_amount then
    raise exception 'Insufficient Aura Wallet balance ($%).', v_wallet.balance;
  end if;

  if v_order.total_amount > 0 then
    v_new_bal := v_wallet.balance - v_order.total_amount;
    update public.wallets set balance = v_new_bal where id = v_wallet.id;

    insert into public.wallet_transactions (
      wallet_id, user_id, tx_type, amount, balance_after, status,
      title, reference_type, reference_id, idempotency_key
    ) values (
      v_wallet.id,
      v_uid,
      'order_payment',
      -v_order.total_amount,
      v_new_bal,
      'completed',
      'Paid Order ' || v_order.order_number,
      'order',
      p_order_id::text,
      'ord:' || p_order_id::text
    );
  else
    v_new_bal := v_wallet.balance;
  end if;

  update public.orders
  set
    payment_method = 'wallet',
    payment_status = 'paid',
    status = case when status = 'pending' then 'confirmed' else status end,
    confirmed_at = coalesce(confirmed_at, now())
  where id = p_order_id;

  update public.payments
  set
    method = 'wallet',
    provider = 'aura_wallet',
    status = 'paid',
    paid_amount = v_order.total_amount,
    paid_currency = 'USD',
    verified_at = now()
  where order_id = p_order_id and status <> 'paid';

  insert into public.notifications (user_id, title, body, type, related_order_id)
  values (
    v_uid,
    'Order ' || v_order.order_number || ' Paid via Wallet',
    '$' || to_char(v_order.total_amount, 'FM999999990.00') || ' paid from Aura Wallet.',
    'payment',
    p_order_id
  );

  return jsonb_build_object(
    'success', true,
    'order_id', p_order_id,
    'balance', v_new_bal
  );
end;
$$;

revoke all on function public.pay_order_with_wallet(uuid, text) from public, anon;
grant execute on function public.pay_order_with_wallet(uuid, text) to authenticated;

-- ----------------------------------------------------------------------------
-- RPC: purchase_wallet_evoucher (Convert Wallet balance into redeemable Gift Voucher)
-- ----------------------------------------------------------------------------
create or replace function public.purchase_wallet_evoucher(
  p_amount_usd numeric,
  p_pin text,
  p_idempotency_key text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid;
  v_wallet public.wallets;
  v_amt numeric(12, 2);
  v_new_bal numeric(12, 2);
  v_code text;
  v_coupon_id uuid;
  v_voucher record;
  v_idem text;
begin
  v_uid := auth.uid();
  if v_uid is null then
    raise exception 'Authentication required.';
  end if;

  v_amt := round(coalesce(p_amount_usd, 0)::numeric, 2);
  if v_amt < 1.00 or v_amt > 500.00 then
    raise exception 'E-Voucher amount must be between $1.00 and $500.00.';
  end if;

  select * into v_wallet from public.wallets where user_id = v_uid for update;
  if not found then
    raise exception 'Aura Wallet not initialized.';
  end if;

  if v_wallet.is_frozen then
    raise exception 'Your wallet is currently frozen.';
  end if;

  perform public._verify_wallet_pin_internal(v_wallet.id, p_pin);

  if v_wallet.balance < v_amt then
    raise exception 'Insufficient Aura Wallet balance ($%).', v_wallet.balance;
  end if;

  v_new_bal := v_wallet.balance - v_amt;
  update public.wallets set balance = v_new_bal where id = v_wallet.id;

  v_code := 'GIFT-' || upper(substring(replace(gen_random_uuid()::text, '-', ''), 1, 8));
  v_idem := coalesce(nullif(trim(coalesce(p_idempotency_key, '')), ''), v_code);

  insert into public.coupons (
    code, description, discount_type, discount_value,
    min_order_amount, max_uses, expires_at, is_active
  ) values (
    v_code,
    'Aura Wallet Gift E-Voucher ($' || to_char(v_amt, 'FM999999990.00') || ')',
    'fixed',
    v_amt,
    0.00,
    1,
    now() + interval '180 days',
    true
  )
  returning id into v_coupon_id;

  insert into public.wallet_vouchers (
    user_id, coupon_id, code, amount_usd, expires_at
  ) values (
    v_uid, v_coupon_id, v_code, v_amt, now() + interval '180 days'
  )
  returning * into v_voucher;

  insert into public.wallet_transactions (
    wallet_id, user_id, tx_type, amount, balance_after, status,
    title, reference_type, reference_id, idempotency_key
  ) values (
    v_wallet.id,
    v_uid,
    'voucher_purchase',
    -v_amt,
    v_new_bal,
    'completed',
    'Purchased E-Voucher (' || v_code || ')',
    'wallet_voucher',
    v_voucher.id::text,
    'evch:' || v_idem
  );

  return to_jsonb(v_voucher);
end;
$$;

revoke all on function public.purchase_wallet_evoucher(numeric, text, text) from public, anon;
grant execute on function public.purchase_wallet_evoucher(numeric, text, text) to authenticated;

-- ----------------------------------------------------------------------------
-- Helper RPC: set_default_wallet_card
-- ----------------------------------------------------------------------------
create or replace function public.set_default_wallet_card(p_card_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid;
begin
  v_uid := auth.uid();
  if v_uid is null then
    raise exception 'Authentication required.';
  end if;

  update public.wallet_cards set is_default = false where user_id = v_uid;
  update public.wallet_cards set is_default = true where id = p_card_id and user_id = v_uid;
end;
$$;

revoke all on function public.set_default_wallet_card(uuid) from public, anon;
grant execute on function public.set_default_wallet_card(uuid) to authenticated;
