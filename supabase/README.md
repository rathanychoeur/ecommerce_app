# Supabase Backend Setup & Deployment Guide

Project Reference: `dgjqjjfjhcfaxzbxvykz`

## 1. Apply Versioned Database Migrations

You can apply the migrations using either the Supabase CLI (recommended) or the Supabase Dashboard SQL Editor.

### Option A: Supabase CLI (via HTTPS Management API)
```powershell
npx --yes supabase login
npx --yes supabase link --project-ref dgjqjjfjhcfaxzbxvykz
npx --yes supabase db push
```

### Option B: Supabase Dashboard SQL Editor (Fastest — Single File)
Open `supabase/ALL_IN_ONE_SETUP.sql` (which combines migrations `0001` through `0010` in exact order), paste its contents into **Supabase Dashboard → SQL Editor**, and click **Run** once.

Or run the ten files in `supabase/migrations/` in exact numeric order:
1. `202612080001_initial_schema.sql` — 15 core tables, constraints, and indexes.
2. `202612080002_triggers_and_functions.sql` — Auth profile trigger, privilege-escalation guard, atomic checkout RPC (`create_order_from_cart`), safe delete, admin RPCs, and smart recommendation engine (`get_recommended_products`).
3. `202612080003_rls_and_storage.sql` — Row Level Security policies on all tables, `product-images` & `avatars` Storage buckets, and Realtime publication.
4. `202612080004_seed_catalog.sql` — Idempotent starter catalog.
5. `202612080005_legacy_catalog_extensions.sql` — Colors, sizes, product variants, countries, FAQs, store services, and hero banners tables + RLS.
6. `202612080006_import_ecommerceweb_data.sql` — Full imported `ecommerceweb` dataset (29 colors, 47 sizes, 245 countries, 3-level category tree, all 20 products `p_id 83..102`, product color/size mappings, 5 FAQs, 6 services, 3 banners).
7. `202612080007_grant_api_roles.sql` — Schema & table privileges for Supabase `anon` and `authenticated` API roles.
8. `202612080008_fix_variant_stock_check.sql` — Aggregate stock validation across multiple product color/size variants during checkout.
9. `202612080009_admin_executive_features.sql` — Coupons, subscribers, shipping rates, coupon-aware server checkout, and executive dashboard stats RPC.
10. `202612080010_enhance_store_banners.sql` — Banner `image_url`, `storage_path`, `sort_order`, and 4 default image sliders.
11. `202612080011_bakong_khqr_fields.sql` — Official NBC Bakong KHQR MD5/transaction hash tracking & USD/KHR checkout support.
12. `202612080012_grant_service_role.sql` — Grants `service_role` full table/sequence privileges for Edge Functions.
13. `202612080013_dynamic_shipping_methods.sql` — Admin-configurable checkout shipping methods (`shipping_methods`) and server-side checkout fee lookup.

## 2. Deploy Edge Functions (Bakong KHQR Generation & Verification)
```powershell
npx --yes supabase functions deploy create-khqr --project-ref dgjqjjfjhcfaxzbxvykz --no-verify-jwt
npx --yes supabase functions deploy verify-payment --project-ref dgjqjjfjhcfaxzbxvykz --no-verify-jwt
```

Set Bakong secrets on Supabase (never commit secrets in source code):
```powershell
npx --yes supabase secrets set --project-ref dgjqjjfjhcfaxzbxvykz BAKONG_ACCOUNT_ID=... BAKONG_MERCHANT_NAME=AuraStore BAKONG_MERCHANT_CITY="Phnom Penh" BAKONG_API_TOKEN=...
```

## 3. Create Your First Administrator User
1. Register a normal user account in the app (all signups default safely to `'customer'`).
2. In the **Supabase SQL Editor** (running as `postgres`), promote that specific account to `'admin'`:
```sql
UPDATE public.profiles
SET role = 'admin'
WHERE email = 'your-admin-email@example.com';
```

## 4. Run Customer App & Admin Web Dashboard
- **Customer App (Mobile / Web)**:
  ```powershell
  flutter run
  ```
- **Admin Web Dashboard**:
  ```powershell
  flutter run -d chrome -t lib/main_admin.dart
  ```
- **Production Builds**:
  ```powershell
  flutter build web --release
  flutter build web --release -t lib/main_admin.dart -o build/web_admin
  flutter build apk --release
  ```
