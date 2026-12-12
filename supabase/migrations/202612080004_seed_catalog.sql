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
