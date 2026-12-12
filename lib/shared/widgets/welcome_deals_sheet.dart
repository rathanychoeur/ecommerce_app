import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/admin_extras.dart';
import '../../models/coin_models.dart';
import '../../providers/auth_providers.dart';
import '../../providers/catalog_providers.dart';
import '../../providers/customer_providers.dart';
import '../../providers/supabase_providers.dart';
import 'app_feedback.dart';
import 'google_auth_button.dart';

/// Opens the Shopee-inspired "Sign Up To Unlock Deals!" welcome popup modal.
Future<void> showWelcomeDealsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const WelcomeDealsSheet(),
  );
}

class WelcomeDealsSheet extends ConsumerStatefulWidget {
  const WelcomeDealsSheet({super.key});

  @override
  ConsumerState<WelcomeDealsSheet> createState() => _WelcomeDealsSheetState();
}

class _WelcomeDealsSheetState extends ConsumerState<WelcomeDealsSheet> {
  late Timer _timer;
  Duration _remaining = const Duration(hours: 5, minutes: 50, seconds: 25);
  bool _googleLoading = false;

  @override
  void initState() {
    super.initState();
    _syncCountdown();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      _syncCountdown();
    });
  }

  void _syncCountdown() {
    final settings = ref.read(storeSettingsProvider).asData?.value;
    final ends = settings?.flashSaleEndsAt;
    Duration next;
    if (ends != null && ends.isAfter(DateTime.now())) {
      next = ends.difference(DateTime.now());
    } else {
      // Rolling daily welcome offer countdown fallback
      final sec = _remaining.inSeconds - 1;
      next = Duration(seconds: sec > 0 ? sec : 5 * 3600 + 50 * 60 + 25);
    }
    if (mounted) {
      setState(() => _remaining = next);
    }
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  String _pad(int v) => v.toString().padLeft(2, '0');

  Future<void> _handleGoogleSignIn() async {
    setState(() => _googleLoading = true);
    try {
      await ref.read(authRepositoryProvider).signInWithGoogle();
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        AppSnackbars.showError(context, e);
      }
    } finally {
      if (mounted) {
        setState(() => _googleLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings =
        ref.watch(storeSettingsProvider).asData?.value ?? const StoreSettingsModel();
    final coupons = ref.watch(activeCouponsProvider).asData?.value ?? const [];
    final currencyCode = ref.watch(currencyCodeProvider);
    final biometricEnabled = ref.watch(quickBiometricProvider);

    final hours = _pad(_remaining.inHours.clamp(0, 99));
    final mins = _pad(_remaining.inMinutes % 60);
    final secs = _pad(_remaining.inSeconds % 60);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bannerHeadingColor =
        isDark ? const Color(0xFFFDE68A) : const Color(0xFF78350F);

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          Container(
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F172A) : Colors.white,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(22)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Top Warm Gift Banner + Voucher Ticket
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(16, 20, 14, 18),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: isDark
                          ? const [Color(0xFF451A03), Color(0xFF29140E)]
                          : const [Color(0xFFFFF1DF), Color(0xFFFFE5CA)],
                    ),
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(22)),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              alignment: WrapAlignment.center,
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                Text(
                                  'Sign Up To Unlock Deals!',
                                  style: TextStyle(
                                    fontSize: 17.5,
                                    fontWeight: FontWeight.w900,
                                    color: bannerHeadingColor,
                                  ),
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    DigitalCountdownBox(hours),
                                    Text(' : ',
                                        style: TextStyle(
                                            fontWeight: FontWeight.w900,
                                            color: bannerHeadingColor)),
                                    DigitalCountdownBox(mins),
                                    Text(' : ',
                                        style: TextStyle(
                                            fontWeight: FontWeight.w900,
                                            color: bannerHeadingColor)),
                                    DigitalCountdownBox(secs),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Close',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => Navigator.of(context).pop(),
                            icon: Icon(
                              Icons.close_rounded,
                              color: bannerHeadingColor,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Builder(
                        builder: (_) {
                          final offer = WelcomeVoucherOffer.fromData(
                            settings: settings,
                            coupons: coupons,
                            currencyCode: currencyCode,
                          );
                          return WelcomeVoucherTicket(
                            headline: offer.headline,
                            subtitle: offer.subtitle,
                          );
                        },
                      ),
                    ],
                  ),
                ),

                // Sign-In / Sign-Up Options Body
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
                  child: Column(
                    children: [
                      GoogleAuthButton(
                        loading: _googleLoading,
                        onPressed: _handleGoogleSignIn,
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 48,
                        width: double.infinity,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: isDark
                                ? const Color(0xFF1E293B)
                                : Colors.white,
                            foregroundColor: isDark
                                ? const Color(0xFFF1F5F9)
                                : const Color(0xFF1E293B),
                            side: BorderSide(
                                color: isDark
                                    ? const Color(0xFF334155)
                                    : const Color(0xFFE2E8F0),
                                width: 1.2),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                          ),
                          onPressed: () {
                            Navigator.of(context).pop();
                            context.push('/register');
                          },
                          child: Row(
                            children: [
                              Icon(
                                Icons.mail_outline_rounded,
                                size: 21,
                                color: isDark
                                    ? const Color(0xFFCBD5E1)
                                    : const Color(0xFF475569),
                              ),
                              Expanded(
                                child: Text(
                                  'Continue with Email',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: isDark
                                        ? const Color(0xFFF1F5F9)
                                        : const Color(0xFF1E293B),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 21),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: () {
                          Navigator.of(context).pop();
                          context.push('/login');
                        },
                        child: Text(
                          'Other Methods',
                          style: TextStyle(
                            color: isDark
                                ? const Color(0xFF60A5FA)
                                : const Color(0xFF2563EB),
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      GestureDetector(
                        onTap: () {
                          Navigator.of(context).pop();
                          context.push('/about');
                        },
                        child: RichText(
                          textAlign: TextAlign.center,
                          text: TextSpan(
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark
                                  ? const Color(0xFF94A3B8)
                                  : const Color(0xFF64748B),
                              height: 1.4,
                            ),
                            children: [
                              const TextSpan(
                                  text: "By continuing, I agree to AuraStore's "),
                              TextSpan(
                                text: 'Terms of Service',
                                style: TextStyle(
                                  color: isDark
                                      ? const Color(0xFFF1F5F9)
                                      : const Color(0xFF1E293B),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const TextSpan(text: ' & '),
                              TextSpan(
                                text: 'Privacy Policy.',
                                style: TextStyle(
                                  color: isDark
                                      ? const Color(0xFFF1F5F9)
                                      : const Color(0xFF1E293B),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                Divider(
                  height: 1,
                  color: isDark
                      ? const Color(0xFF1F2937)
                      : const Color(0xFFE2E8F0),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 14, 14),
                  child: Row(
                    children: [
                      Icon(
                        Icons.fingerprint_rounded,
                        size: 24,
                        color: isDark
                            ? const Color(0xFFCBD5E1)
                            : const Color(0xFF334155),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Enable Biometric / Touch ID Quick Sign-In',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            color: isDark
                                ? const Color(0xFFF1F5F9)
                                : const Color(0xFF1E293B),
                          ),
                        ),
                      ),
                      Tooltip(
                        message:
                            'Remember quick sign-in readiness on this device.',
                        child: Icon(
                          Icons.help_outline_rounded,
                          size: 18,
                          color: Colors.grey.shade500,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Switch.adaptive(
                        value: biometricEnabled,
                        activeTrackColor: const Color(0xFF22C55E),
                        onChanged: (v) =>
                            ref.read(quickBiometricProvider.notifier).toggle(v),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Decorative golden ribbon bow peeking above top border (like Picture 2)
          const Positioned(
            top: -22,
            child: _GoldenBowCrest(),
          ),
        ],
      ),
    );
  }
}

/// Shared perforated voucher ticket card used in both Guest Profile & Popup Sheet.
class WelcomeVoucherTicket extends StatelessWidget {
  const WelcomeVoucherTicket({
    super.key,
    required this.headline,
    required this.subtitle,
  });

  final String headline;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        CustomPaint(
          painter: _TicketShapePainter(),
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 54, 12),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(
                    gradient: AppTheme.commerceGradient,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.shopping_bag_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 1,
                  height: 36,
                  color: const Color(0xFFE2E8F0),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        headline,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppTheme.accentColor,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF64748B),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          right: 6,
          bottom: -4,
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              gradient: AppTheme.goldGradient,
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.coinGold.withValues(alpha: 0.4),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: const Icon(
              Icons.card_giftcard_rounded,
              color: Color(0xFF78350F),
              size: 24,
            ),
          ),
        ),
      ],
    );
  }
}

/// Shared offer headline/subtitle builder for Guest Profile & Welcome Deals popup.
class WelcomeVoucherOffer {
  const WelcomeVoucherOffer({
    required this.headline,
    required this.subtitle,
  });

  final String headline;
  final String subtitle;

  factory WelcomeVoucherOffer.fromData({
    required StoreSettingsModel settings,
    required List<CouponModel> coupons,
    required String currencyCode,
  }) {
    final firstCoupon = coupons.isNotEmpty ? coupons.first : null;
    final welcomeCoinsValueUsd = AppFormatters.coinsToUsd(
      settings.welcomeBonusCoins,
      coinsPerUsd: settings.coinsPerUsd,
    );

    if (firstCoupon != null) {
      final headline = firstCoupon.discountType == 'percent'
          ? '${firstCoupon.discountValue.toStringAsFixed(0)}% OFF • +${settings.welcomeBonusCoins} Coins'
          : '${AppFormatters.displayMoney(firstCoupon.discountValue, currencyCode: currencyCode, khrRate: settings.usdToKhrRate)} off';
      final subtitle =
          'Code: ${firstCoupon.code} • Min. Spend ${AppFormatters.displayMoney(firstCoupon.minOrderAmount, currencyCode: currencyCode, khrRate: settings.usdToKhrRate)}';
      return WelcomeVoucherOffer(headline: headline, subtitle: subtitle);
    }

    return WelcomeVoucherOffer(
      headline:
          '+${settings.welcomeBonusCoins} Free Coins (${AppFormatters.displayMoney(welcomeCoinsValueUsd, currencyCode: currencyCode, khrRate: settings.usdToKhrRate)})',
      subtitle: 'New Friend Welcome Gift • Spend on any product',
    );
  }
}

/// Digital dark countdown tile used inside Guest Profile & Welcome Deals popup.
class DigitalCountdownBox extends StatelessWidget {
  const DigitalCountdownBox(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w900,
          fontFamily: 'monospace',
        ),
      ),
    );
  }
}

class _GoldenBowCrest extends StatelessWidget {
  const _GoldenBowCrest();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Transform.rotate(
          angle: -0.35,
          child: Container(
            width: 34,
            height: 22,
            decoration: BoxDecoration(
              gradient: AppTheme.goldGradient,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white, width: 1.5),
            ),
          ),
        ),
        Transform.translate(
          offset: const Offset(0, 2),
          child: Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              color: const Color(0xFFF59E0B),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 1.5),
            ),
          ),
        ),
        Transform.rotate(
          angle: 0.35,
          child: Container(
            width: 34,
            height: 22,
            decoration: BoxDecoration(
              gradient: AppTheme.goldGradient,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}

class _TicketShapePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const notchRadius = 7.0;
    const cornerRadius = 10.0;
    final path = Path()
      ..moveTo(cornerRadius, 0)
      ..lineTo(size.width - cornerRadius, 0)
      ..quadraticBezierTo(size.width, 0, size.width, cornerRadius)
      ..lineTo(size.width, size.height / 2 - notchRadius)
      ..arcToPoint(
        Offset(size.width, size.height / 2 + notchRadius),
        radius: const Radius.circular(notchRadius),
        clockwise: false,
      )
      ..lineTo(size.width, size.height - cornerRadius)
      ..quadraticBezierTo(
          size.width, size.height, size.width - cornerRadius, size.height)
      ..lineTo(cornerRadius, size.height)
      ..quadraticBezierTo(0, size.height, 0, size.height - cornerRadius)
      ..lineTo(0, size.height / 2 + notchRadius)
      ..arcToPoint(
        Offset(0, size.height / 2 - notchRadius),
        radius: const Radius.circular(notchRadius),
        clockwise: false,
      )
      ..lineTo(0, cornerRadius)
      ..quadraticBezierTo(0, 0, cornerRadius, 0)
      ..close();

    canvas.drawShadow(path, Colors.black.withValues(alpha: 0.12), 4, false);
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
