import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../models/order.dart';
import '../../../providers/admin_providers.dart';
import '../../../providers/supabase_providers.dart';
import '../../../shared/widgets/app_feedback.dart';
import '../../../shared/widgets/app_image.dart';
import '../../../shared/widgets/status_badge.dart';
import '../admin_section.dart';

class AdminOverviewTab extends ConsumerWidget {
  const AdminOverviewTab({
    super.key,
    required this.onNavigate,
  });

  final ValueChanged<AdminSection> onNavigate;

  Future<void> _showOrderQuickModal(
    BuildContext context,
    WidgetRef ref,
    OrderModel order,
  ) async {
    String selectedStatus = order.status;
    final trackingCtrl =
        TextEditingController(text: order.trackingNumber ?? '');

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Order #${order.orderNumber}'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Customer: ${order.customerName ?? 'Customer'} (${order.customerEmail ?? ''})',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Text('Shipping Address: ${order.formattedShippingAddress}'),
                  const SizedBox(height: 6),
                  Text(
                    'Total: ${AppFormatters.currency(order.totalAmount)} (≈ ${AppFormatters.currencyKhr(order.totalAmount)})',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const Divider(height: 20),
                  ...order.items.map(
                    (item) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${item.productName} × ${item.quantity}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(AppFormatters.currency(item.lineTotal)),
                        ],
                      ),
                    ),
                  ),
                  const Divider(height: 20),
                  DropdownButtonFormField<String>(
                    initialValue: selectedStatus,
                    decoration:
                        const InputDecoration(labelText: 'Order Status'),
                    items: const [
                      'pending',
                      'confirmed',
                      'processing',
                      'shipped',
                      'delivered',
                      'cancelled',
                      'refunded',
                    ]
                        .map((s) => DropdownMenuItem(
                              value: s,
                              child: Text(s.toUpperCase()),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => selectedStatus = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: trackingCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Tracking Number'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  await ref.read(adminRepositoryProvider).updateOrderStatus(
                        orderId: order.id,
                        status: selectedStatus,
                        trackingNumber: trackingCtrl.text,
                      );
                  ref.invalidate(adminOrdersProvider);
                  ref.invalidate(adminStatsProvider);
                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                    AppSnackbars.showSuccess(
                      context,
                      'Order ${order.orderNumber} updated.',
                    );
                  }
                } catch (e) {
                  if (ctx.mounted) AppSnackbars.showError(ctx, e);
                }
              },
              child: const Text('Save Status'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statsAsync = ref.watch(adminStatsProvider);
    final ordersAsync = ref.watch(adminOrdersProvider);
    final currency = ref.watch(adminCurrencyProvider);
    final theme = Theme.of(context);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(adminStatsProvider);
        ref.invalidate(adminOrdersProvider);
      },
      child: statsAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorStateView(
          message: e.toString(),
          onRetry: () => ref.invalidate(adminStatsProvider),
        ),
        data: (stats) => SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Executive Header Row
              Wrap(
                spacing: 16,
                runSpacing: 12,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 480,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Executive eCommerce Dashboard',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Real-time revenue, order fulfillment, and inventory analytics.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF10B981),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 42),
                        ),
                        onPressed: () => onNavigate(AdminSection.products),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Add Product'),
                      ),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF2563EB),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 42),
                        ),
                        onPressed: () => onNavigate(AdminSection.orders),
                        icon: const Icon(Icons.shopping_cart_outlined, size: 18),
                        label: const Text('Manage Orders'),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Quick-Jump Pill Strip
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _QuickPill(
                    icon: Icons.bar_chart_rounded,
                    iconColor: const Color(0xFF2563EB),
                    label: 'Sales Reports',
                    onTap: () => onNavigate(AdminSection.reports),
                  ),
                  _QuickPill(
                    icon: Icons.local_offer_outlined,
                    iconColor: const Color(0xFFF59E0B),
                    label: 'Coupons (${stats.totalCoupons})',
                    onTap: () => onNavigate(AdminSection.coupons),
                  ),
                  _QuickPill(
                    icon: Icons.star_rounded,
                    iconColor: const Color(0xFFEAB308),
                    label: 'Reviews (${stats.totalReviews})',
                    onTap: () => onNavigate(AdminSection.reviews),
                  ),
                  _QuickPill(
                    icon: Icons.add_circle_outline,
                    iconColor: const Color(0xFF10B981),
                    label: 'New Product',
                    onTap: () => onNavigate(AdminSection.products),
                  ),
                  _QuickPill(
                    icon: Icons.receipt_long_outlined,
                    iconColor: const Color(0xFF2563EB),
                    label: 'Orders (${stats.totalOrders})',
                    onTap: () => onNavigate(AdminSection.orders),
                  ),
                  _QuickPill(
                    icon: Icons.inventory_2_outlined,
                    iconColor: const Color(0xFF4F46E5),
                    label: 'Products (${stats.totalProducts})',
                    onTap: () => onNavigate(AdminSection.products),
                  ),
                  _QuickPill(
                    icon: Icons.people_outline,
                    iconColor: const Color(0xFF7C3AED),
                    label: 'Customers (${stats.totalCustomers})',
                    onTap: () => onNavigate(AdminSection.customers),
                  ),
                  _QuickPill(
                    icon: Icons.open_in_new,
                    iconColor: const Color(0xFF10B981),
                    label: 'Live Storefront',
                    onTap: () => context.go('/home'),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // 4 Top-Bordered KPI Cards
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 1060
                      ? 4
                      : constraints.maxWidth >= 600
                          ? 2
                          : 1;
                  final salesHeadline = AppFormatters.displayMoney(
                    stats.totalSales,
                    currencyCode: currency,
                  );
                  final salesSub = currency == 'USD'
                      ? '≈ ${AppFormatters.currencyKhr(stats.totalSales)}'
                      : '≈ ${AppFormatters.currency(stats.totalSales)}';

                  final kpis = [
                    _KpiSpec(
                      accentColor: const Color(0xFF10B981),
                      label: 'GROSS COMPLETED SALES ($currency)',
                      value: salesHeadline,
                      subtext: '${stats.paidTransactions} paid • $salesSub',
                      subtextColor: const Color(0xFF10B981),
                      icon: Icons.attach_money,
                    ),
                    _KpiSpec(
                      accentColor: const Color(0xFF2563EB),
                      label: 'TOTAL ORDERS PLACED',
                      value: '${stats.totalOrders}',
                      subtext:
                          '${stats.completedOrders} completed • ${stats.pendingOrders} active',
                      subtextColor: const Color(0xFF64748B),
                      icon: Icons.shopping_cart_outlined,
                    ),
                    _KpiSpec(
                      accentColor: const Color(0xFFF59E0B),
                      label: 'ACTIVE INVENTORY',
                      value: '${stats.totalProducts} Items',
                      subtext: stats.lowStockProducts > 0
                          ? '▲ ${stats.lowStockProducts} low stock items'
                          : 'All inventory healthy',
                      subtextColor: stats.lowStockProducts > 0
                          ? AppTheme.dangerColor
                          : AppTheme.successColor,
                      icon: Icons.inventory_2_outlined,
                    ),
                    _KpiSpec(
                      accentColor: const Color(0xFF8B5CF6),
                      label: 'CUSTOMER BASE',
                      value: '${stats.totalCustomers} Active',
                      subtext: '${stats.totalSubscribers} newsletter subscribers',
                      subtextColor: const Color(0xFF64748B),
                      icon: Icons.groups_outlined,
                    ),
                  ];

                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: cols,
                      mainAxisSpacing: 14,
                      crossAxisSpacing: 14,
                      childAspectRatio: cols == 1 ? 2.6 : 1.95,
                    ),
                    itemCount: kpis.length,
                    itemBuilder: (_, i) => _ExecutiveKpiCard(spec: kpis[i]),
                  );
                },
              ),
              const SizedBox(height: 20),

              // 2-Column Main Panel: Recent Orders (Left) + Low Stock & Most Viewed (Right)
              LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth >= 960;

                  final recentOrdersCard = _RecentOrdersCard(
                    ordersAsync: ordersAsync,
                    currency: currency,
                    onViewAll: () => onNavigate(AdminSection.orders),
                    onDetails: (o) => _showOrderQuickModal(context, ref, o),
                  );

                  final salesChartCard = _SalesChartCard(
                    stats: stats,
                    currency: currency,
                  );

                  final lowStockCard = _LowStockAlertsCard(
                    stats: stats,
                    currency: currency,
                    onManageInventory: () => onNavigate(AdminSection.inventory),
                  );

                  final mostViewedCard = _MostViewedProductsCard(
                    stats: stats,
                    currency: currency,
                  );

                  if (isWide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 65,
                          child: Column(
                            children: [
                              recentOrdersCard,
                              const SizedBox(height: 16),
                              salesChartCard,
                            ],
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          flex: 35,
                          child: Column(
                            children: [
                              lowStockCard,
                              const SizedBox(height: 16),
                              mostViewedCard,
                            ],
                          ),
                        ),
                      ],
                    );
                  }

                  return Column(
                    children: [
                      recentOrdersCard,
                      const SizedBox(height: 16),
                      lowStockCard,
                      const SizedBox(height: 16),
                      mostViewedCard,
                      const SizedBox(height: 16),
                      salesChartCard,
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickPill extends StatelessWidget {
  const _QuickPill({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: iconColor),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1E293B),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KpiSpec {
  const _KpiSpec({
    required this.accentColor,
    required this.label,
    required this.value,
    required this.subtext,
    required this.subtextColor,
    required this.icon,
  });

  final Color accentColor;
  final String label;
  final String value;
  final String subtext;
  final Color subtextColor;
  final IconData icon;
}

class _ExecutiveKpiCard extends StatelessWidget {
  const _ExecutiveKpiCard({required this.spec});
  final _KpiSpec spec;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(height: 3.5, color: spec.accentColor),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          spec.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF64748B),
                            letterSpacing: 0.4,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          spec.value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          spec.subtext,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: spec.subtextColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: spec.accentColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(spec.icon, color: spec.accentColor, size: 22),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecentOrdersCard extends StatelessWidget {
  const _RecentOrdersCard({
    required this.ordersAsync,
    required this.currency,
    required this.onViewAll,
    required this.onDetails,
  });

  final AsyncValue<List<OrderModel>> ordersAsync;
  final String currency;
  final VoidCallback onViewAll;
  final ValueChanged<OrderModel> onDetails;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(Icons.history, size: 18, color: Color(0xFF2563EB)),
                  SizedBox(width: 8),
                  Text(
                    'Recent Orders & Quick Status',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                ],
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                onPressed: onViewAll,
                child: const Text('View All Orders »',
                    style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ordersAsync.when(
            loading: () => const LinearProgressIndicator(),
            error: (e, _) => Text('Error loading orders: $e'),
            data: (orders) {
              if (orders.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(
                    child: Text(
                      'No orders placed yet. Orders from the customer app will appear here in real time.',
                      style: TextStyle(color: Color(0xFF64748B)),
                    ),
                  ),
                );
              }
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  headingRowHeight: 38,
                  dataRowMinHeight: 54,
                  dataRowMaxHeight: 62,
                  columnSpacing: 20,
                  headingTextStyle: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF64748B),
                  ),
                  columns: const [
                    DataColumn(label: Text('ORDER #')),
                    DataColumn(label: Text('CUSTOMER')),
                    DataColumn(label: Text('TOTAL')),
                    DataColumn(label: Text('METHOD')),
                    DataColumn(label: Text('PAYMENT')),
                    DataColumn(label: Text('SHIPPING')),
                    DataColumn(label: Text('ACTION')),
                  ],
                  rows: orders.take(7).map((o) {
                    return DataRow(
                      cells: [
                        DataCell(
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '#${o.orderNumber}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
                                ),
                              ),
                              Text(
                                AppFormatters.date(o.createdAt),
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                        DataCell(
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                o.customerName ?? 'Customer',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12.5,
                                ),
                              ),
                              Text(
                                o.customerEmail ?? o.userId,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                        DataCell(
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppFormatters.displayMoney(
                                  o.totalAmount,
                                  currencyCode: currency,
                                ),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12.5,
                                ),
                              ),
                              Text(
                                currency == 'USD'
                                    ? '≈ ${AppFormatters.currencyKhr(o.totalAmount)}'
                                    : '≈ ${AppFormatters.currency(o.totalAmount)}',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                        DataCell(
                          Text(
                            o.paymentMethod.replaceAll('_', ' ').toUpperCase(),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        DataCell(StatusBadge(status: o.paymentStatus)),
                        DataCell(StatusBadge(status: o.status)),
                        DataCell(
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 32),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                            ),
                            onPressed: () => onDetails(o),
                            child: const Text('Details',
                                style: TextStyle(fontSize: 12)),
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _LowStockAlertsCard extends StatelessWidget {
  const _LowStockAlertsCard({
    required this.stats,
    required this.currency,
    required this.onManageInventory,
  });

  final dynamic stats;
  final String currency;
  final VoidCallback onManageInventory;

  @override
  Widget build(BuildContext context) {
    final items = stats.lowStockItems as List;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.warning_amber_rounded,
                  size: 18, color: Color(0xFFF59E0B)),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Low Stock Alerts',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppTheme.dangerColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${stats.lowStockProducts} ITEMS',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.dangerColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (items.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'All active products are well stocked above threshold.',
                style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
              ),
            )
          else
            ...items.map(
              (item) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    AppNetworkImage(
                      imageUrl: item.primaryImageUrl,
                      width: 40,
                      height: 40,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                          ),
                          Text(
                            AppFormatters.displayMoney(
                              item.price,
                              currencyCode: currency,
                            ),
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '${item.stockQuantity} left',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.dangerColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 36)),
              onPressed: onManageInventory,
              child: const Text('Open Inventory Manager'),
            ),
          ),
        ],
      ),
    );
  }
}

class _MostViewedProductsCard extends StatelessWidget {
  const _MostViewedProductsCard({
    required this.stats,
    required this.currency,
  });

  final dynamic stats;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final items = stats.mostViewedItems as List;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.trending_up_rounded,
                  size: 18, color: Color(0xFF10B981)),
              SizedBox(width: 8),
              Text(
                'Most Viewed Products',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0F172A),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (items.isEmpty)
            const Text('No product views recorded yet.')
          else
            ...items.map(
              (item) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    AppNetworkImage(
                      imageUrl: item.primaryImageUrl,
                      width: 38,
                      height: 38,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                          ),
                          Text(
                            AppFormatters.displayMoney(
                              item.price,
                              currencyCode: currency,
                            ),
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${item.viewCount} views',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF047857),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SalesChartCard extends StatelessWidget {
  const _SalesChartCard({required this.stats, required this.currency});
  final dynamic stats;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final dailySales = stats.dailySales as List;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '14-Day Sales Revenue ($currency)',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 210,
            child: dailySales.isEmpty
                ? const Center(child: Text('No sales data yet.'))
                : BarChart(
                    BarChartData(
                      alignment: BarChartAlignment.spaceAround,
                      borderData: FlBorderData(show: false),
                      gridData: const FlGridData(
                        show: true,
                        drawVerticalLine: false,
                      ),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            getTitlesWidget: (val, _) {
                              final idx = val.toInt();
                              if (idx < 0 ||
                                  idx >= dailySales.length ||
                                  idx % 2 != 0) {
                                return const SizedBox.shrink();
                              }
                              final day = dailySales[idx].day as String;
                              return Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  day.length >= 10 ? day.substring(5) : day,
                                  style: const TextStyle(fontSize: 10),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      barGroups: List.generate(
                        dailySales.length,
                        (i) {
                          final rev = (dailySales[i].revenue as double);
                          final y = currency == 'KHR'
                              ? rev * AppFormatters.khrPerUsd
                              : rev;
                          return BarChartGroupData(
                            x: i,
                            barRods: [
                              BarChartRodData(
                                toY: y,
                                width: 14,
                                borderRadius: BorderRadius.circular(4),
                                color: const Color(0xFF2563EB),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
