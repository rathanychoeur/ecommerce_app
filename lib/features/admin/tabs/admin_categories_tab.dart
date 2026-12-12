import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/validators.dart';
import '../../../models/category.dart';
import '../../../providers/admin_providers.dart';
import '../../../providers/catalog_providers.dart';
import '../../../providers/supabase_providers.dart';
import '../../../shared/widgets/app_feedback.dart';
import '../../../shared/widgets/status_badge.dart';

class AdminCategoriesTab extends ConsumerWidget {
  const AdminCategoriesTab({super.key});

  static const _iconOptions = [
    ('category', 'Default / General', Icons.category_outlined),
    ('devices', 'Electronics / Devices', Icons.devices_outlined),
    ('checkroom', 'Fashion / Clothing', Icons.checkroom_outlined),
    ('weekend', 'Home & Living', Icons.weekend_outlined),
    ('watch', 'Accessories & Watches', Icons.watch_outlined),
    ('fitness_center', 'Sports & Fitness', Icons.fitness_center_outlined),
    ('child_care', 'Kids & Baby', Icons.child_care_outlined),
    ('health_and_safety', 'Health & Beauty', Icons.health_and_safety_outlined),
  ];

  static IconData _iconFor(String? iconName) {
    for (final opt in _iconOptions) {
      if (opt.$1 == iconName) return opt.$3;
    }
    return Icons.category_outlined;
  }

  Future<void> _openCategoryDialog(
    BuildContext context,
    WidgetRef ref, {
    Category? existing,
    required List<Category> allCategories,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final slugCtrl = TextEditingController(text: existing?.slug ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final sortCtrl =
        TextEditingController(text: '${existing?.sortOrder ?? 0}');
    String? parentId = existing?.parentId;
    String iconName = _iconOptions.any((o) => o.$1 == existing?.iconName)
        ? existing!.iconName!
        : 'category';
    bool isActive = existing?.isActive ?? true;
    final formKey = GlobalKey<FormState>();

    final parentChoices =
        allCategories.where((c) => c.id != existing?.id).toList();
    if (parentId != null && !parentChoices.any((c) => c.id == parentId)) {
      parentId = null;
    }

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Add Category' : 'Edit Category'),
          content: SizedBox(
            width: 440,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(labelText: 'Name'),
                      validator: (v) => AppValidators.requiredField(v, 'Name'),
                      onChanged: (v) {
                        if (existing == null) {
                          slugCtrl.text = AppFormatters.slugify(v);
                        }
                      },
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: slugCtrl,
                      decoration: const InputDecoration(labelText: 'Slug'),
                      validator: (v) => AppValidators.requiredField(v, 'Slug'),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String?>(
                      initialValue: parentId,
                      decoration: const InputDecoration(
                        labelText: 'Parent Category (optional)',
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('None (Top-Level Category)'),
                        ),
                        ...parentChoices.map(
                          (c) => DropdownMenuItem<String?>(
                            value: c.id,
                            child: Text(c.name),
                          ),
                        ),
                      ],
                      onChanged: (v) => setDialogState(() => parentId = v),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: iconName,
                      decoration: const InputDecoration(
                        labelText: 'Category Icon',
                      ),
                      items: _iconOptions
                          .map(
                            (opt) => DropdownMenuItem<String>(
                              value: opt.$1,
                              child: Row(
                                children: [
                                  Icon(opt.$3, size: 18),
                                  const SizedBox(width: 8),
                                  Text(opt.$2),
                                ],
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setDialogState(() => iconName = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: descCtrl,
                      decoration:
                          const InputDecoration(labelText: 'Description'),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: sortCtrl,
                      keyboardType: TextInputType.number,
                      decoration:
                          const InputDecoration(labelText: 'Sort Order'),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Active'),
                      value: isActive,
                      onChanged: (v) => setDialogState(() => isActive = v),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                if (!formKey.currentState!.validate()) return;
                try {
                  await ref.read(adminRepositoryProvider).upsertCategory(
                        id: existing?.id,
                        parentId: parentId,
                        name: nameCtrl.text,
                        slug: slugCtrl.text,
                        description: descCtrl.text,
                        iconName: iconName,
                        sortOrder: int.tryParse(sortCtrl.text) ?? 0,
                        isActive: isActive,
                      );
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (e) {
                  if (ctx.mounted) AppSnackbars.showError(ctx, e);
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      ref.invalidate(adminCategoriesProvider);
      ref.invalidate(categoriesProvider);
      if (context.mounted) {
        AppSnackbars.showSuccess(context, 'Category saved');
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catsAsync = ref.watch(adminCategoriesProvider);
    final allCats = catsAsync.asData?.value ?? const <Category>[];

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Categories',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              FilledButton.icon(
                onPressed: () => _openCategoryDialog(
                  context,
                  ref,
                  allCategories: allCats,
                ),
                icon: const Icon(Icons.add),
                label: const Text('Add Category'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: catsAsync.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorStateView(message: e.toString()),
              data: (cats) {
                final byId = {for (final c in cats) c.id: c.name};
                return Card(
                  child: ListView.separated(
                    itemCount: cats.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final cat = cats[index];
                      final parentName =
                          cat.parentId != null ? byId[cat.parentId] : null;
                      return ListTile(
                        leading: CircleAvatar(
                          child: Icon(_iconFor(cat.iconName), size: 18),
                        ),
                        title: Text(
                          cat.name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${parentName != null ? 'Parent: $parentName • ' : 'Top-Level • '}${cat.slug} • Sort: ${cat.sortOrder}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            StatusBadge(
                              status: cat.isActive ? 'active' : 'inactive',
                            ),
                            IconButton(
                              onPressed: () => _openCategoryDialog(
                                context,
                                ref,
                                existing: cat,
                                allCategories: cats,
                              ),
                              icon: const Icon(Icons.edit_outlined),
                            ),
                          IconButton(
                            onPressed: () async {
                              try {
                                await ref
                                    .read(adminRepositoryProvider)
                                    .deleteCategory(cat.id);
                                ref.invalidate(adminCategoriesProvider);
                                ref.invalidate(categoriesProvider);
                              } catch (e) {
                                if (context.mounted) {
                                  AppSnackbars.showError(context, e);
                                }
                              }
                            },
                            icon: const Icon(Icons.delete_outline,
                                color: Colors.redAccent),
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
