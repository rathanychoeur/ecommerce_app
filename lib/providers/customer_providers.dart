import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/utils/formatters.dart';
import '../models/address.dart';
import '../models/app_notification.dart';
import '../models/coin_models.dart';
import '../models/order.dart';
import '../models/recommended_product.dart';
import '../models/support_and_returns.dart';
import '../models/wallet_models.dart';
import '../models/wishlist_item.dart';
import 'auth_providers.dart';
import 'supabase_providers.dart';

final addressesProvider = FutureProvider<List<Address>>((ref) async {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return const [];
  return ref.watch(addressRepositoryProvider).fetchAddresses();
});

final wishlistProvider = FutureProvider<List<WishlistItem>>((ref) async {
  ref.watch(currentUserIdProvider);
  return ref.watch(wishlistRepositoryProvider).fetchWishlist();
});

final wishlistedIdsProvider = Provider<Set<String>>((ref) {
  final items = ref.watch(wishlistProvider).asData?.value ?? const [];
  return items.map((e) => e.productId).toSet();
});

final myOrdersProvider = FutureProvider<List<OrderModel>>((ref) async {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return const [];
  return ref.watch(orderRepositoryProvider).fetchMyOrders();
});

final orderDetailProvider =
    FutureProvider.family<OrderModel, String>((ref, orderId) {
  return ref.watch(orderRepositoryProvider).fetchOrderById(orderId);
});

final orderRealtimeProvider =
    StreamProvider.family<OrderModel, String>((ref, orderId) {
  return ref.watch(orderRepositoryProvider).watchOrder(orderId);
});

final notificationsStreamProvider =
    StreamProvider<List<AppNotification>>((ref) {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(notificationRepositoryProvider).watchNotifications();
});

final unreadNotificationCountProvider = Provider<int>((ref) {
  final list = ref.watch(notificationsStreamProvider).asData?.value ?? const [];
  return list.where((n) => !n.isRead).length;
});

final recommendedProductsProvider =
    FutureProvider<List<RecommendedProduct>>((ref) {
  ref.watch(currentUserIdProvider);
  return ref.watch(recommendationRepositoryProvider).fetchRecommendations(limit: 10);
});

final storeSettingsProvider = FutureProvider<StoreSettingsModel>((ref) async {
  final settings = await ref.watch(coinRepositoryProvider).fetchStoreSettings();
  AppFormatters.khrPerUsd = settings.usdToKhrRate;
  return settings;
});

final activeCoinCampaignsProvider =
    FutureProvider<List<CoinCampaignModel>>((ref) async {
  return ref.watch(coinRepositoryProvider).fetchActiveCampaigns();
});

final myCoinClaimsProvider = FutureProvider<List<CoinClaimModel>>((ref) async {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return const [];
  return ref.watch(coinRepositoryProvider).fetchMyClaims();
});

final claimedCampaignIdsProvider = Provider<Set<String>>((ref) {
  final list = ref.watch(myCoinClaimsProvider).asData?.value ?? const [];
  return list.map((e) => e.campaignId).toSet();
});

final myCoinTransactionsProvider =
    FutureProvider<List<CoinTransactionModel>>((ref) async {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return const [];
  return ref.watch(coinRepositoryProvider).fetchMyTransactions();
});

final myWalletProvider = FutureProvider<WalletModel?>((ref) async {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return null;
  return ref.watch(walletRepositoryProvider).fetchOrCreateMyWallet();
});

final myWalletTransactionsProvider =
    FutureProvider<List<WalletTransactionModel>>((ref) async {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return const [];
  return ref.watch(walletRepositoryProvider).fetchMyTransactions();
});

final myWalletDepositsProvider =
    FutureProvider<List<WalletDepositModel>>((ref) async {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return const [];
  return ref.watch(walletRepositoryProvider).fetchMyDeposits();
});

final myWalletWithdrawalsProvider =
    FutureProvider<List<WalletWithdrawalModel>>((ref) async {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return const [];
  return ref.watch(walletRepositoryProvider).fetchMyWithdrawals();
});

final orderReturnRequestProvider =
    FutureProvider.family<ReturnRequestModel?, String>((ref, orderId) async {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return null;
  return ref.watch(supportRepositoryProvider).fetchReturnRequestForOrder(orderId);
});

final mySupportTicketsProvider =
    FutureProvider<List<SupportTicketModel>>((ref) async {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return const [];
  return ref.watch(supportRepositoryProvider).fetchMyTickets();
});

final supportTicketMessagesProvider =
    StreamProvider.family<List<SupportMessageModel>, String>((ref, ticketId) {
  return ref.watch(supportRepositoryProvider).watchTicketMessages(ticketId);
});

final myWalletRequestsProvider =
    FutureProvider<List<WalletRequestModel>>((ref) async {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return const [];
  return ref.watch(walletRepositoryProvider).fetchMyMoneyRequests();
});

final myWalletVouchersProvider =
    FutureProvider<List<WalletVoucherModel>>((ref) async {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return const [];
  return ref.watch(walletRepositoryProvider).fetchMyVouchers();
});

final myWalletCardsProvider =
    FutureProvider<List<WalletCardModel>>((ref) async {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return const [];
  return ref.watch(walletRepositoryProvider).fetchMyCards();
});

class WalletBalanceHiddenNotifier extends Notifier<bool> {
  @override
  bool build() => ref.watch(localPreferencesServiceProvider).walletBalanceHidden;

  Future<void> toggle() async {
    final next = !state;
    state = next;
    await ref.read(localPreferencesServiceProvider).setWalletBalanceHidden(next);
  }
}

final walletBalanceHiddenProvider =
    NotifierProvider<WalletBalanceHiddenNotifier, bool>(
  WalletBalanceHiddenNotifier.new,
);
