import '../core/utils/json_parsers.dart';

class DailySalesPoint {
  const DailySalesPoint({
    required this.day,
    required this.revenue,
    required this.orders,
  });

  final String day;
  final double revenue;
  final int orders;

  factory DailySalesPoint.fromJson(Map<String, dynamic> json) {
    return DailySalesPoint(
      day: (json['day'] ?? '') as String,
      revenue: parseDouble(json['revenue']),
      orders: parseInt(json['orders']),
    );
  }
}

class LowStockProductItem {
  const LowStockProductItem({
    required this.id,
    required this.name,
    required this.price,
    required this.stockQuantity,
    required this.lowStockThreshold,
    this.primaryImageUrl,
  });

  final String id;
  final String name;
  final double price;
  final int stockQuantity;
  final int lowStockThreshold;
  final String? primaryImageUrl;

  factory LowStockProductItem.fromJson(Map<String, dynamic> json) {
    return LowStockProductItem(
      id: (json['id'] ?? '') as String,
      name: (json['name'] ?? '') as String,
      price: parseDouble(json['price']),
      stockQuantity: parseInt(json['stock_quantity']),
      lowStockThreshold: parseInt(json['low_stock_threshold'], fallback: 5),
      primaryImageUrl: json['primary_image_url'] as String?,
    );
  }
}

class MostViewedProductItem {
  const MostViewedProductItem({
    required this.id,
    required this.name,
    required this.price,
    required this.viewCount,
    required this.salesCount,
    this.primaryImageUrl,
  });

  final String id;
  final String name;
  final double price;
  final int viewCount;
  final int salesCount;
  final String? primaryImageUrl;

  factory MostViewedProductItem.fromJson(Map<String, dynamic> json) {
    return MostViewedProductItem(
      id: (json['id'] ?? '') as String,
      name: (json['name'] ?? '') as String,
      price: parseDouble(json['price']),
      viewCount: parseInt(json['view_count']),
      salesCount: parseInt(json['sales_count']),
      primaryImageUrl: json['primary_image_url'] as String?,
    );
  }
}

class AdminDashboardStats {
  const AdminDashboardStats({
    required this.totalSales,
    required this.paidTransactions,
    required this.totalOrders,
    required this.completedOrders,
    required this.pendingOrders,
    required this.totalCustomers,
    required this.totalSubscribers,
    required this.totalProducts,
    required this.lowStockProducts,
    required this.totalCoupons,
    required this.totalReviews,
    required this.dailySales,
    required this.statusBreakdown,
    required this.lowStockItems,
    required this.mostViewedItems,
  });

  final double totalSales;
  final int paidTransactions;
  final int totalOrders;
  final int completedOrders;
  final int pendingOrders;
  final int totalCustomers;
  final int totalSubscribers;
  final int totalProducts;
  final int lowStockProducts;
  final int totalCoupons;
  final int totalReviews;
  final List<DailySalesPoint> dailySales;
  final Map<String, int> statusBreakdown;
  final List<LowStockProductItem> lowStockItems;
  final List<MostViewedProductItem> mostViewedItems;

  factory AdminDashboardStats.fromJson(Map<String, dynamic> json) {
    final rawDaily = (json['daily_sales'] as List?) ?? const [];
    final rawBreakdown = (json['status_breakdown'] as Map?) ?? const {};
    final rawLowStock = (json['low_stock_items'] as List?) ?? const [];
    final rawMostViewed = (json['most_viewed_items'] as List?) ?? const [];

    return AdminDashboardStats(
      totalSales: parseDouble(json['total_sales']),
      paidTransactions: parseInt(json['paid_transactions']),
      totalOrders: parseInt(json['total_orders']),
      completedOrders: parseInt(json['completed_orders']),
      pendingOrders: parseInt(json['pending_orders']),
      totalCustomers: parseInt(json['total_customers']),
      totalSubscribers: parseInt(json['total_subscribers']),
      totalProducts: parseInt(json['total_products']),
      lowStockProducts: parseInt(json['low_stock_products']),
      totalCoupons: parseInt(json['total_coupons']),
      totalReviews: parseInt(json['total_reviews']),
      dailySales: rawDaily
          .map((e) => DailySalesPoint.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      statusBreakdown: rawBreakdown.map(
        (k, v) => MapEntry(k.toString(), parseInt(v)),
      ),
      lowStockItems: rawLowStock
          .map((e) =>
              LowStockProductItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      mostViewedItems: rawMostViewed
          .map((e) => MostViewedProductItem.fromJson(
              Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }
}
