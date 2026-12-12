import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../providers/admin_providers.dart';
import '../../../providers/supabase_providers.dart';
import '../../../shared/widgets/app_feedback.dart';

class AdminInventoryTab extends ConsumerStatefulWidget {
  const AdminInventoryTab({super.key});

  @override
  ConsumerState<AdminInventoryTab> createState() => _AdminInventoryTabState();
}

class _AdminInventoryTabState extends ConsumerState<AdminInventoryTab> {
  bool _lowStockOnly = false;

  Future<void> _adjustStockDialog(
      String productId, String name, int currentStock) async {
    final ctrl = TextEditingController(text: '$currentStock');
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Update Stock • $name'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'New Stock Quantity'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final val = int.tryParse(ctrl.text.trim());
              if (val == null || val < 0) {
                AppSnackbars.showError(
                    ctx, 'Enter a valid non-negative integer.');
                return;
              }
              try {
                await ref.read(adminRepositoryProvider).updateStockQuantity(
                      productId: productId,
                      stockQuantity: val,
                    );
                if (ctx.mounted) Navigator.pop(ctx, true);
              } catch (e) {
                if (ctx.mounted) AppSnackbars.showError(ctx, e);
              }
            },
            child: const Text('Update'),
          ),
        ],
      ),
    );

    if (saved == true) {
      ref.invalidate(adminProductsProvider);
      ref.invalidate(adminStatsProvider);
      if (mounted) AppSnackbars.showSuccess(context, 'Stock updated.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final productsAsync = ref.watch(adminProductsProvider);

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Inventory Management',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              FilterChip(
                label: const Text('Low / Out of Stock Only'),
                selected: _lowStockOnly,
                onSelected: (v) => setState(() => _lowStockOnly = v),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: productsAsync.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorStateView(message: e.toString()),
              data: (products) {
                final list = _lowStockOnly
                    ? products
                        .where((p) => p.stockQuantity <= p.lowStockThreshold)
                        .toList()
                    : products;

                if (list.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.check_circle_outline,
                    title: 'Healthy Inventory',
                    subtitle: 'No products match the low-stock filter.',
                  );
                }

                return Card(
                  child: ListView.separated(
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, index) {
                      final p = list[index];
                      final low = p.stockQuantity <= p.lowStockThreshold;
                      return ListTile(
                        title: Text(p.name,
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(
                          'SKU: ${p.sku ?? '-'} • Threshold: ${p.lowStockThreshold}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Chip(
                              backgroundColor: low
                                  ? AppTheme.dangerColor.withValues(alpha: 0.12)
                                  : AppTheme.successColor
                                      .withValues(alpha: 0.12),
                              label: Text(
                                '${p.stockQuantity} units',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: low
                                      ? AppTheme.dangerColor
                                      : AppTheme.successColor,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton(
                              onPressed: () => _adjustStockDialog(
                                p.id,
                                p.name,
                                p.stockQuantity,
                              ),
                              child: const Text('Adjust'),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
