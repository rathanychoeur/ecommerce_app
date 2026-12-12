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
