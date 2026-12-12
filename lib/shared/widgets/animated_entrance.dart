import 'package:flutter/material.dart';

/// Lightweight slide-and-fade entrance animation for commerce cards and sections.
class AnimatedEntrance extends StatelessWidget {
  const AnimatedEntrance({
    super.key,
    required this.child,
    this.delayMs = 0,
    this.durationMs = 360,
    this.offsetY = 18,
  });

  final Widget child;
  final int delayMs;
  final int durationMs;
  final double offsetY;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: durationMs + delayMs),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        final t = delayMs == 0
            ? value
            : ((value * (durationMs + delayMs) - delayMs) / durationMs)
                .clamp(0.0, 1.0);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, offsetY * (1.0 - t)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

/// Interactive press/hover micro-scale wrapper for Shopee/Alibaba style cards.
class InteractiveScaleCard extends StatefulWidget {
  const InteractiveScaleCard({
    super.key,
    required this.child,
    this.onTap,
  });

  final Widget child;
  final VoidCallback? onTap;

  @override
  State<InteractiveScaleCard> createState() => _InteractiveScaleCardState();
}

class _InteractiveScaleCardState extends State<InteractiveScaleCard> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final scale = _pressed
        ? 0.97
        : _hovered
            ? 1.015
            : 1.0;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        child: AnimatedScale(
          scale: scale,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          child: widget.child,
        ),
      ),
    );
  }
}
