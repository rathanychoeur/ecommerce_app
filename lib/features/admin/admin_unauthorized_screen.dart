import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../providers/auth_providers.dart';
import '../../providers/supabase_providers.dart';
import '../../shared/widgets/animated_entrance.dart';
import '../../shared/widgets/genz_backgrounds.dart';

class AdminUnauthorizedScreen extends ConsumerWidget {
  const AdminUnauthorizedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = ref.watch(currentUserIdProvider);
    return Scaffold(
      body: GenZAnimatedBackdrop(
        darkCyber: true,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: AnimatedEntrance(
                child: GlassmorphicSurface(
                  dark: true,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const FloatingWidget(
                        child: Icon(Icons.gpp_bad_rounded,
                            size: 62, color: Colors.redAccent),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Administrator Access Required',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'This portal is restricted to verified administrator accounts enforced by Supabase Row Level Security.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white70),
                      ),
                      const SizedBox(height: 22),
                      if (uid == null)
                        FilledButton(
                          onPressed: () => context.go('/admin-login'),
                          child: const Text('Sign In as Admin'),
                        )
                      else ...[
                        FilledButton(
                          onPressed: () => context.go('/home'),
                          child: const Text('Go to Customer Store'),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: () async {
                            await ref.read(authRepositoryProvider).signOut();
                            if (context.mounted) context.go('/admin-login');
                          },
                          child: const Text(
                            'Sign Out & Switch to Admin Account',
                            style: TextStyle(color: Color(0xFF38BDF8)),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
