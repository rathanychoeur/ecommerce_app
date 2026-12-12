import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/export_helper.dart';
import '../../../core/utils/formatters.dart';
import '../../../models/coin_models.dart';
import '../../../models/sales_report_analytics.dart';
import '../../../providers/admin_providers.dart';
import '../../../providers/auth_providers.dart';
import '../../../providers/customer_providers.dart';
import '../../../providers/supabase_providers.dart';
import '../../../shared/widgets/app_feedback.dart';
import '../../../shared/widgets/app_image.dart';

class AdminReportsTab extends ConsumerStatefulWidget {
  const AdminReportsTab({super.key});

  @override
  ConsumerState<AdminReportsTab> createState() => _AdminReportsTabState();
}

class _AdminReportsTabState extends ConsumerState<AdminReportsTab> {
  ReportDatePreset _preset = ReportDatePreset.allTime;
  DateTime? _customStart;
  DateTime? _customEnd;
  DateTime? _draftStart;
  DateTime? _draftEnd;
  bool _groupByMonth = true;
  bool _showChart = true;

  String _formatDateInput(DateTime? d) {
    if (d == null) return 'mm/dd/yyyy';
    final mm = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    return '$mm/$dd/${d.year}';
  }

  Future<void> _pickDate({required bool isStart}) async {
    final initial = isStart
        ? (_draftStart ?? DateTime.now().subtract(const Duration(days: 30)))
        : (_draftEnd ?? DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null && mounted) {
      setState(() {
        if (isStart) {
          _draftStart = picked;
        } else {
          _draftEnd = picked;
        }
      });
    }
  }

  void _applyCustomFilter() {
    if (_draftStart == null && _draftEnd == null) {
      AppSnackbars.showError(context, 'Select at least a From or To date.');
      return;
    }
    if (_draftStart != null &&
        _draftEnd != null &&
        _draftStart!.isAfter(_draftEnd!)) {
      AppSnackbars.showError(context, 'From date must be before To date.');
      return;
    }
    setState(() {
      _customStart = _draftStart;
      _customEnd = _draftEnd;
      _preset = ReportDatePreset.custom;
    });
  }

  void _selectPreset(ReportDatePreset preset) {
    setState(() {
      _preset = preset;
      if (preset != ReportDatePreset.custom) {
        _draftStart = null;
        _draftEnd = null;
        _customStart = null;
        _customEnd = null;
      }
    });
  }

  Future<void> _exportCsv(
    SalesReportAnalytics analytics,
    String presetLabel,
  ) async {
    final csv = analytics.toCsv(presetLabel: presetLabel);
    final slug = presetLabel.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    try {
      await ExportHelper.shareCsvFile(
        csvContent: csv,
        filename: 'aurastore_sales_report_$slug.csv',
        subject: 'AuraStore Sales & Financial Report ($presetLabel)',
      );
      return;
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: csv));
    }
    if (!mounted) return;
    AppSnackbars.showSuccess(
      context,
      'Full Sales & Financial CSV report copied to clipboard.',
    );
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.table_view_rounded, color: Color(0xFF10B981)),
            SizedBox(width: 8),
            Expanded(child: Text('CSV Export Ready')),
          ],
        ),
        content: SizedBox(
          width: 620,
          child: SingleChildScrollView(
            child: SelectableText(
              csv,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF10B981),
            ),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: csv));
              if (ctx.mounted) {
                Navigator.pop(ctx);
                AppSnackbars.showSuccess(ctx, 'CSV copied again!');
              }
            },
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('Copy CSV'),
          ),
        ],
      ),
    );
  }

  Future<void> _openPrintPreview(
    SalesReportAnalytics analytics,
    String currencyCode,
    double khrRate,
    String periodTitle,
  ) async {
    try {
      final pdfBytes = await ExportHelper.buildSalesReportPdf(
        analytics: analytics,
        presetLabel: periodTitle,
        currencyCode: currencyCode,
        khrRate: khrRate,
      );
      await ExportHelper.sharePdfBytes(
        bytes: pdfBytes,
        filename: 'aurastore_executive_report.pdf',
      );
      return;
    } catch (_) {
      // Fallback to interactive dialog preview if native share/print plugin unavailable
    }
    String money(double usd) => AppFormatters.displayMoney(
          usd,
          currencyCode: currencyCode,
          khrRate: khrRate,
        );

    final reportText = StringBuffer()
      ..writeln('AURASTORE — SALES & FINANCIAL EXECUTIVE REPORT')
      ..writeln('Period: $periodTitle | Currency: $currencyCode')
      ..writeln('=' * 56)
      ..writeln('Gross Completed Sales : ${money(analytics.grossCompletedSalesUsd)}')
      ..writeln('Paid Orders           : ${analytics.paidOrdersCount} (${analytics.completionRatePercent}% completion)')
      ..writeln('Average Order Value   : ${money(analytics.avgOrderValueUsd)}')
      ..writeln('Units Sold            : ${analytics.unitsSold} Items')
      ..writeln('Discounts & Coins     : ${money(analytics.discountsAndCoinsUsd)}')
      ..writeln('Shipping Collected    : ${money(analytics.shippingCollectedUsd)}')
      ..writeln('\nTOP PRODUCTS:')
      ..writeAll(
        analytics.topProducts.take(8).map(
              (p) =>
                  ' • ${p.name} — ${p.unitsSold} sold — ${money(p.revenueUsd)}\n',
            ),
      )
      ..writeln('\nVIP CUSTOMERS:')
      ..writeAll(
        analytics.vipCustomers.take(8).map(
              (c) =>
                  ' • ${c.name} (${c.ordersCount} orders) — ${money(c.totalSpentUsd)}\n',
            ),
      );

    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.print_outlined, color: Color(0xFF2563EB)),
            SizedBox(width: 8),
            Expanded(child: Text('Executive Report Print Preview')),
          ],
        ),
        content: SizedBox(
          width: 640,
          child: SingleChildScrollView(
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: SelectableText(
                reportText.toString(),
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  color: Color(0xFF0F172A),
                  height: 1.45,
                ),
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          FilledButton.icon(
            onPressed: () async {
              await Clipboard.setData(
                ClipboardData(text: reportText.toString()),
              );
              if (ctx.mounted) {
                Navigator.pop(ctx);
                AppSnackbars.showSuccess(
                  ctx,
                  'Formatted financial summary copied for printing.',
                );
              }
            },
            icon: const Icon(Icons.copy_all, size: 16),
            label: const Text('Copy Printable Text'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ordersAsync = ref.watch(adminOrdersProvider);
    final productsAsync = ref.watch(adminProductsProvider);
    final currencyCode = ref.watch(adminCurrencyProvider);
    final settings =
        ref.watch(storeSettingsProvider).asData?.value ?? const StoreSettingsModel();

    final bounds = SalesReportAnalytics.resolvePresetBounds(
      _preset,
      customStart: _customStart,
      customEnd: _customEnd,
    );

    final presetLabel = _preset == ReportDatePreset.custom
        ? '${_formatDateInput(_customStart)} – ${_formatDateInput(_customEnd)}'
        : _preset.label;

    return ordersAsync.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorStateView(
        message: e.toString(),
        onRetry: () {
          ref.invalidate(adminOrdersProvider);
          ref.invalidate(adminProductsProvider);
        },
      ),
      data: (orders) {
        final products = productsAsync.asData?.value ?? const [];
        final analytics = SalesReportAnalytics.compute(
          orders: orders,
          products: products,
          startDate: bounds.start,
          endDate: bounds.end,
          groupByMonth: _groupByMonth,
        );

        String money(double usd) => AppFormatters.displayMoney(
              usd,
              currencyCode: currencyCode,
              khrRate: settings.usdToKhrRate,
            );

        return RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(adminOrdersProvider);
            ref.invalidate(adminProductsProvider);
            ref.invalidate(adminStatsProvider);
          },
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Page Header + Export CSV & Print Actions
                Wrap(
                  spacing: 14,
                  runSpacing: 12,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF2563EB).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.analytics_rounded,
                            color: Color(0xFF2563EB),
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Sales & Financial Reports',
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineSmall
                                    ?.copyWith(fontWeight: FontWeight.w900),
                              ),
                              Text(
                                'Deep-dive business analytics, revenue trends, top-selling items & VIP customers.',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SegmentedButton<String>(
                          style: const ButtonStyle(
                            visualDensity: VisualDensity.compact,
                          ),
                          segments: const [
                            ButtonSegment(value: 'USD', label: Text('USD')),
                            ButtonSegment(value: 'KHR', label: Text('KHR')),
                          ],
                          selected: {currencyCode},
                          onSelectionChanged: (s) => ref
                              .read(adminCurrencyProvider.notifier)
                              .setCurrency(s.first),
                        ),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF10B981),
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 40),
                          ),
                          onPressed: () => _exportCsv(analytics, presetLabel),
                          icon: const Icon(Icons.download_rounded, size: 17),
                          label: const Text('Export to CSV'),
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 40),
                          ),
                          onPressed: () => _openPrintPreview(
                            analytics,
                            currencyCode,
                            settings.usdToKhrRate,
                            presetLabel,
                          ),
                          icon: const Icon(Icons.print_outlined, size: 17),
                          label: const Text('Print Report'),
                        ),
                        IconButton(
                          tooltip: 'Refresh Data',
                          onPressed: () {
                            ref.invalidate(adminOrdersProvider);
                            ref.invalidate(adminProductsProvider);
                          },
                          icon: const Icon(Icons.refresh_rounded),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // 2. Quick Presets & Custom Date Filter Toolbar
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'QUICK PRESETS:',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.6,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),
                            for (final p in [
                              ReportDatePreset.allTime,
                              ReportDatePreset.today,
                              ReportDatePreset.last7Days,
                              ReportDatePreset.thisMonth,
                              ReportDatePreset.thisYear,
                            ])
                              ChoiceChip(
                                label: Text(p.label),
                                selected: _preset == p,
                                selectedColor: const Color(0xFF2563EB),
                                labelStyle: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: _preset == p ? Colors.white : null,
                                ),
                                showCheckmark: false,
                                onSelected: (_) => _selectPreset(p),
                              ),
                          ],
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _DatePickerChip(
                              label: _formatDateInput(_draftStart ?? _customStart),
                              onTap: () => _pickDate(isStart: true),
                            ),
                            const Text('to', style: TextStyle(fontSize: 12.5)),
                            _DatePickerChip(
                              label: _formatDateInput(_draftEnd ?? _customEnd),
                              onTap: () => _pickDate(isStart: false),
                            ),
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF2563EB),
                                minimumSize: const Size(0, 38),
                              ),
                              onPressed: _applyCustomFilter,
                              icon: const Icon(Icons.filter_alt_outlined,
                                  size: 16),
                              label: const Text('Apply Filter'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // 3. Top 4 Executive KPI Cards (matching left color stripe + pastel icon badge)
                LayoutBuilder(
                  builder: (context, constraints) {
                    final w = constraints.maxWidth;
                    final cols = w >= 1040 ? 4 : (w >= 580 ? 2 : 1);
                    final cardWidth = (w - (cols - 1) * 14) / cols;
                    return Wrap(
                      spacing: 14,
                      runSpacing: 14,
                      children: [
                        _ReportKpiCard(
                          width: cardWidth,
                          accentColor: const Color(0xFF10B981),
                          title: 'GROSS COMPLETED SALES',
                          value: money(analytics.grossCompletedSalesUsd),
                          subtitle:
                              'Net collected revenue (${AppFormatters.currencyKhr(analytics.grossCompletedSalesUsd, rate: settings.usdToKhrRate)})',
                          subtitleIcon: Icons.check_circle_outline,
                          icon: Icons.attach_money_rounded,
                        ),
                        _ReportKpiCard(
                          width: cardWidth,
                          accentColor: const Color(0xFF2563EB),
                          title: 'PAID ORDERS',
                          value: '${analytics.paidOrdersCount}',
                          subtitle:
                              'Completed purchases (${analytics.completionRatePercent}% of ${analytics.totalFilteredOrdersCount})',
                          subtitleIcon: Icons.shopping_bag_outlined,
                          icon: Icons.shopping_bag_rounded,
                        ),
                        _ReportKpiCard(
                          width: cardWidth,
                          accentColor: const Color(0xFFF59E0B),
                          title: 'AVG ORDER VALUE (AOV)',
                          value: money(analytics.avgOrderValueUsd),
                          subtitle: 'Average ticket size',
                          subtitleIcon: Icons.show_chart_rounded,
                          icon: Icons.balance_rounded,
                        ),
                        _ReportKpiCard(
                          width: cardWidth,
                          accentColor: const Color(0xFF8B5CF6),
                          title: 'UNITS SOLD',
                          value: '${analytics.unitsSold} Items',
                          subtitle: 'Products checked out',
                          subtitleIcon: Icons.inventory_2_outlined,
                          icon: Icons.layers_rounded,
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),

                // 4. Bonus Financial Metrics Strip (Discounts, Shipping, Pending, Cancelled)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    child: Wrap(
                      spacing: 24,
                      runSpacing: 10,
                      alignment: WrapAlignment.spaceAround,
                      children: [
                        _MiniMetric(
                          label: 'Discounts & Coins Redeemed',
                          value: money(analytics.discountsAndCoinsUsd),
                          color: AppTheme.accentColor,
                        ),
                        _MiniMetric(
                          label: 'Shipping Fees Collected',
                          value: money(analytics.shippingCollectedUsd),
                          color: const Color(0xFF0EA5E9),
                        ),
                        _MiniMetric(
                          label: 'Pending / Awaiting Payment',
                          value:
                              '${analytics.pendingOrdersCount} (${money(analytics.pendingVolumeUsd)})',
                          color: AppTheme.warningColor,
                        ),
                        _MiniMetric(
                          label: 'Cancelled / Refunded',
                          value: '${analytics.cancelledOrdersCount} orders',
                          color: AppTheme.dangerColor,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // 5. Interactive Revenue Trend Chart Card (fl_chart)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 12,
                          runSpacing: 8,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.bar_chart_rounded,
                                    color: Color(0xFF2563EB)),
                                const SizedBox(width: 8),
                                Text(
                                  _groupByMonth
                                      ? 'Monthly Revenue Trend'
                                      : 'Daily Revenue Trend',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15.5,
                                  ),
                                ),
                              ],
                            ),
                            Wrap(
                              spacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                SegmentedButton<bool>(
                                  style: const ButtonStyle(
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  segments: const [
                                    ButtonSegment(
                                        value: true, label: Text('Monthly')),
                                    ButtonSegment(
                                        value: false, label: Text('Daily')),
                                  ],
                                  selected: {_groupByMonth},
                                  onSelectionChanged: (s) => setState(
                                      () => _groupByMonth = s.first),
                                ),
                                IconButton(
                                  tooltip: _showChart
                                      ? 'Hide Chart'
                                      : 'Show Chart',
                                  onPressed: () =>
                                      setState(() => _showChart = !_showChart),
                                  icon: Icon(_showChart
                                      ? Icons.expand_less
                                      : Icons.expand_more),
                                ),
                              ],
                            ),
                          ],
                        ),
                        if (_showChart) ...[
                          const SizedBox(height: 14),
                          if (analytics.periodSales.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 28),
                              child: Center(
                                child: Text(
                                    'No completed revenue data in this period.'),
                              ),
                            )
                          else
                            SizedBox(
                              height: 200,
                              child: _PeriodRevenueChart(
                                periods:
                                    analytics.periodSales.reversed.take(12).toList(),
                                currencyCode: currencyCode,
                                khrRate: settings.usdToKhrRate,
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // 6. Main 2-Column Executive Breakdown Grid (matches reference screenshot!)
                LayoutBuilder(
                  builder: (context, constraints) {
                    final isWide = constraints.maxWidth >= 980;
                    final leftColumn = Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _SalesByPeriodCard(
                          periods: analytics.periodSales,
                          currencyCode: currencyCode,
                          khrRate: settings.usdToKhrRate,
                        ),
                        const SizedBox(height: 16),
                        _VipCustomersCard(
                          customers: analytics.vipCustomers,
                          currencyCode: currencyCode,
                          khrRate: settings.usdToKhrRate,
                        ),
                      ],
                    );

                    final rightColumn = Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _TopProductsCard(
                          products: analytics.topProducts,
                          currencyCode: currencyCode,
                          khrRate: settings.usdToKhrRate,
                        ),
                        const SizedBox(height: 16),
                        _PaymentMethodsShareCard(
                          methods: analytics.paymentMethods,
                          currencyCode: currencyCode,
                          khrRate: settings.usdToKhrRate,
                        ),
                        const SizedBox(height: 16),
                        _CategoryAndFunnelCard(
                          categories: analytics.categoryShares,
                          statusCounts: analytics.statusCounts,
                          currencyCode: currencyCode,
                          khrRate: settings.usdToKhrRate,
                        ),
                      ],
                    );

                    if (isWide) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 6, child: leftColumn),
                          const SizedBox(width: 16),
                          Expanded(flex: 5, child: rightColumn),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        leftColumn,
                        const SizedBox(height: 16),
                        rightColumn,
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DatePickerChip extends StatelessWidget {
  const _DatePickerChip({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: theme.dividerColor.withValues(alpha: 0.6)),
          color: theme.colorScheme.surface,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: const TextStyle(fontSize: 12.5)),
            const SizedBox(width: 8),
            const Icon(Icons.calendar_today_outlined, size: 15),
          ],
        ),
      ),
    );
  }
}

class _ReportKpiCard extends StatelessWidget {
  const _ReportKpiCard({
    required this.width,
    required this.accentColor,
    required this.title,
    required this.value,
    required this.subtitle,
    required this.subtitleIcon,
    required this.icon,
  });

  final double width;
  final Color accentColor;
  final String title;
  final String value;
  final String subtitle;
  final IconData subtitleIcon;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: width,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(color: accentColor, width: 4),
            ),
          ),
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(subtitleIcon, size: 13, color: accentColor),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: accentColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: accentColor, size: 22),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniMetric extends StatelessWidget {
  const _MiniMetric({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w900,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _PeriodRevenueChart extends StatelessWidget {
  const _PeriodRevenueChart({
    required this.periods,
    required this.currencyCode,
    required this.khrRate,
  });

  final List<PeriodSalesRow> periods;
  final String currencyCode;
  final double khrRate;

  @override
  Widget build(BuildContext context) {
    final maxRev = periods.fold<double>(
      1,
      (m, p) => p.revenueUsd > m ? p.revenueUsd : m,
    );

    return BarChart(
      BarChartData(
        maxY: maxRev * 1.18,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => FlLine(
            color: Colors.grey.withValues(alpha: 0.18),
            strokeWidth: 1,
          ),
        ),
        borderData: FlBorderData(show: false),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipItem: (group, _, rod, _) {
              final p = periods[group.x.toInt()];
              final money = AppFormatters.displayMoney(
                p.revenueUsd,
                currencyCode: currencyCode,
                khrRate: khrRate,
              );
              return BarTooltipItem(
                '${p.label}\n$money (${p.ordersCount} orders)',
                const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 11.5,
                ),
              );
            },
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 52,
              getTitlesWidget: (val, _) => Text(
                '\$${val.toInt()}',
                style: const TextStyle(fontSize: 10, color: Colors.grey),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (val, _) {
                final idx = val.toInt();
                if (idx < 0 || idx >= periods.length) {
                  return const SizedBox.shrink();
                }
                final label = periods[idx].key;
                final shortLabel =
                    label.length > 7 ? label.substring(5) : label;
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    shortLabel,
                    style: const TextStyle(fontSize: 10, color: Colors.grey),
                  ),
                );
              },
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < periods.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: periods[i].revenueUsd,
                  width: 18,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(6)),
                  gradient: const LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Color(0xFF2563EB), Color(0xFF38BDF8)],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _SalesByPeriodCard extends StatelessWidget {
  const _SalesByPeriodCard({
    required this.periods,
    required this.currencyCode,
    required this.khrRate,
  });

  final List<PeriodSalesRow> periods;
  final String currencyCode;
  final double khrRate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(Icons.calendar_month_rounded, color: Color(0xFF2563EB)),
                SizedBox(width: 8),
                Text(
                  'Sales by Period',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (periods.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text('No paid sales found for the selected dates.'),
              )
            else ...[
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Text('PERIOD',
                          style: TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text('ORDERS',
                          style: TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text('TOTAL REVENUE',
                          style: TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text('PERFORMANCE',
                          style: TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              ...periods.take(10).map((row) {
                return Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                          color: theme.dividerColor.withValues(alpha: 0.35)),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Text(
                          row.label,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: _CountPill('${row.ordersCount} ORDERS'),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          AppFormatters.displayMoney(
                            row.revenueUsd,
                            currencyCode: currencyCode,
                            khrRate: khrRate,
                          ),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 3,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: row.ratio.clamp(0.03, 1.0),
                            minHeight: 7,
                            backgroundColor:
                                Colors.grey.withValues(alpha: 0.16),
                            color: const Color(0xFF2563EB),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }
}

class _VipCustomersCard extends StatelessWidget {
  const _VipCustomersCard({
    required this.customers,
    required this.currencyCode,
    required this.khrRate,
  });

  final List<VipCustomerRow> customers;
  final String currencyCode;
  final double khrRate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(Icons.emoji_events_rounded, color: Color(0xFFF59E0B)),
                SizedBox(width: 8),
                Text(
                  'Top Spenders / VIP Customers',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (customers.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text('No customer spending recorded in this period.'),
              )
            else ...[
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  children: [
                    Expanded(
                      flex: 4,
                      child: Text('CUSTOMER',
                          style: TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text('ORDERS',
                          style: TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text('TOTAL SPENT',
                          style: TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text('LAST ACTIVE',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
              ...customers.take(8).map((c) {
                return Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                          color: theme.dividerColor.withValues(alpha: 0.35)),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 4,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              c.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            if (c.email.isNotEmpty)
                              Text(
                                c.email,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: _CountPill('${c.ordersCount} ORDERS'),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          AppFormatters.displayMoney(
                            c.totalSpentUsd,
                            currencyCode: currencyCode,
                            khrRate: khrRate,
                          ),
                          style: const TextStyle(
                            color: Color(0xFF10B981),
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          AppFormatters.date(c.lastActive),
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }
}

class _TopProductsCard extends StatelessWidget {
  const _TopProductsCard({
    required this.products,
    required this.currencyCode,
    required this.khrRate,
  });

  final List<TopProductRow> products;
  final String currencyCode;
  final double khrRate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(Icons.local_fire_department_rounded,
                    color: AppTheme.accentColor),
                SizedBox(width: 8),
                Text(
                  'Top Products by Revenue',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (products.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text('No product sales found in this period.'),
              )
            else ...[
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Expanded(
                      flex: 5,
                      child: Text('PRODUCT',
                          style: TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                    const Expanded(
                      flex: 2,
                      child: Text('SOLD',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text('SALES ($currencyCode)',
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
              ...products.take(8).map((p) {
                final lowStock = p.stockRemaining <= p.lowStockThreshold;
                return Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                          color: theme.dividerColor.withValues(alpha: 0.35)),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 5,
                        child: Row(
                          children: [
                            AppNetworkImage(
                              imageUrl: p.imageUrl,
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
                                    p.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                  Text(
                                    'Stock remaining: ${p.stockRemaining}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: lowStock
                                          ? AppTheme.dangerColor
                                          : theme.colorScheme.onSurfaceVariant,
                                      fontWeight: lowStock
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Center(child: _CountPill('${p.unitsSold} SOLD')),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          AppFormatters.displayMoney(
                            p.revenueUsd,
                            currencyCode: currencyCode,
                            khrRate: khrRate,
                          ),
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }
}

class _PaymentMethodsShareCard extends StatelessWidget {
  const _PaymentMethodsShareCard({
    required this.methods,
    required this.currencyCode,
    required this.khrRate,
  });

  final List<PaymentMethodShareRow> methods;
  final String currencyCode;
  final double khrRate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const palette = [
      Color(0xFF2563EB),
      Color(0xFF10B981),
      Color(0xFFF59E0B),
      Color(0xFF8B5CF6),
      Color(0xFFEF4444),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(Icons.credit_card_rounded, color: Color(0xFF6366F1)),
                SizedBox(width: 8),
                Text(
                  'Payment Methods Share',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (methods.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text('No payment transactions found in this period.'),
              )
            else ...[
              // Proportional horizontal bar showing share mix at a glance
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: SizedBox(
                  height: 10,
                  child: Row(
                    children: [
                      for (var i = 0; i < methods.length; i++)
                        if (methods[i].sharePercent > 0)
                          Expanded(
                            flex: methods[i].sharePercent,
                            child: Container(color: palette[i % palette.length]),
                          ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  children: [
                    Expanded(
                      flex: 4,
                      child: Text('METHOD',
                          style: TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text('TRANSACTIONS',
                          style: TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text('TOTAL VOLUME',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
              ...methods.asMap().entries.map((entry) {
                final m = entry.value;
                final color = palette[entry.key % palette.length];
                return Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                          color: theme.dividerColor.withValues(alpha: 0.35)),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 4,
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                m.displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '${m.sharePercent}%',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: color,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        flex: 3,
                        child: Text(
                          '${m.ordersCount} ${m.ordersCount == 1 ? 'order' : 'orders'}',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          AppFormatters.displayMoney(
                            m.totalVolumeUsd,
                            currencyCode: currencyCode,
                            khrRate: khrRate,
                          ),
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }
}

class _CategoryAndFunnelCard extends StatelessWidget {
  const _CategoryAndFunnelCard({
    required this.categories,
    required this.statusCounts,
    required this.currencyCode,
    required this.khrRate,
  });

  final List<CategoryShareRow> categories;
  final Map<String, int> statusCounts;
  final String currencyCode;
  final double khrRate;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(Icons.pie_chart_rounded, color: Color(0xFF0EA5E9)),
                SizedBox(width: 8),
                Text(
                  'Category Mix & Order Funnel',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (statusCounts.isNotEmpty) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: statusCounts.entries.map((e) {
                  return Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      '${e.key.toUpperCase()}: ${e.value}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
            ],
            if (categories.isEmpty)
              const Text('No category sales breakdown yet.')
            else
              ...categories.take(6).map(
                    (c) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  '${c.categoryName} (${c.unitsSold} sold)',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Text(
                                '${AppFormatters.displayMoney(c.revenueUsd, currencyCode: currencyCode, khrRate: khrRate)} (${c.sharePercent}%)',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: (c.sharePercent / 100).clamp(0.04, 1.0),
                              minHeight: 6,
                              backgroundColor:
                                  Colors.grey.withValues(alpha: 0.14),
                              color: const Color(0xFF0EA5E9),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ],
        ),
      ),
    );
  }
}

class _CountPill extends StatelessWidget {
  const _CountPill(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.grey.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class AdminProfileTab extends ConsumerWidget {
  const AdminProfileTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentProfileProvider).asData?.value;
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircleAvatar(
                    radius: 36,
                    child: Icon(Icons.admin_panel_settings, size: 36),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    profile?.fullName ?? 'Administrator',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  Text(profile?.email ?? ''),
                  const SizedBox(height: 8),
                  const Chip(label: Text('ROLE: ADMIN')),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => context.go('/home'),
                      icon: const Icon(Icons.storefront),
                      label: const Text('Switch to Customer Storefront'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () async {
                        await ref.read(authRepositoryProvider).signOut();
                        if (context.mounted) context.go('/login');
                      },
                      icon: const Icon(Icons.logout),
                      label: const Text('Sign Out'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
