import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../models/admin_extras.dart';
import '../../models/cart_item.dart';
import '../../models/coin_models.dart';
import '../../models/product.dart';
import '../../models/wallet_models.dart';
import '../../providers/auth_providers.dart';
import '../../providers/cart_providers.dart';
import '../../providers/catalog_providers.dart';
import '../../providers/customer_providers.dart';
import '../../providers/supabase_providers.dart';
import '../../repositories/order_repository.dart';
import '../../services/payment_service.dart';
import '../../shared/widgets/animated_entrance.dart';
import '../../shared/widgets/app_feedback.dart';
import '../../shared/widgets/app_image.dart';
import '../../shared/widgets/coin_wallet_sheet.dart';
import '../../shared/widgets/currency_coin_bar.dart';
import '../../shared/widgets/smart_back_button.dart';
import '../../shared/widgets/wallet_pin_verify_sheet.dart';

class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({
    super.key,
    this.buyNowItem,
    this.selectedCartItemIds,
  });

  final BuyNowOrderItem? buyNowItem;
  final List<String>? selectedCartItemIds;

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  String? _selectedAddressId;
  String _shippingMethod = 'standard';
  String _paymentMethod = 'bakong_khqr';
  String _khqrCurrency = 'USD';
  bool _currencyInitialized = false;
  bool _useCoins = false;
  int _coinsToUse = 0;
  bool _itemsExpanded = true;
  final _notesController = TextEditingController();
  final _couponController = TextEditingController();
  CouponModel? _appliedCoupon;
  bool _checkingCoupon = false;
  String _idempotencyKey = const Uuid().v4();
  bool _submitting = false;

  @override
  void dispose() {
    _notesController.dispose();
    _couponController.dispose();
    super.dispose();
  }

  Future<void> _applyCoupon(double subtotal) async {
    setState(() => _checkingCoupon = true);
    try {
      final coupon = await ref.read(catalogRepositoryProvider).validateCoupon(
            code: _couponController.text,
            subtotal: subtotal,
          );
      if (!mounted) return;
      setState(() => _appliedCoupon = coupon);
      AppSnackbars.showSuccess(context, 'Coupon ${coupon.code} applied!');
    } catch (e) {
      if (mounted) {
        setState(() => _appliedCoupon = null);
        AppSnackbars.showError(context, e);
      }
    } finally {
      if (mounted) setState(() => _checkingCoupon = false);
    }
  }

  Future<void> _placeOrder({
    required int activeCoinsToUse,
    required double totalPreview,
    required WalletModel? wallet,
    required String displayCurrency,
    required double khrRate,
  }) async {
    if (_selectedAddressId == null) {
      AppSnackbars.showError(
        context,
        'Please select or create a delivery address.',
      );
      return;
    }

    String? verifiedPin;
    if (_paymentMethod == 'wallet' && totalPreview > 0) {
      final balance = wallet?.balance ?? 0.0;
      if (balance < totalPreview) {
        AppSnackbars.showError(
          context,
          'Insufficient Aura Wallet balance. Add money or select another payment method.',
        );
        return;
      }
      if (wallet?.hasPin != true) {
        AppSnackbars.showError(
          context,
          'Please set a Wallet PIN in Aura Wallet first.',
        );
        return;
      }

      verifiedPin = await showWalletPinVerifyPopup(
        context,
        amountLabel: AppFormatters.displayMoney(
          totalPreview,
          currencyCode: displayCurrency,
          khrRate: khrRate,
        ),
        balanceLabel: AppFormatters.displayMoney(
          balance,
          currencyCode: displayCurrency,
          khrRate: khrRate,
        ),
        onForgotPin: () => context.push('/wallet'),
      );
      if (verifiedPin == null || !mounted) return;
    }

    setState(() => _submitting = true);
    try {
      final result = await ref.read(orderRepositoryProvider).checkoutFromCart(
            addressId: _selectedAddressId!,
            paymentMethod: _paymentMethod,
            shippingMethod: _shippingMethod,
            customerNotes: _notesController.text,
            idempotencyKey: _idempotencyKey,
            couponCode: _appliedCoupon?.code,
            currency: _paymentMethod == 'bakong_khqr' ? _khqrCurrency : 'USD',
            coinsToUse: activeCoinsToUse,
            walletPin: verifiedPin,
            buyNowItem: widget.buyNowItem,
            selectedCartItemIds: widget.selectedCartItemIds,
          );

      if (result.totalAmount > 0 && _paymentMethod == 'bakong_khqr') {
        try {
          await ref
              .read(paymentServiceProvider)
              .createBakongKhqr(result.paymentId);
        } catch (_) {
          // PaymentScreen will retry dynamic KHQR generation if needed.
        }
      }

      _idempotencyKey = const Uuid().v4();

      ref.invalidate(cartProvider);
      ref.invalidate(myOrdersProvider);
      ref.invalidate(recommendedProductsProvider);
      ref.invalidate(currentProfileProvider);
      ref.invalidate(myCoinTransactionsProvider);
      ref.invalidate(myWalletProvider);
      ref.invalidate(myWalletTransactionsProvider);

      if (!mounted) return;
      if (_paymentMethod == 'cod' ||
          _paymentMethod == 'wallet' ||
          result.paymentStatus == 'paid' ||
          result.totalAmount <= 0) {
        context.go('/order-success/${result.orderId}');
      } else {
        context.go('/payment/${result.paymentId}');
      }
    } catch (e) {
      if (mounted) AppSnackbars.showError(context, e);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cartAsync = ref.watch(cartProvider);
    final addressesAsync = ref.watch(addressesProvider);
    final shippingMethodsAsync = ref.watch(shippingMethodsProvider);
    final shippingRates =
        ref.watch(shippingRatesProvider).asData?.value ?? const [];
    final allCartItems = cartAsync.asData?.value ?? const <CartItem>[];
    final cartItemsRaw = widget.selectedCartItemIds != null
        ? allCartItems
            .where((c) => widget.selectedCartItemIds!.contains(c.id))
            .toList()
        : allCartItems;
    final subtotal = widget.buyNowItem != null
        ? widget.buyNowItem!.lineTotal
        : cartItemsRaw.fold<double>(0.0, (sum, item) => sum + item.lineTotal);
    final profile = ref.watch(currentProfileProvider).asData?.value;
    final wallet = ref.watch(myWalletProvider).asData?.value;
    final settings =
        ref.watch(storeSettingsProvider).asData?.value ?? const StoreSettingsModel();
    final displayCurrency = ref.watch(currencyCodeProvider);

    if (!_currencyInitialized) {
      _currencyInitialized = true;
      _khqrCurrency = displayCurrency;
    }

    // Filter payment methods using Store Settings toggles & gateway readiness
    final enabledPaymentMethods = PaymentService.supportedMethods.where((m) {
      if (!m.isGatewayConfigured) return false;
      return switch (m.code) {
        'bakong_khqr' => settings.khqrEnabled,
        'wallet' => settings.walletEnabled,
        'cod' => settings.codEnabled,
        _ => false,
      };
    }).toList();

    if (enabledPaymentMethods.isNotEmpty &&
        !enabledPaymentMethods.any((m) => m.code == _paymentMethod)) {
      _paymentMethod = enabledPaymentMethods.first.code;
    }

    // Match selected address country -> shipping_rates table
    final addresses = addressesAsync.asData?.value ?? const [];
    String? selectedCountry;
    if (addresses.isNotEmpty) {
      final addr = addresses.firstWhere(
        (a) => a.id == _selectedAddressId,
        orElse: () => addresses.firstWhere(
          (a) => a.isDefault,
          orElse: () => addresses.first,
        ),
      );
      selectedCountry = addr.country;
    }
    double? matchedCountryRate;
    if (shippingRates.isNotEmpty) {
      final cleanCountry = (selectedCountry ?? '').trim().toLowerCase();
      final exact = shippingRates
          .where((r) => r.countryName.trim().toLowerCase() == cleanCountry)
          .toList();
      if (exact.isNotEmpty) {
        matchedCountryRate = exact.first.amount;
      } else {
        final fallback =
            shippingRates.where((r) => r.isDefaultFallback).toList();
        if (fallback.isNotEmpty) {
          matchedCountryRate = fallback.first.amount;
        }
      }
    }

    final discountPreview = _appliedCoupon?.computeDiscount(subtotal) ?? 0.0;
    final activeMethods = shippingMethodsAsync.asData?.value ?? const [];
    ShippingMethodModel? selectedMethodObj;
    if (activeMethods.isNotEmpty) {
      selectedMethodObj = activeMethods.firstWhere(
        (m) => m.code == _shippingMethod,
        orElse: () => activeMethods.first,
      );
      _shippingMethod = selectedMethodObj.code;
    }
    final shippingPreview = selectedMethodObj != null
        ? selectedMethodObj.computeFeeWithCountryRate(
            subtotal,
            countryRateAmount: matchedCountryRate,
          )
        : previewShippingFee(subtotal, _shippingMethod);

    final remainingBeforeCoins =
        ((subtotal - discountPreview) + shippingPreview).clamp(0.0, 999999.0);

    final availableCoins = profile?.coinBalance ?? 0;
    final maxNeededCoins =
        (remainingBeforeCoins * settings.coinsPerUsd).ceil();
    final maxUsableCoins = availableCoins < maxNeededCoins
        ? availableCoins
        : maxNeededCoins;

    final effectiveCoins =
        _useCoins ? _coinsToUse.clamp(0, maxUsableCoins) : 0;
    final coinDiscountUsd =
        (effectiveCoins / settings.coinsPerUsd).clamp(0.0, remainingBeforeCoins);
    final totalPreview =
        (remainingBeforeCoins - coinDiscountUsd).clamp(0.0, 999999.0);
    final totalSavingsUsd = discountPreview + coinDiscountUsd;

    final theme = Theme.of(context);
    final checkoutLines = widget.buyNowItem != null
        ? [
            _CheckoutLineData(
              name: widget.buyNowItem!.product.name,
              imageUrl: widget.buyNowItem!.product.primaryImageUrl,
              quantity: widget.buyNowItem!.quantity,
              variantLabel: widget.buyNowItem!.variantLabel,
              lineTotal: widget.buyNowItem!.lineTotal,
              product: widget.buyNowItem!.product,
            ),
          ]
        : cartItemsRaw
            .map(
              (c) => _CheckoutLineData(
                name: c.product?.name ?? 'Product',
                imageUrl: c.product?.primaryImageUrl,
                quantity: c.quantity,
                variantLabel: c.variantLabel,
                lineTotal: c.lineTotal,
                product: c.product,
              ),
            )
            .toList();
    final hasAnyItems = checkoutLines.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        leading: const SmartBackButton(
          fallbackRoute: '/cart',
          color: Colors.white,
        ),
        flexibleSpace: Container(
          decoration: const BoxDecoration(gradient: AppTheme.commerceGradient),
        ),
        backgroundColor: AppTheme.accentColor,
        foregroundColor: Colors.white,
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.verified_user_outlined, size: 20),
            SizedBox(width: 8),
            Text(
              'Secure Checkout',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ],
        ),
        actions: [
          Center(
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(999),
              ),
              child: const CurrencyTogglePill(compact: true),
            ),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: (widget.buyNowItem == null && cartAsync.isLoading)
          ? const LoadingView()
          : (widget.buyNowItem == null && cartAsync.hasError)
              ? ErrorStateView(message: cartAsync.error.toString())
              : !hasAnyItems
                  ? EmptyStateView(
                      icon: Icons.shopping_cart_outlined,
                      title: 'No Items to Checkout',
                      subtitle:
                          'Add products to your cart before checking out.',
                      actionLabel: 'Go to Catalog',
                      onAction: () => context.go('/products'),
                    )
                  : Builder(
                      builder: (context) {
                        final totalUnitCount = checkoutLines.fold<int>(
                          0,
                          (sum, e) => sum + e.quantity,
                        );

                        return SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 840),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // Step Progress Strip
                                  AnimatedEntrance(
                                    child: _CheckoutProgressStrip(
                                      itemCount: totalUnitCount,
                                    ),
                                  ),
                                  const SizedBox(height: 12),

                                  // Order Items Summary Card
                                  AnimatedEntrance(
                                    delayMs: 30,
                                    child: _CheckoutSectionCard(
                                      icon: Icons.shopping_bag_rounded,
                                      iconColor: const Color(0xFFEC4899),
                                      title: widget.buyNowItem != null
                                          ? 'Buy Now Summary ($totalUnitCount ${totalUnitCount == 1 ? 'item' : 'items'})'
                                          : 'Order Summary ($totalUnitCount ${totalUnitCount == 1 ? 'item' : 'items'})',
                                      trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (widget.buyNowItem == null)
                                            TextButton(
                                              style: TextButton.styleFrom(
                                                visualDensity:
                                                    VisualDensity.compact,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                ),
                                              ),
                                              onPressed: () =>
                                                  context.go('/cart'),
                                              child: const Text('Edit Cart'),
                                            ),
                                          IconButton(
                                            visualDensity:
                                                VisualDensity.compact,
                                            onPressed: () => setState(() =>
                                                _itemsExpanded =
                                                    !_itemsExpanded),
                                            icon: Icon(
                                              _itemsExpanded
                                                  ? Icons.expand_less
                                                  : Icons.expand_more,
                                            ),
                                          ),
                                        ],
                                      ),
                                      child: Column(
                                        children: [
                                          if (!_itemsExpanded)
                                            Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment
                                                      .spaceBetween,
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    checkoutLines
                                                        .map((e) =>
                                                            '${e.quantity}× ${e.name}')
                                                        .join(', '),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: theme
                                                        .textTheme.bodySmall,
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Text(
                                                  AppFormatters.displayMoney(
                                                    subtotal,
                                                    currencyCode:
                                                        displayCurrency,
                                                    khrRate:
                                                        settings.usdToKhrRate,
                                                  ),
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w900,
                                                    color: AppTheme.accentColor,
                                                  ),
                                                ),
                                              ],
                                            )
                                          else
                                            Column(
                                              children: checkoutLines
                                                  .asMap()
                                                  .entries
                                                  .map((entry) {
                                                final idx = entry.key;
                                                final item = entry.value;
                                                final product = item.product;
                                                return Padding(
                                                  padding: EdgeInsets.only(
                                                    bottom: idx ==
                                                            checkoutLines
                                                                    .length -
                                                                1
                                                        ? 0
                                                        : 10,
                                                  ),
                                                  child: Row(
                                                    children: [
                                                      AppNetworkImage(
                                                        imageUrl: item.imageUrl,
                                                        width: 54,
                                                        height: 54,
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(10),
                                                      ),
                                                      const SizedBox(width: 12),
                                                      Expanded(
                                                        child: Column(
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .start,
                                                          children: [
                                                            Text(
                                                              item.name,
                                                              maxLines: 1,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style:
                                                                  const TextStyle(
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                                fontSize: 13.5,
                                                              ),
                                                            ),
                                              const SizedBox(height: 2),
                                              Wrap(
                                                spacing: 6,
                                                crossAxisAlignment:
                                                    WrapCrossAlignment.center,
                                                children: [
                                                  Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 6,
                                                      vertical: 1,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: AppTheme
                                                          .accentColor
                                                          .withValues(
                                                              alpha: 0.12),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              5),
                                                    ),
                                                    child: Text(
                                                      'Qty: ${item.quantity}',
                                                      style: const TextStyle(
                                                        fontSize: 10.5,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        color: AppTheme
                                                            .accentColor,
                                                      ),
                                                    ),
                                                  ),
                                                  if (item
                                                      .variantLabel.isNotEmpty)
                                                    Text(
                                                      item.variantLabel,
                                                      style: TextStyle(
                                                        fontSize: 11.5,
                                                        color: theme.colorScheme
                                                            .onSurfaceVariant,
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.end,
                                          children: [
                                            Text(
                                              AppFormatters.displayMoney(
                                                item.lineTotal,
                                                currencyCode: displayCurrency,
                                                khrRate: settings.usdToKhrRate,
                                              ),
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 13.5,
                                              ),
                                            ),
                                            if (product != null &&
                                                product.hasDiscount)
                                              Text(
                                                AppFormatters.displayMoney(
                                                  product.compareAtPrice! *
                                                      item.quantity,
                                                  currencyCode: displayCurrency,
                                                  khrRate:
                                                      settings.usdToKhrRate,
                                                ),
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  color: Colors.grey.shade500,
                                                  decoration: TextDecoration
                                                      .lineThrough,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  );
                                }).toList(),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // 1. Delivery Address
                    AnimatedEntrance(
                      delayMs: 55,
                      child: _CheckoutSectionCard(
                        icon: Icons.location_on_rounded,
                        iconColor: const Color(0xFF0EA5E9),
                        title: '1. Delivery Address',
                        trailing: FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            minimumSize: const Size(0, 32),
                          ),
                          onPressed: () => context.push('/addresses'),
                          icon: const Icon(Icons.edit_location_alt, size: 15),
                          label: const Text(
                            'Manage',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                        child: addressesAsync.when(
                          loading: () => const LinearProgressIndicator(),
                          error: (e, _) => Text('Error: $e'),
                          data: (addresses) {
                            if (addresses.isEmpty) {
                              return OutlinedButton.icon(
                                onPressed: () => context.push('/addresses'),
                                icon: const Icon(Icons.add),
                                label: const Text('Add Delivery Address'),
                              );
                            }
                            _selectedAddressId ??= addresses
                                .firstWhere(
                                  (a) => a.isDefault,
                                  orElse: () => addresses.first,
                                )
                                .id;

                            return Column(
                              children: addresses.map((addr) {
                                final selected = _selectedAddressId == addr.id;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: _SelectableOptionTile(
                                    selected: selected,
                                    accentColor: const Color(0xFF0EA5E9),
                                    onTap: () => setState(
                                        () => _selectedAddressId = addr.id),
                                    leading: Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: (selected
                                                ? const Color(0xFF0EA5E9)
                                                : Colors.grey)
                                            .withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Icon(
                                        Icons.home_work_outlined,
                                        size: 18,
                                        color: selected
                                            ? const Color(0xFF0EA5E9)
                                            : theme
                                                .colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                    title: '${addr.label} • ${addr.recipientName}',
                                    subtitle:
                                        '${addr.formattedAddress}\n${addr.phone}',
                                  ),
                                );
                              }).toList(),
                            );
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // 2. Shipping Method
                    AnimatedEntrance(
                      delayMs: 80,
                      child: _CheckoutSectionCard(
                        icon: Icons.local_shipping_rounded,
                        iconColor: const Color(0xFF6366F1),
                        title: '2. Shipping Method',
                        child: shippingMethodsAsync.when(
                          loading: () => const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: LinearProgressIndicator(),
                          ),
                          error: (e, _) => Text('Error loading shipping: $e'),
                          data: (methods) {
                            if (methods.isEmpty) {
                              return const Text(
                                'No active shipping methods configured by admin.',
                              );
                            }
                            return Column(
                              children: methods.map((m) {
                                final selected = _shippingMethod == m.code;
                                final fee = m.computeFeeWithCountryRate(
                                  subtotal,
                                  countryRateAmount: matchedCountryRate,
                                );
                                final feeDisplay = AppFormatters.displayMoney(
                                  fee,
                                  currencyCode: displayCurrency,
                                  khrRate: settings.usdToKhrRate,
                                );
                                final freeOverDisplay =
                                    m.freeOverAmount != null
                                        ? AppFormatters.displayMoney(
                                            m.freeOverAmount!,
                                            currencyCode: displayCurrency,
                                            khrRate: settings.usdToKhrRate,
                                          )
                                        : null;
                                final isPickup =
                                    m.code.toLowerCase().contains('pickup');
                                final isExpress =
                                    m.code.toLowerCase().contains('express');

                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: _SelectableOptionTile(
                                    selected: selected,
                                    accentColor: const Color(0xFF6366F1),
                                    onTap: () => setState(
                                        () => _shippingMethod = m.code),
                                    leading: Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: (selected
                                                ? const Color(0xFF6366F1)
                                                : Colors.grey)
                                            .withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Icon(
                                        isPickup
                                            ? Icons.storefront_rounded
                                            : isExpress
                                                ? Icons.bolt_rounded
                                                : Icons.local_shipping_outlined,
                                        size: 18,
                                        color: selected
                                            ? const Color(0xFF6366F1)
                                            : theme
                                                .colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                    title: m.name,
                                    subtitle: m.description.isNotEmpty
                                        ? m.description
                                        : (freeOverDisplay != null
                                            ? 'Free over $freeOverDisplay'
                                            : 'Courier delivery'),
                                    trailingBadge: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: (fee == 0
                                                ? AppTheme.successColor
                                                : const Color(0xFF6366F1))
                                            .withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        fee == 0 ? 'FREE' : feeDisplay,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w900,
                                          color: fee == 0
                                              ? AppTheme.successColor
                                              : const Color(0xFF6366F1),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            );
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // 3. Payment Method
                    AnimatedEntrance(
                      delayMs: 105,
                      child: _CheckoutSectionCard(
                        icon: Icons.payments_rounded,
                        iconColor: AppTheme.accentColor,
                        title: '3. Payment Method',
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (enabledPaymentMethods.isEmpty)
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppTheme.warningColor
                                      .withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Text(
                                  'No payment methods are currently enabled in Store Settings.',
                                  style: TextStyle(
                                    color: AppTheme.warningColor,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              )
                            else
                              ...enabledPaymentMethods.map((m) {
                              final selected = _paymentMethod == m.code;
                              final style = _paymentMethodStyle(m.code);
                              String? rightLabel;
                              if (m.code == 'bakong_khqr') {
                                rightLabel = 'INSTANT';
                              } else if (m.code == 'wallet' && wallet != null) {
                                rightLabel = AppFormatters.displayMoney(
                                  wallet.balance,
                                  currencyCode: displayCurrency,
                                  khrRate: settings.usdToKhrRate,
                                );
                              }

                              return Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: _SelectableOptionTile(
                                  selected: selected,
                                  accentColor: style.color,
                                  onTap: () =>
                                      setState(() => _paymentMethod = m.code),
                                  leading: Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: style.color.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(
                                      style.icon,
                                      size: 18,
                                      color: style.color,
                                    ),
                                  ),
                                  title: m.title,
                                  subtitle: m.subtitle,
                                  trailingBadge: rightLabel != null
                                      ? Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: style.color
                                                .withValues(alpha: 0.14),
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            rightLabel,
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w900,
                                              color: style.color,
                                            ),
                                          ),
                                        )
                                      : null,
                                ),
                              );
                            }),
                            if (_paymentMethod == 'wallet' &&
                                totalPreview > 0) ...[
                              const SizedBox(height: 6),
                              _WalletCheckoutBox(
                                wallet: wallet,
                                totalPreview: totalPreview,
                                displayCurrency: displayCurrency,
                                khrRate: settings.usdToKhrRate,
                                onOpenWallet: () => context.push('/wallet'),
                              ),
                            ],
                            if (_paymentMethod == 'bakong_khqr' &&
                                totalPreview > 0) ...[
                              const SizedBox(height: 8),
                              Text(
                                'KHQR Settlement Currency',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 8),
                              SegmentedButton<String>(
                                segments: [
                                  ButtonSegment(
                                    value: 'USD',
                                    label: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        'USD (${AppFormatters.currency(totalPreview)})',
                                        maxLines: 1,
                                      ),
                                    ),
                                  ),
                                  ButtonSegment(
                                    value: 'KHR',
                                    label: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        'KHR (${AppFormatters.currencyKhr(totalPreview, rate: settings.usdToKhrRate)})',
                                        maxLines: 1,
                                      ),
                                    ),
                                  ),
                                ],
                                selected: {_khqrCurrency},
                                onSelectionChanged: (s) =>
                                    setState(() => _khqrCurrency = s.first),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // 4. Aura Coins & Promo Vouchers + Delivery Notes
                    AnimatedEntrance(
                      delayMs: 130,
                      child: Card(
                        clipBehavior: Clip.antiAlias,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                          side: BorderSide(
                            color: AppTheme.coinGold.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? const [
                                          Color(0xFF451A03),
                                          Color(0xFF78350F),
                                        ]
                                      : const [
                                          Color(0xFFFFFBEB),
                                          Color(0xFFFEF3C7),
                                        ],
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(7),
                                        decoration: BoxDecoration(
                                          color: AppTheme.coinGold
                                              .withValues(alpha: 0.25),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: const Icon(
                                          Icons.monetization_on_rounded,
                                          color: AppTheme.coinGoldDark,
                                          size: 20,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            const Text(
                                              '4. Use Aura Coins',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 15,
                                                color: Color(0xFF78350F),
                                              ),
                                            ),
                                            Text(
                                              'Balance: $availableCoins Coins (${AppFormatters.displayMoney(AppFormatters.coinsToUsd(availableCoins, coinsPerUsd: settings.coinsPerUsd), currencyCode: displayCurrency, khrRate: settings.usdToKhrRate)})',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: Color(0xFF92400E),
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Switch(
                                        value: _useCoins && maxUsableCoins > 0,
                                        activeTrackColor: AppTheme.coinGoldDark,
                                        onChanged: maxUsableCoins <= 0
                                            ? null
                                            : (val) => setState(() {
                                                  _useCoins = val;
                                                  _coinsToUse = val
                                                      ? maxUsableCoins
                                                      : 0;
                                                }),
                                      ),
                                    ],
                                  ),
                                  if (availableCoins <= 0)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: TextButton.icon(
                                        onPressed: () =>
                                            showCoinWalletSheet(context),
                                        icon: const Icon(Icons.card_giftcard,
                                            size: 16),
                                        label: const Text(
                                            'Claim Free Welcome or Festival Coins'),
                                      ),
                                    )
                                  else if (_useCoins &&
                                      maxUsableCoins > 0) ...[
                                    const SizedBox(height: 8),
                                    Wrap(
                                      alignment: WrapAlignment.spaceBetween,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      spacing: 8,
                                      runSpacing: 6,
                                      children: [
                                        Text(
                                          'Redeeming $effectiveCoins Coins (-${AppFormatters.displayMoney(coinDiscountUsd, currencyCode: displayCurrency, khrRate: settings.usdToKhrRate)})',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            color: AppTheme.coinGoldDark,
                                          ),
                                        ),
                                        Wrap(
                                          spacing: 6,
                                          children: [
                                            ActionChip(
                                              visualDensity:
                                                  VisualDensity.compact,
                                              label: const Text('Max'),
                                              onPressed: () => setState(() =>
                                                  _coinsToUse = maxUsableCoins),
                                            ),
                                            ActionChip(
                                              visualDensity:
                                                  VisualDensity.compact,
                                              label: const Text('50%'),
                                              onPressed: () => setState(() =>
                                                  _coinsToUse =
                                                      (maxUsableCoins / 2)
                                                          .round()),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                    if (maxUsableCoins > 1)
                                      Slider(
                                        value: effectiveCoins.toDouble(),
                                        min: 0,
                                        max: maxUsableCoins.toDouble(),
                                        divisions: maxUsableCoins > 20
                                            ? 20
                                            : maxUsableCoins,
                                        activeColor: AppTheme.coinGoldDark,
                                        onChanged: (v) => setState(
                                            () => _coinsToUse = v.round()),
                                      ),
                                  ],
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextField(
                                          controller: _couponController,
                                          textCapitalization:
                                              TextCapitalization.characters,
                                          decoration: InputDecoration(
                                            prefixIcon: const Icon(
                                                Icons.confirmation_number_outlined),
                                            labelText:
                                                'Promo / Coupon Code (WELCOME10)',
                                            suffixIcon: _appliedCoupon != null
                                                ? IconButton(
                                                    icon:
                                                        const Icon(Icons.close),
                                                    onPressed: () =>
                                                        setState(() {
                                                      _appliedCoupon = null;
                                                      _couponController.clear();
                                                    }),
                                                  )
                                                : null,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      FilledButton(
                                        style: FilledButton.styleFrom(
                                          backgroundColor: AppTheme.accentColor,
                                          minimumSize: const Size(0, 48),
                                        ),
                                        onPressed: _checkingCoupon
                                            ? null
                                            : () => _applyCoupon(subtotal),
                                        child: Text(
                                            _checkingCoupon ? '...' : 'Apply'),
                                      ),
                                    ],
                                  ),
                                  if (_appliedCoupon != null)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Text(
                                        'Applied ${_appliedCoupon!.code}: ${_appliedCoupon!.description}',
                                        style: const TextStyle(
                                          color: AppTheme.successColor,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  const SizedBox(height: 12),
                                  TextField(
                                    controller: _notesController,
                                    maxLines: 2,
                                    decoration: const InputDecoration(
                                      prefixIcon: Icon(Icons.note_alt_outlined),
                                      labelText: 'Delivery Notes (optional)',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // 5. Financial Breakdown Summary Card
                    AnimatedEntrance(
                      delayMs: 155,
                      child: _CheckoutSectionCard(
                        icon: Icons.receipt_long_rounded,
                        iconColor: const Color(0xFF10B981),
                        title: 'Payment Details',
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _SummaryRow(
                              label: 'Items Subtotal (${checkoutLines.length})',
                              value: AppFormatters.displayMoney(
                                subtotal,
                                currencyCode: displayCurrency,
                                khrRate: settings.usdToKhrRate,
                              ),
                            ),
                            if (discountPreview > 0) ...[
                              const SizedBox(height: 6),
                              _SummaryRow(
                                label: 'Coupon (${_appliedCoupon!.code})',
                                value:
                                    '-${AppFormatters.displayMoney(discountPreview, currencyCode: displayCurrency, khrRate: settings.usdToKhrRate)}',
                                valueColor: AppTheme.successColor,
                              ),
                            ],
                            if (coinDiscountUsd > 0) ...[
                              const SizedBox(height: 6),
                              _SummaryRow(
                                label: 'Aura Coins ($effectiveCoins)',
                                value:
                                    '-${AppFormatters.displayMoney(coinDiscountUsd, currencyCode: displayCurrency, khrRate: settings.usdToKhrRate)}',
                                valueColor: AppTheme.coinGoldDark,
                              ),
                            ],
                            const SizedBox(height: 6),
                            _SummaryRow(
                              label: 'Shipping Fee',
                              value: shippingPreview == 0
                                  ? 'FREE'
                                  : AppFormatters.displayMoney(
                                      shippingPreview,
                                      currencyCode: displayCurrency,
                                      khrRate: settings.usdToKhrRate,
                                    ),
                              valueColor: shippingPreview == 0
                                  ? AppTheme.successColor
                                  : null,
                            ),
                            if (totalSavingsUsd > 0) ...[
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.successColor
                                      .withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'You save ${AppFormatters.displayMoney(totalSavingsUsd, currencyCode: displayCurrency, khrRate: settings.usdToKhrRate)} on this order!',
                                  style: const TextStyle(
                                    color: AppTheme.successColor,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ],
                            const Divider(height: 20),
                            _SummaryRow(
                              label: 'Estimated Total',
                              value:
                                  '${AppFormatters.currency(totalPreview)} (≈ ${AppFormatters.currencyKhr(totalPreview, rate: settings.usdToKhrRate)})',
                              bold: true,
                              valueColor: AppTheme.accentColor,
                            ),
                            if (totalPreview == 0) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: AppTheme.successColor
                                      .withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Text(
                                  '100% covered by Aura Coins / Coupons! Your order will confirm immediately.',
                                  style: TextStyle(
                                    color: AppTheme.successColor,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Icon(
                                  Icons.lock_outline,
                                  size: 14,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Final prices, coin values & stock are locked atomically on the server.',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
      bottomNavigationBar: !hasAnyItems
          ? null
          : Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 16,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Total Payable',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            AppFormatters.displayMoney(
                              totalPreview,
                              currencyCode: displayCurrency,
                              khrRate: settings.usdToKhrRate,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                              color: AppTheme.accentColor,
                            ),
                          ),
                          Text(
                            displayCurrency == 'KHR'
                                ? AppFormatters.currency(totalPreview)
                                : '≈ ${AppFormatters.currencyKhr(totalPreview, rate: settings.usdToKhrRate)}',
                            style: TextStyle(
                              fontSize: 11,
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      decoration: BoxDecoration(
                        gradient: totalPreview == 0
                            ? const LinearGradient(
                                colors: [Color(0xFF10B981), Color(0xFF059669)],
                              )
                            : AppTheme.commerceGradient,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: (totalPreview == 0
                                    ? AppTheme.successColor
                                    : AppTheme.accentColor)
                                .withValues(alpha: 0.35),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 14,
                          ),
                        ),
                        onPressed: (_submitting || enabledPaymentMethods.isEmpty)
                            ? null
                            : () => _placeOrder(
                                  activeCoinsToUse: effectiveCoins,
                                  totalPreview: totalPreview,
                                  wallet: wallet,
                                  displayCurrency: displayCurrency,
                                  khrRate: settings.usdToKhrRate,
                                ),
                        icon: _submitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.lock_rounded, size: 17),
                        label: Text(
                          _submitting
                              ? 'Placing...'
                              : (totalPreview == 0
                                  ? 'Confirm Order'
                                  : 'Place Order'),
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  ({IconData icon, Color color}) _paymentMethodStyle(String code) {
    return switch (code) {
      'bakong_khqr' => (
          icon: Icons.qr_code_2_rounded,
          color: const Color(0xFFE11D48),
        ),
      'wallet' => (
          icon: Icons.account_balance_wallet_rounded,
          color: const Color(0xFF1D4ED8),
        ),
      'cod' => (
          icon: Icons.payments_outlined,
          color: const Color(0xFF059669),
        ),
      _ => (
          icon: Icons.credit_card_rounded,
          color: const Color(0xFF7C3AED),
        ),
    };
  }
}

class _CheckoutLineData {
  const _CheckoutLineData({
    required this.name,
    this.imageUrl,
    required this.quantity,
    required this.variantLabel,
    required this.lineTotal,
    this.product,
  });

  final String name;
  final String? imageUrl;
  final int quantity;
  final String variantLabel;
  final double lineTotal;
  final Product? product;
}

class _CheckoutProgressStrip extends StatelessWidget {
  const _CheckoutProgressStrip({required this.itemCount});
  final int itemCount;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? const [Color(0xFF1E293B), Color(0xFF281B29)]
              : const [Color(0xFFFFF5F0), Color(0xFFFFEDE5)],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppTheme.accentColor.withValues(alpha: 0.22),
        ),
      ),
      child: Row(
        children: [
          _StepChip(
            number: '✓',
            label: 'Bag ($itemCount)',
            done: true,
          ),
          Expanded(
            child: Divider(
              color: AppTheme.accentColor.withValues(alpha: 0.45),
              thickness: 1.5,
              indent: 6,
              endIndent: 6,
            ),
          ),
          const _StepChip(
            number: '2',
            label: 'Address & Pay',
            active: true,
          ),
          Expanded(
            child: Divider(
              color: Colors.grey.withValues(alpha: 0.3),
              thickness: 1.5,
              indent: 6,
              endIndent: 6,
            ),
          ),
          const _StepChip(
            number: '3',
            label: 'Done',
          ),
        ],
      ),
    );
  }
}

class _StepChip extends StatelessWidget {
  const _StepChip({
    required this.number,
    required this.label,
    this.done = false,
    this.active = false,
  });

  final String number;
  final String label;
  final bool done;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = done
        ? AppTheme.successColor
        : active
            ? AppTheme.accentColor
            : (isDark ? const Color(0xFF334155) : Colors.grey.shade300);
    final fg = (done || active)
        ? Colors.white
        : (isDark ? const Color(0xFFCBD5E1) : Colors.grey.shade700);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircleAvatar(
          radius: 11,
          backgroundColor: bg,
          child: Text(
            number,
            style: TextStyle(
              color: fg,
              fontSize: 10.5,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: (done || active) ? FontWeight.w800 : FontWeight.w600,
            color: done
                ? AppTheme.successColor
                : active
                    ? AppTheme.accentColor
                    : Colors.grey.shade600,
          ),
        ),
      ],
    );
  }
}

class _CheckoutSectionCard extends StatelessWidget {
  const _CheckoutSectionCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.child,
    this.trailing,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0.5,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: Theme.of(context).dividerColor.withValues(alpha: 0.35),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 18, color: iconColor),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                ),
                ?trailing,
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class _SelectableOptionTile extends StatelessWidget {
  const _SelectableOptionTile({
    required this.selected,
    required this.accentColor,
    required this.onTap,
    required this.leading,
    required this.title,
    required this.subtitle,
    this.trailingBadge,
  });

  final bool selected;
  final Color accentColor;
  final VoidCallback onTap;
  final Widget leading;
  final String title;
  final String subtitle;
  final Widget? trailingBadge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: selected
          ? accentColor.withValues(alpha: 0.06)
          : theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected
              ? accentColor
              : theme.dividerColor.withValues(alpha: 0.4),
          width: selected ? 1.6 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              leading,
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                        if (trailingBadge != null) ...[
                          const SizedBox(width: 8),
                          trailingBadge!,
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 20,
                color: selected ? accentColor : Colors.grey.shade400,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    this.bold = false,
    this.valueColor,
  });

  final String label;
  final String value;
  final bool bold;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final baseStyle = bold
        ? Theme.of(context)
            .textTheme
            .titleMedium
            ?.copyWith(fontWeight: FontWeight.w900)
        : Theme.of(context).textTheme.bodyMedium;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(child: Text(label, style: baseStyle)),
        const SizedBox(width: 10),
        Text(
          value,
          style: baseStyle?.copyWith(color: valueColor ?? baseStyle.color),
        ),
      ],
    );
  }
}

class _WalletCheckoutBox extends StatelessWidget {
  const _WalletCheckoutBox({
    required this.wallet,
    required this.totalPreview,
    required this.displayCurrency,
    required this.khrRate,
    required this.onOpenWallet,
  });

  final WalletModel? wallet;
  final double totalPreview;
  final String displayCurrency;
  final double khrRate;
  final VoidCallback onOpenWallet;

  @override
  Widget build(BuildContext context) {
    final bal = wallet?.balance ?? 0.0;
    final hasPin = wallet?.hasPin ?? false;
    final enough = bal >= totalPreview;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.primarySeed.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: enough
              ? AppTheme.primarySeed.withValues(alpha: 0.25)
              : AppTheme.dangerColor.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.account_balance_wallet_rounded,
                  size: 18, color: AppTheme.primarySeed),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Aura Wallet Balance: ${AppFormatters.displayMoney(bal, currencyCode: displayCurrency, khrRate: khrRate)}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              TextButton(
                onPressed: onOpenWallet,
                child: Text(enough ? 'Manage' : 'Add Money'),
              ),
            ],
          ),
          if (!enough)
            const Text(
              'Insufficient wallet balance for this order. Add money to your wallet or choose Bakong KHQR.',
              style: TextStyle(color: AppTheme.dangerColor, fontSize: 12),
            )
          else if (!hasPin)
            const Text(
              'Please create a Wallet PIN in Aura Wallet before paying with Wallet.',
              style: TextStyle(color: AppTheme.warningColor, fontSize: 12),
            )
          else
            Container(
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: AppTheme.successColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.verified_user_outlined,
                    size: 16,
                    color: AppTheme.successColor,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'PIN verification popup will appear when you tap Place Order.',
                      style: TextStyle(
                        color: AppTheme.successColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
