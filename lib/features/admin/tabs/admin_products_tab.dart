import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/validators.dart';
import '../../../models/admin_extras.dart';
import '../../../models/product.dart';
import '../../../providers/admin_providers.dart';
import '../../../providers/catalog_providers.dart';
import '../../../providers/supabase_providers.dart';
import '../../../repositories/admin_repository.dart';
import '../../../shared/widgets/app_feedback.dart';
import '../../../shared/widgets/app_image.dart';
import '../../../shared/widgets/status_badge.dart';

class AdminProductsTab extends ConsumerStatefulWidget {
  const AdminProductsTab({super.key});

  @override
  ConsumerState<AdminProductsTab> createState() => _AdminProductsTabState();
}

class _AdminProductsTabState extends ConsumerState<AdminProductsTab> {
  String _search = '';

  Future<void> _openProductDialog({Product? existing}) async {
    final categories = await ref.read(adminCategoriesProvider.future);
    final allColors = await ref.read(adminColorsProvider.future);
    final allSizes = await ref.read(adminSizesProvider.future);
    if (!mounted) return;

    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final slugCtrl = TextEditingController(text: existing?.slug ?? '');
    final skuCtrl = TextEditingController(text: existing?.sku ?? '');
    final brandCtrl = TextEditingController(text: existing?.brand ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final newPriceCtrl = TextEditingController(
      text: existing != null ? existing.price.toStringAsFixed(2) : '',
    );
    final oldPriceCtrl = TextEditingController(
      text: existing?.compareAtPrice?.toStringAsFixed(2) ?? '',
    );
    final stockCtrl = TextEditingController(
      text: existing != null ? existing.stockQuantity.toString() : '10',
    );
    final lowStockCtrl = TextEditingController(
      text: existing != null ? existing.lowStockThreshold.toString() : '5',
    );
    final tagsCtrl = TextEditingController(
      text: existing != null ? existing.tags.join(', ') : '',
    );
    final imageUrlCtrl = TextEditingController();

    final selectedColorIds = <int>{
      for (final c in allColors)
        if (existing != null && existing.colors.contains(c.name)) c.id,
    };
    final selectedSizeIds = <int>{
      for (final s in allSizes)
        if (existing != null && existing.sizes.contains(s.name)) s.id,
    };
    final variantRows = <({
      TextEditingController sizeCtrl,
      TextEditingController colorCtrl,
      TextEditingController stockCtrl,
      TextEditingController priceCtrl,
    })>[
      if (existing != null)
        for (final v in existing.variants)
          (
            sizeCtrl: TextEditingController(text: v.sizeName),
            colorCtrl: TextEditingController(text: v.colorName),
            stockCtrl: TextEditingController(text: '${v.stockQuantity}'),
            priceCtrl: TextEditingController(
              text: v.priceOverride?.toStringAsFixed(2) ?? '',
            ),
          ),
    ];

    String? selectedCatId =
        existing?.categoryId ?? (categories.isNotEmpty ? categories.first.id : null);
    bool isActive = existing?.isActive ?? true;
    bool isFeatured = existing?.isFeatured ?? false;
    final pickedFiles = <XFile>[];
    final formKey = GlobalKey<FormState>();
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Add Product' : 'Edit Product'),
          content: SizedBox(
            width: 560,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(labelText: 'Product Name'),
                      validator: (v) =>
                          AppValidators.requiredField(v, 'Product name'),
                      onChanged: (v) {
                        if (existing == null) {
                          slugCtrl.text = AppFormatters.slugify(v);
                        }
                      },
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: slugCtrl,
                            decoration: const InputDecoration(labelText: 'Slug'),
                            validator: (v) =>
                                AppValidators.requiredField(v, 'Slug'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: skuCtrl,
                            decoration: const InputDecoration(labelText: 'SKU'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: selectedCatId,
                            decoration:
                                const InputDecoration(labelText: 'Category'),
                            items: categories
                                .map(
                                  (c) => DropdownMenuItem(
                                    value: c.id,
                                    child: Text(c.name),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) =>
                                setDialogState(() => selectedCatId = v),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: brandCtrl,
                            decoration:
                                const InputDecoration(labelText: 'Brand'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: oldPriceCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: const InputDecoration(
                              labelText: 'Old Price (USD)',
                              hintText: 'e.g. 25.00',
                              helperText: 'Deleted / original price',
                            ),
                            onChanged: (_) => setDialogState(() {}),
                            validator: (v) {
                              if (v == null || v.trim().isEmpty) return null;
                              final oldVal = double.tryParse(v.trim());
                              if (oldVal == null || oldVal < 0) {
                                return 'Enter valid price';
                              }
                              final newVal =
                                  double.tryParse(newPriceCtrl.text.trim());
                              if (newVal != null && oldVal <= newVal) {
                                return 'Must exceed New Price';
                              }
                              return null;
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: newPriceCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: const InputDecoration(
                              labelText: 'New Price (USD) *',
                              hintText: 'e.g. 18.00',
                              helperText: 'Selling price',
                            ),
                            onChanged: (_) => setDialogState(() {}),
                            validator: AppValidators.nonNegativePrice,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Builder(
                      builder: (_) {
                        final newVal =
                            double.tryParse(newPriceCtrl.text.trim());
                        final oldVal =
                            double.tryParse(oldPriceCtrl.text.trim());
                        final hasDiscount = oldVal != null &&
                            newVal != null &&
                            oldVal > 0 &&
                            oldVal > newVal;
                        final pct = hasDiscount
                            ? (((oldVal - newVal) / oldVal) * 100).round()
                            : 0;
                        final savedUsd = hasDiscount ? (oldVal - newVal) : 0.0;
                        return Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: hasDiscount
                                ? Colors.red.withValues(alpha: 0.07)
                                : Colors.grey.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: hasDiscount
                                  ? Colors.red.withValues(alpha: 0.25)
                                  : Colors.grey.withValues(alpha: 0.22),
                            ),
                          ),
                          child: hasDiscount
                              ? Wrap(
                                  spacing: 10,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      AppFormatters.currency(oldVal),
                                      style: const TextStyle(
                                        decoration: TextDecoration.lineThrough,
                                        color: Colors.grey,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      AppFormatters.currency(newVal),
                                      style: const TextStyle(
                                        color: Colors.redAccent,
                                        fontWeight: FontWeight.w900,
                                        fontSize: 15,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: Colors.redAccent,
                                        borderRadius:
                                            BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        '-$pct% OFF',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      '(Save ${AppFormatters.currency(savedUsd)})',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                )
                              : const Text(
                                  'Discount Preview: Enter Old Price higher than New Price to calculate & show -% OFF.',
                                  style: TextStyle(fontSize: 12),
                                ),
                        );
                      },
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: stockCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Stock Quantity',
                            ),
                            validator: (v) =>
                                AppValidators.nonNegativeInt(v, 'Stock'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: lowStockCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Low Stock Alert',
                            ),
                            validator: (v) => AppValidators.nonNegativeInt(
                              v,
                              'Low stock threshold',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: tagsCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Tags (comma-separated)',
                        hintText: 'e.g. sneaker, summer, trending',
                      ),
                    ),
                    if (allColors.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Text(
                        'Available Colors',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: allColors.map((AttributeOption col) {
                          final selected = selectedColorIds.contains(col.id);
                          return FilterChip(
                            label: Text(col.name),
                            selected: selected,
                            onSelected: (v) => setDialogState(() {
                              if (v) {
                                selectedColorIds.add(col.id);
                              } else {
                                selectedColorIds.remove(col.id);
                              }
                            }),
                          );
                        }).toList(),
                      ),
                    ],
                    if (allSizes.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Text(
                        'Available Sizes',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: allSizes.map((AttributeOption sz) {
                          final selected = selectedSizeIds.contains(sz.id);
                          return FilterChip(
                            label: Text(sz.name),
                            selected: selected,
                            onSelected: (v) => setDialogState(() {
                              if (v) {
                                selectedSizeIds.add(sz.id);
                              } else {
                                selectedSizeIds.remove(sz.id);
                              }
                            }),
                          );
                        }).toList(),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(
                          child: Text(
                            'Variant Stock & Price Overrides',
                            style: TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 13),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => setDialogState(() {
                            variantRows.add((
                              sizeCtrl: TextEditingController(),
                              colorCtrl: TextEditingController(),
                              stockCtrl: TextEditingController(text: '5'),
                              priceCtrl: TextEditingController(),
                            ));
                          }),
                          icon: const Icon(Icons.add, size: 16),
                          label: const Text('Add Variant'),
                        ),
                      ],
                    ),
                    ...variantRows.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final row = entry.value;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: TextField(
                                controller: row.sizeCtrl,
                                decoration:
                                    const InputDecoration(labelText: 'Size'),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              flex: 2,
                              child: TextField(
                                controller: row.colorCtrl,
                                decoration:
                                    const InputDecoration(labelText: 'Color'),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              flex: 2,
                              child: TextField(
                                controller: row.stockCtrl,
                                keyboardType: TextInputType.number,
                                decoration:
                                    const InputDecoration(labelText: 'Stock'),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              flex: 2,
                              child: TextField(
                                controller: row.priceCtrl,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                        decimal: true),
                                decoration:
                                    const InputDecoration(labelText: 'Price'),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Remove variant',
                              onPressed: () => setDialogState(() {
                                variantRows.removeAt(idx);
                              }),
                              icon: const Icon(
                                Icons.delete_outline,
                                size: 18,
                                color: Colors.redAccent,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: descCtrl,
                      maxLines: 3,
                      decoration:
                          const InputDecoration(labelText: 'Description'),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Active'),
                            value: isActive,
                            onChanged: (v) =>
                                setDialogState(() => isActive = v),
                          ),
                        ),
                        Expanded(
                          child: SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Featured'),
                            value: isFeatured,
                            onChanged: (v) =>
                                setDialogState(() => isFeatured = v),
                          ),
                        ),
                      ],
                    ),
                    const Divider(),
                    const Text(
                      'Product Images (Upload to Supabase Storage or paste URL)',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () async {
                            final picker = ImagePicker();
                            final files = await picker.pickMultiImage(
                              maxWidth: 1200,
                              imageQuality: 85,
                            );
                            if (files.isNotEmpty) {
                              setDialogState(() => pickedFiles.addAll(files));
                            }
                          },
                          icon: const Icon(Icons.upload_file),
                          label: Text(
                            'Upload Images (${pickedFiles.length} queued)',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: imageUrlCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Optional Direct Image URL',
                      ),
                    ),
                    if (existing != null && existing.images.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: existing.images
                            .map(
                              (img) => Stack(
                                children: [
                                  AppNetworkImage(
                                    imageUrl: img.imageUrl,
                                    width: 64,
                                    height: 64,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  Positioned(
                                    top: 0,
                                    right: 0,
                                    child: InkWell(
                                      onTap: () async {
                                        await ref
                                            .read(adminRepositoryProvider)
                                            .deleteProductImageRecord(img.id);
                                        if (img.storagePath != null) {
                                          await ref
                                              .read(storageServiceProvider)
                                              .deleteProductImage(
                                                  img.storagePath!);
                                        }
                                        ref.invalidate(adminProductsProvider);
                                        if (ctx.mounted) Navigator.pop(ctx);
                                      },
                                      child: const CircleAvatar(
                                        radius: 10,
                                        backgroundColor: Colors.red,
                                        child: Icon(Icons.close,
                                            size: 12, color: Colors.white),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )
                            .toList(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() => saving = true);
                      try {
                        final savedProduct = await ref
                            .read(adminRepositoryProvider)
                            .upsertProduct(
                              id: existing?.id,
                              categoryId: selectedCatId,
                              name: nameCtrl.text,
                              slug: slugCtrl.text,
                              sku: skuCtrl.text,
                              brand: brandCtrl.text,
                              description: descCtrl.text,
                              price: double.parse(newPriceCtrl.text.trim()),
                              compareAtPrice: oldPriceCtrl.text.trim().isEmpty
                                  ? null
                                  : double.tryParse(oldPriceCtrl.text.trim()),
                              stockQuantity: int.parse(stockCtrl.text.trim()),
                              lowStockThreshold:
                                  int.tryParse(lowStockCtrl.text.trim()) ?? 5,
                              tags: tagsCtrl.text
                                  .split(',')
                                  .map((e) => e.trim())
                                  .where((e) => e.isNotEmpty)
                                  .toList(),
                              colorIds: selectedColorIds.toList(),
                              sizeIds: selectedSizeIds.toList(),
                              variants: variantRows
                                  .where((v) =>
                                      v.sizeCtrl.text.trim().isNotEmpty ||
                                      v.colorCtrl.text.trim().isNotEmpty)
                                  .map(
                                    (v) => ProductVariantInput(
                                      sizeName: v.sizeCtrl.text.trim(),
                                      colorName: v.colorCtrl.text.trim(),
                                      stockQuantity: int.tryParse(
                                              v.stockCtrl.text.trim()) ??
                                          0,
                                      priceOverride:
                                          v.priceCtrl.text.trim().isEmpty
                                              ? null
                                              : double.tryParse(
                                                  v.priceCtrl.text.trim()),
                                    ),
                                  )
                                  .toList(),
                              isActive: isActive,
                              isFeatured: isFeatured,
                            );

                        int orderOffset = existing?.images.length ?? 0;
                        for (var i = 0; i < pickedFiles.length; i++) {
                          final uploaded = await ref
                              .read(storageServiceProvider)
                              .uploadProductImage(
                                productId: savedProduct.id,
                                file: pickedFiles[i],
                              );
                          await ref
                              .read(adminRepositoryProvider)
                              .addProductImageRecord(
                                productId: savedProduct.id,
                                imageUrl: uploaded.publicUrl,
                                storagePath: uploaded.storagePath,
                                isPrimary: orderOffset == 0 && i == 0,
                                sortOrder: orderOffset + i,
                              );
                        }

                        if (imageUrlCtrl.text.trim().isNotEmpty) {
                          await ref
                              .read(adminRepositoryProvider)
                              .addProductImageRecord(
                                productId: savedProduct.id,
                                imageUrl: imageUrlCtrl.text.trim(),
                                isPrimary:
                                    orderOffset == 0 && pickedFiles.isEmpty,
                                sortOrder: orderOffset + pickedFiles.length,
                              );
                        }

                        ref.invalidate(adminProductsProvider);
                        ref.invalidate(paginatedAdminProductsProvider);
                        ref.invalidate(filteredProductsProvider);
                        ref.invalidate(paginatedCatalogProvider);
                        ref.invalidate(featuredProductsProvider);
                        if (ctx.mounted) {
                          Navigator.pop(ctx);
                        }
                        if (mounted) {
                          AppSnackbars.showSuccess(
                            context,
                            'Product saved successfully.',
                          );
                        }
                      } catch (e) {
                        setDialogState(() => saving = false);
                        if (ctx.mounted) AppSnackbars.showError(ctx, e);
                      }
                    },
              child: Text(saving ? 'Saving...' : 'Save Product'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _safeDelete(Product product) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete "${product.name}"?'),
        content: const Text(
          'If this product has existing order history, it will be safely deactivated instead of deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Proceed'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final msg = await ref
          .read(adminRepositoryProvider)
          .safeDeleteProduct(product.id);
      ref.invalidate(adminProductsProvider);
      ref.invalidate(paginatedAdminProductsProvider);
      ref.invalidate(filteredProductsProvider);
      ref.invalidate(paginatedCatalogProvider);
      if (mounted) AppSnackbars.showSuccess(context, msg);
    } catch (e) {
      if (mounted) AppSnackbars.showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final productsAsync = ref.watch(paginatedAdminProductsProvider);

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
              Text(
                'Products & Images',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              SizedBox(
                width: 280,
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Filter by name or SKU...',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (v) => setState(() => _search = v.toLowerCase()),
                ),
              ),
              FilledButton.icon(
                onPressed: () => _openProductDialog(),
                icon: const Icon(Icons.add),
                label: const Text('Add Product'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: productsAsync.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorStateView(
                message: e.toString(),
                onRetry: () {
                  ref.invalidate(paginatedAdminProductsProvider);
                  ref.invalidate(adminProductsProvider);
                },
              ),
              data: (pageState) {
                final products = pageState.items;
                final filtered = products.where((p) {
                  if (_search.isEmpty) return true;
                  return p.name.toLowerCase().contains(_search) ||
                      (p.sku ?? '').toLowerCase().contains(_search);
                }).toList();

                if (filtered.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.inventory_2_outlined,
                    title: 'No Products Found',
                    subtitle: 'Add a product to populate your Supabase catalog.',
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Card(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.vertical,
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: DataTable(
                              columns: const [
                                DataColumn(label: Text('Product')),
                                DataColumn(label: Text('Category')),
                                DataColumn(label: Text('Price')),
                                DataColumn(label: Text('Stock')),
                                DataColumn(label: Text('Status')),
                                DataColumn(label: Text('Actions')),
                              ],
                              rows: filtered.map((p) {
                          return DataRow(
                            cells: [
                              DataCell(
                                Row(
                                  children: [
                                    AppNetworkImage(
                                      imageUrl: p.primaryImageUrl,
                                      width: 40,
                                      height: 40,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      p.name,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600),
                                    ),
                                  ],
                                ),
                              ),
                              DataCell(Text(p.category?.name ?? '-')),
                              DataCell(
                                Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          AppFormatters.currency(p.price),
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w800),
                                        ),
                                        if (p.hasDiscount) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 5, vertical: 1),
                                            decoration: BoxDecoration(
                                              color: Colors.redAccent
                                                  .withValues(alpha: 0.14),
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              '-${p.discountPercent}%',
                                              style: const TextStyle(
                                                color: Colors.redAccent,
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    if (p.hasDiscount)
                                      Text(
                                        AppFormatters.currency(
                                            p.compareAtPrice!),
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: Colors.grey,
                                          decoration:
                                              TextDecoration.lineThrough,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              DataCell(Text('${p.stockQuantity}')),
                              DataCell(
                                StatusBadge(
                                  status: p.isActive ? 'active' : 'inactive',
                                ),
                              ),
                              DataCell(
                                Row(
                                  children: [
                                    IconButton(
                                      tooltip: 'Edit',
                                      onPressed: () =>
                                          _openProductDialog(existing: p),
                                      icon: const Icon(Icons.edit_outlined),
                                    ),
                                    IconButton(
                                      tooltip: p.isActive
                                          ? 'Deactivate'
                                          : 'Activate',
                                      onPressed: () async {
                                            await ref
                                                .read(adminRepositoryProvider)
                                                .toggleProductActive(
                                                  productId: p.id,
                                                  isActive: !p.isActive,
                                                );
                                            ref.invalidate(adminProductsProvider);
                                            ref.invalidate(
                                                paginatedAdminProductsProvider);
                                      },
                                      icon: Icon(
                                        p.isActive
                                            ? Icons.visibility_off_outlined
                                            : Icons.visibility_outlined,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Safe Delete',
                                      onPressed: () => _safeDelete(p),
                                      icon: const Icon(Icons.delete_outline,
                                          color: Colors.redAccent),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          );
                        }).toList(),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Showing ${filtered.length} of ${products.length} loaded product(s)',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          if (pageState.isLoadingMore)
                            const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          else if (pageState.hasMore)
                            OutlinedButton.icon(
                              onPressed: () => ref
                                  .read(paginatedAdminProductsProvider.notifier)
                                  .loadMore(),
                              icon: const Icon(Icons.expand_more),
                              label: const Text('Load More Products'),
                            ),
                        ],
                      ),
                    ),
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
