import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/supabase_providers.dart';
import '../../shared/widgets/animated_entrance.dart';
import '../../shared/widgets/genz_backgrounds.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _controller = PageController();
  int _page = 0;

  static const _slides = [
    (
      asset: 'assets/images/genz_signin_hero.jpg',
      badge: 'NEXT-GEN SHOPPING',
      title: 'Curated Drops & Viral Styles',
      body:
          'Discover trending tech, streetwear, and lifestyle gear with live USD & Khmer Riel pricing.',
    ),
    (
      asset: 'assets/images/genz_signup_welcome.jpg',
      badge: 'FREE AURA COINS',
      title: 'Claim Coins & Festival Drops',
      body:
          'Unlock welcome bonus coins on sign up plus anniversary & holiday drops you can spend on any product.',
    ),
    (
      asset: 'assets/images/genz_rewards_drops.jpg',
      badge: 'OFFICIAL BAKONG KHQR',
      title: 'Instant Scan, Live Tracking',
      body:
          'Pay seamlessly in USD or KHR with NBC Bakong KHQR, stack coupons + coins, and track orders in realtime.',
    ),
  ];

  Future<void> _finish() async {
    await ref.read(localPreferencesServiceProvider).setOnboardingSeen();
    if (!mounted) return;
    context.go('/home');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: GenZAnimatedBackdrop(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 22),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                gradient: AppTheme.commerceGradient,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.shopping_bag_rounded,
                                size: 18,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Text(
                              'AuraStore',
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 17,
                              ),
                            ),
                          ],
                        ),
                        TextButton(
                          onPressed: _finish,
                          child: const Text(
                            'Skip',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: PageView.builder(
                        controller: _controller,
                        itemCount: _slides.length,
                        onPageChanged: (i) => setState(() => _page = i),
                        itemBuilder: (_, index) {
                          final slide = _slides[index];
                          return AnimatedEntrance(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                GenZHeroArtwork(
                                  assetPath: slide.asset,
                                  badgeText: slide.badge,
                                  title: slide.title,
                                  subtitle: slide.body,
                                  height: 290,
                                ),
                                const SizedBox(height: 24),
                                GlassmorphicSurface(
                                  padding: const EdgeInsets.all(20),
                                  child: Column(
                                    children: [
                                      Text(
                                        slide.title,
                                        textAlign: TextAlign.center,
                                        style: theme.textTheme.titleLarge
                                            ?.copyWith(
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        slide.body,
                                        textAlign: TextAlign.center,
                                        style:
                                            theme.textTheme.bodyMedium?.copyWith(
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                          height: 1.45,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(
                        _slides.length,
                        (i) => AnimatedContainer(
                          duration: const Duration(milliseconds: 240),
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          width: _page == i ? 28 : 8,
                          height: 8,
                          decoration: BoxDecoration(
                            gradient: _page == i
                                ? AppTheme.commerceGradient
                                : null,
                            color: _page == i
                                ? null
                                : theme.colorScheme.outlineVariant,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: AppTheme.commerceGradient,
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                              color:
                                  AppTheme.accentColor.withValues(alpha: 0.3),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () {
                            if (_page < _slides.length - 1) {
                              _controller.nextPage(
                                duration: const Duration(milliseconds: 300),
                                curve: Curves.easeOutCubic,
                              );
                            } else {
                              _finish();
                            }
                          },
                          child: Text(
                            _page == _slides.length - 1
                                ? 'Explore AuraStore Now'
                                : 'Next Vibe →',
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () async {
                        await ref
                            .read(localPreferencesServiceProvider)
                            .setOnboardingSeen();
                        if (!context.mounted) return;
                        context.go('/login');
                      },
                      child: const Text('Already have an account? Sign In'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
