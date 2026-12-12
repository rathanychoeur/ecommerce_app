import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/validators.dart';
import '../../../models/admin_extras.dart';
import '../../../models/store_content.dart';
import '../../../providers/admin_providers.dart';
import '../../../providers/catalog_providers.dart';
import '../../../providers/supabase_providers.dart';
import '../../../shared/widgets/app_feedback.dart';
import '../../../shared/widgets/app_image.dart';
import '../../../shared/widgets/status_badge.dart';

// ---------------------------------------------------------------------------
// 1. PRODUCT ATTRIBUTES (COLORS & SIZES)
// ---------------------------------------------------------------------------
class AdminAttributesTab extends ConsumerWidget {
  const AdminAttributesTab({super.key});

  Future<void> _addAttributeDialog(
    BuildContext context,
    WidgetRef ref, {
    required bool isColor,
    required int nextId,
  }) async {
    final ctrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isColor ? 'Add Color' : 'Add Size'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: ctrl,
            decoration: InputDecoration(
              labelText: isColor ? 'Color Name' : 'Size Label',
            ),
            validator: (v) =>
                AppValidators.requiredField(v, isColor ? 'Color' : 'Size'),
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
                if (isColor) {
                  await ref
                      .read(adminRepositoryProvider)
                      .addColor(nextId, ctrl.text);
                } else {
                  await ref
                      .read(adminRepositoryProvider)
                      .addSize(nextId, ctrl.text);
                }
                if (ctx.mounted) Navigator.pop(ctx, true);
              } catch (e) {
                if (ctx.mounted) AppSnackbars.showError(ctx, e);
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );

    if (saved == true) {
      ref.invalidate(isColor ? adminColorsProvider : adminSizesProvider);
      if (context.mounted) AppSnackbars.showSuccess(context, 'Attribute added.');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorsAsync = ref.watch(adminColorsProvider);
    final sizesAsync = ref.watch(adminSizesProvider);
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Product Attributes (Colors & Sizes)',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 780;
                final colorsCard = Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: colorsAsync.when(
                      loading: () => const LoadingView(),
                      error: (e, _) => ErrorStateView(message: e.toString()),
                      data: (colors) {
                        final nextId = colors.isEmpty
                            ? 1
                            : colors
                                    .map((c) => c.id)
                                    .reduce((a, b) => a > b ? a : b) +
                                1;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Colors (${colors.length})',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                FilledButton.icon(
                                  onPressed: () => _addAttributeDialog(
                                    context,
                                    ref,
                                    isColor: true,
                                    nextId: nextId,
                                  ),
                                  icon: const Icon(Icons.add, size: 18),
                                  label: const Text('Add Color'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Expanded(
                              child: SingleChildScrollView(
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: colors
                                      .map(
                                        (c) => Chip(
                                          label: Text(c.name),
                                          onDeleted: () async {
                                            await ref
                                                .read(adminRepositoryProvider)
                                                .deleteColor(c.id);
                                            ref.invalidate(adminColorsProvider);
                                          },
                                        ),
                                      )
                                      .toList(),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                );

                final sizesCard = Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: sizesAsync.when(
                      loading: () => const LoadingView(),
                      error: (e, _) => ErrorStateView(message: e.toString()),
                      data: (sizes) {
                        final nextId = sizes.isEmpty
                            ? 1
                            : sizes
                                    .map((s) => s.id)
                                    .reduce((a, b) => a > b ? a : b) +
                                1;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Sizes (${sizes.length})',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                FilledButton.icon(
                                  onPressed: () => _addAttributeDialog(
                                    context,
                                    ref,
                                    isColor: false,
                                    nextId: nextId,
                                  ),
                                  icon: const Icon(Icons.add, size: 18),
                                  label: const Text('Add Size'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Expanded(
                              child: SingleChildScrollView(
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: sizes
                                      .map(
                                        (s) => Chip(
                                          label: Text(s.name),
                                          onDeleted: () async {
                                            await ref
                                                .read(adminRepositoryProvider)
                                                .deleteSize(s.id);
                                            ref.invalidate(adminSizesProvider);
                                          },
                                        ),
                                      )
                                      .toList(),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                );

                if (isWide) {
                  return Row(
                    children: [
                      Expanded(child: colorsCard),
                      const SizedBox(width: 16),
                      Expanded(child: sizesCard),
                    ],
                  );
                }
                return Column(
                  children: [
                    Expanded(child: colorsCard),
                    const SizedBox(height: 12),
                    Expanded(child: sizesCard),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 2. COUPONS & DISCOUNTS
// ---------------------------------------------------------------------------
class AdminCouponsTab extends ConsumerWidget {
  const AdminCouponsTab({super.key});

  Future<void> _openCouponDialog(
    BuildContext context,
    WidgetRef ref, {
    CouponModel? existing,
  }) async {
    final codeCtrl = TextEditingController(text: existing?.code ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final valueCtrl = TextEditingController(
      text: existing != null ? existing.discountValue.toStringAsFixed(2) : '10',
    );
    final minCtrl = TextEditingController(
      text: existing != null ? existing.minOrderAmount.toStringAsFixed(2) : '0',
    );
    final maxUsesCtrl = TextEditingController(
      text: existing?.maxUses?.toString() ?? '',
    );
    String type = existing?.discountType ?? 'percent';
    bool isActive = existing?.isActive ?? true;
    DateTime? startsAt = existing?.startsAt;
    DateTime? expiresAt = existing?.expiresAt;
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Create Coupon' : 'Edit Coupon'),
          content: SizedBox(
            width: 440,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: codeCtrl,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(labelText: 'Coupon Code'),
                      validator: (v) =>
                          AppValidators.requiredField(v, 'Coupon code'),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: descCtrl,
                      decoration: const InputDecoration(labelText: 'Description'),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: type,
                            decoration: const InputDecoration(labelText: 'Type'),
                            items: const [
                              DropdownMenuItem(
                                  value: 'percent', child: Text('Percent (%)')),
                              DropdownMenuItem(
                                  value: 'fixed', child: Text('Fixed (USD)')),
                            ],
                            onChanged: (v) {
                              if (v != null) setDialogState(() => type = v);
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: valueCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Value'),
                            validator: AppValidators.nonNegativePrice,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: minCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                                labelText: 'Min Subtotal (\$)'),
                            validator: AppValidators.nonNegativePrice,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: maxUsesCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                                labelText: 'Max Uses (optional)'),
                          ),
                        ),
                      ],
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Active'),
                      value: isActive,
                      onChanged: (v) => setDialogState(() => isActive = v),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: ctx,
                                initialDate: startsAt ?? DateTime.now(),
                                firstDate: DateTime(2024),
                                lastDate: DateTime(2035),
                              );
                              if (picked != null) {
                                setDialogState(() => startsAt = picked);
                              }
                            },
                            icon: const Icon(Icons.event_outlined, size: 16),
                            label: Text(
                              startsAt == null
                                  ? 'Start: Now'
                                  : 'Start: ${AppFormatters.date(startsAt)}',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: ctx,
                                initialDate: expiresAt ??
                                    DateTime.now().add(const Duration(days: 30)),
                                firstDate: DateTime(2024),
                                lastDate: DateTime(2035),
                              );
                              if (picked != null) {
                                setDialogState(
                                  () => expiresAt = DateTime(
                                    picked.year,
                                    picked.month,
                                    picked.day,
                                    23,
                                    59,
                                    59,
                                  ),
                                );
                              }
                            },
                            icon: const Icon(Icons.event_busy_outlined, size: 16),
                            label: Text(
                              expiresAt == null
                                  ? 'Expires: Never'
                                  : 'Exp: ${AppFormatters.date(expiresAt)}',
                            ),
                          ),
                        ),
                        if (startsAt != null || expiresAt != null)
                          IconButton(
                            tooltip: 'Clear Schedule',
                            onPressed: () => setDialogState(() {
                              startsAt = null;
                              expiresAt = null;
                            }),
                            icon: const Icon(Icons.clear, size: 18),
                          ),
                      ],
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
                  await ref.read(adminRepositoryProvider).upsertCoupon(
                        id: existing?.id,
                        code: codeCtrl.text,
                        description: descCtrl.text,
                        discountType: type,
                        discountValue: double.parse(valueCtrl.text.trim()),
                        minOrderAmount: double.parse(minCtrl.text.trim()),
                        maxUses: maxUsesCtrl.text.trim().isEmpty
                            ? null
                            : int.tryParse(maxUsesCtrl.text.trim()),
                        startsAt: startsAt,
                        expiresAt: expiresAt,
                        isActive: isActive,
                      );
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (e) {
                  if (ctx.mounted) AppSnackbars.showError(ctx, e);
                }
              },
              child: const Text('Save Coupon'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      ref.invalidate(adminCouponsProvider);
      ref.invalidate(adminStatsProvider);
      if (context.mounted) AppSnackbars.showSuccess(context, 'Coupon saved.');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final couponsAsync = ref.watch(adminCouponsProvider);

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Coupons & Discounts',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              FilledButton.icon(
                onPressed: () => _openCouponDialog(context, ref),
                icon: const Icon(Icons.add),
                label: const Text('New Coupon'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: couponsAsync.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorStateView(message: e.toString()),
              data: (coupons) => Card(
                child: ListView.separated(
                  itemCount: coupons.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, idx) {
                    final c = coupons[idx];
                    final valueText = c.discountType == 'percent'
                        ? '${c.discountValue.toStringAsFixed(0)}% OFF'
                        : '${AppFormatters.currency(c.discountValue)} OFF';
                    return ListTile(
                      title: Text(
                        '${c.code} • $valueText',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Text(
                        '${c.description} • Min: ${AppFormatters.currency(c.minOrderAmount)} • Used: ${c.usedCount}${c.maxUses != null ? '/${c.maxUses}' : ''}'
                        '${c.startsAt != null ? ' • From: ${AppFormatters.date(c.startsAt)}' : ''}'
                        '${c.expiresAt != null ? ' • Exp: ${AppFormatters.date(c.expiresAt)}' : ''}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          StatusBadge(
                              status: c.isActive ? 'active' : 'inactive'),
                          IconButton(
                            onPressed: () =>
                                _openCouponDialog(context, ref, existing: c),
                            icon: const Icon(Icons.edit_outlined),
                          ),
                          IconButton(
                            onPressed: () async {
                              await ref
                                  .read(adminRepositoryProvider)
                                  .deleteCoupon(c.id);
                              ref.invalidate(adminCouponsProvider);
                              ref.invalidate(adminStatsProvider);
                            },
                            icon: const Icon(Icons.delete_outline,
                                color: Colors.redAccent),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 3. SUBSCRIBERS
// ---------------------------------------------------------------------------
class AdminSubscribersTab extends ConsumerWidget {
  const AdminSubscribersTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subsAsync = ref.watch(adminSubscribersProvider);

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Newsletter Subscribers',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: subsAsync.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorStateView(message: e.toString()),
              data: (subs) => Card(
                child: ListView.separated(
                  itemCount: subs.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, idx) {
                    final s = subs[idx];
                    return ListTile(
                      leading: const CircleAvatar(
                        child: Icon(Icons.mark_email_read_outlined, size: 18),
                      ),
                      title: Text(s.email,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text('Joined: ${AppFormatters.dateTime(s.createdAt)}'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Switch(
                            value: s.isActive,
                            onChanged: (v) async {
                              await ref
                                  .read(adminRepositoryProvider)
                                  .toggleSubscriber(s.id, v);
                              ref.invalidate(adminSubscribersProvider);
                              ref.invalidate(adminStatsProvider);
                            },
                          ),
                          IconButton(
                            onPressed: () async {
                              await ref
                                  .read(adminRepositoryProvider)
                                  .deleteSubscriber(s.id);
                              ref.invalidate(adminSubscribersProvider);
                              ref.invalidate(adminStatsProvider);
                            },
                            icon: const Icon(Icons.delete_outline,
                                color: Colors.redAccent),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 4. SLIDERS, SERVICES & FAQS
// ---------------------------------------------------------------------------
class AdminSlidersTab extends ConsumerWidget {
  const AdminSlidersTab({super.key});

  static const _quickLinks = [
    ('/products', 'All Products (/products)'),
    ('/categories', 'Categories (/categories)'),
    ('/search', 'Search (/search)'),
    ('/orders', 'Order History (/orders)'),
    ('/wishlist', 'Wishlist (/wishlist)'),
    ('/faqs', 'Help & FAQs (/faqs)'),
  ];

  Future<void> _editBannerDialog(
    BuildContext context,
    WidgetRef ref,
    StoreBanner? existing,
    int nextId,
    int nextSortOrder,
  ) async {
    final targetId = existing?.id ?? nextId;
    final headCtrl = TextEditingController(text: existing?.heading ?? '');
    final contentCtrl = TextEditingController(text: existing?.content ?? '');
    final btnCtrl =
        TextEditingController(text: existing?.buttonText ?? 'Explore Catalog');
    final urlCtrl =
        TextEditingController(text: existing?.buttonUrl ?? '/products');
    final imageUrlCtrl =
        TextEditingController(text: existing?.imageUrl ?? '');
    final sortCtrl = TextEditingController(
      text: '${existing?.sortOrder ?? nextSortOrder}',
    );
    String? storagePath = existing?.storagePath;
    bool isActive = existing?.isActive ?? true;
    DateTime? startsAt = existing?.startsAt;
    DateTime? endsAt = existing?.endsAt;
    bool uploading = false;
    bool saving = false;
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Add Slider / Banner' : 'Edit Slider / Banner'),
          content: SizedBox(
            width: 520,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (imageUrlCtrl.text.trim().isNotEmpty) ...[
                      SizedBox(
                        height: 140,
                        child: AppNetworkImage(
                          imageUrl: imageUrlCtrl.text.trim(),
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Row(
                      children: [
                        OutlinedButton.icon(
                          onPressed: uploading
                              ? null
                              : () async {
                                  final picker = ImagePicker();
                                  final picked = await picker.pickImage(
                                    source: ImageSource.gallery,
                                    maxWidth: 1600,
                                    imageQuality: 85,
                                  );
                                  if (picked == null) return;
                                  setDialogState(() => uploading = true);
                                  try {
                                    final uploaded = await ref
                                        .read(storageServiceProvider)
                                        .uploadBannerImage(
                                          bannerId: targetId,
                                          file: picked,
                                        );
                                    setDialogState(() {
                                      imageUrlCtrl.text = uploaded.publicUrl;
                                      storagePath = uploaded.storagePath;
                                      uploading = false;
                                    });
                                  } catch (e) {
                                    setDialogState(() => uploading = false);
                                    if (ctx.mounted) {
                                      AppSnackbars.showError(ctx, e);
                                    }
                                  }
                                },
                          icon: const Icon(Icons.upload_file),
                          label: Text(
                            uploading ? 'Uploading...' : 'Upload Banner Image',
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: sortCtrl,
                            keyboardType: TextInputType.number,
                            decoration:
                                const InputDecoration(labelText: 'Sort Order'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: imageUrlCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Banner Image URL (upload above or paste URL)',
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: headCtrl,
                      decoration: const InputDecoration(labelText: 'Slider Title'),
                      validator: (v) =>
                          AppValidators.requiredField(v, 'Slider title'),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: contentCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(labelText: 'Subtitle'),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: btnCtrl,
                            decoration:
                                const InputDecoration(labelText: 'Button Text'),
                            validator: (v) =>
                                AppValidators.requiredField(v, 'Button text'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _quickLinks
                                    .any((q) => q.$1 == urlCtrl.text.trim())
                                ? urlCtrl.text.trim()
                                : null,
                            decoration: const InputDecoration(
                              labelText: 'Quick Link Preset',
                            ),
                            items: _quickLinks
                                .map(
                                  (q) => DropdownMenuItem(
                                    value: q.$1,
                                    child: Text(q.$2),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) {
                              if (v != null) {
                                setDialogState(() => urlCtrl.text = v);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: urlCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Button Link (/products, /categories, /products/<id>...)',
                      ),
                      validator: (v) =>
                          AppValidators.requiredField(v, 'Button link'),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Active (Show in Home Carousel)'),
                      value: isActive,
                      onChanged: (v) => setDialogState(() => isActive = v),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: ctx,
                                initialDate: startsAt ?? DateTime.now(),
                                firstDate: DateTime(2024),
                                lastDate: DateTime(2035),
                              );
                              if (picked != null) {
                                setDialogState(() => startsAt = picked);
                              }
                            },
                            icon: const Icon(Icons.schedule, size: 16),
                            label: Text(
                              startsAt == null
                                  ? 'Start: Now'
                                  : 'From: ${AppFormatters.date(startsAt)}',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: ctx,
                                initialDate: endsAt ??
                                    DateTime.now().add(const Duration(days: 14)),
                                firstDate: DateTime(2024),
                                lastDate: DateTime(2035),
                              );
                              if (picked != null) {
                                setDialogState(
                                  () => endsAt = DateTime(
                                    picked.year,
                                    picked.month,
                                    picked.day,
                                    23,
                                    59,
                                    59,
                                  ),
                                );
                              }
                            },
                            icon: const Icon(Icons.event_busy, size: 16),
                            label: Text(
                              endsAt == null
                                  ? 'End: Always'
                                  : 'Ends: ${AppFormatters.date(endsAt)}',
                            ),
                          ),
                        ),
                        if (startsAt != null || endsAt != null)
                          IconButton(
                            tooltip: 'Clear Dates',
                            onPressed: () => setDialogState(() {
                              startsAt = null;
                              endsAt = null;
                            }),
                            icon: const Icon(Icons.clear, size: 18),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() => saving = true);
                      try {
                        await ref.read(adminRepositoryProvider).upsertBanner(
                              id: targetId,
                              heading: headCtrl.text,
                              content: contentCtrl.text,
                              buttonText: btnCtrl.text,
                              buttonUrl: urlCtrl.text,
                              imageUrl: imageUrlCtrl.text,
                              storagePath: storagePath,
                              sortOrder: int.tryParse(sortCtrl.text.trim()) ??
                                  nextSortOrder,
                              isActive: isActive,
                              startsAt: startsAt,
                              endsAt: endsAt,
                            );
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setDialogState(() => saving = false);
                        if (ctx.mounted) AppSnackbars.showError(ctx, e);
                      }
                    },
              child: Text(saving ? 'Saving...' : 'Save Slider'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      ref.invalidate(adminBannersProvider);
      ref.invalidate(storeBannersProvider);
      if (context.mounted) AppSnackbars.showSuccess(context, 'Slider saved.');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bannersAsync = ref.watch(adminBannersProvider);

    return Padding(
      padding: const EdgeInsets.all(20),
      child: bannersAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorStateView(message: e.toString()),
        data: (banners) {
          final nextId = banners.isEmpty
              ? 1
              : banners.map((b) => b.id).reduce((a, b) => a > b ? a : b) + 1;
          final activeCount = banners.where((b) => b.isActive).length;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Home Sliders & Banners ($activeCount active / ${banners.length} total)',
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        'Configure 3, 4, or more promotional banners with custom images, titles, and button links.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                  FilledButton.icon(
                    onPressed: () => _editBannerDialog(
                      context,
                      ref,
                      null,
                      nextId,
                      banners.length + 1,
                    ),
                    icon: const Icon(Icons.add),
                    label: const Text('Add Slider'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Expanded(
                child: banners.isEmpty
                    ? EmptyStateView(
                        icon: Icons.photo_library_outlined,
                        title: 'No Sliders Configured',
                        subtitle:
                            'Add 3 or 4 banners with images, titles, and button links.',
                        actionLabel: 'Add First Slider',
                        onAction: () => _editBannerDialog(
                          context,
                          ref,
                          null,
                          nextId,
                          1,
                        ),
                      )
                    : Card(
                        child: ListView.separated(
                          itemCount: banners.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (_, i) {
                            final b = banners[i];
                            return ListTile(
                              contentPadding: const EdgeInsets.all(12),
                              leading: AppNetworkImage(
                                imageUrl: b.imageUrl,
                                width: 92,
                                height: 58,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              title: Row(
                                children: [
                                  Chip(
                                    visualDensity: VisualDensity.compact,
                                    label: Text('#${b.sortOrder}'),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      b.heading,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                ],
                              ),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  '${b.content}\nButton: "${b.buttonText}" → ${b.buttonUrl}',
                                ),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Switch(
                                    value: b.isActive,
                                    onChanged: (val) async {
                                      await ref
                                          .read(adminRepositoryProvider)
                                          .upsertBanner(
                                            id: b.id,
                                            heading: b.heading,
                                            content: b.content,
                                            buttonText: b.buttonText,
                                            buttonUrl: b.buttonUrl,
                                            imageUrl: b.imageUrl,
                                            storagePath: b.storagePath,
                                            sortOrder: b.sortOrder,
                                            isActive: val,
                                          );
                                      ref.invalidate(adminBannersProvider);
                                      ref.invalidate(storeBannersProvider);
                                    },
                                  ),
                                  IconButton(
                                    tooltip: 'Edit',
                                    onPressed: () => _editBannerDialog(
                                      context,
                                      ref,
                                      b,
                                      nextId,
                                      b.sortOrder,
                                    ),
                                    icon: const Icon(Icons.edit_outlined),
                                  ),
                                  IconButton(
                                    tooltip: 'Delete',
                                    onPressed: () async {
                                      await ref
                                          .read(adminRepositoryProvider)
                                          .deleteBanner(b.id);
                                      ref.invalidate(adminBannersProvider);
                                      ref.invalidate(storeBannersProvider);
                                    },
                                    icon: const Icon(Icons.delete_outline,
                                        color: Colors.redAccent),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class AdminServicesTab extends ConsumerWidget {
  const AdminServicesTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final servicesAsync = ref.watch(adminServicesProvider);
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Store Services & Guarantees',
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          Expanded(
            child: servicesAsync.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorStateView(message: e.toString()),
              data: (items) => Card(
                child: ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final s = items[i];
                    return ListTile(
                      leading: const Icon(Icons.verified_outlined),
                      title: Text(s.title,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(s.content),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AdminFaqsTab extends ConsumerWidget {
  const AdminFaqsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final faqsAsync = ref.watch(adminFaqsProvider);
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Store FAQs',
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          Expanded(
            child: faqsAsync.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorStateView(message: e.toString()),
              data: (items) => Card(
                child: ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final f = items[i];
                    return ListTile(
                      title: Text(f.title,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(f.content, maxLines: 2, overflow: TextOverflow.ellipsis),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 5. SHIPPING METHODS & COUNTRY RATES
// ---------------------------------------------------------------------------
class AdminShippingRatesTab extends ConsumerWidget {
  const AdminShippingRatesTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 2,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Shipping Methods & Rates',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 10),
            const TabBar(
              isScrollable: true,
              tabs: [
                Tab(text: 'Checkout Shipping Methods'),
                Tab(text: 'Country Shipping Rates'),
              ],
            ),
            const SizedBox(height: 12),
            const Expanded(
              child: TabBarView(
                children: [
                  _ShippingMethodsSubTab(),
                  _CountryRatesSubTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShippingMethodsSubTab extends ConsumerWidget {
  const _ShippingMethodsSubTab();

  Future<void> _editMethodDialog(
    BuildContext context,
    WidgetRef ref, {
    ShippingMethodModel? existing,
    required int nextSortOrder,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final codeCtrl = TextEditingController(text: existing?.code ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final priceCtrl = TextEditingController(
      text: existing != null ? existing.price.toStringAsFixed(2) : '5.00',
    );
    final freeOverCtrl = TextEditingController(
      text: existing?.freeOverAmount != null
          ? existing!.freeOverAmount!.toStringAsFixed(2)
          : '',
    );
    final minDaysCtrl =
        TextEditingController(text: '${existing?.estimatedDaysMin ?? 1}');
    final maxDaysCtrl =
        TextEditingController(text: '${existing?.estimatedDaysMax ?? 3}');
    final sortCtrl =
        TextEditingController(text: '${existing?.sortOrder ?? nextSortOrder}');
    bool isActive = existing?.isActive ?? true;
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            existing == null ? 'Add Shipping Method' : 'Edit Shipping Method',
          ),
          content: SizedBox(
            width: 500,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Display Name (e.g. Same-Day Courier)',
                      ),
                      validator: (v) =>
                          AppValidators.requiredField(v, 'Display name'),
                      onChanged: (v) {
                        if (existing == null) {
                          codeCtrl.text = AppFormatters.slugify(v)
                              .replaceAll('-', '_');
                        }
                      },
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: codeCtrl,
                            enabled: existing == null,
                            decoration: const InputDecoration(
                              labelText: 'Method Code (unique)',
                            ),
                            validator: (v) =>
                                AppValidators.requiredField(v, 'Code'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: sortCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Sort Order',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: descCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Subtitle / Description',
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: priceCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Price (USD)',
                            ),
                            validator: AppValidators.nonNegativePrice,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: freeOverCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Free Over Subtotal (optional)',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: minDaysCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Min Days',
                            ),
                            validator: (v) =>
                                AppValidators.nonNegativeInt(v, 'Min days'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: maxDaysCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Max Days',
                            ),
                            validator: (v) =>
                                AppValidators.nonNegativeInt(v, 'Max days'),
                          ),
                        ),
                      ],
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Active in Customer Checkout'),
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
                  await ref.read(adminRepositoryProvider).upsertShippingMethod(
                        id: existing?.id,
                        code: codeCtrl.text,
                        name: nameCtrl.text,
                        description: descCtrl.text,
                        price: double.parse(priceCtrl.text.trim()),
                        freeOverAmount: freeOverCtrl.text.trim().isEmpty
                            ? null
                            : double.tryParse(freeOverCtrl.text.trim()),
                        estimatedDaysMin: int.parse(minDaysCtrl.text.trim()),
                        estimatedDaysMax: int.parse(maxDaysCtrl.text.trim()),
                        sortOrder:
                            int.tryParse(sortCtrl.text.trim()) ?? nextSortOrder,
                        isActive: isActive,
                      );
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (e) {
                  if (ctx.mounted) AppSnackbars.showError(ctx, e);
                }
              },
              child: const Text('Save Method'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      ref.invalidate(adminShippingMethodsProvider);
      ref.invalidate(shippingMethodsProvider);
      if (context.mounted) {
        AppSnackbars.showSuccess(context, 'Shipping method saved.');
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final methodsAsync = ref.watch(adminShippingMethodsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Expanded(
              child: Text(
                'Configure checkout delivery options, prices, and free-shipping thresholds.',
              ),
            ),
            FilledButton.icon(
              onPressed: () {
                final count = methodsAsync.asData?.value.length ?? 0;
                _editMethodDialog(context, ref, nextSortOrder: count + 1);
              },
              icon: const Icon(Icons.add),
              label: const Text('Add Shipping Method'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: methodsAsync.when(
            loading: () => const LoadingView(),
            error: (e, _) => ErrorStateView(message: e.toString()),
            data: (methods) => Card(
              child: ListView.separated(
                itemCount: methods.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final m = methods[i];
                  final freeNote = m.freeOverAmount != null
                      ? ' • Free over ${AppFormatters.currency(m.freeOverAmount!)}'
                      : '';
                  return ListTile(
                    leading: const CircleAvatar(
                      child: Icon(Icons.local_shipping_outlined, size: 18),
                    ),
                    title: Text(
                      m.name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      'Code: ${m.code} • ${m.estimatedDaysMin}-${m.estimatedDaysMax} days$freeNote\n${m.description}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          AppFormatters.currency(m.price),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Switch(
                          value: m.isActive,
                          onChanged: (v) async {
                            await ref
                                .read(adminRepositoryProvider)
                                .upsertShippingMethod(
                                  id: m.id,
                                  code: m.code,
                                  name: m.name,
                                  description: m.description,
                                  price: m.price,
                                  freeOverAmount: m.freeOverAmount,
                                  estimatedDaysMin: m.estimatedDaysMin,
                                  estimatedDaysMax: m.estimatedDaysMax,
                                  sortOrder: m.sortOrder,
                                  isActive: v,
                                );
                            ref.invalidate(adminShippingMethodsProvider);
                            ref.invalidate(shippingMethodsProvider);
                          },
                        ),
                        IconButton(
                          tooltip: 'Edit',
                          onPressed: () => _editMethodDialog(
                            context,
                            ref,
                            existing: m,
                            nextSortOrder: m.sortOrder,
                          ),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                        IconButton(
                          tooltip: 'Delete',
                          onPressed: () async {
                            await ref
                                .read(adminRepositoryProvider)
                                .deleteShippingMethod(m.id);
                            ref.invalidate(adminShippingMethodsProvider);
                            ref.invalidate(shippingMethodsProvider);
                          },
                          icon: const Icon(Icons.delete_outline,
                              color: Colors.redAccent),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CountryRatesSubTab extends ConsumerWidget {
  const _CountryRatesSubTab();

  Future<void> _editRateDialog(
    BuildContext context,
    WidgetRef ref, {
    ShippingRateModel? existing,
  }) async {
    final countryCtrl =
        TextEditingController(text: existing?.countryName ?? '');
    final amountCtrl = TextEditingController(
      text: existing != null ? existing.amount.toStringAsFixed(2) : '10.00',
    );
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Add Country Rate' : 'Edit Rate'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: countryCtrl,
                decoration:
                    const InputDecoration(labelText: 'Country / Region'),
                validator: (v) =>
                    AppValidators.requiredField(v, 'Country / Region'),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Amount (USD)'),
                validator: AppValidators.nonNegativePrice,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              try {
                await ref.read(adminRepositoryProvider).upsertShippingRate(
                      id: existing?.id,
                      countryId: existing?.countryId,
                      countryName: countryCtrl.text,
                      amount: double.parse(amountCtrl.text.trim()),
                      isDefaultFallback: existing?.isDefaultFallback ?? false,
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
    );

    if (saved == true) ref.invalidate(adminShippingRatesProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ratesAsync = ref.watch(adminShippingRatesProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            FilledButton.icon(
              onPressed: () => _editRateDialog(context, ref),
              icon: const Icon(Icons.add),
              label: const Text('Add Country Rate'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ratesAsync.when(
            loading: () => const LoadingView(),
            error: (e, _) => ErrorStateView(message: e.toString()),
            data: (rates) => Card(
              child: ListView.separated(
                itemCount: rates.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final r = rates[i];
                  return ListTile(
                    leading: const Icon(Icons.public_outlined),
                    title: Text(r.countryName,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      r.isDefaultFallback
                          ? 'Default International Rate'
                          : 'Country-specific rate',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          AppFormatters.currency(r.amount),
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        IconButton(
                          onPressed: () =>
                              _editRateDialog(context, ref, existing: r),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                        if (!r.isDefaultFallback)
                          IconButton(
                            onPressed: () async {
                              await ref
                                  .read(adminRepositoryProvider)
                                  .deleteShippingRate(r.id);
                              ref.invalidate(adminShippingRatesProvider);
                            },
                            icon: const Icon(Icons.delete_outline,
                                color: Colors.redAccent),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class AdminCountriesTab extends ConsumerStatefulWidget {
  const AdminCountriesTab({super.key});

  @override
  ConsumerState<AdminCountriesTab> createState() => _AdminCountriesTabState();
}

class _AdminCountriesTabState extends ConsumerState<AdminCountriesTab> {
  String _filter = '';

  @override
  Widget build(BuildContext context) {
    final countriesAsync = ref.watch(adminCountriesProvider);

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Supported Countries (245)',
                  style: Theme.of(context)
                      .textTheme
                      .headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w800)),
              SizedBox(
                width: 260,
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Search country...',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (v) => setState(() => _filter = v.toLowerCase()),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: countriesAsync.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorStateView(message: e.toString()),
              data: (items) {
                final filtered = items
                    .where((c) => c.name.toLowerCase().contains(_filter))
                    .toList();
                return Card(
                  child: ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final c = filtered[i];
                      return ListTile(
                        leading: CircleAvatar(
                          radius: 16,
                          child: Text('${c.id}',
                              style: const TextStyle(fontSize: 11)),
                        ),
                        title: Text(c.name),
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
