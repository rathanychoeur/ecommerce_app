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
