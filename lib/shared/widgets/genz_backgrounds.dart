import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

/// Animated Gen-Z gradient mesh backdrop with drifting neon/pastel aura orbs.
class GenZAnimatedBackdrop extends StatefulWidget {
  const GenZAnimatedBackdrop({
    super.key,
    required this.child,
    this.darkCyber = false,
  });

  final Widget child;
  final bool darkCyber;

  @override
  State<GenZAnimatedBackdrop> createState() => _GenZAnimatedBackdropState();
}

class _GenZAnimatedBackdropState extends State<GenZAnimatedBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 9),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark =
        widget.darkCyber || Theme.of(context).brightness == Brightness.dark;
    final baseGradient = isDark
        ? const LinearGradient(
            colors: [Color(0xFF060B19), Color(0xFF121836), Color(0xFF1B1035)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          )
        : const LinearGradient(
            colors: [Color(0xFFFFF4EE), Color(0xFFF6F2FF), Color(0xFFEEF7FF)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          );

    return Stack(
      children: [
        Positioned.fill(
          child: Container(decoration: BoxDecoration(gradient: baseGradient)),
        ),
        Positioned.fill(
          child: AnimatedBuilder(
            animation: _ctrl,
            builder: (_, _) {
              final t = _ctrl.value;
              final dx1 = math.sin(t * math.pi * 2) * 32;
              final dy1 = math.cos(t * math.pi * 2) * 24;
              final dx2 = math.cos(t * math.pi * 2) * -36;
              final dy2 = math.sin(t * math.pi * 2) * 28;
              return Stack(
                children: [
                  Positioned(
                    top: -60 + dy1,
                    left: -40 + dx1,
                    child: _GlowOrb(
                      size: 260,
                      color: (isDark
                              ? const Color(0xFF06B6D4)
                              : AppTheme.accentColor)
                          .withValues(alpha: isDark ? 0.24 : 0.18),
                    ),
                  ),
                  Positioned(
                    bottom: -80 + dy2,
                    right: -50 + dx2,
                    child: _GlowOrb(
                      size: 300,
                      color: (isDark
                              ? const Color(0xFF7C3AED)
                              : const Color(0xFF8B5CF6))
                          .withValues(alpha: isDark ? 0.28 : 0.16),
                    ),
                  ),
                  Positioned(
                    top: 180 + dy2 * 0.5,
                    right: 20 + dx1 * 0.4,
                    child: _GlowOrb(
                      size: 170,
                      color: (isDark
                              ? const Color(0xFF3B82F6)
                              : AppTheme.coinGold)
                          .withValues(alpha: isDark ? 0.20 : 0.14),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        Positioned.fill(child: widget.child),
      ],
    );
  }
}

class _GlowOrb extends StatelessWidget {
  const _GlowOrb({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [color, color.withValues(alpha: 0)],
        ),
      ),
    );
  }
}

/// Frosted glassmorphism container used across Gen-Z Auth & Promo cards.
class GlassmorphicSurface extends StatelessWidget {
  const GlassmorphicSurface({
    super.key,
    required this.child,
    this.borderRadius = 26,
    this.padding = const EdgeInsets.all(24),
    this.dark = false,
  });

  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final isDark = dark || Theme.of(context).brightness == Brightness.dark;
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(borderRadius),
            color: isDark
                ? const Color(0xFF0F172A).withValues(alpha: 0.78)
                : Colors.white.withValues(alpha: 0.86),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.14)
                  : Colors.white.withValues(alpha: 0.9),
              width: 1.3,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
                blurRadius: 28,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Gentle continuous levitation animation for hero artwork and badges.
class FloatingWidget extends StatefulWidget {
  const FloatingWidget({
    super.key,
    required this.child,
    this.amplitude = 7,
    this.durationMs = 2800,
  });

  final Widget child;
  final double amplitude;
  final int durationMs;

  @override
  State<FloatingWidget> createState() => _FloatingWidgetState();
}

class _FloatingWidgetState extends State<FloatingWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: widget.durationMs),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, child) {
        final offset = math.sin(_ctrl.value * math.pi) * widget.amplitude;
        return Transform.translate(
          offset: Offset(0, -offset),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

/// Clean Gen-Z artwork banner card that gracefully renders bundled assets
/// even if an image isn't found in unit tests.
class GenZHeroArtwork extends StatelessWidget {
  const GenZHeroArtwork({
    super.key,
    required this.assetPath,
    required this.badgeText,
    required this.title,
    required this.subtitle,
    this.height = 178,
    this.darkCyber = false,
  });

  final String assetPath;
  final String badgeText;
  final String title;
  final String subtitle;
  final double height;
  final bool darkCyber;

  @override
  Widget build(BuildContext context) {
    return FloatingWidget(
      amplitude: 5,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                assetPath,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  decoration: BoxDecoration(
                    gradient: darkCyber
                        ? const LinearGradient(
                            colors: [Color(0xFF0F172A), Color(0xFF1D4ED8)],
                          )
                        : AppTheme.commerceGradient,
                  ),
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.black.withValues(alpha: 0.72),
                      Colors.black.withValues(alpha: 0.16),
                    ],
                    begin: Alignment.bottomLeft,
                    end: Alignment.topRight,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        gradient: darkCyber
                            ? const LinearGradient(
                                colors: [Color(0xFF06B6D4), Color(0xFF3B82F6)],
                              )
                            : AppTheme.commerceGradient,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        badgeText,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
