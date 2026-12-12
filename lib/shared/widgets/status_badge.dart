import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg) = switch (status.toLowerCase()) {
      'paid' || 'delivered' || 'approved' || 'active' => (
          AppTheme.successColor.withValues(alpha: 0.12),
          AppTheme.successColor,
        ),
      'confirmed' || 'processing' || 'shipped' => (
          const Color(0xFF2563EB).withValues(alpha: 0.12),
          const Color(0xFF1D4ED8),
        ),
      'pending' || 'awaiting_verification' => (
          AppTheme.warningColor.withValues(alpha: 0.12),
          AppTheme.warningColor,
        ),
      'cancelled' || 'failed' || 'expired' || 'refunded' || 'inactive' => (
          AppTheme.dangerColor.withValues(alpha: 0.12),
          AppTheme.dangerColor,
        ),
      _ => (
          Theme.of(context).colorScheme.surfaceContainerLow,
          Theme.of(context).colorScheme.onSurfaceVariant,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        status.replaceAll('_', ' ').toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: fg,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}
