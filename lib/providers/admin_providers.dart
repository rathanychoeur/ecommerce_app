import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/admin_dashboard_stats.dart';
import '../models/admin_extras.dart';
import '../models/category.dart';
import '../models/coin_models.dart';
import '../models/order.dart';
import '../models/payment.dart';
import '../models/product.dart';
import '../models/profile.dart';
import '../models/review.dart';
import '../models/store_content.dart';
import '../models/support_and_returns.dart';
import '../models/wallet_models.dart';
import 'auth_providers.dart';
import 'catalog_providers.dart';
import 'supabase_providers.dart';

class AdminCurrencyNotifier extends Notifier<String> {
  @override
  String build() => 'USD';

  void setCurrency(String code) {
    state = code == 'KHR' ? 'KHR' : 'USD';
  }
}

final adminCurrencyProvider =
    NotifierProvider<AdminCurrencyNotifier, String>(
  AdminCurrencyNotifier.new,
);

final adminStatsProvider = FutureProvider<AdminDashboardStats>((ref) async {
  final isAdmin = ref.watch(isAdminProvider);
  if (!isAdmin) throw StateError('Admin access required');
  return ref.watch(adminRepositoryProvider).fetchDashboardStats();
});

final adminProductsProvider = FutureProvider<List<Product>>((ref) async {
  final isAdmin = ref.watch(isAdminProvider);
  if (!isAdmin) return const [];
  return ref.watch(adminRepositoryProvider).fetchAllProducts();
});

class PaginatedAdminProductsNotifier extends AsyncNotifier<PaginatedProductsState> {
  static const int pageSize = 25;

  @override
  Future<PaginatedProductsState> build() async {
    final isAdmin = ref.watch(isAdminProvider);
    if (!isAdmin) return const PaginatedProductsState(hasMore: false);
    final items = await ref
        .watch(adminRepositoryProvider)
        .fetchAllProducts(limit: pageSize, offset: 0);
    return PaginatedProductsState(
      items: items,
      hasMore: items.length >= pageSize,
    );
  }

  Future<void> loadMore() async {
    final current = state.asData?.value;
    if (current == null || current.isLoadingMore || !current.hasMore) return;
    state = AsyncData(current.copyWith(isLoadingMore: true));
    try {
      final next = await ref
          .read(adminRepositoryProvider)
          .fetchAllProducts(limit: pageSize, offset: current.items.length);
      state = AsyncData(
        PaginatedProductsState(
          items: [...current.items, ...next],
          hasMore: next.length >= pageSize,
          isLoadingMore: false,
        ),
      );
    } catch (_) {
      state = AsyncData(current.copyWith(isLoadingMore: false));
    }
  }
}

final paginatedAdminProductsProvider =
    AsyncNotifierProvider<PaginatedAdminProductsNotifier, PaginatedProductsState>(
  PaginatedAdminProductsNotifier.new,
);

class PaginatedAdminOrdersState {
  const PaginatedAdminOrdersState({
    this.items = const [],
    this.hasMore = true,
    this.isLoadingMore = false,
  });

  final List<OrderModel> items;
  final bool hasMore;
  final bool isLoadingMore;

  PaginatedAdminOrdersState copyWith({
    List<OrderModel>? items,
    bool? hasMore,
    bool? isLoadingMore,
  }) =>
      PaginatedAdminOrdersState(
        items: items ?? this.items,
        hasMore: hasMore ?? this.hasMore,
        isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      );
}

class PaginatedAdminOrdersNotifier
    extends AsyncNotifier<PaginatedAdminOrdersState> {
  static const int pageSize = 25;

  @override
  Future<PaginatedAdminOrdersState> build() async {
    final isAdmin = ref.watch(isAdminProvider);
    if (!isAdmin) return const PaginatedAdminOrdersState(hasMore: false);
    final items = await ref
        .watch(adminRepositoryProvider)
        .fetchAllOrders(limit: pageSize, offset: 0);
    return PaginatedAdminOrdersState(
      items: items,
      hasMore: items.length >= pageSize,
    );
  }

  Future<void> loadMore() async {
    final current = state.asData?.value;
    if (current == null || current.isLoadingMore || !current.hasMore) return;
    state = AsyncData(current.copyWith(isLoadingMore: true));
    try {
      final next = await ref
          .read(adminRepositoryProvider)
          .fetchAllOrders(limit: pageSize, offset: current.items.length);
      state = AsyncData(
        PaginatedAdminOrdersState(
          items: [...current.items, ...next],
          hasMore: next.length >= pageSize,
          isLoadingMore: false,
        ),
      );
    } catch (_) {
      state = AsyncData(current.copyWith(isLoadingMore: false));
    }
  }
}

final paginatedAdminOrdersProvider =
    AsyncNotifierProvider<PaginatedAdminOrdersNotifier, PaginatedAdminOrdersState>(
  PaginatedAdminOrdersNotifier.new,
);

final adminReturnRequestsProvider =
    FutureProvider<List<ReturnRequestModel>>((ref) async {
  final isAdmin = ref.watch(isAdminProvider);
  if (!isAdmin) return const [];
  return ref.watch(supportRepositoryProvider).adminFetchAllReturnRequests();
});

final adminSupportTicketsProvider =
    FutureProvider<List<SupportTicketModel>>((ref) async {
  final isAdmin = ref.watch(isAdminProvider);
  if (!isAdmin) return const [];
  return ref.watch(supportRepositoryProvider).adminFetchAllTickets();
});

final adminAuditLogsProvider =
    FutureProvider<List<AdminAuditLogModel>>((ref) async {
  final isAdmin = ref.watch(isAdminProvider);
  if (!isAdmin) return const [];
  return ref.watch(supportRepositoryProvider).adminFetchAuditLogs(limit: 120);
});

final adminCategoriesProvider = FutureProvider<List<Category>>((ref) async {
  final isAdmin = ref.watch(isAdminProvider);
  if (!isAdmin) return const [];
  return ref.watch(adminRepositoryProvider).fetchAllCategories();
});

final adminOrdersProvider = FutureProvider<List<OrderModel>>((ref) async {
  final isAdmin = ref.watch(isAdminProvider);
  if (!isAdmin) return const [];
  return ref.watch(adminRepositoryProvider).fetchAllOrders();
});

final adminCustomersProvider = FutureProvider<List<Profile>>((ref) async {
  final isAdmin = ref.watch(isAdminProvider);
  if (!isAdmin) return const [];
  return ref.watch(adminRepositoryProvider).fetchAllCustomers();
});

final adminPaymentsProvider = FutureProvider<List<PaymentModel>>((ref) async {
  final isAdmin = ref.watch(isAdminProvider);
  if (!isAdmin) return const [];
  return ref.watch(adminRepositoryProvider).fetchAllPayments();
});

final adminReviewsProvider = FutureProvider<List<Review>>((ref) async {
  final isAdmin = ref.watch(isAdminProvider);
  if (!isAdmin) return const [];
  return ref.watch(adminRepositoryProvider).fetchAllReviews();
});

final adminCouponsProvider = FutureProvider<List<CouponModel>>((ref) async {
  final isAdmin = ref.watch(isAdminProvider);
  if (!isAdmin) return const [];
  return ref.watch(adminRepositoryProvider).fetchCoupons();
});

final adminSubscribersProvider =
    FutureProvider<List<SubscriberModel>>((ref) async {
  final isAdmin = ref.watch(isAdminProvider);
  if (!isAdmin) return const [];
  return ref.watch(adminRepositoryProvider).fetchSubscribers();
});

final adminShippingMethodsProvider =
    FutureProvider<List<ShippingMethodModel>>((ref) async {
  final isAdmin = ref.watch(isAdminProvider);
  if (!isAdmin) return const [];
  return ref.watch(adminRepositoryProvider).fetchAllShippingMethods();
});

final adminShippingRatesProvider =
    FutureProvider<List<ShippingRateModel>>((ref) async {
  final isAdmin = ref.watch(isAdminProvider);
  if (!isAdmin) return const [];
  return ref.watch(adminRepositoryProvider).fetchShippingRates();
});

final adminColorsProvider = FutureProvider<List<AttributeOption>>((ref) async {
  final isAdmin = ref.watch(isAdminProvider);
  if (!isAdmin) return const [];
  return ref.watch(adminRepositoryProvider).fetchColors();
});

final adminSizesProvider = FutureProvider<List<AttributeOption>>((ref) async {
  final isAdmin = ref.watch(isAdminProvider);
  if (!isAdmin) return const [];
  return ref.watch(adminRepositoryProvider).fetchSizes();
});

final adminBannersProvider = FutureProvider<List<StoreBanner>>((ref) async {
  final isAdmin = ref.watch(isAdminProvider);
  if (!isAdmin) return const [];
  return ref.watch(adminRepositoryProvider).fetchAllBanners();
});

final adminServicesProvider =
    FutureProvider<List<StoreServiceItem>>((ref) async {
  final isAdmin = ref.watch(isAdminProvider);
  if (!isAdmin) return const [];
  return ref.watch(adminRepositoryProvider).fetchAllServices();
});

final adminFaqsProvider = FutureProvider<List<FaqItem>>((ref) async {
  final isAdmin = ref.watch(isAdminProvider);
  if (!isAdmin) return const [];
  return ref.watch(adminRepositoryProvider).fetchAllFaqs();
});

final adminCountriesProvider = FutureProvider<List<CountryItem>>((ref) async {
  final isAdmin = ref.watch(isAdminProvider);
  if (!isAdmin) return const [];
  return ref.watch(adminRepositoryProvider).fetchCountries();
});

final adminStoreSettingsProvider =
    FutureProvider<StoreSettingsModel>((ref) async {
  final isAdmin = ref.watch(isAdminProvider);
  if (!isAdmin) return const StoreSettingsModel();
  return ref.watch(adminRepositoryProvider).fetchStoreSettings();
});

final adminCoinCampaignsProvider =
    FutureProvider<List<CoinCampaignModel>>((ref) async {
  final isAdmin = ref.watch(isAdminProvider);
  if (!isAdmin) return const [];
  return ref.watch(adminRepositoryProvider).fetchAllCoinCampaigns();
});

final adminWalletDepositsProvider =
    FutureProvider<List<WalletDepositModel>>((ref) async {
  final isAdmin = ref.watch(isAdminProvider);
  if (!isAdmin) return const [];
  return ref.watch(adminRepositoryProvider).fetchAllWalletDeposits();
});

final adminWalletWithdrawalsProvider =
    FutureProvider<List<WalletWithdrawalModel>>((ref) async {
  final isAdmin = ref.watch(isAdminProvider);
  if (!isAdmin) return const [];
  return ref.watch(adminRepositoryProvider).fetchAllWalletWithdrawals();
});

final adminWalletsProvider =
    FutureProvider<Map<String, WalletModel>>((ref) async {
  final isAdmin = ref.watch(isAdminProvider);
  if (!isAdmin) return const {};
  return ref.watch(adminRepositoryProvider).fetchAllWallets();
});
