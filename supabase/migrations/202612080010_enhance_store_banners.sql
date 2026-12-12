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
