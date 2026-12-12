import '../core/utils/formatters.dart';
import 'order.dart';
import 'product.dart';

enum ReportDatePreset {
  allTime('All Time'),
  today('Today'),
  last7Days('Last 7 Days'),
  thisMonth('This Month'),
  thisYear('This Year'),
  custom('Custom Range');

  const ReportDatePreset(this.label);
  final String label;
}

class PeriodSalesRow {
  const PeriodSalesRow({
    required this.key,
    required this.label,
    required this.ordersCount,
    required this.revenueUsd,
    required this.ratio,
  });

  final String key;
  final String label;
  final int ordersCount;
  final double revenueUsd;
  final double ratio;
}

class TopProductRow {
  const TopProductRow({
    required this.productId,
    required this.name,
    this.imageUrl,
    required this.stockRemaining,
    required this.lowStockThreshold,
    required this.unitsSold,
    required this.revenueUsd,
    this.categoryName,
  });

  final String productId;
  final String name;
  final String? imageUrl;
  final int stockRemaining;
  final int lowStockThreshold;
  final int unitsSold;
  final double revenueUsd;
  final String? categoryName;
}

class VipCustomerRow {
  const VipCustomerRow({
    required this.userId,
    required this.name,
    required this.email,
    required this.ordersCount,
    required this.totalSpentUsd,
    this.lastActive,
  });

  final String userId;
  final String name;
  final String email;
  final int ordersCount;
  final double totalSpentUsd;
  final DateTime? lastActive;
}

class PaymentMethodShareRow {
  const PaymentMethodShareRow({
    required this.methodKey,
    required this.displayName,
    required this.ordersCount,
    required this.totalVolumeUsd,
    required this.sharePercent,
  });

  final String methodKey;
  final String displayName;
  final int ordersCount;
  final double totalVolumeUsd;
  final int sharePercent;
}

class CategoryShareRow {
  const CategoryShareRow({
    required this.categoryName,
    required this.unitsSold,
    required this.revenueUsd,
    required this.sharePercent,
  });

  final String categoryName;
  final int unitsSold;
  final double revenueUsd;
  final int sharePercent;
}

class SalesReportAnalytics {
  const SalesReportAnalytics({
    required this.grossCompletedSalesUsd,
    required this.paidOrdersCount,
    required this.avgOrderValueUsd,
    required this.unitsSold,
    required this.totalFilteredOrdersCount,
    required this.pendingOrdersCount,
    required this.pendingVolumeUsd,
    required this.cancelledOrdersCount,
    required this.discountsAndCoinsUsd,
    required this.shippingCollectedUsd,
    required this.completionRatePercent,
    required this.periodSales,
    required this.topProducts,
    required this.vipCustomers,
    required this.paymentMethods,
    required this.categoryShares,
    required this.statusCounts,
  });

  final double grossCompletedSalesUsd;
  final int paidOrdersCount;
  final double avgOrderValueUsd;
  final int unitsSold;
  final int totalFilteredOrdersCount;
  final int pendingOrdersCount;
  final double pendingVolumeUsd;
  final int cancelledOrdersCount;
  final double discountsAndCoinsUsd;
  final double shippingCollectedUsd;
  final int completionRatePercent;
  final List<PeriodSalesRow> periodSales;
  final List<TopProductRow> topProducts;
  final List<VipCustomerRow> vipCustomers;
  final List<PaymentMethodShareRow> paymentMethods;
  final List<CategoryShareRow> categoryShares;
  final Map<String, int> statusCounts;

  static bool isOrderCountedPaid(OrderModel order) {
    if (order.status == 'cancelled' || order.status == 'refunded') {
      return false;
    }
    return order.paymentStatus == 'paid' ||
        order.status == 'delivered' ||
        order.status == 'confirmed';
  }

  static String formatPaymentMethod(String raw) {
    final lower = raw.trim().toLowerCase();
    return switch (lower) {
      'bakong_khqr' => 'Bakong KHQR',
      'wallet' => 'Aura Wallet',
      'cash_on_delivery' || 'cod' => 'Cash on Delivery',
      'bank_transfer' || 'bank_deposit' => 'Bank Deposit',
      'card' || 'stripe' => 'Online Card',
      'paypal' => 'PayPal',
      '' => 'Other',
      _ => raw
          .split('_')
          .where((e) => e.isNotEmpty)
          .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
          .join(' '),
    };
  }

  static ({DateTime? start, DateTime? end}) resolvePresetBounds(
    ReportDatePreset preset, {
    DateTime? nowOverride,
    DateTime? customStart,
    DateTime? customEnd,
  }) {
    final now = nowOverride ?? DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59, 999);

    return switch (preset) {
      ReportDatePreset.allTime => (start: null, end: null),
      ReportDatePreset.today => (start: todayStart, end: todayEnd),
      ReportDatePreset.last7Days => (
          start: todayStart.subtract(const Duration(days: 6)),
          end: todayEnd,
        ),
      ReportDatePreset.thisMonth => (
          start: DateTime(now.year, now.month, 1),
          end: todayEnd,
        ),
      ReportDatePreset.thisYear => (
          start: DateTime(now.year, 1, 1),
          end: todayEnd,
        ),
      ReportDatePreset.custom => (
          start: customStart != null
              ? DateTime(customStart.year, customStart.month, customStart.day)
              : null,
          end: customEnd != null
              ? DateTime(
                  customEnd.year, customEnd.month, customEnd.day, 23, 59, 59, 999)
              : null,
        ),
    };
  }

  factory SalesReportAnalytics.compute({
    required List<OrderModel> orders,
    required List<Product> products,
    DateTime? startDate,
    DateTime? endDate,
    bool groupByMonth = true,
  }) {
    final productById = {for (final p in products) p.id: p};

    final filteredOrders = orders.where((o) {
      final created = o.createdAt;
      if (created == null) return startDate == null && endDate == null;
      if (startDate != null && created.isBefore(startDate)) return false;
      if (endDate != null && created.isAfter(endDate)) return false;
      return true;
    }).toList();

    final statusCounts = <String, int>{};
    int pendingOrdersCount = 0;
    double pendingVolumeUsd = 0;
    int cancelledOrdersCount = 0;

    final paidOrders = <OrderModel>[];
    for (final o in filteredOrders) {
      statusCounts[o.status] = (statusCounts[o.status] ?? 0) + 1;
      if (o.status == 'cancelled' || o.status == 'refunded') {
        cancelledOrdersCount++;
      } else if (isOrderCountedPaid(o)) {
        paidOrders.add(o);
      } else {
        pendingOrdersCount++;
        pendingVolumeUsd += o.totalAmount;
      }
    }

    double grossCompletedSalesUsd = 0;
    int unitsSold = 0;
    double discountsAndCoinsUsd = 0;
    double shippingCollectedUsd = 0;

    final periodAcc = <String, ({String label, int orders, double revenue, DateTime sortKey})>{};
    final productAcc = <String, ({
      String id,
      String name,
      String? imageUrl,
      int stock,
      int lowThreshold,
      int units,
      double sales,
      String? categoryName,
    })>{};
    final customerAcc = <String, ({
      String userId,
      String name,
      String email,
      int orders,
      double spent,
      DateTime? lastActive,
    })>{};
    final methodAcc = <String, ({String display, int orders, double volume})>{};
    final categoryAcc = <String, ({int units, double revenue})>{};

    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    const shortMonths = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];

    for (final o in paidOrders) {
      grossCompletedSalesUsd += o.totalAmount;
      discountsAndCoinsUsd += o.discountAmount + o.coinDiscountAmount;
      shippingCollectedUsd += o.shippingFee;

      // 1. Period accumulation
      final dt = o.createdAt ?? DateTime.now();
      final String pKey;
      final String pLabel;
      final DateTime pSort;
      if (groupByMonth) {
        pKey = '${dt.year}-${dt.month.toString().padLeft(2, '0')}';
        pLabel = '${months[dt.month - 1]} ${dt.year}';
        pSort = DateTime(dt.year, dt.month);
      } else {
        pKey =
            '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
        pLabel = '${shortMonths[dt.month - 1]} ${dt.day}, ${dt.year}';
        pSort = DateTime(dt.year, dt.month, dt.day);
      }
      final prevP = periodAcc[pKey];
      periodAcc[pKey] = (
        label: pLabel,
        orders: (prevP?.orders ?? 0) + 1,
        revenue: (prevP?.revenue ?? 0) + o.totalAmount,
        sortKey: pSort,
      );

      // 2. Payment method accumulation
      final methodKey = o.paymentMethod.trim().isEmpty
          ? 'other'
          : o.paymentMethod.trim().toLowerCase();
      final prevM = methodAcc[methodKey];
      methodAcc[methodKey] = (
        display: formatPaymentMethod(methodKey),
        orders: (prevM?.orders ?? 0) + 1,
        volume: (prevM?.volume ?? 0) + o.totalAmount,
      );

      // 3. VIP customer accumulation
      final custKey = o.userId;
      final prevC = customerAcc[custKey];
      final existingLast = prevC?.lastActive;
      final DateTime? latest = (existingLast == null ||
              (o.createdAt != null && o.createdAt!.isAfter(existingLast)))
          ? o.createdAt
          : existingLast;
      customerAcc[custKey] = (
        userId: custKey,
        name: (o.customerName?.trim().isNotEmpty == true)
            ? o.customerName!.trim()
            : 'Customer',
        email: o.customerEmail ?? '',
        orders: (prevC?.orders ?? 0) + 1,
        spent: (prevC?.spent ?? 0) + o.totalAmount,
        lastActive: latest,
      );

      // 4. Items -> Top Products + Category Share
      for (final item in o.items) {
        unitsSold += item.quantity;
        final catalogProduct =
            item.productId != null ? productById[item.productId!] : null;
        final prodKey = item.productId ?? item.productName;
        final catName = catalogProduct?.category?.name ?? 'Uncategorized';

        final prevProd = productAcc[prodKey];
        productAcc[prodKey] = (
          id: prodKey,
          name: item.productName.isNotEmpty
              ? item.productName
              : (catalogProduct?.name ?? 'Product'),
          imageUrl: item.productImageUrl ?? catalogProduct?.primaryImageUrl,
          stock: catalogProduct?.stockQuantity ?? prevProd?.stock ?? 0,
          lowThreshold: catalogProduct?.lowStockThreshold ?? 5,
          units: (prevProd?.units ?? 0) + item.quantity,
          sales: (prevProd?.sales ?? 0) + item.lineTotal,
          categoryName: catName,
        );

        final prevCat = categoryAcc[catName];
        categoryAcc[catName] = (
          units: (prevCat?.units ?? 0) + item.quantity,
          revenue: (prevCat?.revenue ?? 0) + item.lineTotal,
        );
      }
    }

    final sortedPeriodEntries = periodAcc.entries.toList()
      ..sort((a, b) => b.value.sortKey.compareTo(a.value.sortKey));
    final maxPeriodRev = sortedPeriodEntries.fold<double>(
      0,
      (m, e) => e.value.revenue > m ? e.value.revenue : m,
    );
    final periodSales = sortedPeriodEntries.map((e) {
      final ratio =
          maxPeriodRev > 0 ? (e.value.revenue / maxPeriodRev).clamp(0.0, 1.0) : 0.0;
      return PeriodSalesRow(
        key: e.key,
        label: e.value.label,
        ordersCount: e.value.orders,
        revenueUsd: e.value.revenue,
        ratio: ratio,
      );
    }).toList();

    final topProducts = productAcc.values
        .map(
          (v) => TopProductRow(
            productId: v.id,
            name: v.name,
            imageUrl: v.imageUrl,
            stockRemaining: v.stock,
            lowStockThreshold: v.lowThreshold,
            unitsSold: v.units,
            revenueUsd: v.sales,
            categoryName: v.categoryName,
          ),
        )
        .toList()
      ..sort((a, b) => b.revenueUsd.compareTo(a.revenueUsd));

    final vipCustomers = customerAcc.values
        .map(
          (v) => VipCustomerRow(
            userId: v.userId,
            name: v.name,
            email: v.email,
            ordersCount: v.orders,
            totalSpentUsd: v.spent,
            lastActive: v.lastActive,
          ),
        )
        .toList()
      ..sort((a, b) => b.totalSpentUsd.compareTo(a.totalSpentUsd));

    final paymentMethods = methodAcc.entries.map((e) {
      final pct = grossCompletedSalesUsd > 0
          ? ((e.value.volume / grossCompletedSalesUsd) * 100).round()
          : (paidOrders.isNotEmpty
              ? ((e.value.orders / paidOrders.length) * 100).round()
              : 0);
      return PaymentMethodShareRow(
        methodKey: e.key,
        displayName: e.value.display,
        ordersCount: e.value.orders,
        totalVolumeUsd: e.value.volume,
        sharePercent: pct,
      );
    }).toList()
      ..sort((a, b) => b.totalVolumeUsd.compareTo(a.totalVolumeUsd));

    final totalCatRev = categoryAcc.values.fold<double>(
      0,
      (sum, c) => sum + c.revenue,
    );
    final categoryShares = categoryAcc.entries.map((e) {
      final pct = totalCatRev > 0
          ? ((e.value.revenue / totalCatRev) * 100).round()
          : 0;
      return CategoryShareRow(
        categoryName: e.key,
        unitsSold: e.value.units,
        revenueUsd: e.value.revenue,
        sharePercent: pct,
      );
    }).toList()
      ..sort((a, b) => b.revenueUsd.compareTo(a.revenueUsd));

    final paidOrdersCount = paidOrders.length;
    final avgOrderValueUsd =
        paidOrdersCount > 0 ? grossCompletedSalesUsd / paidOrdersCount : 0.0;
    final completionRatePercent = filteredOrders.isNotEmpty
        ? ((paidOrdersCount / filteredOrders.length) * 100).round()
        : 0;

    return SalesReportAnalytics(
      grossCompletedSalesUsd: grossCompletedSalesUsd,
      paidOrdersCount: paidOrdersCount,
      avgOrderValueUsd: avgOrderValueUsd,
      unitsSold: unitsSold,
      totalFilteredOrdersCount: filteredOrders.length,
      pendingOrdersCount: pendingOrdersCount,
      pendingVolumeUsd: pendingVolumeUsd,
      cancelledOrdersCount: cancelledOrdersCount,
      discountsAndCoinsUsd: discountsAndCoinsUsd,
      shippingCollectedUsd: shippingCollectedUsd,
      completionRatePercent: completionRatePercent,
      periodSales: periodSales,
      topProducts: topProducts,
      vipCustomers: vipCustomers,
      paymentMethods: paymentMethods,
      categoryShares: categoryShares,
      statusCounts: statusCounts,
    );
  }

  String toCsv({required String presetLabel}) {
    String csvEscape(String v) => '"${v.replaceAll('"', '""')}"';
    final buf = StringBuffer()
      ..writeln('AuraStore Sales & Financial Report,$presetLabel')
      ..writeln(
        'Gross Completed Sales (USD),Paid Orders,Average Order Value (USD),Units Sold,Discounts & Coins (USD),Shipping Collected (USD)',
      )
      ..writeln(
        '${grossCompletedSalesUsd.toStringAsFixed(2)},$paidOrdersCount,${avgOrderValueUsd.toStringAsFixed(2)},$unitsSold,${discountsAndCoinsUsd.toStringAsFixed(2)},${shippingCollectedUsd.toStringAsFixed(2)}',
      )
      ..writeln()
      ..writeln('--- Sales by Period ---')
      ..writeln('Period,Orders,Total Revenue (USD)')
      ..writeAll(
        periodSales.map((p) =>
            '${csvEscape(p.label)},${p.ordersCount},${p.revenueUsd.toStringAsFixed(2)}\n'),
      )
      ..writeln()
      ..writeln('--- Top Products by Revenue ---')
      ..writeln('Product,Category,Units Sold,Stock Remaining,Sales (USD)')
      ..writeAll(
        topProducts.map((p) =>
            '${csvEscape(p.name)},${csvEscape(p.categoryName ?? '')},${p.unitsSold},${p.stockRemaining},${p.revenueUsd.toStringAsFixed(2)}\n'),
      )
      ..writeln()
      ..writeln('--- Top Spenders / VIP Customers ---')
      ..writeln('Customer,Email,Orders,Total Spent (USD),Last Active')
      ..writeAll(
        vipCustomers.map((c) =>
            '${csvEscape(c.name)},${csvEscape(c.email)},${c.ordersCount},${c.totalSpentUsd.toStringAsFixed(2)},${csvEscape(AppFormatters.date(c.lastActive))}\n'),
      )
      ..writeln()
      ..writeln('--- Payment Methods Share ---')
      ..writeln('Method,Transactions,Share (%),Total Volume (USD)')
      ..writeAll(
        paymentMethods.map((m) =>
            '${csvEscape(m.displayName)},${m.ordersCount},${m.sharePercent}%,${m.totalVolumeUsd.toStringAsFixed(2)}\n'),
      );
    return buf.toString();
  }
}
