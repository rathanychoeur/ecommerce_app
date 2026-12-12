import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/validators.dart';
import '../../models/coin_models.dart';
import '../../models/product.dart';
import '../../providers/auth_providers.dart';
import '../../providers/catalog_providers.dart';
import '../../providers/customer_providers.dart';
import '../../providers/supabase_providers.dart';
import '../../repositories/order_repository.dart';
import '../../shared/widgets/app_feedback.dart';
import '../../shared/widgets/app_image.dart';
import '../../shared/widgets/currency_coin_bar.dart';
import '../../shared/widgets/product_grid.dart';
import '../../shared/widgets/quantity_stepper.dart';
import '../../shared/widgets/smart_back_button.dart';

class ProductDetailsScreen extends ConsumerStatefulWidget {
  const ProductDetailsScreen({super.key, required this.productId});

  final String productId;

  @override
  ConsumerState<ProductDetailsScreen> createState() =>
      _ProductDetailsScreenState();
}

class _ProductDetailsScreenState extends ConsumerState<ProductDetailsScreen> {
  int _selectedImageIndex = 0;
  int _quantity = 1;
  String? _selectedSize;
  String? _selectedColor;
  bool _viewTracked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_viewTracked) {
        _viewTracked = true;
        ref
            .read(catalogRepositoryProvider)
            .recordProductView(widget.productId, source: 'details');
      }
    });
  }

  void _openImageLightbox(List<String> urls, int initialIndex) {
    if (urls.isEmpty) return;
    final ctrl = PageController(initialPage: initialIndex.clamp(0, urls.length - 1));
    int current = initialIndex.clamp(0, urls.length - 1);
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.92),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            foregroundColor: Colors.white,
            title: Text('${current + 1} / ${urls.length}'),
            leading: IconButton(
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.pop(ctx),
            ),
          ),
          body: PageView.builder(
            controller: ctrl,
            itemCount: urls.length,
            onPageChanged: (i) => setDialogState(() => current = i),
            itemBuilder: (_, idx) => Center(
              child: InteractiveViewer(
                minScale: 1.0,
                maxScale: 4.0,
                child: AppNetworkImage(
                  imageUrl: urls[idx],
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _shareProduct(Product product, String currencyCode, double khrRate) async {
    final priceText = AppFormatters.displayMoney(
      product.price,
      currencyCode: currencyCode,
      khrRate: khrRate,
    );
    final url = 'https://aurastore.app/products/${product.id}';
    await SharePlus.instance.share(
      ShareParams(
        text: 'Check out ${product.name} ($priceText) on AuraStore!\n$url',
        subject: product.name,
      ),
    );
  }

  Future<void> _openReviewDialog(Product product) async {
    final uid = ref.read(currentUserIdProvider);
    if (uid == null) {
      context.push('/login');
      return;
    }

    final canReview = await ref
        .read(catalogRepositoryProvider)
        .canReviewProduct(product.id);
    if (!mounted) return;
    if (!canReview) {
      AppSnackbars.showError(
        context,
        'Only verified buyers who received a delivered order containing this item can submit a review.',
      );
      return;
    }

    int rating = 5;
    final titleCtrl = TextEditingController();
    final commentCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final pickedUrls = <String>[];
    bool uploading = false;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Review ${product.name}'),
          content: SizedBox(
            width: 440,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.successColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.verified_outlined,
                              size: 16, color: AppTheme.successColor),
                          SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Verified Buyer (+25 Coins reward on first review!)',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.successColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text('Rating'),
                    const SizedBox(height: 4),
                    Row(
                      children: List.generate(5, (i) {
                        final star = i + 1;
                        return IconButton(
                          onPressed: () => setDialogState(() => rating = star),
                          icon: Icon(
                            star <= rating ? Icons.star : Icons.star_border,
                            color: Colors.amber,
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(labelText: 'Headline'),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: commentCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Your Review',
                      ),
                      validator: (v) =>
                          AppValidators.requiredField(v, 'Review comment'),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ...pickedUrls.asMap().entries.map(
                              (entry) => Stack(
                                children: [
                                  AppNetworkImage(
                                    imageUrl: entry.value,
                                    width: 60,
                                    height: 60,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  Positioned(
                                    top: -6,
                                    right: -6,
                                    child: IconButton(
                                      iconSize: 16,
                                      style: IconButton.styleFrom(
                                        backgroundColor: Colors.black87,
                                        foregroundColor: Colors.white,
                                        padding: EdgeInsets.zero,
                                        minimumSize: const Size(20, 20),
                                      ),
                                      onPressed: () => setDialogState(
                                        () => pickedUrls.removeAt(entry.key),
                                      ),
                                      icon: const Icon(Icons.close, size: 12),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        if (pickedUrls.length < 3)
                          OutlinedButton.icon(
                            onPressed: uploading
                                ? null
                                : () async {
                                    final picker = ImagePicker();
                                    final file = await picker.pickImage(
                                      source: ImageSource.gallery,
                                      maxWidth: 1024,
                                      imageQuality: 82,
                                    );
                                    if (file == null) return;
                                    setDialogState(() => uploading = true);
                                    try {
                                      final up = await ref
                                          .read(storageServiceProvider)
                                          .uploadCustomerPhoto(
                                            userId: uid,
                                            folder: 'reviews/${product.id}',
                                            file: file,
                                          );
                                      setDialogState(() {
                                        pickedUrls.add(up.publicUrl);
                                      });
                                    } catch (e) {
                                      if (ctx.mounted) {
                                        AppSnackbars.showError(ctx, e);
                                      }
                                    } finally {
                                      if (ctx.mounted) {
                                        setDialogState(() => uploading = false);
                                      }
                                    }
                                  },
                            icon: const Icon(Icons.add_a_photo_outlined,
                                size: 16),
                            label: Text(
                              uploading ? 'Uploading...' : 'Add Photo',
                            ),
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
              onPressed: uploading
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      try {
                        await ref.read(catalogRepositoryProvider).upsertReview(
                              productId: product.id,
                              rating: rating,
                              title: titleCtrl.text,
                              comment: commentCtrl.text,
                              imageUrls: pickedUrls,
                            );
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        if (ctx.mounted) AppSnackbars.showError(ctx, e);
                      }
                    },
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      ref.invalidate(productDetailProvider(product.id));
      ref.invalidate(productReviewsProvider(product.id));
      ref.invalidate(currentProfileProvider);
      ref.invalidate(myCoinTransactionsProvider);
      if (mounted) {
        AppSnackbars.showSuccess(
          context,
          'Verified review submitted! (+25 Coins reward credited if first review)',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final productAsync = ref.watch(productDetailProvider(widget.productId));
    final reviewsAsync = ref.watch(productReviewsProvider(widget.productId));
    final wishlisted =
        ref.watch(wishlistedIdsProvider).contains(widget.productId);
    final currencyCode = ref.watch(currencyCodeProvider);
    final settings =
        ref.watch(storeSettingsProvider).asData?.value ?? const StoreSettingsModel();
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        leading: const SmartBackButton(fallbackRoute: '/home'),
        title: const Text('Product Details'),
        actions: [
          const Center(child: CurrencyTogglePill(compact: true)),
          const SizedBox(width: 4),
          if (productAsync.asData?.value != null)
            IconButton(
              tooltip: 'Share Product',
              onPressed: () => _shareProduct(
                productAsync.asData!.value,
                currencyCode,
                settings.usdToKhrRate,
              ),
              icon: const Icon(Icons.share_outlined),
            ),
          IconButton(
            onPressed: () =>
                handleToggleWishlist(context, ref, widget.productId),
            icon: Icon(
              wishlisted ? Icons.favorite : Icons.favorite_border,
              color: wishlisted ? AppTheme.dangerColor : null,
            ),
          ),
          IconButton(
            onPressed: () => context.go('/cart'),
            icon: const Icon(Icons.shopping_cart_outlined),
          ),
        ],
      ),
      bottomNavigationBar: productAsync.asData?.value == null
          ? null
          : SafeArea(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  border: Border(top: BorderSide(color: theme.dividerColor)),
                ),
                child: Row(
                  children: [
                    IconButton.outlined(
                      tooltip: 'Wishlist',
                      onPressed: () =>
                          handleToggleWishlist(context, ref, widget.productId),
                      icon: Icon(
                        wishlisted ? Icons.favorite : Icons.favorite_border,
                        color: wishlisted ? AppTheme.dangerColor : null,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Builder(
                        builder: (_) {
                          final p = productAsync.asData!.value;
                          final chosenSize = _selectedSize ??
                              (p.sizes.isNotEmpty ? p.sizes.first : '');
                          final chosenColor = _selectedColor ??
                              (p.colors.isNotEmpty ? p.colors.first : '');
                          final effectiveStock = p.effectiveStock(
                            size: chosenSize,
                            color: chosenColor,
                          );
                          return OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppTheme.accentColor,
                              side: const BorderSide(color: AppTheme.accentColor),
                            ),
                            onPressed: effectiveStock > 0
                                ? () => handleAddToCart(
                                      context,
                                      ref,
                                      p,
                                      quantity: _quantity,
                                      selectedSize: chosenSize,
                                      selectedColor: chosenColor,
                                    )
                                : null,
                            icon: const Icon(Icons.add_shopping_cart_rounded,
                                size: 18),
                            label: const Text('Add to Cart'),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Builder(
                        builder: (_) {
                          final p = productAsync.asData!.value;
                          final chosenSize = _selectedSize ??
                              (p.sizes.isNotEmpty ? p.sizes.first : '');
                          final chosenColor = _selectedColor ??
                              (p.colors.isNotEmpty ? p.colors.first : '');
                          final effectiveStock = p.effectiveStock(
                            size: chosenSize,
                            color: chosenColor,
                          );
                          return FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppTheme.accentColor,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: effectiveStock > 0
                                ? () {
                                    if (ref.read(currentUserIdProvider) == null) {
                                      context.push('/login');
                                      return;
                                    }
                                    if (_quantity > effectiveStock) {
                                      AppSnackbars.showError(
                                        context,
                                        'Only $effectiveStock units available for selected variant.',
                                      );
                                      return;
                                    }
                                    context.push(
                                      '/checkout',
                                      extra: BuyNowOrderItem(
                                        product: p,
                                        quantity: _quantity,
                                        selectedSize: chosenSize,
                                        selectedColor: chosenColor,
                                      ),
                                    );
                                  }
                                : null,
                            icon: const Icon(Icons.flash_on_rounded, size: 18),
                            label: const Text('Buy Now'),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
      body: productAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorStateView(
          message: e.toString(),
          onRetry: () => ref.invalidate(productDetailProvider(widget.productId)),
        ),
        data: (product) {
          final images = product.images;
          final currentImageUrl = images.isNotEmpty
              ? images[_selectedImageIndex.clamp(0, images.length - 1)]
                  .imageUrl
              : null;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final isWide = constraints.maxWidth >= 780;
                        final gallery = Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            GestureDetector(
                              onTap: () => _openImageLightbox(
                                images.map((e) => e.imageUrl).toList(),
                                _selectedImageIndex,
                              ),
                              child: Stack(
                                children: [
                                  AspectRatio(
                                    aspectRatio: 1.15,
                                    child: Hero(
                                      tag: 'product-${product.id}',
                                      child: AppNetworkImage(
                                        imageUrl: currentImageUrl,
                                        borderRadius: BorderRadius.circular(18),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    right: 12,
                                    bottom: 12,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color:
                                            Colors.black.withValues(alpha: 0.55),
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.zoom_in_rounded,
                                              color: Colors.white, size: 15),
                                          SizedBox(width: 4),
                                          Text(
                                            'Tap to Zoom',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (images.length > 1) ...[
                              const SizedBox(height: 12),
                              SizedBox(
                                height: 72,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: images.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(width: 10),
                                  itemBuilder: (_, idx) {
                                    final selected = idx == _selectedImageIndex;
                                    return GestureDetector(
                                      onTap: () => setState(
                                          () => _selectedImageIndex = idx),
                                      child: Container(
                                        width: 72,
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(
                                            color: selected
                                                ? theme.colorScheme.primary
                                                : theme.dividerColor,
                                            width: selected ? 2.5 : 1,
                                          ),
                                        ),
                                        child: AppNetworkImage(
                                          imageUrl: images[idx].imageUrl,
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ],
                        );

                        final details = Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                if (product.category != null)
                                  Chip(label: Text(product.category!.name)),
                                if (product.brand != null &&
                                    product.brand!.isNotEmpty)
                                  Chip(label: Text(product.brand!)),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              product.name,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                const Icon(Icons.star,
                                    color: Colors.amber, size: 18),
                                const SizedBox(width: 4),
                                Text(
                                  '${product.ratingAvg.toStringAsFixed(1)} (${product.reviewCount} reviews)',
                                  style: theme.textTheme.bodyMedium,
                                ),
                                const SizedBox(width: 16),
                                Builder(
                                  builder: (_) {
                                    final chosenSize = _selectedSize ??
                                        (product.sizes.isNotEmpty
                                            ? product.sizes.first
                                            : '');
                                    final chosenColor = _selectedColor ??
                                        (product.colors.isNotEmpty
                                            ? product.colors.first
                                            : '');
                                    final effStock = product.effectiveStock(
                                      size: chosenSize,
                                      color: chosenColor,
                                    );
                                    return Text(
                                      effStock > 0
                                          ? '$effStock in stock'
                                          : 'Out of stock',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: effStock > 0
                                            ? AppTheme.successColor
                                            : AppTheme.dangerColor,
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Builder(
                              builder: (_) {
                                final chosenSize = _selectedSize ??
                                    (product.sizes.isNotEmpty
                                        ? product.sizes.first
                                        : '');
                                final chosenColor = _selectedColor ??
                                    (product.colors.isNotEmpty
                                        ? product.colors.first
                                        : '');
                                final effPrice = product.effectivePrice(
                                  size: chosenSize,
                                  color: chosenColor,
                                );
                                return Wrap(
                                  spacing: 10,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    AnimatedSwitcher(
                                      duration:
                                          const Duration(milliseconds: 220),
                                      child: Text(
                                        AppFormatters.displayMoney(
                                          effPrice,
                                          currencyCode: currencyCode,
                                          khrRate: settings.usdToKhrRate,
                                        ),
                                        key: ValueKey(
                                            'price-$currencyCode-$effPrice'),
                                        style: theme.textTheme.headlineMedium
                                            ?.copyWith(
                                          fontWeight: FontWeight.w900,
                                          color: AppTheme.accentColor,
                                        ),
                                      ),
                                    ),
                                    if (product.hasDiscount &&
                                        effPrice == product.price) ...[
                                      Text(
                                        AppFormatters.displayMoney(
                                          product.compareAtPrice!,
                                          currencyCode: currencyCode,
                                          khrRate: settings.usdToKhrRate,
                                        ),
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                          decoration:
                                              TextDecoration.lineThrough,
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppTheme.accentColor
                                              .withValues(alpha: 0.14),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          '-${product.discountPercent}% OFF',
                                          style: const TextStyle(
                                            color: AppTheme.accentColor,
                                            fontWeight: FontWeight.w900,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                    ],
                                    Text(
                                      currencyCode == 'KHR'
                                          ? AppFormatters.currency(effPrice)
                                          : '≈ ${AppFormatters.currencyKhr(effPrice, rate: settings.usdToKhrRate)}',
                                      style:
                                          theme.textTheme.bodyMedium?.copyWith(
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.coinGold.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.monetization_on_rounded,
                                      size: 16, color: AppTheme.coinGoldDark),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      'Redeemable with ${(product.price * settings.coinsPerUsd).ceil()} Aura Coins or combine with KHQR',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF78350F),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              product.description,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                height: 1.5,
                              ),
                            ),
                            if (product.sizes.isNotEmpty) ...[
                              const SizedBox(height: 18),
                              Text(
                                'Size',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: product.sizes.map((size) {
                                  final current = _selectedSize ??
                                      product.sizes.first;
                                  return ChoiceChip(
                                    label: Text(size),
                                    selected: current == size,
                                    onSelected: (_) =>
                                        setState(() => _selectedSize = size),
                                  );
                                }).toList(),
                              ),
                            ],
                            if (product.colors.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              Text(
                                'Color',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: product.colors.map((color) {
                                  final current = _selectedColor ??
                                      product.colors.first;
                                  return ChoiceChip(
                                    label: Text(color),
                                    selected: current == color,
                                    onSelected: (_) =>
                                        setState(() => _selectedColor = color),
                                  );
                                }).toList(),
                              ),
                            ],
                            const SizedBox(height: 24),
                            if (product.isInStock) ...[
                              Row(
                                children: [
                                  QuantityStepper(
                                    quantity: _quantity,
                                    max: product.stockQuantity,
                                    onChanged: (q) =>
                                        setState(() => _quantity = q),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: FilledButton.icon(
                                      onPressed: () => handleAddToCart(
                                        context,
                                        ref,
                                        product,
                                        quantity: _quantity,
                                        selectedSize: _selectedSize ??
                                            (product.sizes.isNotEmpty
                                                ? product.sizes.first
                                                : ''),
                                        selectedColor: _selectedColor ??
                                            (product.colors.isNotEmpty
                                                ? product.colors.first
                                                : ''),
                                      ),
                                      icon: const Icon(
                                          Icons.add_shopping_cart),
                                      label: const Text('Add to Cart'),
                                    ),
                                  ),
                                ],
                              ),
                            ] else
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton(
                                  onPressed: null,
                                  child: const Text('Currently Out of Stock'),
                                ),
                              ),
                          ],
                        );

                        if (isWide) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 5, child: gallery),
                              const SizedBox(width: 32),
                              Expanded(flex: 5, child: details),
                            ],
                          );
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            gallery,
                            const SizedBox(height: 20),
                            details,
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 32),
                    const Divider(),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Customer Reviews',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _openReviewDialog(product),
                          icon: const Icon(Icons.rate_review_outlined),
                          label: const Text('Write Review'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    reviewsAsync.when(
                      loading: () => const LoadingView(),
                      error: (e, _) => ErrorStateView(message: e.toString()),
                      data: (reviews) {
                        if (reviews.isEmpty) {
                          return const Card(
                            child: Padding(
                              padding: EdgeInsets.all(20),
                              child: Text(
                                'No reviews yet. Be the first to review this product.',
                              ),
                            ),
                          );
                        }
                        final counts = <int, int>{1: 0, 2: 0, 3: 0, 4: 0, 5: 0};
                        for (final r in reviews) {
                          final star = r.rating.clamp(1, 5);
                          counts[star] = (counts[star] ?? 0) + 1;
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Card(
                              margin: const EdgeInsets.only(bottom: 14),
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Row(
                                  children: [
                                    Column(
                                      children: [
                                        Text(
                                          product.ratingAvg.toStringAsFixed(1),
                                          style: theme.textTheme.headlineLarge
                                              ?.copyWith(
                                            fontWeight: FontWeight.w900,
                                            color: AppTheme.accentColor,
                                          ),
                                        ),
                                        Row(
                                          children: List.generate(
                                            5,
                                            (i) => Icon(
                                              i < product.ratingAvg.round()
                                                  ? Icons.star_rounded
                                                  : Icons.star_border_rounded,
                                              size: 16,
                                              color: Colors.amber,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${reviews.length} review(s)',
                                          style: theme.textTheme.bodySmall,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(width: 20),
                                    Expanded(
                                      child: Column(
                                        children: [5, 4, 3, 2, 1].map((star) {
                                          final c = counts[star] ?? 0;
                                          final ratio = reviews.isEmpty
                                              ? 0.0
                                              : c / reviews.length;
                                          return Padding(
                                            padding: const EdgeInsets.symmetric(
                                                vertical: 2),
                                            child: Row(
                                              children: [
                                                Text('$star★',
                                                    style: const TextStyle(
                                                        fontSize: 11.5,
                                                        fontWeight:
                                                            FontWeight.w700)),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: ClipRRect(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            999),
                                                    child:
                                                        LinearProgressIndicator(
                                                      value: ratio,
                                                      minHeight: 7,
                                                      color: Colors.amber,
                                                      backgroundColor: Theme.of(
                                                                      context)
                                                                  .brightness ==
                                                              Brightness.dark
                                                          ? const Color(
                                                              0xFF334155)
                                                          : Colors
                                                              .grey.shade200,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                SizedBox(
                                                  width: 24,
                                                  child: Text('$c',
                                                      style: const TextStyle(
                                                          fontSize: 11)),
                                                ),
                                              ],
                                            ),
                                          );
                                        }).toList(),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            ...reviews.map((r) {
                              final votedIds = ref
                                      .watch(myHelpfulReviewVotesProvider)
                                      .asData
                                      ?.value ??
                                  const <String>{};
                              final hasVoted = votedIds.contains(r.id);
                              return Card(
                                margin: const EdgeInsets.only(bottom: 10),
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          ...List.generate(
                                            5,
                                            (i) => Icon(
                                              i < r.rating
                                                  ? Icons.star
                                                  : Icons.star_border,
                                              size: 16,
                                              color: Colors.amber,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Flexible(
                                            child: Text(
                                              r.reviewerName ?? 'Customer',
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                          if (r.isVerifiedPurchase) ...[
                                            const SizedBox(width: 6),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 2),
                                              decoration: BoxDecoration(
                                                color: AppTheme.successColor
                                                    .withValues(alpha: 0.12),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: const Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Icons.verified_rounded,
                                                    size: 12,
                                                    color:
                                                        AppTheme.successColor,
                                                  ),
                                                  SizedBox(width: 3),
                                                  Text(
                                                    'Verified Buyer',
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: AppTheme
                                                          .successColor,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                          const Spacer(),
                                          Text(
                                            AppFormatters.date(r.createdAt),
                                            style: theme.textTheme.bodySmall,
                                          ),
                                        ],
                                      ),
                                      if (r.title != null &&
                                          r.title!.isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          r.title!,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 4),
                                      Text(r.comment),
                                      if (r.imageUrls.isNotEmpty) ...[
                                        const SizedBox(height: 10),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 8,
                                          children: r.imageUrls
                                              .asMap()
                                              .entries
                                              .map(
                                                (entry) => GestureDetector(
                                                  onTap: () =>
                                                      _openImageLightbox(
                                                    r.imageUrls,
                                                    entry.key,
                                                  ),
                                                  child: AppNetworkImage(
                                                    imageUrl: entry.value,
                                                    width: 68,
                                                    height: 68,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            10),
                                                  ),
                                                ),
                                              )
                                              .toList(),
                                        ),
                                      ],
                                      const SizedBox(height: 8),
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.end,
                                        children: [
                                          TextButton.icon(
                                            onPressed: () async {
                                              if (ref.read(
                                                      currentUserIdProvider) ==
                                                  null) {
                                                context.push('/login');
                                                return;
                                              }
                                              try {
                                                await ref
                                                    .read(
                                                        catalogRepositoryProvider)
                                                    .toggleReviewHelpful(r.id);
                                                ref.invalidate(
                                                    myHelpfulReviewVotesProvider);
                                                ref.invalidate(
                                                    productReviewsProvider(
                                                        product.id));
                                              } catch (e) {
                                                if (context.mounted) {
                                                  AppSnackbars.showError(
                                                      context, e);
                                                }
                                              }
                                            },
                                            icon: Icon(
                                              hasVoted
                                                  ? Icons.thumb_up
                                                  : Icons.thumb_up_outlined,
                                              size: 16,
                                              color: hasVoted
                                                  ? AppTheme.accentColor
                                                  : null,
                                            ),
                                            label: Text(
                                              'Helpful (${r.helpfulCount})',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: hasVoted
                                                    ? FontWeight.w700
                                                    : FontWeight.w500,
                                                color: hasVoted
                                                    ? AppTheme.accentColor
                                                    : null,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
