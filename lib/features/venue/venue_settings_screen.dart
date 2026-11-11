import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/money.dart';
import '../../data/venues_provider.dart';
import '../../router.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/venue_icon.dart';

/// The venue's rules for guests: ordering ahead and the deposit.
class VenueSettingsScreen extends ConsumerWidget {
  const VenueSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final venue = ref.watch(venueProvider(managedVenueId));
    final actions = ref.read(venuesProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('Venue')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          AppSpacing.sm,
          AppSpacing.screen,
          AppSpacing.xl,
        ),
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: context.colors.primaryContainer,
                foregroundColor: context.colors.onPrimaryContainer,
                child: Icon(venueIcon(venue.kind)),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(venue.name, style: context.text.headlineSmall),
                    Text(
                      '${venue.kind.label} · ${venue.area}',
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          Text('Rules for guests', style: context.text.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Guests order ahead'),
                  subtitle: const Text(
                    'Everyone orders from your menu in the app before they '
                    'come.',
                  ),
                  value: venue.needsPreorder,
                  onChanged: (v) => actions.setNeedsPreorder(managedVenueId, v),
                ),
                const Divider(),
                ListTile(
                  title: const Text('Deposit per person'),
                  subtitle: Text(
                    venue.needsDeposit
                        ? '${venue.deposit.format()}. It comes off their share '
                              'of the bill.'
                        : 'No deposit',
                  ),
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: () async {
                    final value = await showDialog<Money>(
                      context: context,
                      builder: (context) =>
                          _DepositDialog(initial: venue.deposit),
                    );
                    if (value != null) {
                      actions.setDeposit(managedVenueId, value);
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Changes apply to outings planned from now on.',
            style: context.text.bodySmall,
          ),
          const SizedBox(height: AppSpacing.xl),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(AppSizes.buttonHeight),
            ),
            onPressed: () => context.go(Routes.welcome),
            icon: const Icon(Icons.logout),
            label: const Text('Sign out'),
          ),
        ],
      ),
    );
  }
}

class _DepositDialog extends StatefulWidget {
  const _DepositDialog({required this.initial});

  final Money initial;

  @override
  State<_DepositDialog> createState() => _DepositDialogState();
}

class _DepositDialogState extends State<_DepositDialog> {
  late final _amount = TextEditingController(
    text: '${widget.initial.piastres ~/ 100}',
  );

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pounds = int.tryParse(_amount.text);
    return AlertDialog(
      title: const Text('Deposit per person'),
      content: TextField(
        controller: _amount,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: const InputDecoration(
          labelText: 'Amount',
          suffixText: 'EGP',
          helperText: '0 means no deposit',
        ),
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: pounds == null
              ? null
              : () => Navigator.pop(context, Money.egp(pounds)),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
