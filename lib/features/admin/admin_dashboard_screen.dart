import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../config/env_config.dart';
import '../../core/constants/app_constants.dart';
import '../../models/profile.dart';
import '../../providers/admin_providers.dart';
import '../../providers/auth_providers.dart';
import '../../providers/supabase_providers.dart';
import '../../shared/widgets/app_feedback.dart';
import 'admin_section.dart';
import 'admin_unauthorized_screen.dart';
import 'tabs/admin_categories_tab.dart';
import 'tabs/admin_coins_tab.dart';
import 'tabs/admin_customers_reviews_tab.dart';
import 'tabs/admin_extras_tabs.dart';
import 'tabs/admin_inventory_tab.dart';
import 'tabs/admin_operations_tabs.dart';
import 'tabs/admin_orders_tab.dart';
import 'tabs/admin_overview_tab.dart';
import 'tabs/admin_payments_tab.dart';
import 'tabs/admin_products_tab.dart';
import 'tabs/admin_reports_profile_tab.dart';
import 'tabs/admin_returns_support_audit_tabs.dart';

class AdminDashboardScreen extends ConsumerStatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  ConsumerState<AdminDashboardScreen> createState() =>
      _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends ConsumerState<AdminDashboardScreen> {
  AdminSection _section = AdminSection.dashboard;
  bool _sidebarCollapsed = false;

  static const _groups = [
    (
      'MAIN',
      [
        (AdminSection.dashboard, Icons.dashboard_outlined, 'Dashboard'),
      ],
    ),
    (
      'CATALOG & PRODUCTS',
      [
        (AdminSection.products, Icons.inventory_2_outlined, 'All Products'),
        (AdminSection.categories, Icons.account_tree_outlined, 'Category Tree'),
        (AdminSection.attributes, Icons.palette_outlined, 'Product Attributes'),
        (AdminSection.inventory, Icons.warehouse_outlined, 'Inventory Stock'),
        (AdminSection.coupons, Icons.local_offer_outlined, 'Coupons & Discounts'),
        (AdminSection.coinsAndCurrency, Icons.monetization_on_outlined, 'Coins, Drops & Currency'),
        (AdminSection.reviews, Icons.star_outline, 'Product Reviews'),
      ],
    ),
    (
      'SALES & CUSTOMERS',
      [
        (AdminSection.reports, Icons.analytics_outlined, 'Sales Reports & Analytics'),
        (AdminSection.orders, Icons.receipt_long_outlined, 'Orders'),
        (AdminSection.returnsSupport, Icons.support_agent_outlined, 'Returns & Support Chat'),
        (AdminSection.payments, Icons.payments_outlined, 'Payments & KHQR'),
        (AdminSection.customers, Icons.people_outline, 'Customers'),
        (AdminSection.staffRoles, Icons.manage_accounts_outlined, 'Staff & Roles'),
        (AdminSection.auditLogs, Icons.history_edu_outlined, 'Admin Audit Log'),
        (AdminSection.notifications, Icons.notifications_active_outlined, 'Notifications'),
        (AdminSection.subscribers, Icons.mail_outline, 'Subscribers'),
      ],
    ),
    (
      'STORE DESIGN & CONTENT',
      [
        (AdminSection.sliders, Icons.photo_library_outlined, 'Sliders'),
        (AdminSection.services, Icons.verified_outlined, 'Services'),
        (AdminSection.faqs, Icons.help_outline, 'FAQ'),
      ],
    ),
    (
      'CONFIGURATION',
      [
        (AdminSection.shippingRates, Icons.local_shipping_outlined, 'Shipping Methods & Rates'),
        (AdminSection.countries, Icons.public_outlined, 'Countries'),
        (AdminSection.settings, Icons.tune_outlined, 'Store & Flash Sale Settings'),
        (AdminSection.profile, Icons.admin_panel_settings_outlined, 'Admin Profile'),
      ],
    ),
  ];

  static String? requiredPermission(AdminSection section) {
    return switch (section) {
      AdminSection.dashboard || AdminSection.profile => null,
      AdminSection.products ||
      AdminSection.categories ||
      AdminSection.attributes ||
      AdminSection.reviews =>
        'products',
      AdminSection.inventory => 'inventory',
      AdminSection.coupons ||
      AdminSection.coinsAndCurrency ||
      AdminSection.sliders ||
      AdminSection.services ||
      AdminSection.notifications ||
      AdminSection.subscribers =>
        'promotions',
      AdminSection.faqs => 'support',
      AdminSection.returnsSupport => 'orders',
      AdminSection.orders ||
      AdminSection.reports ||
      AdminSection.shippingRates ||
      AdminSection.countries =>
        'orders',
      AdminSection.payments => 'payments',
      AdminSection.customers => 'customers',
      AdminSection.auditLogs ||
      AdminSection.staffRoles ||
      AdminSection.settings =>
        '__super_admin__',
    };
  }

  Widget _buildBody(Profile profile) {
    if (!profile.hasPermission(requiredPermission(_section))) {
      return AdminOverviewTab(
        onNavigate: (sec) => setState(() => _section = sec),
      );
    }
    return switch (_section) {
      AdminSection.dashboard => AdminOverviewTab(
          onNavigate: (sec) => setState(() => _section = sec),
        ),
      AdminSection.products => const AdminProductsTab(),
      AdminSection.categories => const AdminCategoriesTab(),
      AdminSection.attributes => const AdminAttributesTab(),
      AdminSection.inventory => const AdminInventoryTab(),
      AdminSection.coupons => const AdminCouponsTab(),
      AdminSection.coinsAndCurrency => const AdminCoinsTab(),
      AdminSection.reviews => const AdminReviewsTab(),
      AdminSection.reports => const AdminReportsTab(),
      AdminSection.orders => const AdminOrdersTab(),
      AdminSection.returnsSupport => const AdminReturnsSupportTab(),
      AdminSection.payments => const AdminPaymentsTab(),
      AdminSection.customers => const AdminCustomersTab(),
      AdminSection.staffRoles => const AdminStaffRolesTab(),
      AdminSection.auditLogs => const AdminAuditLogsTab(),
      AdminSection.notifications => const AdminNotificationsTab(),
      AdminSection.subscribers => const AdminSubscribersTab(),
      AdminSection.sliders => const AdminSlidersTab(),
      AdminSection.services => const AdminServicesTab(),
      AdminSection.faqs => const AdminFaqsTab(),
      AdminSection.shippingRates => const AdminShippingRatesTab(),
      AdminSection.countries => const AdminCountriesTab(),
      AdminSection.settings => const AdminStoreSettingsTab(),
      AdminSection.profile => const AdminProfileTab(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(currentProfileProvider);
    final currency = ref.watch(adminCurrencyProvider);

    return profileAsync.when(
      loading: () => const Scaffold(
        body: LoadingView(message: 'Verifying admin access...'),
      ),
      error: (e, _) => Scaffold(body: ErrorStateView(message: e.toString())),
      data: (profile) {
        if (profile == null || !profile.isStaffOrAdmin) {
          return const AdminUnauthorizedScreen();
        }

        final width = MediaQuery.sizeOf(context).width;
        final isDesktop = width >= AppConstants.tabletBreakpoint;

        return Scaffold(
          backgroundColor: const Color(0xFFF1F5F9),
          drawer: isDesktop
              ? null
              : Drawer(
                  backgroundColor: const Color(0xFF0F172A),
                  child: _DarkSidebar(
                    profile: profile,
                    selected: _section,
                    collapsed: false,
                    onSelect: (s) {
                      setState(() => _section = s);
                      Navigator.pop(context);
                    },
                  ),
                ),
          body: Row(
            children: [
              if (isDesktop && !_sidebarCollapsed)
                SizedBox(
                  width: 248,
                  child: _DarkSidebar(
                    profile: profile,
                    selected: _section,
                    collapsed: false,
                    onSelect: (s) => setState(() => _section = s),
                  ),
                ),
              Expanded(
                child: Column(
                  children: [
                    _TopAdminHeader(
                      profile: profile,
                      currency: currency,
                      isDesktop: isDesktop,
                      onMenuPressed: () {
                        if (isDesktop) {
                          setState(
                              () => _sidebarCollapsed = !_sidebarCollapsed);
                        } else {
                          Scaffold.of(context).openDrawer();
                        }
                      },
                      onToggleCurrency: (code) => ref
                          .read(adminCurrencyProvider.notifier)
                          .setCurrency(code),
                      onOpenStore: () => context.go('/home'),
                      onOpenProfile: () =>
                          setState(() => _section = AdminSection.profile),
                      onSignOut: () async {
                        await ref.read(authRepositoryProvider).signOut();
                        if (context.mounted) context.go('/login');
                      },
                    ),
                    Expanded(child: _buildBody(profile)),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DarkSidebar extends StatelessWidget {
  const _DarkSidebar({
    required this.profile,
    required this.selected,
    required this.collapsed,
    required this.onSelect,
  });

  final Profile profile;
  final AdminSection selected;
  final bool collapsed;
  final ValueChanged<AdminSection> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF0F172A),
      child: Column(
        children: [
          Container(
            height: 60,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            decoration: const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: Color(0xFF1E293B)),
              ),
            ),
            child: const Row(
              children: [
                Icon(Icons.shopping_bag_rounded,
                    color: Color(0xFF3B82F6), size: 22),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    EnvConfig.appName,
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              children: [
                for (final group in _AdminDashboardScreenState._groups) ...[
                  Builder(
                    builder: (_) {
                      final allowedItems = group.$2
                          .where(
                            (item) => profile.hasPermission(
                              _AdminDashboardScreenState.requiredPermission(
                                item.$1,
                              ),
                            ),
                          )
                          .toList();
                      if (allowedItems.isEmpty) return const SizedBox.shrink();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(10, 14, 10, 6),
                            child: Text(
                              group.$1,
                              style: const TextStyle(
                                color: Color(0xFF64748B),
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.9,
                              ),
                            ),
                          ),
                          for (final item in allowedItems)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 2),
                              child: Material(
                                color: selected == item.$1
                                    ? const Color(0xFF2563EB)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(10),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: () => onSelect(item.$1),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          item.$2,
                                          size: 18,
                                          color: selected == item.$1
                                              ? Colors.white
                                              : const Color(0xFF94A3B8),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            item.$3,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: selected == item.$1
                                                  ? Colors.white
                                                  : const Color(0xFFCBD5E1),
                                              fontSize: 13,
                                              fontWeight: selected == item.$1
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TopAdminHeader extends StatelessWidget {
  const _TopAdminHeader({
    required this.profile,
    required this.currency,
    required this.isDesktop,
    required this.onMenuPressed,
    required this.onToggleCurrency,
    required this.onOpenStore,
    required this.onOpenProfile,
    required this.onSignOut,
  });

  final Profile profile;
  final String currency;
  final bool isDesktop;
  final VoidCallback onMenuPressed;
  final ValueChanged<String> onToggleCurrency;
  final VoidCallback onOpenStore;
  final VoidCallback onOpenProfile;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: Row(
        children: [
          Builder(
            builder: (ctx) => IconButton(
              onPressed: () {
                if (isDesktop) {
                  onMenuPressed();
                } else {
                  Scaffold.of(ctx).openDrawer();
                }
              },
              icon: const Icon(Icons.menu),
            ),
          ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: 'Back to Store',
            onPressed: onOpenStore,
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          const Text(
            'Admin Console',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(999),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.circle, size: 7, color: Color(0xFF10B981)),
                SizedBox(width: 4),
                Text(
                  'LIVE',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF047857),
                  ),
                ),
              ],
            ),
          ),
          if (isDesktop) ...[
            const SizedBox(width: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 34),
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              onPressed: onOpenStore,
              icon: const Icon(Icons.open_in_new, size: 15),
              label: const Text('View Store', style: TextStyle(fontSize: 12)),
            ),
          ],
          const Spacer(),
          // Dual-Currency Switcher ($ USD / ៛ KHR)
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _CurrencyButton(
                  label: '\$ USD',
                  selected: currency == 'USD',
                  onTap: () => onToggleCurrency('USD'),
                ),
                _CurrencyButton(
                  label: '៛ KHR',
                  selected: currency == 'KHR',
                  onTap: () => onToggleCurrency('KHR'),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'profile') onOpenProfile();
              if (v == 'store') onOpenStore();
              if (v == 'logout') onSignOut();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'profile', child: Text('Admin Profile')),
              PopupMenuItem(value: 'store', child: Text('View Storefront')),
              PopupMenuDivider(),
              PopupMenuItem(value: 'logout', child: Text('Sign Out')),
            ],
            child: Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: const Color(0xFF2563EB),
                  child: Text(
                    profile.fullName.isNotEmpty
                        ? profile.fullName[0].toUpperCase()
                        : 'A',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
                if (isDesktop) ...[
                  const SizedBox(width: 8),
                  Text(
                    profile.fullName.isEmpty ? 'Administrator' : profile.fullName,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: Color(0xFF1E293B),
                    ),
                  ),
                  const Icon(Icons.keyboard_arrow_down, size: 18),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CurrencyButton extends StatelessWidget {
  const _CurrencyButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF2563EB) : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : const Color(0xFF475569),
          ),
        ),
      ),
    );
  }
}
