-- Migration 0017: Secure Admin RPC to reset or clear a customer's forgotten Wallet PIN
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
  if not public.is_admin() then
    raise exception 'Admin authorization required.';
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
    delete from public.wallet_secrets
    where wallet_id = v_wallet.id;

    update public.wallets
    set has_pin = false
    where id = v_wallet.id;

    insert into public.notifications (user_id, title, body, type)
    values (
      p_user_id,
      'Wallet PIN Cleared',
      coalesce(
        nullif(trim(p_note), ''),
        'Your forgotten Wallet PIN was cleared by Admin. Open Aura Wallet and tap Set Wallet PIN to choose a new PIN.'
      ),
      'system'
    );

    return jsonb_build_object(
      'user_id', p_user_id,
      'wallet_id', v_wallet.id,
      'has_pin', false,
      'action', 'cleared'
    );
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

  update public.wallets
  set has_pin = true
  where id = v_wallet.id;

  insert into public.notifications (user_id, title, body, type)
  values (
    p_user_id,
    'Wallet PIN Reset by Admin',
    coalesce(
      nullif(trim(p_note), ''),
      'Your Wallet PIN was reset and unlocked by Admin. You can change it anytime in Aura Wallet -> Change PIN.'
    ),
    'system'
  );

  return jsonb_build_object(
    'user_id', p_user_id,
    'wallet_id', v_wallet.id,
    'has_pin', true,
    'action', 'reset'
  );
end;
$$;

revoke all on function public.admin_reset_wallet_pin(uuid, text, boolean, text) from public, anon;
grant execute on function public.admin_reset_wallet_pin(uuid, text, boolean, text) to authenticated;
