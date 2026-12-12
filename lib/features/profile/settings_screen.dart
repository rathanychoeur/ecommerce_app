import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/utils/formatters.dart';
import '../../models/coin_models.dart';
import '../../models/user_preference.dart';
import '../../providers/auth_providers.dart';
import '../../providers/cart_providers.dart';
import '../../providers/catalog_providers.dart';
import '../../providers/customer_providers.dart';
import '../../providers/supabase_providers.dart';
import '../../shared/widgets/app_feedback.dart';
import '../../shared/widgets/smart_back_button.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _saving = false;

  Future<void> _savePrefs(UserPreference updated) async {
    setState(() => _saving = true);
    try {
      await ref.read(authRepositoryProvider).updateUserPreferences(updated);
      ref.invalidate(userPreferencesProvider);
      ref.invalidate(recommendedProductsProvider);
      if (mounted) {
        AppSnackbars.showSuccess(context, 'Preferences updated');
      }
    } catch (e) {
      if (mounted) AppSnackbars.showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _confirmDeleteAccount() async {
    final confirmCtrl = TextEditingController();
    bool deleting = false;

    final deleted = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.red),
              SizedBox(width: 8),
              Text('Delete Account Permanently'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'This will permanently delete your profile, saved addresses, wishlist, and sign-in credentials. Pending unpaid orders will be cancelled.\n\nType DELETE below to confirm:',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: confirmCtrl,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Confirmation',
                  hintText: 'Type DELETE',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: deleting ? null : () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              onPressed: deleting
                  ? null
                  : () async {
                      if (confirmCtrl.text.trim().toUpperCase() != 'DELETE') {
                        AppSnackbars.showError(
                          ctx,
                          'Please type DELETE to confirm.',
                        );
                        return;
                      }
                      setDialogState(() => deleting = true);
                      try {
                        final client = ref.read(supabaseClientProvider);
                        final res = await client.functions.invoke(
                          'delete-account',
                          body: {'confirm': 'DELETE'},
                        );
                        final data = res.data;
                        if (res.status >= 400 ||
                            (data is Map && data['error'] != null)) {
                          throw Exception(
                            data is Map
                                ? (data['error'] ?? 'Delete failed')
                                : 'Delete failed (${res.status})',
                          );
                        }
                        await ref
                            .read(localPreferencesServiceProvider)
                            .clearGuestCartEntries();
                        await client.auth.signOut();
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setDialogState(() => deleting = false);
                        if (ctx.mounted) AppSnackbars.showError(ctx, e);
                      }
                    },
              child: Text(deleting ? 'Deleting...' : 'Delete My Account'),
            ),
          ],
        ),
      ),
    );

    if (deleted == true && mounted) {
      ref.invalidate(currentProfileProvider);
      ref.invalidate(cartProvider);
      AppSnackbars.showSuccess(
        context,
        'Your account has been permanently deleted.',
      );
      context.go('/login');
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final currencyCode = ref.watch(currencyCodeProvider);
    final settings =
        ref.watch(storeSettingsProvider).asData?.value ?? const StoreSettingsModel();
    final prefsAsync = ref.watch(userPreferencesProvider);
    final categoriesAsync = ref.watch(categoriesProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        leading: const SmartBackButton(fallbackRoute: '/profile'),
        title: const Text('Settings & Preferences'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Appearance',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 10),
                        SegmentedButton<ThemeMode>(
                          segments: const [
                            ButtonSegment(
                              value: ThemeMode.system,
                              label: Text('System', maxLines: 1),
                              icon: Icon(Icons.brightness_auto, size: 17),
                            ),
                            ButtonSegment(
                              value: ThemeMode.light,
                              label: Text('Light', maxLines: 1),
                              icon: Icon(Icons.light_mode, size: 17),
                            ),
                            ButtonSegment(
                              value: ThemeMode.dark,
                              label: Text('Dark', maxLines: 1),
                              icon: Icon(Icons.dark_mode, size: 17),
                            ),
                          ],
                          selected: {themeMode},
                          onSelectionChanged: (set) => ref
                              .read(themeModeProvider.notifier)
                              .setThemeMode(set.first),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Store Display Currency',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Exchange rate: \$1.00 = ${AppFormatters.currencyKhr(1, rate: settings.usdToKhrRate)}',
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 10),
                        SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(
                              value: 'USD',
                              label: Text('USD (\$)', maxLines: 1),
                              icon: Icon(Icons.attach_money, size: 17),
                            ),
                            ButtonSegment(
                              value: 'KHR',
                              label: Text('KHR (៛)', maxLines: 1),
                              icon: Icon(Icons.currency_exchange, size: 17),
                            ),
                          ],
                          selected: {currencyCode},
                          onSelectionChanged: (set) => ref
                              .read(currencyCodeProvider.notifier)
                              .setCurrency(set.first),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                prefsAsync.when(
                  loading: () => const LoadingView(),
                  error: (e, _) => ErrorStateView(message: e.toString()),
                  data: (prefs) {
                    if (prefs == null) return const SizedBox.shrink();
                    return Column(
                      children: [
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Recommendation Interests',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Selected categories contribute to your personalized product relevance score.',
                                  style: theme.textTheme.bodySmall,
                                ),
                                const SizedBox(height: 12),
                                categoriesAsync.when(
                                  loading: () =>
                                      const LinearProgressIndicator(),
                                  error: (_, _) => const SizedBox.shrink(),
                                  data: (cats) => Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: cats.map((c) {
                                      final selected = prefs
                                          .preferredCategoryIds
                                          .contains(c.id);
                                      return FilterChip(
                                        label: Text(c.name),
                                        selected: selected,
                                        onSelected: _saving
                                            ? null
                                            : (val) {
                                                final next = [
                                                  ...prefs.preferredCategoryIds
                                                ];
                                                if (val) {
                                                  if (!next.contains(c.id)) {
                                                    next.add(c.id);
                                                  }
                                                } else {
                                                  next.remove(c.id);
                                                }
                                                _savePrefs(
                                                  UserPreference(
                                                    id: prefs.id,
                                                    userId: prefs.userId,
                                                    preferredCategoryIds: next,
                                                    preferredBrands:
                                                        prefs.preferredBrands,
                                                    preferredPriceMin:
                                                        prefs.preferredPriceMin,
                                                    preferredPriceMax:
                                                        prefs.preferredPriceMax,
                                                    emailNotifications: prefs
                                                        .emailNotifications,
                                                    pushNotifications:
                                                        prefs.pushNotifications,
                                                    orderUpdatesNotifications:
                                                        prefs
                                                            .orderUpdatesNotifications,
                                                    promoNotifications: prefs
                                                        .promoNotifications,
                                                    preferredCurrency:
                                                        prefs.preferredCurrency,
                                                  ),
                                                );
                                              },
                                      );
                                    }).toList(),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Card(
                          child: Column(
                            children: [
                              SwitchListTile(
                                title: const Text('Order Status Notifications'),
                                value: prefs.orderUpdatesNotifications,
                                onChanged: (v) => _savePrefs(
                                  UserPreference(
                                    id: prefs.id,
                                    userId: prefs.userId,
                                    preferredCategoryIds:
                                        prefs.preferredCategoryIds,
                                    preferredBrands: prefs.preferredBrands,
                                    preferredPriceMin: prefs.preferredPriceMin,
                                    preferredPriceMax: prefs.preferredPriceMax,
                                    emailNotifications:
                                        prefs.emailNotifications,
                                    pushNotifications: prefs.pushNotifications,
                                    orderUpdatesNotifications: v,
                                    promoNotifications:
                                        prefs.promoNotifications,
                                    preferredCurrency: prefs.preferredCurrency,
                                  ),
                                ),
                              ),
                              SwitchListTile(
                                title: const Text('Promotional Alerts'),
                                value: prefs.promoNotifications,
                                onChanged: (v) => _savePrefs(
                                  UserPreference(
                                    id: prefs.id,
                                    userId: prefs.userId,
                                    preferredCategoryIds:
                                        prefs.preferredCategoryIds,
                                    preferredBrands: prefs.preferredBrands,
                                    preferredPriceMin: prefs.preferredPriceMin,
                                    preferredPriceMax: prefs.preferredPriceMax,
                                    emailNotifications:
                                        prefs.emailNotifications,
                                    pushNotifications: prefs.pushNotifications,
                                    orderUpdatesNotifications:
                                        prefs.orderUpdatesNotifications,
                                    promoNotifications: v,
                                    preferredCurrency: prefs.preferredCurrency,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 14),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.password_outlined),
                        title: const Text('Change Password'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.push('/reset-password'),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(
                          Icons.delete_forever_outlined,
                          color: Colors.red,
                        ),
                        title: const Text(
                          'Delete Account',
                          style: TextStyle(
                            color: Colors.red,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: const Text(
                          'Permanently erase your account and personal data',
                        ),
                        trailing: const Icon(
                          Icons.chevron_right,
                          color: Colors.red,
                        ),
                        onTap: _confirmDeleteAccount,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
