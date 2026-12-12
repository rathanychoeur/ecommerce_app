import 'package:ecommerce_app/core/theme/app_theme.dart';
import 'package:ecommerce_app/core/utils/formatters.dart';
import 'package:ecommerce_app/models/product.dart';
import 'package:ecommerce_app/providers/auth_providers.dart';
import 'package:ecommerce_app/providers/supabase_providers.dart';
import 'package:ecommerce_app/shared/widgets/app_feedback.dart';
import 'package:ecommerce_app/shared/widgets/google_auth_button.dart';
import 'package:ecommerce_app/shared/widgets/product_card.dart';
import 'package:ecommerce_app/shared/widgets/status_badge.dart';
import 'package:ecommerce_app/shared/widgets/wallet_pin_verify_sheet.dart';
import 'package:ecommerce_app/shared/widgets/welcome_deals_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('ProductCard renders product details, currency, discount, and stock state',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    const product = Product(
      id: 'prod-1',
      name: 'Aura ANC Wireless Headphones',
      slug: 'aura-anc-wireless-headphones',
      brand: 'AuraAudio',
      description: 'Studio-tuned wireless headphones',
      price: 149.00,
      compareAtPrice: 189.00,
      stockQuantity: 12,
      lowStockThreshold: 5,
      isActive: true,
      isFeatured: true,
      ratingAvg: 4.8,
      reviewCount: 24,
      salesCount: 40,
      viewCount: 300,
      tags: ['audio'],
      images: [],
    );

    var tapped = false;
    var added = false;

    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: SizedBox(
              width: 240,
              height: 360,
              child: ProductCard(
                product: product,
                onTap: () => tapped = true,
                onAddToCart: () => added = true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Aura ANC Wireless Headphones'), findsOneWidget);
    expect(find.text('\$149.00'), findsOneWidget);
    expect(find.text('\$189.00'), findsOneWidget);
    expect(find.text('-21% OFF'), findsOneWidget);
    expect(find.text('4.8 (24) • 40 sold'), findsOneWidget);

    await container.read(currencyCodeProvider.notifier).setCurrency('KHR');
    await tester.pumpAndSettle();
    expect(
      find.text(AppFormatters.currencyKhr(149.00)),
      findsOneWidget,
    );
    expect(
      find.text(AppFormatters.currencyKhr(189.00)),
      findsOneWidget,
    );

    await tester.tap(find.byIcon(Icons.add_shopping_cart_rounded));
    expect(added, isTrue);

    await tester.tap(find.text('Aura ANC Wireless Headphones'));
    expect(tapped, isTrue);
  });

  testWidgets('StatusBadge and EmptyStateView render cleanly',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: Column(
            children: [
              StatusBadge(status: 'awaiting_verification'),
              Expanded(
                child: EmptyStateView(
                  icon: Icons.shopping_bag_outlined,
                  title: 'Empty Cart',
                  subtitle: 'Add items to continue.',
                ),
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('AWAITING VERIFICATION'), findsOneWidget);
    expect(find.text('Empty Cart'), findsOneWidget);
    expect(find.text('Add items to continue.'), findsOneWidget);
  });

  testWidgets('GoogleAuthButton and WelcomeVoucherTicket render and tap cleanly',
      (WidgetTester tester) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                const WelcomeVoucherTicket(
                  headline: '+500 Free Coins (\$5.00)',
                  subtitle: 'Welcome Gift • Valid on any product',
                ),
                const SizedBox(height: 12),
                GoogleAuthButton(onPressed: () => tapped = true),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('+500 Free Coins (\$5.00)'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    await tester.tap(find.text('Continue with Google'));
    expect(tapped, isTrue);
  });

  testWidgets('WalletPinVerifySheet requires 6 digits and returns PIN on Confirm',
      (WidgetTester tester) async {
    String? resultPin;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (ctx) => ElevatedButton(
              onPressed: () async {
                resultPin = await showWalletPinVerifyPopup(
                  ctx,
                  amountLabel: '\$10.00',
                  balanceLabel: '\$50.00',
                );
              },
              child: const Text('Open PIN'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open PIN'));
    await tester.pumpAndSettle();

    expect(find.text('Enter 6-Digit Wallet PIN'), findsOneWidget);
    await tester.tap(find.text('1'));
    await tester.tap(find.text('2'));
    await tester.tap(find.text('3'));
    await tester.tap(find.text('4'));
    await tester.pumpAndSettle();

    // 4 digits is not enough — Confirm must stay disabled until all 6 digits are entered
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(resultPin, isNull);

    await tester.tap(find.text('5'));
    await tester.tap(find.text('6'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(resultPin, '123456');
  });
}
