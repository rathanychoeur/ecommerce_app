import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config/app_router.dart';
import 'config/env_config.dart';
import 'core/theme/app_theme.dart';
import 'models/app_notification.dart';
import 'providers/auth_providers.dart';
import 'providers/cart_providers.dart';
import 'providers/customer_providers.dart';
import 'providers/supabase_providers.dart';
import 'services/local_notification_service.dart';

class EcommerceApp extends ConsumerStatefulWidget {
  const EcommerceApp({super.key, this.adminEntry = false});

  final bool adminEntry;

  @override
  ConsumerState<EcommerceApp> createState() => _EcommerceAppState();
}

class _EcommerceAppState extends ConsumerState<EcommerceApp> {
  late final GoRouter _router;
  final Set<String> _seenNotifIds = {};
  bool _notifsSeeded = false;

  @override
  void initState() {
    super.initState();
    _router = createAppRouter(ref, adminEntry: widget.adminEntry);
    LocalNotificationService.instance.init();
  }

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);

    ref.listen<AsyncValue<AuthState>>(authStateStreamProvider, (_, next) {
      final event = next.asData?.value.event;
      if (event == AuthChangeEvent.passwordRecovery) {
        _router.go('/reset-password');
      } else if (event == AuthChangeEvent.signedIn) {
        ref.invalidate(currentProfileProvider);
        ref.read(cartProvider.notifier).syncGuestCartOnSignIn();
        ref
            .read(wishlistRepositoryProvider)
            .syncGuestWishlistToServer()
            .then((_) => ref.invalidate(wishlistProvider));
        final loc = _router.routerDelegate.currentConfiguration.uri.path;
        if (loc == '/auth-callback' || loc == '/login' || loc == '/register') {
          _router.go(widget.adminEntry ? '/admin' : '/home');
        }
      } else if (event == AuthChangeEvent.signedOut) {
        _seenNotifIds.clear();
        _notifsSeeded = false;
      }
    });

    ref.listen<AsyncValue<List<AppNotification>>>(
      notificationsStreamProvider,
      (_, next) {
        final list = next.asData?.value;
        if (list == null) return;
        if (!_notifsSeeded) {
          _notifsSeeded = true;
          _seenNotifIds.addAll(list.map((e) => e.id));
          return;
        }
        for (final n in list) {
          if (_seenNotifIds.add(n.id) && !n.isRead) {
            LocalNotificationService.instance.show(
              id: n.id.hashCode & 0x7fffffff,
              title: n.title,
              body: n.body,
            );
          }
        }
      },
    );

    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      title: widget.adminEntry ? EnvConfig.adminAppTitle : EnvConfig.appName,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      routerConfig: _router,
    );
  }
}
