import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/constants/app_constants.dart';
import '../../providers/auth_providers.dart';
import '../../providers/cart_providers.dart';
import '../../providers/customer_providers.dart';

class CustomerShell extends ConsumerWidget {
  const CustomerShell({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cartCount = ref.watch(cartItemCountProvider);
    final unreadNotifs = ref.watch(unreadNotificationCountProvider);
    final isAdmin = ref.watch(isAdminProvider);
    final width = MediaQuery.sizeOf(context).width;
    final useRail = width >= AppConstants.tabletBreakpoint;

    final destinations = [
      const NavigationDestination(
        icon: Icon(Icons.home_outlined),
        selectedIcon: Icon(Icons.home),
        label: 'Home',
      ),
      const NavigationDestination(
        icon: Icon(Icons.grid_view_outlined),
        selectedIcon: Icon(Icons.grid_view_rounded),
        label: 'Categories',
      ),
      NavigationDestination(
        icon: Badge.count(
          count: cartCount,
          isLabelVisible: cartCount > 0,
          child: const Icon(Icons.shopping_cart_outlined),
        ),
        selectedIcon: Badge.count(
          count: cartCount,
          isLabelVisible: cartCount > 0,
          child: const Icon(Icons.shopping_cart),
        ),
        label: 'Cart',
      ),
      const NavigationDestination(
        icon: Icon(Icons.favorite_outline),
        selectedIcon: Icon(Icons.favorite),
        label: 'Wishlist',
      ),
      NavigationDestination(
        icon: Badge.count(
          count: unreadNotifs,
          isLabelVisible: unreadNotifs > 0,
          child: const Icon(Icons.person_outline),
        ),
        selectedIcon: Badge.count(
          count: unreadNotifs,
          isLabelVisible: unreadNotifs > 0,
          child: const Icon(Icons.person),
        ),
        label: 'Profile',
      ),
    ];

    if (useRail) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: navigationShell.currentIndex,
              onDestinationSelected: (idx) => navigationShell.goBranch(
                idx,
                initialLocation: idx == navigationShell.currentIndex,
              ),
              labelType: NavigationRailLabelType.all,
              leading: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  children: [
                    Icon(
                      Icons.shopping_bag_rounded,
                      size: 32,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(height: 8),
                    if (isAdmin)
                      IconButton(
                        tooltip: 'Open Admin Dashboard',
                        onPressed: () => context.go('/admin'),
                        icon: const Icon(Icons.admin_panel_settings_outlined),
                      ),
                  ],
                ),
              ),
              destinations: [
                const NavigationRailDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home),
                  label: Text('Home'),
                ),
                const NavigationRailDestination(
                  icon: Icon(Icons.grid_view_outlined),
                  selectedIcon: Icon(Icons.grid_view_rounded),
                  label: Text('Categories'),
                ),
                NavigationRailDestination(
                  icon: Badge.count(
                    count: cartCount,
                    isLabelVisible: cartCount > 0,
                    child: const Icon(Icons.shopping_cart_outlined),
                  ),
                  selectedIcon: Badge.count(
                    count: cartCount,
                    isLabelVisible: cartCount > 0,
                    child: const Icon(Icons.shopping_cart),
                  ),
                  label: const Text('Cart'),
                ),
                const NavigationRailDestination(
                  icon: Icon(Icons.favorite_outline),
                  selectedIcon: Icon(Icons.favorite),
                  label: Text('Wishlist'),
                ),
                NavigationRailDestination(
                  icon: Badge.count(
                    count: unreadNotifs,
                    isLabelVisible: unreadNotifs > 0,
                    child: const Icon(Icons.person_outline),
                  ),
                  selectedIcon: Badge.count(
                    count: unreadNotifs,
                    isLabelVisible: unreadNotifs > 0,
                    child: const Icon(Icons.person),
                  ),
                  label: const Text('Profile'),
                ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: navigationShell),
          ],
        ),
      );
    }

    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: (idx) => navigationShell.goBranch(
          idx,
          initialLocation: idx == navigationShell.currentIndex,
        ),
        destinations: destinations,
      ),
    );
  }
}
