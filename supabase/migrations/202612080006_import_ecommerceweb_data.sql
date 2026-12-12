-- Migration 0006: Full Import of ecommerceweb SQL Dataset (Converted to PostgreSQL)
-- Imports: 29 colors, 47 sizes, 245 countries, 3-level category tree (top/mid/end),
-- 20 products (p_id 83..102), product colors, product sizes, product images,
-- 5 FAQs, 6 store services, and 3 home banners.
-- Note: Legacy MD5 password tables (tbl_customer, tbl_user) and test secret keys are
-- intentionally excluded for security; accounts are managed by Supabase Auth.

-- ---------------------------------------------------------------------------
-- 1. COLORS (29 rows)
-- ---------------------------------------------------------------------------
insert into public.colors (id, name) values
  (1, 'Red'), (2, 'Black'), (3, 'Blue'), (4, 'Yellow'), (5, 'Green'),
  (6, 'White'), (7, 'Orange'), (8, 'Brown'), (9, 'Tan'), (10, 'Pink'),
  (11, 'Mixed'), (12, 'Lightblue'), (13, 'Violet'), (14, 'Light Purple'), (15, 'Salmon'),
  (16, 'Gold'), (17, 'Gray'), (18, 'Ash'), (19, 'Maroon'), (20, 'Silver'),
  (21, 'Dark Clay'), (22, 'Cognac'), (23, 'Coffee'), (24, 'Charcoal'), (25, 'Navy'),
  (26, 'Fuchsia'), (27, 'Olive'), (28, 'Burgundy'), (29, 'Midnight Blue')
on conflict (id) do update set name = excluded.name;

-- ---------------------------------------------------------------------------
-- 2. SIZES (47 rows)
-- ---------------------------------------------------------------------------
insert into public.sizes (id, name) values
  (1, 'XS'), (2, 'S'), (3, 'M'), (4, 'L'), (5, 'XL'),
  (6, 'XXL'), (7, '3XL'), (8, '31'), (9, '32'), (10, '33'),
  (11, '34'), (12, '35'), (13, '36'), (14, '37'), (15, '38'),
  (16, '39'), (17, '40'), (18, '41'), (19, '42'), (20, '43'),
  (21, '44'), (22, '45'), (23, '46'), (24, '47'), (25, '48'),
  (26, 'Free Size'), (27, 'One Size for All'), (28, '10'), (29, '12 Months'), (30, '2T'),
  (31, '3T'), (32, '4T'), (33, '5T'), (34, '6 Years'), (35, '7 Years'),
  (36, '8 Years'), (37, '10 Years'), (38, '12 Years'), (39, '14 Years'), (40, '256 GB'),
  (41, '128 GB'), (42, '14 Plus'), (43, '16 Plus'), (44, '18 Plus'), (45, '20 Plus'),
  (46, '22 Plus'), (47, '24 Plus')
on conflict (id) do update set name = excluded.name;

-- ---------------------------------------------------------------------------
-- 3. COUNTRIES (245 rows)
-- ---------------------------------------------------------------------------
insert into public.countries (id, name) values
  (1, 'Afghanistan'), (2, 'Albania'), (3, 'Algeria'), (4, 'American Samoa'), (5, 'Andorra'),
  (6, 'Angola'), (7, 'Anguilla'), (8, 'Antarctica'), (9, 'Antigua and Barbuda'), (10, 'Argentina'),
  (11, 'Armenia'), (12, 'Aruba'), (13, 'Australia'), (14, 'Austria'), (15, 'Azerbaijan'),
  (16, 'Bahamas'), (17, 'Bahrain'), (18, 'Bangladesh'), (19, 'Barbados'), (20, 'Belarus'),
  (21, 'Belgium'), (22, 'Belize'), (23, 'Benin'), (24, 'Bermuda'), (25, 'Bhutan'),
  (26, 'Bolivia'), (27, 'Bosnia and Herzegovina'), (28, 'Botswana'), (29, 'Bouvet Island'), (30, 'Brazil'),
  (31, 'British Indian Ocean Territory'), (32, 'Brunei Darussalam'), (33, 'Bulgaria'), (34, 'Burkina Faso'), (35, 'Burundi'),
  (36, 'Cambodia'), (37, 'Cameroon'), (38, 'Canada'), (39, 'Cape Verde'), (40, 'Cayman Islands'),
  (41, 'Central African Republic'), (42, 'Chad'), (43, 'Chile'), (44, 'China'), (45, 'Christmas Island'),
  (46, 'Cocos (Keeling) Islands'), (47, 'Colombia'), (48, 'Comoros'), (49, 'Congo'), (50, 'Cook Islands'),
  (51, 'Costa Rica'), (52, 'Croatia (Hrvatska)'), (53, 'Cuba'), (54, 'Cyprus'), (55, 'Czech Republic'),
  (56, 'Denmark'), (57, 'Djibouti'), (58, 'Dominica'), (59, 'Dominican Republic'), (60, 'East Timor'),
  (61, 'Ecuador'), (62, 'Egypt'), (63, 'El Salvador'), (64, 'Equatorial Guinea'), (65, 'Eritrea'),
  (66, 'Estonia'), (67, 'Ethiopia'), (68, 'Falkland Islands (Malvinas)'), (69, 'Faroe Islands'), (70, 'Fiji'),
  (71, 'Finland'), (72, 'France'), (73, 'France, Metropolitan'), (74, 'French Guiana'), (75, 'French Polynesia'),
  (76, 'French Southern Territories'), (77, 'Gabon'), (78, 'Gambia'), (79, 'Georgia'), (80, 'Germany'),
  (81, 'Ghana'), (82, 'Gibraltar'), (83, 'Guernsey'), (84, 'Greece'), (85, 'Greenland'),
  (86, 'Grenada'), (87, 'Guadeloupe'), (88, 'Guam'), (89, 'Guatemala'), (90, 'Guinea'),
  (91, 'Guinea-Bissau'), (92, 'Guyana'), (93, 'Haiti'), (94, 'Heard and Mc Donald Islands'), (95, 'Honduras'),
  (96, 'Hong Kong'), (97, 'Hungary'), (98, 'Iceland'), (99, 'India'), (100, 'Isle of Man'),
  (101, 'Indonesia'), (102, 'Iran (Islamic Republic of)'), (103, 'Iraq'), (104, 'Ireland'), (105, 'Israel'),
  (106, 'Italy'), (107, 'Ivory Coast'), (108, 'Jersey'), (109, 'Jamaica'), (110, 'Japan'),
  (111, 'Jordan'), (112, 'Kazakhstan'), (113, 'Kenya'), (114, 'Kiribati'), (115, 'Korea, Democratic People''s Republic of'),
  (116, 'Korea, Republic of'), (117, 'Kosovo'), (118, 'Kuwait'), (119, 'Kyrgyzstan'), (120, 'Lao People''s Democratic Republic'),
  (121, 'Latvia'), (122, 'Lebanon'), (123, 'Lesotho'), (124, 'Liberia'), (125, 'Libyan Arab Jamahiriya'),
  (126, 'Liechtenstein'), (127, 'Lithuania'), (128, 'Luxembourg'), (129, 'Macau'), (130, 'Macedonia'),
  (131, 'Madagascar'), (132, 'Malawi'), (133, 'Malaysia'), (134, 'Maldives'), (135, 'Mali'),
  (136, 'Malta'), (137, 'Marshall Islands'), (138, 'Martinique'), (139, 'Mauritania'), (140, 'Mauritius'),
  (141, 'Mayotte'), (142, 'Mexico'), (143, 'Micronesia, Federated States of'), (144, 'Moldova, Republic of'), (145, 'Monaco'),
  (146, 'Mongolia'), (147, 'Montenegro'), (148, 'Montserrat'), (149, 'Morocco'), (150, 'Mozambique'),
  (151, 'Myanmar'), (152, 'Namibia'), (153, 'Nauru'), (154, 'Nepal'), (155, 'Netherlands'),
  (156, 'Netherlands Antilles'), (157, 'New Caledonia'), (158, 'New Zealand'), (159, 'Nicaragua'), (160, 'Niger'),
  (161, 'Nigeria'), (162, 'Niue'), (163, 'Norfolk Island'), (164, 'Northern Mariana Islands'), (165, 'Norway'),
  (166, 'Oman'), (167, 'Pakistan'), (168, 'Palau'), (169, 'Palestine'), (170, 'Panama'),
  (171, 'Papua New Guinea'), (172, 'Paraguay'), (173, 'Peru'), (174, 'Philippines'), (175, 'Pitcairn'),
  (176, 'Poland'), (177, 'Portugal'), (178, 'Puerto Rico'), (179, 'Qatar'), (180, 'Reunion'),
  (181, 'Romania'), (182, 'Russian Federation'), (183, 'Rwanda'), (184, 'Saint Kitts and Nevis'), (185, 'Saint Lucia'),
  (186, 'Saint Vincent and the Grenadines'), (187, 'Samoa'), (188, 'San Marino'), (189, 'Sao Tome and Principe'), (190, 'Saudi Arabia'),
  (191, 'Senegal'), (192, 'Serbia'), (193, 'Seychelles'), (194, 'Sierra Leone'), (195, 'Singapore'),
  (196, 'Slovakia'), (197, 'Slovenia'), (198, 'Solomon Islands'), (199, 'Somalia'), (200, 'South Africa'),
  (201, 'South Georgia South Sandwich Islands'), (202, 'Spain'), (203, 'Sri Lanka'), (204, 'St. Helena'), (205, 'St. Pierre and Miquelon'),
  (206, 'Sudan'), (207, 'Suriname'), (208, 'Svalbard and Jan Mayen Islands'), (209, 'Swaziland'), (210, 'Sweden'),
  (211, 'Switzerland'), (212, 'Syrian Arab Republic'), (213, 'Taiwan'), (214, 'Tajikistan'), (215, 'Tanzania, United Republic of'),
  (216, 'Thailand'), (217, 'Togo'), (218, 'Tokelau'), (219, 'Tonga'), (220, 'Trinidad and Tobago'),
  (221, 'Tunisia'), (222, 'Turkey'), (223, 'Turkmenistan'), (224, 'Turks and Caicos Islands'), (225, 'Tuvalu'),
  (226, 'Uganda'), (227, 'Ukraine'), (228, 'United Arab Emirates'), (229, 'United Kingdom'), (230, 'United States'),
  (231, 'United States minor outlying islands'), (232, 'Uruguay'), (233, 'Uzbekistan'), (234, 'Vanuatu'), (235, 'Vatican City State'),
  (236, 'Venezuela'), (237, 'Vietnam'), (238, 'Virgin Islands (British)'), (239, 'Virgin Islands (U.S.)'), (240, 'Wallis and Futuna Islands'),
  (241, 'Western Sahara'), (242, 'Yemen'), (243, 'Zaire'), (244, 'Zambia'), (245, 'Zimbabwe')
on conflict (id) do update set name = excluded.name;

-- ---------------------------------------------------------------------------
-- 4. CATEGORIES (Top -> Mid -> End Category Tree)
-- ---------------------------------------------------------------------------
-- Top Categories (tcat_id 1..5)
insert into public.categories (id, name, slug, description, icon_name, parent_id, sort_order, is_active) values
  ('10000000-0000-4000-8000-000000000001', 'Men', 'legacy-men', 'Men clothing, shoes, and accessories', 'checkroom', null, 1, true),
  ('10000000-0000-4000-8000-000000000002', 'Women', 'legacy-women', 'Women clothing, beauty, shoes, and accessories', 'checkroom', null, 2, true),
  ('10000000-0000-4000-8000-000000000003', 'Kids', 'legacy-kids', 'Kids apparel, footwear, and accessories', 'child_care', null, 3, true),
  ('10000000-0000-4000-8000-000000000004', 'Electronics & Tech', 'legacy-electronics', 'Electronic devices, audio, computers, and VR', 'devices', null, 4, true),
  ('10000000-0000-4000-8000-000000000005', 'Health and Household', 'legacy-health-household', 'Medical supplies, household, and daily care', 'health_and_safety', null, 5, true)
on conflict (id) do nothing;

-- Mid Categories (mcat_id)
insert into public.categories (id, name, slug, parent_id, sort_order, is_active) values
  ('10000000-0000-4000-8000-000000000101', 'Men Accessories', 'mcat-1-men-accessories', '10000000-0000-4000-8000-000000000001', 10, true),
  ('10000000-0000-4000-8000-000000000102', 'Men''s Shoes', 'mcat-2-mens-shoes', '10000000-0000-4000-8000-000000000001', 11, true),
  ('10000000-0000-4000-8000-000000000103', 'Beauty Products', 'mcat-3-beauty-products', '10000000-0000-4000-8000-000000000002', 12, true),
  ('10000000-0000-4000-8000-000000000104', 'Women Accessories', 'mcat-4-women-accessories', '10000000-0000-4000-8000-000000000002', 13, true),
  ('10000000-0000-4000-8000-000000000106', 'Women Shoes', 'mcat-6-women-shoes', '10000000-0000-4000-8000-000000000002', 14, true),
  ('10000000-0000-4000-8000-000000000107', 'Women Clothing', 'mcat-7-women-clothing', '10000000-0000-4000-8000-000000000002', 15, true),
  ('10000000-0000-4000-8000-000000000108', 'Men Bottoms', 'mcat-8-men-bottoms', '10000000-0000-4000-8000-000000000001', 16, true),
  ('10000000-0000-4000-8000-000000000109', 'Men T-shirts & Shirts', 'mcat-9-men-tshirts-shirts', '10000000-0000-4000-8000-000000000001', 17, true),
  ('10000000-0000-4000-8000-000000000110', 'Kids Clothing', 'mcat-10-kids-clothing', '10000000-0000-4000-8000-000000000003', 18, true),
  ('10000000-0000-4000-8000-000000000111', 'Kids Shoes', 'mcat-11-kids-shoes', '10000000-0000-4000-8000-000000000003', 19, true),
  ('10000000-0000-4000-8000-000000000112', 'Kids Accessories', 'mcat-12-kids-accessories', '10000000-0000-4000-8000-000000000003', 20, true),
  ('10000000-0000-4000-8000-000000000114', 'Electronic Items', 'mcat-14-electronic-items', '10000000-0000-4000-8000-000000000004', 21, true),
  ('10000000-0000-4000-8000-000000000115', 'Computers', 'mcat-15-computers', '10000000-0000-4000-8000-000000000004', 22, true),
  ('10000000-0000-4000-8000-000000000116', 'Health', 'mcat-16-health', '10000000-0000-4000-8000-000000000005', 23, true),
  ('10000000-0000-4000-8000-000000000117', 'Household', 'mcat-17-household', '10000000-0000-4000-8000-000000000005', 24, true)
on conflict (id) do nothing;

-- Key End Categories referenced by products (plus full end category tree)
insert into public.categories (id, name, slug, parent_id, sort_order, is_active) values
  ('10000000-0000-4000-8000-000000001003', 'Men Watches', 'ecat-3-watches', '10000000-0000-4000-8000-000000000101', 30, true),
  ('10000000-0000-4000-8000-000000001014', 'Hoodies', 'ecat-14-hoodies', '10000000-0000-4000-8000-000000000107', 31, true),
  ('10000000-0000-4000-8000-000000001015', 'Coats & Jackets', 'ecat-15-coats-jackets', '10000000-0000-4000-8000-000000000107', 32, true),
  ('10000000-0000-4000-8000-000000001018', 'Joggers', 'ecat-18-joggers', '10000000-0000-4000-8000-000000000108', 33, true),
  ('10000000-0000-4000-8000-000000001020', 'Men T-shirts', 'ecat-20-tshirts', '10000000-0000-4000-8000-000000000109', 34, true),
  ('10000000-0000-4000-8000-000000001021', 'Casual Shirts', 'ecat-21-casual-shirts', '10000000-0000-4000-8000-000000000109', 35, true),
  ('10000000-0000-4000-8000-000000001025', 'Casual Shoes', 'ecat-25-casual-shoes', '10000000-0000-4000-8000-000000000102', 36, true),
  ('10000000-0000-4000-8000-000000001026', 'Kids Boys Clothing', 'ecat-26-boys', '10000000-0000-4000-8000-000000000110', 37, true),
  ('10000000-0000-4000-8000-000000001032', 'Dresses', 'ecat-32-dresses', '10000000-0000-4000-8000-000000000107', 38, true),
  ('10000000-0000-4000-8000-000000001042', 'Jewellery', 'ecat-42-jewellery', '10000000-0000-4000-8000-000000000104', 39, true),
  ('10000000-0000-4000-8000-000000001060', 'Bags', 'ecat-60-bags', '10000000-0000-4000-8000-000000000104', 40, true),
  ('10000000-0000-4000-8000-000000001061', 'Cell Phone and Accessories', 'ecat-61-cell-phone-accessories', '10000000-0000-4000-8000-000000000114', 41, true),
  ('10000000-0000-4000-8000-000000001062', 'Headphones', 'ecat-62-headphones', '10000000-0000-4000-8000-000000000114', 42, true),
  ('10000000-0000-4000-8000-000000001071', 'External Components', 'ecat-71-external-components', '10000000-0000-4000-8000-000000000115', 43, true),
  ('10000000-0000-4000-8000-000000001073', 'Medical Supplies and Equipment', 'ecat-73-medical-supplies', '10000000-0000-4000-8000-000000000116', 44, true)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- 5. ALL 20 PRODUCTS FROM tbl_product (p_id 83..102)
-- ---------------------------------------------------------------------------
insert into public.products (
  id, category_id, name, slug, sku, brand, description, price, compare_at_price,
  stock_quantity, low_stock_threshold, is_active, is_featured, view_count, sales_count, tags
) values
  (
    '20000000-0000-4000-8000-000000000083',
    '10000000-0000-4000-8000-000000001021',
    'Men''s Ultra Cotton T-Shirt, Multipack',
    'mens-ultra-cotton-t-shirt-multipack',
    'LEGACY-83',
    'Gildan',
    'Style 20020-Multipack. Solids: 100% Cotton; Sport Grey & Antique Heather: 90% Cotton, 10% Polyester. Pull-on closure, machine wash, double-stitched hems, and tear-away tag. 15 to 30-day return window.',
    19.00, 26.00, 77, 10, true, false, 3, 1, array['men', 'tshirt', 'cotton']
  ),
  (
    '20000000-0000-4000-8000-000000000084',
    '10000000-0000-4000-8000-000000001032',
    'Loose-fit One-Shoulder Cutout Rib Knit Maxi Dress',
    'loose-fit-one-shoulder-cutout-rib-knit-maxi-dress',
    'LEGACY-84',
    'The Drop',
    '86% Tencel, 14% Elastane. This maxi dress measures 48"/122 cm long with a loose-fit silhouette designed for comfort and a subtle twist cutout.',
    39.00, 51.00, 26, 5, true, true, 13, 0, array['women', 'dress', 'maxi']
  ),
  (
    '20000000-0000-4000-8000-000000000085',
    '10000000-0000-4000-8000-000000001025',
    'Men''s Soft Classic Sneaker',
    'mens-soft-classic-sneaker',
    'LEGACY-85',
    'ECCO',
    'Brings a formal leather finish to a laidback silhouette with textile lining, molded removable insole, and lightweight cushioned sole.',
    91.00, 110.00, 32, 5, true, false, 5, 0, array['men', 'sneakers', 'shoes']
  ),
  (
    '20000000-0000-4000-8000-000000000086',
    '10000000-0000-4000-8000-000000001003',
    'Amazfit GTS 3 Smart Watch for Android iPhone',
    'amazfit-gts-3-smart-watch',
    'LEGACY-86',
    'Amazfit',
    'Alexa built-in GPS fitness smartwatch with 150+ sports modes, 1.75" Ultra HD AMOLED display, 12-day battery life, 5 ATM water resistance, and BioTracker PPG 3.0 heart-rate & blood-oxygen monitoring.',
    179.00, 199.00, 32, 5, true, true, 9, 0, array['smartwatch', 'fitness', 'watch']
  ),
  (
    '20000000-0000-4000-8000-000000000087',
    '10000000-0000-4000-8000-000000001026',
    'Truck Boys Pajamas Toddler Sleepwear Clothes',
    'truck-boys-pajamas-toddler-sleepwear',
    'LEGACY-87',
    'KidsCo',
    '100% natural cotton T-shirt and pants pajama set for kids sizes 1Y-14Y. Breathable, soft, and easy machine wash.',
    37.00, 59.00, 68, 8, true, false, 2, 0, array['kids', 'pajamas', 'cotton']
  ),
  (
    '20000000-0000-4000-8000-000000000088',
    '10000000-0000-4000-8000-000000001021',
    'Under Armour Men''s Sportstyle Left Chest Short Sleeve T-shirt',
    'under-armour-mens-sportstyle-tshirt',
    'LEGACY-88',
    'Under Armour',
    'Loose fuller cut for complete comfort. Super-soft cotton-blend fabric provides all-day comfort for training or casual wear.',
    83.00, 108.00, 59, 8, true, false, 4, 0, array['men', 'sportswear', 'under armour']
  ),
  (
    '20000000-0000-4000-8000-000000000089',
    '10000000-0000-4000-8000-000000001018',
    'Men''s Fleece Jogger Pant',
    'mens-fleece-jogger-pant',
    'LEGACY-89',
    'Amazon Essentials',
    'Relaxed leg, elastic drawstring waistband, elastic cuffs at ankle, and on-seam side pockets for lounge-ready comfort.',
    37.00, 58.00, 110, 10, true, false, 1, 0, array['men', 'joggers', 'fleece']
  ),
  (
    '20000000-0000-4000-8000-000000000090',
    '10000000-0000-4000-8000-000000001014',
    'Women''s Thin Cotton Zip Up Hoodie Jacket',
    'womens-thin-cotton-zip-up-hoodie-jacket',
    'LEGACY-90',
    'ActiveFit',
    'Casual & comfy thin cotton full zip-up hoodie with pockets, uniquely lightweight design ideal for year-round layering.',
    32.00, 43.00, 64, 8, true, false, 4, 0, array['women', 'hoodie', 'cotton']
  ),
  (
    '20000000-0000-4000-8000-000000000091',
    '10000000-0000-4000-8000-000000001014',
    'Women''s Oversized Fleece Hoodie',
    'womens-oversized-fleece-hoodie',
    'LEGACY-91',
    'NordStyle',
    'Oversized silhouette for maximum comfort and quality layering. Soft and warm fleece for everyday wearability.',
    56.00, 68.00, 41, 6, true, false, 3, 0, array['women', 'hoodie', 'fleece']
  ),
  (
    '20000000-0000-4000-8000-000000000092',
    '10000000-0000-4000-8000-000000001060',
    'Travelpro Laptop Carry-on Travel Tote Bag',
    'travelpro-laptop-carry-on-travel-tote-bag',
    'LEGACY-92',
    'Travelpro',
    'Padded laptop (up to 14") and tablet sleeves, DuraGuard water-resistant polyester, magnetic quick-access front pocket, and rear luggage strap.',
    91.00, 110.00, 29, 5, true, false, 13, 1, array['bag', 'travel', 'laptop']
  ),
  (
    '20000000-0000-4000-8000-000000000093',
    '10000000-0000-4000-8000-000000001042',
    'Gold Plated Leopard Print Crystal Big Round Hoop Earrings',
    'gold-plated-crystal-hoop-earrings',
    'LEGACY-93',
    'LuxeGem',
    '18k gold-filled hoop earrings (2-inch diameter, 6mm width) accented with sparkling cubic zirconia stones.',
    25.00, 32.00, 165, 10, true, false, 1, 0, array['jewellery', 'earrings', 'gold']
  ),
  (
    '20000000-0000-4000-8000-000000000094',
    '10000000-0000-4000-8000-000000001071',
    'WD 5TB Elements Portable External Hard Drive HDD',
    'wd-5tb-elements-portable-external-hard-drive',
    'LEGACY-94',
    'Western Digital',
    '5TB high-capacity portable storage with fast USB 3.0 and USB 2.0 compatibility for PC, Mac, PS4, and Xbox.',
    149.00, 160.00, 46, 6, true, false, 6, 1, array['storage', 'hdd', 'usb3']
  ),
  (
    '20000000-0000-4000-8000-000000000095',
    '10000000-0000-4000-8000-000000001062',
    'Bose QuietComfort 45 Bluetooth Wireless Headphones',
    'bose-quietcomfort-45-bluetooth-headphones',
    'LEGACY-95',
    'Bose',
    'Iconic noise-cancelling Bluetooth headphones with Quiet and Aware modes, TriPort acoustic architecture, USB-C charging, and up to 24-hour battery life.',
    279.00, 329.00, 52, 6, true, true, 12, 1, array['audio', 'headphones', 'bose', 'anc']
  ),
  (
    '20000000-0000-4000-8000-000000000096',
    '10000000-0000-4000-8000-000000001020',
    'Men''s Loose Fit Heavyweight Long-Sleeve Pocket T-Shirt',
    'carhartt-mens-heavyweight-long-sleeve-pocket-tshirt',
    'LEGACY-96',
    'Carhartt',
    'Heavyweight 100% cotton jersey long-sleeve t-shirt with rib-knit crewneck and cuffs, left-chest pocket, and roomy loose fit.',
    23.00, 29.00, 102, 10, true, true, 12, 0, array['men', 'carhartt', 'longsleeve']
  ),
  (
    '20000000-0000-4000-8000-000000000097',
    '10000000-0000-4000-8000-000000001032',
    'Women''s Tea Length Dress with Rosette Detail (Petite & Regular)',
    'womens-tea-length-dress-rosette-detail',
    'LEGACY-97',
    'Joanna Chen',
    'Short-sleeve v-neck midi dress featuring solid stretch top, soutache sequin skirt, tie belt, and center back zip.',
    67.00, 87.00, 53, 6, true, true, 13, 0, array['women', 'dress', 'evening']
  ),
  (
    '20000000-0000-4000-8000-000000000098',
    '10000000-0000-4000-8000-000000001015',
    'Women''s Fuzzy Fleece Lapel Open Front Long Cardigan Coat',
    'womens-fuzzy-fleece-lapel-cardigan-coat',
    'LEGACY-98',
    'WarmWear',
    '85% Polyester, 15% Spandex. Knee-length open-front fuzzy faux-fur lapel coat suitable for casual or formal autumn and winter layering.',
    43.00, 52.00, 41, 6, true, true, 2, 0, array['women', 'coat', 'fleece']
  ),
  (
    '20000000-0000-4000-8000-000000000099',
    '10000000-0000-4000-8000-000000001061',
    'Oculus Quest 2 - Advanced All-In-One Virtual Reality Headset',
    'oculus-quest-2-all-in-one-vr-headset',
    'LEGACY-99',
    'Meta Oculus',
    'All-in-one wireless VR headset with blazing-fast processor, high-resolution display, Touch controllers, 3D positional audio, and optional PC VR Link support.',
    495.00, 512.00, 46, 5, true, true, 8, 0, array['vr', 'gaming', 'electronics']
  ),
  (
    '20000000-0000-4000-8000-000000000100',
    '10000000-0000-4000-8000-000000001018',
    'Men''s Long Cuffed Jogger Yoga Sweat Pant',
    'mens-long-cuffed-jogger-yoga-sweat-pant',
    'LEGACY-100',
    '4-rth',
    'Custom MODAL French-Terry fabric from sustainable Birch wood, 6.5" deep side pockets, and flexible rib-cuffed fit for yoga, gym, or lounging.',
    95.00, 105.00, 78, 8, true, false, 3, 0, array['men', 'yoga', 'joggers']
  ),
  (
    '20000000-0000-4000-8000-000000000101',
    '10000000-0000-4000-8000-000000001073',
    'Digital Infrared Thermometer for Adults and Kids',
    'digital-infrared-thermometer-adults-kids',
    'LEGACY-101',
    'iHealth',
    'No-touch PT3 infrared forehead thermometer with tri-point sensor accuracy, 1-second reading, quiet vibration alert, and extra-large LED screen.',
    70.00, 79.00, 289, 15, true, true, 4, 1, array['health', 'thermometer', 'medical']
  ),
  (
    '20000000-0000-4000-8000-000000000102',
    '10000000-0000-4000-8000-000000001032',
    'Women''s Plus-Size Shirt Dress with Gold Hardware',
    'womens-plus-size-shirt-dress-gold-hardware',
    'LEGACY-102',
    'Calvin Klein',
    'Cap-sleeve shirt dress featuring belted waist with gold-tone hardware accents, split v-neckline, comfortable stretch, and exposed center back zipper.',
    169.00, 190.00, 112, 10, true, true, 11, 0, array['women', 'dress', 'calvin klein']
  )
on conflict (slug) do update set
  name = excluded.name,
  price = excluded.price,
  compare_at_price = excluded.compare_at_price,
  stock_quantity = excluded.stock_quantity,
  is_featured = excluded.is_featured,
  category_id = excluded.category_id;

-- ---------------------------------------------------------------------------
-- 6. PRODUCT IMAGES FOR ALL 20 PRODUCTS
-- ---------------------------------------------------------------------------
insert into public.product_images (id, product_id, storage_path, image_url, alt_text, is_primary, sort_order) values
  ('30000000-0000-4000-8000-000000000083', '20000000-0000-4000-8000-000000000083', 'legacy/product-featured-83.jpg', 'https://images.unsplash.com/photo-1521572163474-6864f9cf17ab?auto=format&fit=crop&w=900&q=80', 'Men Ultra Cotton T-Shirt', true, 0),
  ('30000000-0000-4000-8000-000000000084', '20000000-0000-4000-8000-000000000084', 'legacy/product-featured-84.jpg', 'https://images.unsplash.com/photo-1595777457583-95e059d581b8?auto=format&fit=crop&w=900&q=80', 'One-Shoulder Rib Knit Maxi Dress', true, 0),
  ('30000000-0000-4000-8000-000000000085', '20000000-0000-4000-8000-000000000085', 'legacy/product-featured-85.jpg', 'https://images.unsplash.com/photo-1549298916-b41d501d3772?auto=format&fit=crop&w=900&q=80', 'Men Soft Classic Sneaker', true, 0),
  ('30000000-0000-4000-8000-000000000086', '20000000-0000-4000-8000-000000000086', 'legacy/product-featured-86.jpg', 'https://images.unsplash.com/photo-1523275335684-37898b6baf30?auto=format&fit=crop&w=900&q=80', 'Amazfit GTS 3 Smart Watch', true, 0),
  ('30000000-0000-4000-8000-000000000087', '20000000-0000-4000-8000-000000000087', 'legacy/product-featured-87.jpg', 'https://images.unsplash.com/photo-1519238263530-99bdd11df2ea?auto=format&fit=crop&w=900&q=80', 'Kids Sleepwear Set', true, 0),
  ('30000000-0000-4000-8000-000000000088', '20000000-0000-4000-8000-000000000088', 'legacy/product-featured-88.jpg', 'https://images.unsplash.com/photo-1583743814966-8936f5b7be1a?auto=format&fit=crop&w=900&q=80', 'Under Armour Sportstyle T-Shirt', true, 0),
  ('30000000-0000-4000-8000-000000000089', '20000000-0000-4000-8000-000000000089', 'legacy/product-featured-89.jpg', 'https://images.unsplash.com/photo-1552902865-b72c031ac5ea?auto=format&fit=crop&w=900&q=80', 'Men Fleece Jogger Pant', true, 0),
  ('30000000-0000-4000-8000-000000000090', '20000000-0000-4000-8000-000000000090', 'legacy/product-featured-90.jpg', 'https://images.unsplash.com/photo-1556821840-3a63f95609a7?auto=format&fit=crop&w=900&q=80', 'Women Zip Up Hoodie Jacket', true, 0),
  ('30000000-0000-4000-8000-000000000091', '20000000-0000-4000-8000-000000000091', 'legacy/product-featured-91.jpg', 'https://images.unsplash.com/photo-1515886657613-9f3515b0c78f?auto=format&fit=crop&w=900&q=80', 'Women Oversized Fleece Hoodie', true, 0),
  ('30000000-0000-4000-8000-000000000092', '20000000-0000-4000-8000-000000000092', 'legacy/product-featured-92.jpg', 'https://images.unsplash.com/photo-1548036328-c9fa89d128fa?auto=format&fit=crop&w=900&q=80', 'Travelpro Laptop Carry-on Tote', true, 0),
  ('30000000-0000-4000-8000-000000000093', '20000000-0000-4000-8000-000000000093', 'legacy/product-featured-93.jpg', 'https://images.unsplash.com/photo-1535632066927-ab7c9ab60908?auto=format&fit=crop&w=900&q=80', 'Gold Plated Hoop Earrings', true, 0),
  ('30000000-0000-4000-8000-000000000094', '20000000-0000-4000-8000-000000000094', 'legacy/product-featured-94.jpg', 'https://images.unsplash.com/photo-1531492746076-161ca9bcad58?auto=format&fit=crop&w=900&q=80', 'WD 5TB Portable Hard Drive', true, 0),
  ('30000000-0000-4000-8000-000000000095', '20000000-0000-4000-8000-000000000095', 'legacy/product-featured-95.jpg', 'https://images.unsplash.com/photo-1546435770-a3e426bf472b?auto=format&fit=crop&w=900&q=80', 'Bose QuietComfort 45 Headphones', true, 0),
  ('30000000-0000-4000-8000-000000000096', '20000000-0000-4000-8000-000000000096', 'legacy/product-featured-96.jpg', 'https://images.unsplash.com/photo-1618354691373-d851c5c3a990?auto=format&fit=crop&w=900&q=80', 'Heavyweight Long-Sleeve Pocket T-Shirt', true, 0),
  ('30000000-0000-4000-8000-000000000097', '20000000-0000-4000-8000-000000000097', 'legacy/product-featured-97.jpg', 'https://images.unsplash.com/photo-1572804013309-59a88b7e92f1?auto=format&fit=crop&w=900&q=80', 'Tea Length Dress with Rosette Detail', true, 0),
  ('30000000-0000-4000-8000-000000000098', '20000000-0000-4000-8000-000000000098', 'legacy/product-featured-98.jpg', 'https://images.unsplash.com/photo-1539533018447-63fcce2678e3?auto=format&fit=crop&w=900&q=80', 'Fuzzy Fleece Lapel Cardigan Coat', true, 0),
  ('30000000-0000-4000-8000-000000000099', '20000000-0000-4000-8000-000000000099', 'legacy/product-featured-99.jpg', 'https://images.unsplash.com/photo-1622979135225-d2ba269cf1ac?auto=format&fit=crop&w=900&q=80', 'Oculus Quest 2 VR Headset', true, 0),
  ('30000000-0000-4000-8000-000000000100', '20000000-0000-4000-8000-000000000100', 'legacy/product-featured-100.jpg', 'https://images.unsplash.com/photo-1506629082955-511b1aa562c8?auto=format&fit=crop&w=900&q=80', 'Long Cuffed Jogger Yoga Pant', true, 0),
  ('30000000-0000-4000-8000-000000000101', '20000000-0000-4000-8000-000000000101', 'legacy/product-featured-101.jpg', 'https://images.unsplash.com/photo-1584036561566-baf8f5f1b144?auto=format&fit=crop&w=900&q=80', 'Digital Infrared Thermometer', true, 0),
  ('30000000-0000-4000-8000-000000000102', '20000000-0000-4000-8000-000000000102', 'legacy/product-featured-102.jpg', 'https://images.unsplash.com/photo-1539008835657-9e8e9680c956?auto=format&fit=crop&w=900&q=80', 'Plus-Size Shirt Dress with Gold Hardware', true, 0)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- 7. PRODUCT COLORS & SIZES MAPPING (from tbl_product_color & tbl_product_size)
-- ---------------------------------------------------------------------------
insert into public.product_colors (product_id, color_id) values
  ('20000000-0000-4000-8000-000000000083', 1), ('20000000-0000-4000-8000-000000000083', 2),
  ('20000000-0000-4000-8000-000000000083', 3), ('20000000-0000-4000-8000-000000000083', 4),
  ('20000000-0000-4000-8000-000000000083', 5), ('20000000-0000-4000-8000-000000000083', 6),
  ('20000000-0000-4000-8000-000000000083', 8), ('20000000-0000-4000-8000-000000000083', 14),
  ('20000000-0000-4000-8000-000000000083', 17), ('20000000-0000-4000-8000-000000000083', 18),
  ('20000000-0000-4000-8000-000000000084', 2),
  ('20000000-0000-4000-8000-000000000085', 21), ('20000000-0000-4000-8000-000000000085', 22), ('20000000-0000-4000-8000-000000000085', 23),
  ('20000000-0000-4000-8000-000000000086', 2), ('20000000-0000-4000-8000-000000000086', 6), ('20000000-0000-4000-8000-000000000086', 17),
  ('20000000-0000-4000-8000-000000000087', 3), ('20000000-0000-4000-8000-000000000087', 17),
  ('20000000-0000-4000-8000-000000000088', 2), ('20000000-0000-4000-8000-000000000088', 8), ('20000000-0000-4000-8000-000000000088', 17),
  ('20000000-0000-4000-8000-000000000089', 12),
  ('20000000-0000-4000-8000-000000000090', 2), ('20000000-0000-4000-8000-000000000090', 6), ('20000000-0000-4000-8000-000000000090', 25), ('20000000-0000-4000-8000-000000000090', 27), ('20000000-0000-4000-8000-000000000090', 28),
  ('20000000-0000-4000-8000-000000000091', 27),
  ('20000000-0000-4000-8000-000000000092', 2), ('20000000-0000-4000-8000-000000000092', 29),
  ('20000000-0000-4000-8000-000000000093', 16),
  ('20000000-0000-4000-8000-000000000094', 2),
  ('20000000-0000-4000-8000-000000000095', 2), ('20000000-0000-4000-8000-000000000095', 6),
  ('20000000-0000-4000-8000-000000000096', 5), ('20000000-0000-4000-8000-000000000096', 24),
  ('20000000-0000-4000-8000-000000000097', 25),
  ('20000000-0000-4000-8000-000000000098', 5),
  ('20000000-0000-4000-8000-000000000099', 6),
  ('20000000-0000-4000-8000-000000000100', 14),
  ('20000000-0000-4000-8000-000000000101', 6),
  ('20000000-0000-4000-8000-000000000102', 2)
on conflict (product_id, color_id) do nothing;

insert into public.product_sizes (product_id, size_id) values
  ('20000000-0000-4000-8000-000000000083', 1), ('20000000-0000-4000-8000-000000000083', 2), ('20000000-0000-4000-8000-000000000083', 3), ('20000000-0000-4000-8000-000000000083', 4), ('20000000-0000-4000-8000-000000000083', 5), ('20000000-0000-4000-8000-000000000083', 6), ('20000000-0000-4000-8000-000000000083', 7),
  ('20000000-0000-4000-8000-000000000084', 2), ('20000000-0000-4000-8000-000000000084', 3), ('20000000-0000-4000-8000-000000000084', 4), ('20000000-0000-4000-8000-000000000084', 5), ('20000000-0000-4000-8000-000000000084', 6),
  ('20000000-0000-4000-8000-000000000085', 15), ('20000000-0000-4000-8000-000000000085', 16), ('20000000-0000-4000-8000-000000000085', 17), ('20000000-0000-4000-8000-000000000085', 18), ('20000000-0000-4000-8000-000000000085', 19), ('20000000-0000-4000-8000-000000000085', 20), ('20000000-0000-4000-8000-000000000085', 21), ('20000000-0000-4000-8000-000000000085', 22), ('20000000-0000-4000-8000-000000000085', 23), ('20000000-0000-4000-8000-000000000085', 24), ('20000000-0000-4000-8000-000000000085', 25),
  ('20000000-0000-4000-8000-000000000086', 26),
  ('20000000-0000-4000-8000-000000000087', 29), ('20000000-0000-4000-8000-000000000087', 30), ('20000000-0000-4000-8000-000000000087', 31), ('20000000-0000-4000-8000-000000000087', 32), ('20000000-0000-4000-8000-000000000087', 33), ('20000000-0000-4000-8000-000000000087', 34), ('20000000-0000-4000-8000-000000000087', 35), ('20000000-0000-4000-8000-000000000087', 36), ('20000000-0000-4000-8000-000000000087', 37), ('20000000-0000-4000-8000-000000000087', 38), ('20000000-0000-4000-8000-000000000087', 39),
  ('20000000-0000-4000-8000-000000000088', 3), ('20000000-0000-4000-8000-000000000088', 4), ('20000000-0000-4000-8000-000000000088', 5), ('20000000-0000-4000-8000-000000000088', 6), ('20000000-0000-4000-8000-000000000088', 7),
  ('20000000-0000-4000-8000-000000000089', 3), ('20000000-0000-4000-8000-000000000089', 4), ('20000000-0000-4000-8000-000000000089', 5), ('20000000-0000-4000-8000-000000000089', 6), ('20000000-0000-4000-8000-000000000089', 7),
  ('20000000-0000-4000-8000-000000000090', 1), ('20000000-0000-4000-8000-000000000090', 2), ('20000000-0000-4000-8000-000000000090', 3), ('20000000-0000-4000-8000-000000000090', 4),
  ('20000000-0000-4000-8000-000000000091', 2), ('20000000-0000-4000-8000-000000000091', 3), ('20000000-0000-4000-8000-000000000091', 4), ('20000000-0000-4000-8000-000000000091', 5), ('20000000-0000-4000-8000-000000000091', 6),
  ('20000000-0000-4000-8000-000000000092', 27),
  ('20000000-0000-4000-8000-000000000093', 27),
  ('20000000-0000-4000-8000-000000000094', 33),
  ('20000000-0000-4000-8000-000000000095', 27),
  ('20000000-0000-4000-8000-000000000096', 3), ('20000000-0000-4000-8000-000000000096', 4), ('20000000-0000-4000-8000-000000000096', 5), ('20000000-0000-4000-8000-000000000096', 6), ('20000000-0000-4000-8000-000000000096', 7),
  ('20000000-0000-4000-8000-000000000097', 8), ('20000000-0000-4000-8000-000000000097', 9), ('20000000-0000-4000-8000-000000000097', 10), ('20000000-0000-4000-8000-000000000097', 11), ('20000000-0000-4000-8000-000000000097', 12), ('20000000-0000-4000-8000-000000000097', 13), ('20000000-0000-4000-8000-000000000097', 14), ('20000000-0000-4000-8000-000000000097', 15), ('20000000-0000-4000-8000-000000000097', 16), ('20000000-0000-4000-8000-000000000097', 17), ('20000000-0000-4000-8000-000000000097', 18), ('20000000-0000-4000-8000-000000000097', 19),
  ('20000000-0000-4000-8000-000000000098', 4), ('20000000-0000-4000-8000-000000000098', 5), ('20000000-0000-4000-8000-000000000098', 6), ('20000000-0000-4000-8000-000000000098', 7),
  ('20000000-0000-4000-8000-000000000099', 40), ('20000000-0000-4000-8000-000000000099', 41),
  ('20000000-0000-4000-8000-000000000100', 3), ('20000000-0000-4000-8000-000000000100', 4), ('20000000-0000-4000-8000-000000000100', 5), ('20000000-0000-4000-8000-000000000100', 6),
  ('20000000-0000-4000-8000-000000000101', 27),
  ('20000000-0000-4000-8000-000000000102', 42), ('20000000-0000-4000-8000-000000000102', 43), ('20000000-0000-4000-8000-000000000102', 44), ('20000000-0000-4000-8000-000000000102', 45), ('20000000-0000-4000-8000-000000000102', 46), ('20000000-0000-4000-8000-000000000102', 47)
on conflict (product_id, size_id) do nothing;

-- ---------------------------------------------------------------------------
-- 8. FAQS (5 rows), STORE SERVICES (6 rows) & STORE BANNERS (3 rows)
-- ---------------------------------------------------------------------------
insert into public.faqs (id, title, content, sort_order, is_active) values
  (1, 'How to find an item?', 'Use the keyword search bar at the top of the app, or browse Shop Categories to explore Men, Women, Kids, Electronics, and Health & Household collections.', 1, true),
  (2, 'What is your return policy?', 'You have 15 days to make a return or refund request after your order has been delivered.', 2, true),
  (3, 'I received a defective/damaged item, can I get a refund?', 'Yes. Return the item in its original condition with original packaging intact. Once inspected and verified as defective or damaged, we process a full refund including shipping fees.', 3, true),
  (4, 'When are returns not possible?', 'Returns are not eligible outside the 15-day window, on used or damaged items, missing serial numbers/tags/accessories, or fragile/hygiene items.', 4, true),
  (5, 'What items cannot be returned?', 'Clearance items marked No-Return, underwear, lingerie, socks, swimwear, beauty & fragrances, software, books, and opened consumable items cannot be returned.', 5, true)
on conflict (id) do update set title = excluded.title, content = excluded.content;

insert into public.store_services (id, title, content, icon_name, is_active) values
  (5, 'Easy Returns', 'Return any eligible item within 15 days!', 'assignment_return', true),
  (6, 'Free Shipping', 'Enjoy free standard shipping on orders $100+.', 'local_shipping', true),
  (7, 'Fast Shipping', 'Orders are prepared and shipped within 24 hours.', 'bolt', true),
  (8, 'Satisfaction Guarantee', 'Verified quality across all curated products.', 'verified', true),
  (9, 'Secure Checkout', 'Server-verified totals and protected transactions.', 'lock', true),
  (10, 'Money Back Guarantee', '15-day refund protection on eligible orders.', 'payments', true)
on conflict (id) do update set title = excluded.title, content = excluded.content;

insert into public.store_banners (id, heading, content, button_text, button_url, position, is_active) values
  (1, 'Welcome to AuraStore', 'Shop Online for Latest Men, Women, Kids & Electronics Collections', 'Explore Catalog', '/products', 'Center', true),
  (2, 'Special Seasonal Deals', 'Save on featured headphones, smartwatches, fashion, and travel essentials.', 'Shop Featured', '/products', 'Center', true),
  (3, '24 Hours Customer Support', 'Track every order live and get instant delivery updates.', 'Track Orders', '/orders', 'Right', true)
on conflict (id) do update set heading = excluded.heading, content = excluded.content;
