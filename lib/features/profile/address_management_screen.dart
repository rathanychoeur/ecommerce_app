import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/utils/validators.dart';
import '../../models/address.dart';
import '../../providers/catalog_providers.dart';
import '../../providers/customer_providers.dart';
import '../../providers/supabase_providers.dart';
import '../../shared/widgets/app_feedback.dart';
import '../../shared/widgets/smart_back_button.dart';

class AddressManagementScreen extends ConsumerWidget {
  const AddressManagementScreen({super.key});

  Future<void> _openAddressForm(
    BuildContext context,
    WidgetRef ref, {
    Address? existing,
  }) async {
    final countries = await ref.read(countriesProvider.future);
    if (!context.mounted) return;

    final labelCtrl = TextEditingController(text: existing?.label ?? 'Home');
    final nameCtrl = TextEditingController(text: existing?.recipientName ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final line1Ctrl = TextEditingController(text: existing?.streetLine1 ?? '');
    final line2Ctrl = TextEditingController(text: existing?.streetLine2 ?? '');
    final cityCtrl =
        TextEditingController(text: existing?.city ?? 'Phnom Penh');
    final stateCtrl = TextEditingController(text: existing?.stateProvince ?? '');
    final postalCtrl = TextEditingController(text: existing?.postalCode ?? '');
    String selectedCountry = existing?.country ?? 'Cambodia';
    if (countries.isNotEmpty &&
        !countries.any((c) => c.name == selectedCountry)) {
      selectedCountry = countries.first.name;
    }
    final countryCtrl = TextEditingController(text: selectedCountry);
    bool isDefault = existing?.isDefault ?? true;
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Add Address' : 'Edit Address'),
          content: SizedBox(
            width: 440,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: labelCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Label (Home, Office...)'),
                      validator: (v) => AppValidators.requiredField(v, 'Label'),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: nameCtrl,
                      decoration:
                          const InputDecoration(labelText: 'Recipient Name'),
                      validator: (v) =>
                          AppValidators.requiredField(v, 'Recipient name'),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: phoneCtrl,
                      decoration: const InputDecoration(labelText: 'Phone'),
                      validator: AppValidators.phone,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: line1Ctrl,
                      decoration:
                          const InputDecoration(labelText: 'Street Line 1'),
                      validator: (v) =>
                          AppValidators.requiredField(v, 'Street address'),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: line2Ctrl,
                      decoration: const InputDecoration(
                          labelText: 'Apartment / Floor (optional)'),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: cityCtrl,
                            decoration:
                                const InputDecoration(labelText: 'City'),
                            validator: (v) =>
                                AppValidators.requiredField(v, 'City'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: countries.isNotEmpty
                              ? DropdownButtonFormField<String>(
                                  initialValue: selectedCountry,
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                      labelText: 'Country'),
                                  items: countries
                                      .map(
                                        (c) => DropdownMenuItem(
                                          value: c.name,
                                          child: Text(
                                            c.name,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: (val) {
                                    if (val != null) {
                                      selectedCountry = val;
                                      countryCtrl.text = val;
                                    }
                                  },
                                )
                              : TextFormField(
                                  controller: countryCtrl,
                                  decoration: const InputDecoration(
                                      labelText: 'Country'),
                                  validator: (v) =>
                                      AppValidators.requiredField(v, 'Country'),
                                ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: stateCtrl,
                            decoration: const InputDecoration(
                                labelText: 'State / Province'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            controller: postalCtrl,
                            decoration:
                                const InputDecoration(labelText: 'Postal Code'),
                          ),
                        ),
                      ],
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: isDefault,
                      onChanged: (v) =>
                          setDialogState(() => isDefault = v ?? false),
                      title: const Text('Set as default delivery address'),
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
                  await ref.read(addressRepositoryProvider).saveAddress(
                        Address(
                          id: existing?.id ?? '',
                          userId: existing?.userId ?? '',
                          label: labelCtrl.text.trim(),
                          recipientName: nameCtrl.text.trim(),
                          phone: phoneCtrl.text.trim(),
                          streetLine1: line1Ctrl.text.trim(),
                          streetLine2: line2Ctrl.text.trim().isEmpty
                              ? null
                              : line2Ctrl.text.trim(),
                          city: cityCtrl.text.trim(),
                          stateProvince: stateCtrl.text.trim(),
                          postalCode: postalCtrl.text.trim(),
                          country: countryCtrl.text.trim(),
                          isDefault: isDefault,
                        ),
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
      ref.invalidate(addressesProvider);
      if (context.mounted) {
        AppSnackbars.showSuccess(context, 'Address saved');
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final addressesAsync = ref.watch(addressesProvider);

    return Scaffold(
      appBar: AppBar(
        leading: const SmartBackButton(fallbackRoute: '/profile'),
        title: const Text('Delivery Addresses'),
        actions: [
          IconButton(
            onPressed: () => _openAddressForm(context, ref),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openAddressForm(context, ref),
        icon: const Icon(Icons.add_location_alt_outlined),
        label: const Text('Add Address'),
      ),
      body: addressesAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorStateView(
          message: e.toString(),
          onRetry: () => ref.invalidate(addressesProvider),
        ),
        data: (addresses) {
          if (addresses.isEmpty) {
            return EmptyStateView(
              icon: Icons.location_off_outlined,
              title: 'No Saved Addresses',
              subtitle: 'Add a shipping address for faster checkout.',
              actionLabel: 'Add Address',
              onAction: () => _openAddressForm(context, ref),
            );
          }

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: addresses.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final addr = addresses[index];
                  return Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(14),
                      title: Row(
                        children: [
                          Text(
                            '${addr.label} • ${addr.recipientName}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          if (addr.isDefault) ...[
                            const SizedBox(width: 8),
                            const Chip(
                              visualDensity: VisualDensity.compact,
                              label: Text('DEFAULT'),
                            ),
                          ],
                        ],
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text('${addr.formattedAddress}\n${addr.phone}'),
                      ),
                      trailing: PopupMenuButton<String>(
                        onSelected: (action) async {
                          if (action == 'edit') {
                            _openAddressForm(context, ref, existing: addr);
                          } else if (action == 'delete') {
                            await ref
                                .read(addressRepositoryProvider)
                                .deleteAddress(addr.id);
                            ref.invalidate(addressesProvider);
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('Edit')),
                          PopupMenuItem(value: 'delete', child: Text('Delete')),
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
