import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../config/env_config.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/auth_providers.dart';
import '../../providers/supabase_providers.dart';
import '../../shared/widgets/animated_entrance.dart';
import '../../shared/widgets/genz_backgrounds.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key, this.adminEntry = false});

  final bool adminEntry;

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _navigate());
  }

  Future<void> _navigate() async {
    await Future<void>.delayed(const Duration(milliseconds: 650));
    if (!mounted) return;

    if (widget.adminEntry) {
      final uid = ref.read(currentUserIdProvider);
      if (uid == null) {
        context.go('/admin-login');
        return;
      }
      final profile = await ref.read(currentProfileProvider.future);
      if (!mounted) return;
      if (profile != null && profile.isStaffOrAdmin) {
        context.go('/admin');
      } else {
        context.go('/admin-unauthorized');
      }
      return;
    }

    final prefs = ref.read(localPreferencesServiceProvider);
    if (!prefs.hasSeenOnboarding) {
      context.go('/onboarding');
    } else {
      context.go('/home');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: GenZAnimatedBackdrop(
        darkCyber: true,
        child: Center(
          child: AnimatedEntrance(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FloatingWidget(
                  amplitude: 8,
                  child: Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      gradient: widget.adminEntry
                          ? const LinearGradient(
                              colors: [Color(0xFF06B6D4), Color(0xFF3B82F6)],
                            )
                          : AppTheme.commerceGradient,
                      borderRadius: BorderRadius.circular(28),
                      boxShadow: [
                        BoxShadow(
                          color: (widget.adminEntry
                                  ? const Color(0xFF06B6D4)
                                  : AppTheme.accentColor)
                              .withValues(alpha: 0.45),
                          blurRadius: 28,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: Icon(
                      widget.adminEntry
                          ? Icons.admin_panel_settings_rounded
                          : Icons.shopping_bag_rounded,
                      size: 56,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  widget.adminEntry ? EnvConfig.adminAppTitle : EnvConfig.appName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 30,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.18),
                    ),
                  ),
                  child: Text(
                    widget.adminEntry
                        ? 'EXECUTIVE CONSOLE • LIVE OPS'
                        : 'GEN-Z COMMERCE • KHQR & COINS',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.0,
                    ),
                  ),
                ),
                const SizedBox(height: 30),
                SizedBox(
                  width: 120,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      minHeight: 4,
                      backgroundColor: Colors.white12,
                      color: widget.adminEntry
                          ? const Color(0xFF06B6D4)
                          : AppTheme.accentColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
