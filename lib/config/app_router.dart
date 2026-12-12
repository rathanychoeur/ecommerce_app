import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/theme/app_theme.dart';
import '../features/admin/admin_dashboard_screen.dart';
import '../features/admin/admin_unauthorized_screen.dart';
import '../features/auth/forgot_password_screen.dart';
import '../features/auth/login_screen.dart';
import '../features/auth/onboarding_screen.dart';
import '../features/auth/register_screen.dart';
import '../features/auth/reset_password_screen.dart';
import '../features/auth/splash_screen.dart';
import '../features/cart/checkout_screen.dart';
import '../features/cart/shopping_cart_screen.dart';
import '../features/home/category_listing_screen.dart';
import '../features/home/customer_shell.dart';
import '../features/home/home_screen.dart';
import '../features/home/search_screen.dart';
import '../features/orders/order_details_screen.dart';
import '../features/orders/order_history_screen.dart';
import '../features/orders/order_success_screen.dart';
import '../features/orders/order_tracking_screen.dart';
import '../features/orders/payment_screen.dart';
import '../features/products/flash_deals_screen.dart';
import '../features/products/product_details_screen.dart';
import '../features/products/product_listing_screen.dart';
import '../features/profile/about_store_screen.dart';
import '../features/profile/address_management_screen.dart';
import '../features/profile/customer_profile_screen.dart';
import '../features/profile/faqs_screen.dart';
import '../features/profile/notifications_screen.dart';
import '../features/profile/settings_screen.dart';
import '../features/profile/wishlist_screen.dart';
import '../features/rewards/rewards_hub_screen.dart';
import '../features/support/support_center_screen.dart';
import '../features/wallet/wallet_screen.dart';
import '../models/support_and_returns.dart';
import '../providers/auth_providers.dart';
import '../repositories/order_repository.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

GoRouter createAppRouter(WidgetRef ref, {bool adminEntry = false}) {
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/splash',
    redirect: (context, state) {
      final uid = ref.read(currentUserIdProvider);
      final loc = state.matchedLocation;

      // Catch custom-scheme OAuth / password-recovery deep links
      // (e.g. ecommerceapp://auth-callback/?code=...) before GoRouter errors.
      if (state.uri.scheme == 'ecommerceapp' ||
          state.uri.host == 'auth-callback') {
        if (uid != null) {
          return adminEntry ? '/admin' : '/home';
        }
        return '/auth-callback';
      }

      const protectedRoutes = [
        '/checkout',
        '/addresses',
        '/orders',
        '/notifications',
        '/settings',
        '/wallet',
      ];

      final isProtected = protectedRoutes.any((p) => loc.startsWith(p)) ||
          loc.startsWith('/payment/') ||
          loc.startsWith('/order-success/');

      if (isProtected && uid == null) {
        return '/login';
      }

      if (loc.startsWith('/admin') &&
          loc != '/admin-unauthorized' &&
          loc != '/admin-login') {
        if (uid == null) return '/admin-login';
        final profileAsync = ref.read(currentProfileProvider);
        final profile = profileAsync.asData?.value;
        if (!profileAsync.isLoading &&
            profile != null &&
            !profile.isStaffOrAdmin) {
          return '/admin-unauthorized';
        }
      }

      return null;
    },
    errorBuilder: (context, state) {
      return _AuthCallbackScreen(adminEntry: adminEntry);
    },
    routes: [
      GoRoute(
        path: '/auth-callback',
        builder: (_, _) => _AuthCallbackScreen(adminEntry: adminEntry),
      ),
      GoRoute(
        path: '/splash',
        builder: (_, _) => SplashScreen(adminEntry: adminEntry),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (_, _) => const OnboardingScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (_, _) => LoginScreen(adminOnly: adminEntry),
      ),
      GoRoute(
        path: '/admin-login',
        builder: (_, _) => const LoginScreen(adminOnly: true),
      ),
      GoRoute(
        path: '/register',
        builder: (_, _) => const RegisterScreen(),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (_, _) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: '/reset-password',
        builder: (_, _) => const ResetPasswordScreen(),
      ),
      GoRoute(
        path: '/admin',
        builder: (_, _) => const AdminDashboardScreen(),
      ),
      GoRoute(
        path: '/admin-unauthorized',
        builder: (_, _) => const AdminUnauthorizedScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            CustomerShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (_, _) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/categories',
                builder: (_, _) => const CategoryListingScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/cart',
                builder: (_, _) => const ShoppingCartScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/wishlist',
                builder: (_, _) => const WishlistScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                builder: (_, _) => const CustomerProfileScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/products',
        builder: (_, _) => const ProductListingScreen(),
      ),
      GoRoute(
        path: '/products/:id',
        builder: (_, state) => ProductDetailsScreen(
          productId: state.pathParameters['id']!,
        ),
      ),
      GoRoute(
        path: '/search',
        builder: (_, _) => const SearchScreen(),
      ),
      GoRoute(
        path: '/checkout',
        builder: (_, state) => CheckoutScreen(
          buyNowItem: state.extra is BuyNowOrderItem
              ? state.extra as BuyNowOrderItem
              : null,
          selectedCartItemIds: state.extra is List<String>
              ? state.extra as List<String>
              : null,
        ),
      ),
      GoRoute(
        path: '/addresses',
        builder: (_, _) => const AddressManagementScreen(),
      ),
      GoRoute(
        path: '/payment/:paymentId',
        builder: (_, state) => PaymentScreen(
          paymentId: state.pathParameters['paymentId']!,
        ),
      ),
      GoRoute(
        path: '/order-success/:orderId',
        builder: (_, state) => OrderSuccessScreen(
          orderId: state.pathParameters['orderId']!,
        ),
      ),
      GoRoute(
        path: '/orders',
        builder: (_, _) => const OrderHistoryScreen(),
      ),
      GoRoute(
        path: '/orders/:orderId',
        builder: (_, state) => OrderDetailsScreen(
          orderId: state.pathParameters['orderId']!,
        ),
      ),
      GoRoute(
        path: '/orders/:orderId/tracking',
        builder: (_, state) => OrderTrackingScreen(
          orderId: state.pathParameters['orderId']!,
        ),
      ),
      GoRoute(
        path: '/notifications',
        builder: (_, _) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/settings',
        builder: (_, _) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/faqs',
        builder: (_, _) => const FaqsScreen(),
      ),
      GoRoute(
        path: '/support',
        builder: (_, state) {
          final map = state.extra is Map ? state.extra as Map : null;
          return SupportCenterScreen(
            initialOrderId: map?['orderId'] as String?,
            initialOrderNumber: map?['orderNumber'] as String?,
          );
        },
      ),
      GoRoute(
        path: '/support/ticket/:ticketId',
        builder: (_, state) => SupportTicketChatScreen(
          ticketId: state.pathParameters['ticketId']!,
          initialTicket: state.extra is SupportTicketModel
              ? state.extra as SupportTicketModel
              : null,
        ),
      ),
      GoRoute(
        path: '/rewards',
        builder: (_, _) => const RewardsHubScreen(),
      ),
      GoRoute(
        path: '/deals',
        builder: (_, _) => const FlashDealsScreen(),
      ),
      GoRoute(
        path: '/about',
        builder: (_, _) => const StoreAboutScreen(),
      ),
      GoRoute(
        path: '/wallet',
        builder: (_, _) => const WalletScreen(),
      ),
    ],
  );
}

class _AuthCallbackScreen extends ConsumerStatefulWidget {
  const _AuthCallbackScreen({required this.adminEntry});
  final bool adminEntry;

  @override
  ConsumerState<_AuthCallbackScreen> createState() =>
      _AuthCallbackScreenState();
}

class _AuthCallbackScreenState extends ConsumerState<_AuthCallbackScreen> {
  bool _timedOut = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _timedOut = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final uid = ref.watch(currentUserIdProvider);
    if (uid != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          context.go(widget.adminEntry ? '/admin' : '/home');
        }
      });
    }

    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: const BoxDecoration(
                  gradient: AppTheme.commerceGradient,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.shopping_bag_rounded,
                  color: Colors.white,
                  size: 36,
                ),
              ),
              const SizedBox(height: 18),
              if (!_timedOut) ...[
                const CircularProgressIndicator(color: AppTheme.accentColor),
                const SizedBox(height: 14),
                const Text(
                  'Completing Sign-In...',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ] else ...[
                const Text(
                  'Returned from Sign-In',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.accentColor,
                  ),
                  onPressed: () =>
                      context.go(widget.adminEntry ? '/admin' : '/home'),
                  child: const Text('Continue to AuraStore'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
