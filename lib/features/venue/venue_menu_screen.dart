import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/money.dart';
import '../../data/models.dart';
import '../../data/venues_provider.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/amount_text.dart';

/// The venue manager's menu: add, edit and remove dishes.
class VenueMenuScreen extends ConsumerWidget {
  const VenueMenuScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final venue = ref.watch(venueProvider(managedVenueId));
    final actions = ref.read(venuesProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('Menu')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final result = await _editItem(context, title: 'Add a dish');
          if (result == null) return;
          actions.addMenuItem(
            managedVenueId,
            name: result.$1,
            price: result.$2,
          );
        },
        icon: const Icon(Icons.add),
        label: const Text('Add dish'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          AppSpacing.sm,
          AppSpacing.screen,
          96,
        ),
        children: [
          Text(
            'Changes apply to outings planned from now on. Orders already '
            'placed keep their price.',
            style: context.text.bodySmall,
          ),
          const SizedBox(height: AppSpacing.md),
          if (venue.menu.isEmpty)
            Text(
              'No dishes yet. Tap "Add dish".',
              style: context.text.bodyMedium,
            )
          else
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < venue.menu.length; i++) ...[
                    if (i > 0) const Divider(),
                    _DishRow(
                      item: venue.menu[i],
                      onEdit: () async {
                        final item = venue.menu[i];
                        final result = await _editItem(
                          context,
                          title: 'Edit dish',
                          initial: item,
                        );
                        if (result == null) return;
                        actions.updateMenuItem(
                          managedVenueId,
                          MenuItem(
                            id: item.id,
                            name: result.$1,
                            price: result.$2,
                          ),
                        );
                      },
                      onRemove: () => _remove(context, actions, venue.menu[i]),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _remove(
    BuildContext context,
    VenuesController actions,
    MenuItem item,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove ${item.name}?'),
        content: const Text(
          'Guests won\'t see it when they order. Orders already placed '
          'are not changed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok == true) actions.removeMenuItem(managedVenueId, item.id);
  }
}

class _DishRow extends StatelessWidget {
  const _DishRow({
    required this.item,
    required this.onEdit,
    required this.onRemove,
  });

  final MenuItem item;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onEdit,
      title: Text(item.name),
      subtitle: AmountText(
        item.price,
        size: 13,
        color: context.colors.onSurfaceVariant,
      ),
      trailing: IconButton(
        tooltip: 'Remove ${item.name}',
        onPressed: onRemove,
        icon: const Icon(Icons.delete_outline),
      ),
    );
  }
}

/// Asks for a dish name and a whole-pound price. Returns null if cancelled.
Future<(String, Money)?> _editItem(
  BuildContext context, {
  required String title,
  MenuItem? initial,
}) {
  return showDialog<(String, Money)>(
    context: context,
    builder: (context) => _DishDialog(title: title, initial: initial),
  );
}

class _DishDialog extends StatefulWidget {
  const _DishDialog({required this.title, this.initial});

  final String title;
  final MenuItem? initial;

  @override
  State<_DishDialog> createState() => _DishDialogState();
}

class _DishDialogState extends State<_DishDialog> {
  late final _name = TextEditingController(text: widget.initial?.name);
  late final _price = TextEditingController(
    text: widget.initial == null
        ? ''
        : '${widget.initial!.price.piastres ~/ 100}',
  );

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    super.dispose();
  }

  int? get _pounds => int.tryParse(_price.text);

  bool get _valid => _name.text.trim().isNotEmpty && (_pounds ?? 0) > 0;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            autofocus: widget.initial == null,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Name'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _price,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: 'Price',
              suffixText: 'EGP',
              helperText: 'Whole pounds',
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _valid
              ? () => Navigator.pop(context, (
                  _name.text.trim(),
                  Money.egp(_pounds!),
                ))
              : null,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
