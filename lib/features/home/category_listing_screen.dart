import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../models/category.dart';
import '../../providers/catalog_providers.dart';
import '../../shared/widgets/app_feedback.dart';
import '../../shared/widgets/currency_coin_bar.dart';
import '../../shared/widgets/smart_back_button.dart';

class CategoryListingScreen extends ConsumerWidget {
  const CategoryListingScreen({super.key});

  IconData _iconFor(String? iconName) {
    return switch (iconName) {
      'devices' => Icons.devices_outlined,
      'checkroom' => Icons.checkroom_outlined,
      'weekend' => Icons.weekend_outlined,
      'watch' => Icons.watch_outlined,
      'fitness_center' => Icons.fitness_center_outlined,
      'child_care' => Icons.child_care_outlined,
      'health_and_safety' => Icons.health_and_safety_outlined,
      _ => Icons.category_outlined,
    };
  }

  List<Category> _descendants(List<Category> all, String parentId) {
    final direct = all.where((c) => c.parentId == parentId).toList();
    final leaves = <Category>[];
    for (final mid in direct) {
      final children = all.where((c) => c.parentId == mid.id).toList();
      if (children.isEmpty) {
        leaves.add(mid);
      } else {
        leaves.addAll(children);
      }
    }
    return leaves;
  }

  static const List<Color> _palette = [
    AppTheme.accentColor,
    Color(0xFF3B82F6),
    Color(0xFF10B981),
    Color(0xFF8B5CF6),
    Color(0xFFF59E0B),
    Color(0xFFEC4899),
    Color(0xFF06B6D4),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categoriesAsync = ref.watch(categoriesProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        leading: context.canPop() ? const SmartBackButton() : null,
        title: const Text(
          'Categories',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          const Center(child: CurrencyTogglePill(compact: true)),
          IconButton(
            onPressed: () => context.push('/search'),
            icon: const Icon(Icons.search),
          ),
        ],
      ),
      body: categoriesAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorStateView(
          message: e.toString(),
          onRetry: () => ref.invalidate(categoriesProvider),
        ),
        data: (categories) {
          if (categories.isEmpty) {
            return const EmptyStateView(
              icon: Icons.category_outlined,
              title: 'No Categories Yet',
              subtitle: 'Categories added in Supabase will appear here.',
            );
          }

          final topCategories =
              categories.where((c) => c.parentId == null).toList();
          final roots = topCategories.isNotEmpty ? topCategories : categories;

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                itemCount: roots.length + 1,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        gradient: isDark
                            ? AppTheme.navyGradient
                            : AppTheme.commerceGradient,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.accentColor
                                .withValues(alpha: isDark ? 0.14 : 0.24),
                            blurRadius: 18,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(
                              Icons.grid_view_rounded,
                              color: Colors.white,
                              size: 26,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Shop by Department',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 18,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${roots.length} departments • ${categories.length} total collections',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.88),
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          FilledButton(
                            onPressed: () {
                              ref.read(catalogFilterProvider.notifier).update(
                                    (f) => f.copyWith(clearCategory: true),
                                  );
                              context.push('/products');
                            },
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: AppTheme.accentColor,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text(
                              'View All',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  final cat = roots[index - 1];
                  final subCats = _descendants(categories, cat.id);
                  final accent = _palette[(index - 1) % _palette.length];

                  return Container(
                    decoration: BoxDecoration(
                      color: theme.cardTheme.color ?? theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: accent.withValues(alpha: isDark ? 0.30 : 0.22),
                      ),
                      boxShadow: isDark
                          ? null
                          : [
                              BoxShadow(
                                color: accent.withValues(alpha: 0.06),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () {
                              ref.read(catalogFilterProvider.notifier).update(
                                    (f) => f.copyWith(categoryId: cat.id),
                                  );
                              context.push('/products');
                            },
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        accent.withValues(
                                            alpha: isDark ? 0.28 : 0.16),
                                        accent.withValues(
                                            alpha: isDark ? 0.14 : 0.08),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: accent.withValues(alpha: 0.3),
                                    ),
                                  ),
                                  child: Icon(
                                    _iconFor(cat.iconName),
                                    size: 26,
                                    color: accent,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              cat.name,
                                              style: theme
                                                  .textTheme.titleMedium
                                                  ?.copyWith(
                                                fontWeight: FontWeight.w900,
                                              ),
                                            ),
                                          ),
                                          if (subCats.isNotEmpty) ...[
                                            const SizedBox(width: 8),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                      vertical: 2),
                                              decoration: BoxDecoration(
                                                color: accent.withValues(
                                                    alpha: 0.14),
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                              ),
                                              child: Text(
                                                '${subCats.length}',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w800,
                                                  color: accent,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      if (cat.description != null &&
                                          cat.description!.isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          cat.description!,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                            color: theme
                                                .colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: accent.withValues(alpha: 0.12),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.arrow_forward_ios_rounded,
                                    size: 14,
                                    color: accent,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (subCats.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: subCats
                                  .map(
                                    (sub) => ActionChip(
                                      backgroundColor: isDark
                                          ? accent.withValues(alpha: 0.14)
                                          : accent.withValues(alpha: 0.06),
                                      side: BorderSide(
                                        color: accent.withValues(alpha: 0.28),
                                      ),
                                      label: Text(
                                        sub.name,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 12.5,
                                          color: theme.colorScheme.onSurface,
                                        ),
                                      ),
                                      onPressed: () {
                                        ref
                                            .read(
                                                catalogFilterProvider.notifier)
                                            .update(
                                              (f) => f.copyWith(
                                                  categoryId: sub.id),
                                            );
                                        context.push('/products');
                                      },
                                    ),
                                  )
                                  .toList(),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}
