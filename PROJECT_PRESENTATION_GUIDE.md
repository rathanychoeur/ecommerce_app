# AuraStore — E-Commerce Platform Technical Reference & Slide Presentation Guide

> **Prepared from the active codebase (`ecommerce_app`)**  
> **Brand / App Name:** AuraStore (`AuraStore Admin` for web admin console)  
> **Frontend:** Flutter (`Dart ^3.13.7`) — Mobile (Android/iOS), Desktop, & Web  
> **Backend & Infrastructure:** Supabase (PostgreSQL, Auth + Google OAuth, RLS, Storage, Realtime, Deno Edge Functions, `pg_cron` + `pg_net`) + NBC Bakong KHQR Open API  

---

## PART 1: COMPLETE PROJECT TECHNICAL REFERENCE

### 1. Executive Summary
**AuraStore** is a full-stack, cross-platform e-commerce application designed for modern retail in Cambodia and international markets. It pairs a **Gen-Z / Shopee-inspired customer shopping experience** with a **bank-grade digital wallet, NBC Bakong KHQR real-time payments, Aura Coins loyalty economy, AI-powered personalized recommendations**, and a **24-module Admin & Staff RBAC Console** accessible on Web and Mobile.

---

### 2. Tech Stack & Packages (`pubspec.yaml`)

| Layer | Technology / Package | Version | Purpose |
| :--- | :--- | :--- | :--- |
| **UI Framework** | Flutter Material 3 | `Dart ^3.13.7` | Cross-platform customer app & web admin console |
| **State Management** | `flutter_riverpod` | `^3.5.0` | Reactive AsyncNotifiers, auth/session providers, pagination |
| **Navigation & Deep Links** | `go_router` | `^18.2.0` | Declarative routes, role guards, OAuth callback (`ecommerceapp://auth-callback`) |
| **Backend SDK** | `supabase_flutter` | `^2.18.4` | Postgres queries, RPCs, Realtime streams, Auth, Storage, Edge Functions |
| **Charts & Visualization** | `fl_chart` | `^1.3.2` | Revenue & sales analytics charts in Admin Overview & Reports |
| **QR Generation** | `qr_flutter` | `^4.1.0` | Rendering dynamic NBC Bakong KHQR codes for orders & wallet deposits |
| **PDF & File Export** | `pdf`, `printing`, `share_plus`, `path_provider` | `^3.13.1` / `^5.15.1` / `^13.3.1` / `^2.1.6` | Customer PDF invoices, Admin CSV & PDF executive report exports, product sharing |
| **OS Notifications** | `flutter_local_notifications` | `^23.0.4` | Native OS alerts driven by live Supabase Realtime updates |
| **Local Storage & Media** | `shared_preferences`, `image_picker`, `cached_network_image`, `uuid`, `intl` | `^2.5.6` / `^1.2.4` / `^4.1.1` / `^4.6.0` / `^0.20.3` | Guest cart, guest wishlist, theme/currency persistence, image uploads, idempotency |

---

### 3. System Architecture & Dual Entrypoints

AuraStore compiles from one shared codebase into two distinct launch modes:
1. **Customer App (`lib/main.dart`)**: `EcommerceApp(adminEntry: false)` — Mobile/Web shopping app with guest browsing, cart/wishlist, wallet, Bakong KHQR checkout, order tracking, returns, and live support chat.
2. **Dedicated Web/Desktop Admin Console (`lib/main_admin.dart`)**: `EcommerceApp(adminEntry: true)` — Launchable directly with `flutter run -d chrome -t lib/main_admin.dart` or `flutter build web -t lib/main_admin.dart`.

```mermaid
flowchart LR
  User["Customer / Staff App (Flutter)"] -->|"Auth, RLS Queries, Realtime"| Supa["Supabase (Postgres + Auth + Storage)"]
  User -->|"create-khqr / verify-payment / delete-account"| Edge["Supabase Edge Functions (Deno)"]
  Edge -->|"Generate & Verify Dynamic MD5"| Bakong["NBC Bakong Open API"]
  Cron["pg_cron + pg_net (Every 2m / 5m)"] -->|"cleanup_expired_khqr_and_orders & settle-pending-khqr"| Edge
  Supa -->|"Atomic RPCs (Wallet, Orders, Coins, Returns)"| Ledger["Immutable Ledger Tables"]
```

---

### 4. Key Customer Features

#### A. Frictionless Shopping & Guest Mode
- **Guest Cart & Guest Wishlist (No Login Required):** Visitors can add items with size/color variants to cart (`guest_cart_v1`) and tap hearts on wishlist items (`aurastore_guest_wishlist_v1`) stored in `SharedPreferences`.
- **Automatic Cloud Merge on Sign-In:** When a guest logs in (`AuthChangeEvent.signedIn` via Email/Password or Google OAuth), both guest cart items and guest wishlist items automatically merge into Supabase.
- **Shopee-Style Partial Cart Checkout:** Customers can check/uncheck individual cart items or use **Select All**; checkout processes only selected `cart_items` IDs (`p_cart_item_ids`) while keeping unselected items in the cart.
- **Direct "Buy Now":** Checks out a single product/variant cleanly via `BuyNowOrderItem` without disturbing existing cart items.

#### B. Product Discovery, Variants & Social Proof
- **Nested Categories & Infinite Scroll:** Hierarchical parent/child categories, search suggestions, price/stock/sort filters, and `.range(from, to)` paginated infinite scrolling (`paginatedCatalogProvider`).
- **Dynamic Product Variants:** Size/color selectors dynamically resolve per-variant stock (`product_variants.stock_quantity`) and price overrides (`price_override`).
- **Gallery Zoom Lightbox & Sharing:** Pinch-to-zoom multi-image viewer (`InteractiveViewer` + `PageView`) and native product sharing (`share_plus`).
- **AI Personalized Recommendations:** Uses `record_product_view`, `search_history`, and `user_preferences` to rank relevant items (`recommendedProductsProvider`).
- **Flash Sales & Dual Currency:** Live countdown banners and instant switching between **USD (`$`)** and **Cambodian Riel (`KHR / ៛`)** using the admin-configured exchange rate.

#### C. Payments, Aura Wallet & Coins Loyalty
- **Official NBC Bakong KHQR:**
  - Server-side dynamic QR generation (`create-khqr` Edge Function using `store_settings.bakong_account_id` and `bakong_merchant_name`).
  - Unique MD5 tracking, countdown expiry timer, live polling, and server-side verification (`verify-payment`) checking exact amount, currency, receiver account, and unique transaction hash to prevent duplicate settlement.
  - Background `pg_cron` jobs auto-verify pending payments if the customer closes the app (`settle-pending-khqr` every 2 minutes) and expire unpaid orders + restore stock (`cleanup_expired_khqr_and_orders` every 5 minutes).
- **Bank-Grade Customer Wallet (`Aura Wallet`):**
  - Top up via Bakong KHQR or bank transfer, pay for orders, withdraw funds, view immutable `wallet_transactions` history, and receive order refunds directly to wallet.
  - Protected by salted bcrypt 6-digit Wallet PINs isolated in `wallet_secrets` (never exposed to Flutter clients).
  - Admin can clear or reset forgotten user wallet PINs safely.
- **Aura Coins Complete Loyalty Loop:**
  - **Welcome Gift** upon sign-up, **7-Day Escalating Daily Check-In Streaks** (`10` to `40` coins/day via `claim_daily_checkin`), **Anniversary/Festival Campaign Drops**, **Automatic 2% Coin Cashback** when paid orders reach `delivered`, and **+25 Coins** upon submitting a first **Verified Buyer Review**.

#### D. Trust, Post-Purchase & Store Compliance
- **Verified-Buyer Reviews:** Database triggers (`trg_reviews_verify_buyer`) verify the reviewer actually purchased and received the item (`delivered` & `paid`), allow up to 3 uploaded proof photos (`user-uploads` bucket), display a **Verified Buyer** badge, and support **Helpful** voting (`review_helpful_votes`).
- **Order Tracking, Reorder & PDF Invoices:** Live status timeline, one-tap **Buy Again** reorder, and downloadable/printable branded **PDF Invoices** (`ExportHelper.buildOrderInvoicePdf`).
- **Customer Return / Refund Requests:** Customers can request returns/refunds on delivered orders with reason selection, destination preference (`Aura Wallet` or original method), and up to 3 proof photos.
- **Real-Time Support Chat & Tickets:** Order-linked support tickets with real-time messaging (`support_tickets`, `support_messages`) alongside FAQs.
- **Store-Compliant Account Deletion:** Settings screen includes a **Delete Account** workflow requiring `"DELETE"` confirmation, invoking the `delete-account` Edge Function to erase PII/personal tables, cancel pending orders with stock restoration, anonymize financial snapshots, and delete the Supabase Auth account.

---

### 5. Admin & Staff ERP Console (`24` Modules + Granular RBAC)

Access is guarded by **Role-Based Access Control (`admin`, `manager`, `staff`)**:
- **`admin` & `manager` (Super Admin Privileges):** Full console access plus role management, wallet PIN resets, and store configuration (`is_super_admin()`).
- **`staff` (`staff_permissions`):** Sidebar tabs, UI actions, and PostgreSQL RPCs enforce granular permissions (`products`, `inventory`, `orders`, `payments`, `promotions`, `customers`, `support`).

| Group | Modules Included | Key Capabilities |
| :--- | :--- | :--- |
| **Main** | Dashboard Overview | KPIs, revenue summary, quick navigation cards |
| **Catalog & Products** | Products, Categories, Attributes, Inventory, Coupons, Coins & Currency, Reviews | Create/edit products with old/new discount %, low-stock alerts, tags, colors/sizes & per-variant stock/price matrix; parent/child category tree + icons; coupon start/expiry date scheduling; coin drops; review moderation |
| **Sales & Customers** | Reports, Orders, Returns & Support Chat, Payments & KHQR, Customers, Staff & Roles, Audit Log, Notifications, Subscribers | Financial analytics with custom date presets (`fl_chart`), **real `.csv` & `.pdf` downloads**, paginated tables, one-click **Refund to Wallet**, return photo inspection + wallet refund resolution, live staff ticket replies, complete **Admin Audit Log** tracking price/order/refund/role/PIN changes |
| **Store Design** | Sliders, Services, FAQs | Multi-slider carousel with image uploads, button links & start/end date scheduling |
| **Configuration** | Shipping Methods & Rates, Countries, Store & Flash Sale Settings, Admin Profile | Dynamic shipping methods + country-specific rates; global Flash Sale timer; payment method toggles (`COD`, `KHQR`, `Wallet`); Bakong account settings |

---

### 6. Backend Architecture Summary (Database, RPCs & Edge Functions)
- **20 Sequential SQL Migrations** (`supabase/migrations/202612080001` – `202612100020`).
- **5 Deno Edge Functions** (`supabase/functions/`):
  1. `create-khqr`: Generates official dynamic Bakong KHQR payload & MD5 using `store_settings`.
  2. `verify-payment`: Server-side verification against NBC Bakong API for orders & wallet deposits.
  3. `settle-pending-khqr`: Automated `pg_cron` settlement & overdue order/deposit cleanup worker.
  4. `delete-account`: Store-compliant account & PII erasure via Supabase Admin API.
  5. `send-push`: Dispatch endpoint for `user_device_tokens` (FCM-ready).

---

---

## PART 2: SLIDE-BY-SLIDE PRESENTATION BLUEPRINT (14 SLIDES)

Use the structure below directly to build a clean **10–15 minute PowerPoint, Google Slides, or Canva deck**.

---

### Slide 1: Title Slide
- **Title:** AuraStore — Smart Cross-Platform E-Commerce & Digital Payment Ecosystem
- **Subtitle:** Seamless Shopping, NBC Bakong KHQR, Aura Wallet & Real-Time Store Operations
- **Visual:** App logo + 2 side-by-side mockups (Customer Mobile Home Screen + Web Admin Console)
- **Speaker Notes:** Welcome everyone. Today I am presenting AuraStore, a full-stack e-commerce platform built with Flutter and Supabase, tailored for local Cambodian digital payments with Bakong KHQR, a secure digital wallet, loyalty rewards, and a complete 24-module Admin & Staff ERP dashboard.

---

### Slide 2: Problem Statement & Project Goals
- **Headline:** Bridging the Gap Between Local Payments & Modern Mobile Commerce
- **Bullets:**
  - Many local stores rely on manual bank screenshot checks, slow order confirmation, and static QR codes.
  - Customers want Shopee-level UX (guest cart/wishlist, partial checkout, flash deals, live chat) with instant Khmer Riel / USD support.
  - Store owners need automated stock safety, refund protection, staff permission controls, and financial reporting.
- **Visual:** 3 pain-point icons on the left → 3 AuraStore solution badges on the right
- **Speaker Notes:** Small and growing online stores often face manual payment verification bottlenecks and lack inventory-safe checkouts. AuraStore solves this by automating Bakong KHQR verification, isolating wallet money inside server-side ledgers, and giving staff role-based operational tools.

---

### Slide 3: System Architecture & Tech Stack
- **Headline:** Unified Codebase Powered by Flutter & Supabase
- **Bullets:**
  - **Single Codebase, Dual Apps:** Customer App (`main.dart`) + Dedicated Admin Web Console (`main_admin.dart`)
  - **Frontend:** Flutter Material 3, Riverpod state management, GoRouter deep links, `fl_chart`, `pdf` / `printing`
  - **Backend:** Supabase PostgreSQL (20 migrations + RLS), Storage buckets, Realtime streams, 5 Deno Edge Functions, `pg_cron`
  - **External Integration:** NBC Bakong Open API (`create-khqr` & `verify-payment`)
- **Visual:** Clean 3-tier Architecture Diagram (Flutter Client → Supabase Edge/RPCs → Postgres + Bakong API)
- **Speaker Notes:** Both the mobile app and web admin console share models and repositories from one Flutter codebase. All sensitive business logic—stock deduction, pricing, wallet transfers, and Bakong verification—executes strictly on the server via PostgreSQL RPCs and Deno Edge Functions.

---

### Slide 4: Customer Shopping & Conversion UX
- **Headline:** Frictionless Browsing: Built Like Top Global Marketplaces
- **Bullets:**
  - **Shop Without Friction:** Guest Cart & Guest Wishlist saved locally (`SharedPreferences`) and auto-merged when users sign in
  - **Smart Discovery:** Search suggestions, parent/child category tree, AI recommendations, and infinite-scroll pagination
  - **Rich Product Pages:** Per-variant size/color pricing & stock, pinch-to-zoom image lightbox, and one-tap link sharing
  - **Localized Experience:** Live dual-currency toggle (`USD $` ↔ `KHR ៛`) across catalog, cart, and checkout
- **Visual:** 3 mobile screenshots: Home/Flash Sale, Product Details + Variant Picker, Pinch-to-Zoom Lightbox
- **Speaker Notes:** First-time visitors are never blocked by login walls to save favorites or add items to their cart. Once they sign in via Email or Google OAuth, their local wishlist and cart seamlessly merge into the cloud.

---

### Slide 5: Shopee-Style Partial Checkout & Delivery Logic
- **Headline:** Flexible Checkout with Server-Verified Pricing & Country Shipping
- **Bullets:**
  - **Partial Cart Checkout:** Check/uncheck specific cart items or Select All; unselected items stay saved
  - **Direct "Buy Now":** Instant single-item checkout without touching the regular cart
  - **Smart Pricing Engine:** Combines promotional coupons (with start/expiry scheduling), Aura Coins discounts, and country-based shipping rates
  - **Respects Store Toggles:** Dynamically displays only admin-enabled payment methods (`KHQR`, `Wallet`, `COD`)
- **Visual:** 2 screenshots: Cart with Checkboxes + Secure Checkout Summary screen
- **Speaker Notes:** Checkout supports both partial cart selection and Buy Now. The server always recalculates item variant prices, coupon windows, coin conversion, and country-specific shipping fees atomically to prevent client-side price tampering.

---

### Slide 6: Real-Time NBC Bakong KHQR Payment Integration
- **Headline:** Official NBC Dynamic KHQR & Automated Background Settlement
- **Bullets:**
  - **Dynamic Per-Order QR:** Never uses static QR—encodes exact order amount, USD/KHR currency, and unique MD5 hash
  - **Strict Server Validation:** Verifies `responseCode`, `toAccountId`, `currency`, `amount`, and blocks duplicate `txHash` reuse
  - **Real-Time + Background Cron:** Customer screen polls every 5s; if the app is closed, `pg_cron` + `settle-pending-khqr` verifies payments every 2 minutes
  - **Auto Expiry Protection:** Overdue unpaid orders auto-cancel every 5 minutes and release reserved stock
- **Visual:** Screenshot of KHQR Payment Screen + 4-step verification flow diagram (`Order Placed → Scan QR → NBC API Verify → Auto Confirm`)
- **Speaker Notes:** Security is critical here: API tokens remain exclusively in server secrets, and the merchant username ID is kept off the customer UI. Even if a customer closes the app right after scanning, our scheduled cron worker settles the order and notifies them automatically.

---

### Slide 7: Bank-Grade Customer Wallet (`Aura Wallet`)
- **Headline:** Closed-Loop Digital Wallet with Bank-Grade Security
- **Bullets:**
  - **Full Wallet Features:** KHQR top-up, checkout payment, withdrawal requests, transaction history, and instant order refunds
  - **Immutable Append-Only Ledger:** Protected by database triggers blocking direct updates/deletes (`prevent_wallet_ledger_mutation`)
  - **PIN Security Isolation:** 6-digit Wallet PINs hashed with salted `bcrypt` inside an isolated `wallet_secrets` table invisible to clients
  - **Admin PIN Recovery:** Super-admins can safely clear or reset forgotten customer PINs with full audit logging
- **Visual:** Wallet Balance screen + 6-digit PIN Verification Modal + Transaction Ledger snippet
- **Speaker Notes:** Flutter never modifies wallet balances directly. Every deposit, payment, withdrawal hold, and refund executes inside locked PostgreSQL row transactions with idempotency keys to guarantee zero double spending.

---

### Slide 8: Complete Aura Coins Loyalty & Engagement Loop
- **Headline:** Turning Every Interaction Into Customer Retention
- **Bullets:**
  - **Multiple Earning Channels:**
    - Welcome Gift coins on registration
    - 7-Day Escalating Daily Check-In Streak (`+10` to `+40` coins/day)
    - Anniversary & Festival Coin Drops controlled by Admin
    - Automatic **2% Coin Cashback** when paid orders are delivered
    - **+25 Coins** upon submitting a first Verified Buyer Review
  - **Instant Redemption:** Redeem coins at checkout to reduce USD/KHR totals
- **Visual:** Screenshot of Rewards Hub showing Daily Check-In streak cards & Campaign Drops
- **Speaker Notes:** Rather than a one-time promo, Aura Coins create a continuous loyalty loop—check-ins bring daily opens, purchases reward cashback on delivery, and verified reviews reward social proof.

---

### Slide 9: Trust, Post-Purchase & Store Compliance
- **Headline:** End-to-End Post-Order Lifecycle & Store Readiness
- **Bullets:**
  - **Verified-Buyer Reviews:** Database triggers ensure only delivered, paid buyers can review, with up to 3 photos & Helpful voting
  - **Self-Service Returns & Refunds:** Customers submit return forms with reason, refund destination, and proof photos
  - **Live Order Support Chat:** Real-time support tickets linked to specific orders (`support_tickets` + `support_messages`)
  - **PDF Invoices, Reorder & Account Deletion:** One-tap `Buy Again`, branded PDF receipt download, and Google Play / App Store compliant Account Deletion (`delete-account`)
- **Visual:** Screenshots of Order Details (PDF Invoice / Buy Again / Return button), Verified Review badge, and Delete Account confirmation
- **Speaker Notes:** After delivery, customers aren't left stranded. They can download PDF receipts, reorder past purchases, request photo-verified returns, chat live with support staff, or permanently erase their account for full app-store compliance.

---

### Slide 10: Admin ERP & Role-Based Access Control (RBAC)
- **Headline:** 24-Module Web Admin Console with Granular Staff Permissions
- **Bullets:**
  - **Multi-Role Hierarchy:** `admin`, `manager`, and `staff` accounts
  - **Granular Access Filtering:** Staff see only authorized sidebar tabs and can only call permitted backend RPCs (`products`, `inventory`, `orders`, `payments`, `promotions`, `customers`, `support`)
  - **Catalog & Inventory Power:** Discount % calculation (old vs. new price), variant stock/price matrix, low-stock alerts, scheduled banners & coupons
  - **Customer Service Desk:** Dedicated tabs to approve/refund return requests directly to Aura Wallet and reply live to support chats
- **Visual:** Admin Web Dashboard screenshot + Staff Permissions matrix diagram
- **Speaker Notes:** As a store scales, owners shouldn't have to share a single super-admin login. Our RBAC system lets managers assign specific permissions to warehouse or support staff—enforced simultaneously in the Flutter UI and PostgreSQL RLS policies.

---

### Slide 11: Executive Analytics, Real File Exports & Audit Trail
- **Headline:** Data-Driven Insights & Total Accountability
- **Bullets:**
  - **Sales & Financial Reports:** Interactive date presets (`Today`, `7 Days`, `This Month`, `This Year`, `Custom`), revenue trends (`fl_chart`), Top Products, VIP Customers, and Payment Share
  - **Real File Downloads:** Export actual `.csv` spreadsheets and formatted `.pdf` executive reports across Mobile, Desktop, and Web
  - **Admin Audit Log (`admin_audit_logs`):** Automatically records actor identity, timestamp, and before/after diffs for product price/stock edits, order updates, wallet refunds, role changes, and PIN resets
- **Visual:** Screenshots of Sales & Financial Reports dashboard + Admin Audit Log view
- **Speaker Notes:** Store owners get executive-grade visibility alongside compliance—every sensitive action taken by any staff member is permanently recorded in the Audit Log, and financial reports export cleanly to real CSV and PDF files.

---

### Slide 12: Live Security & Database Highlights (Technical Deep Dive)
- **Headline:** Defense-in-Depth Across Client, API & Database
- **Bullets:**
  - **Row-Level Security (RLS)** enabled across all personal and operational tables
  - **Server-Side Authority:** Order totals, coupon eligibility, stock validation, and payment settlement never trust client math
  - **Idempotent Transactions:** UUID idempotency keys prevent duplicate checkouts, deposits, or refunds on flaky mobile networks
  - **Zero Exposed Secrets:** Bakong tokens, cron secrets, and service-role keys reside strictly in Supabase Edge Secrets
- **Visual:** Security shield checklist diagram mapping Flutter → Edge Functions → Postgres RLS
- **Speaker Notes:** This slide summarizes our engineering standards—every financial mutation uses row locks (`FOR UPDATE`), idempotency keys, and immutable audit/ledger tables.

---

### Slide 13: Testing, Quality Verification & Current Status
- **Headline:** Verified Architecture Ready for Production Rollout
- **Bullets:**
  - **Static Analysis:** `flutter analyze` passes with **0 issues**
  - **Automated Testing:** **18/18 unit & widget tests passing** covering validators, currency conversion, RBAC permissions, product variants, guest cart, verified reviews, return requests, coupon/banner scheduling, sales analytics, and wallet PIN modals
  - **Live Cloud Deployment:** All **20 SQL migrations**, **5 Edge Functions**, and **2 `pg_cron` background schedules** deployed and verified on Supabase
- **Visual:** Clean KPI status cards: `0 Analyzer Issues` | `18/18 Tests Passing` | `20 SQL Migrations Live` | `5 Edge Functions Deployed`
- **Speaker Notes:** Every core user flow and edge case—including PostgREST relationship hints, variant stock enforcement, and wallet ledger integrity—has been tested and deployed live.

---

### Slide 14: Live Demo Flow & Future Roadmap (Q&A)
- **Headline:** Platform Walkthrough & Next Steps
- **Suggested 3-Minute Live Demo Script:**
  1. **Guest Experience:** Add item to cart & wishlist without signing in → Toggle USD/KHR → Sign in via Google/Email (show instant cart/wishlist sync)
  2. **Smart Checkout:** Uncheck one item → Select Bakong KHQR (or Aura Wallet with 6-digit PIN) → Show dynamic KHQR screen & real-time confirmation
  3. **Post-Purchase & Loyalty:** Claim Daily Check-In Coins → Open Order Details → Download PDF Invoice
  4. **Admin Console:** Show Sales Report PDF/CSV export, Return & Support tab, and Admin Audit Log
- **Optional Future Enhancements:** Remote Firebase Push (add `google-services.json` + `FCM_SERVER_KEY` to activate `send-push`), international card gateway adapter (Stripe/ABA PayWay).
- **Visual:** QR/App Demo Call-to-Action + "Thank You & Q&A"
- **Speaker Notes:** That concludes our overview of AuraStore. I can now walk through a live demo or answer any questions on the architecture, payment integration, or admin workflows.
