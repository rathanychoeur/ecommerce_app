-- Migration 0016: Populate name and avatar from Google OAuth metadata on new sign-ups
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_full_name text;
  v_avatar_url text;
begin
  v_full_name := coalesce(
    nullif(trim(new.raw_user_meta_data ->> 'full_name'), ''),
    nullif(trim(new.raw_user_meta_data ->> 'name'), ''),
    split_part(coalesce(new.email, 'Customer'), '@', 1)
  );

  v_avatar_url := coalesce(
    nullif(trim(new.raw_user_meta_data ->> 'avatar_url'), ''),
    nullif(trim(new.raw_user_meta_data ->> 'picture'), '')
  );

  insert into public.profiles (id, email, full_name, phone, avatar_url, role)
  values (
    new.id,
    coalesce(new.email, ''),
    v_full_name,
    nullif(trim(new.raw_user_meta_data ->> 'phone'), ''),
    v_avatar_url,
    'customer'
  )
  on conflict (id) do update
  set email = excluded.email,
      avatar_url = coalesce(public.profiles.avatar_url, excluded.avatar_url);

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
