import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/money.dart';
import '../../data/models.dart';
import '../../data/outings_provider.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/amount_text.dart';

/// Ordering from the venue's menu: your own items, or items to share with
/// everyone (split equally).
class MenuScreen extends ConsumerStatefulWidget {
  const MenuScreen({super.key, required this.outingId});

  final String outingId;

  @override
  ConsumerState<MenuScreen> createState() => _MenuScreenState();
}

enum _OrderFor { me, share }

class _MenuScreenState extends ConsumerState<MenuScreen> {
  late final Map<String, int> _own;
  late final Map<String, int> _shared;
  var _orderFor = _OrderFor.me;

  @override
  void initState() {
    super.initState();
    final outing = ref.read(outingProvider(widget.outingId));
    final me = outing.currentUserId;
    _own = {...?outing.orders[me]};
    _shared = {...?outing.sharedOrders[me]};
  }

  Map<String, int> get _current => _orderFor == _OrderFor.me ? _own : _shared;

  void _change(String itemId, int delta) {
    setState(() {
      final next = (_current[itemId] ?? 0) + delta;
      _current[itemId] = next < 0 ? 0 : next;
    });
  }

  Money _total(Venue venue, Map<String, int> lines) => Money.sum([
    for (final e in lines.entries) venue.menuItem(e.key).price * e.value,
  ]);

  @override
  Widget build(BuildContext context) {
    final outing = ref.watch(outingProvider(widget.outingId));
    final venue = outing.likelyVenue;
    final ownTotal = _total(venue, _own);
    final sharedTotal = _total(venue, _shared);
    final hasAnything = ownTotal.isPositive || sharedTotal.isPositive;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Menu'),
            Text(
              '${venue.name} · ${outing.name}',
              style: context.text.bodySmall,
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          AppSpacing.sm,
          AppSpacing.screen,
          AppSpacing.xl,
        ),
        children: [
          SegmentedButton<_OrderFor>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: _OrderFor.me,
                label: Text('For me'),
                icon: Icon(Icons.person_outline),
              ),
              ButtonSegment(
                value: _OrderFor.share,
                label: Text('To share'),
                icon: Icon(Icons.groups_outlined),
              ),
            ],
            selected: {_orderFor},
            onSelectionChanged: (s) => setState(() => _orderFor = s.first),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            _orderFor == _OrderFor.me
                ? 'Only you pay for these.'
                : 'Split equally between all '
                      '${outing.members.length} people.',
            style: context.text.bodySmall,
          ),
          const SizedBox(height: AppSpacing.md),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < venue.menu.length; i++) ...[
                  if (i > 0) const Divider(),
                  _MenuRow(
                    item: venue.menu[i],
                    quantity: _current[venue.menu[i].id] ?? 0,
                    onAdd: () => _change(venue.menu[i].id, 1),
                    onRemove: () => _change(venue.menu[i].id, -1),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: context.colors.surface,
          border: Border(top: BorderSide(color: context.colors.outlineVariant)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _TotalLine(label: 'For me', amount: ownTotal),
                _TotalLine(label: 'Added to share', amount: sharedTotal),
                Text(
                  'Service 12% and VAT 14% are added on the bill.',
                  style: context.text.bodySmall,
                ),
                const SizedBox(height: AppSpacing.md),
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(AppSizes.buttonHeight),
                  ),
                  onPressed: hasAnything
                      ? () {
                          ref
                              .read(outingsProvider.notifier)
                              .confirmMyOrder(
                                widget.outingId,
                                own: _own,
                                shared: _shared,
                              );
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(
                              const SnackBar(
                                content: Text('Your order is saved.'),
                              ),
                            );
                          context.pop();
                        }
                      : null,
                  child: Text(
                    hasAnything ? 'Confirm my order' : 'Add something first',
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

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.item,
    required this.quantity,
    required this.onAdd,
    required this.onRemove,
  });

  final MenuItem item;
  final int quantity;
  final VoidCallback onAdd;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.sm,
        AppSpacing.xs,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.name, style: context.text.bodyLarge),
                AmountText(
                  item.price,
                  size: 13,
                  color: context.colors.onSurfaceVariant,
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Remove one ${item.name}',
            onPressed: quantity > 0 ? onRemove : null,
            icon: const Icon(Icons.remove_circle_outline),
          ),
          SizedBox(
            width: 28,
            child: Text(
              '$quantity',
              textAlign: TextAlign.center,
              semanticsLabel: '$quantity ${item.name}',
              style: context.amountStyle(16),
            ),
          ),
          IconButton(
            tooltip: 'Add one ${item.name}',
            onPressed: onAdd,
            icon: Icon(Icons.add_circle, color: context.colors.primary),
          ),
        ],
      ),
    );
  }
}

class _TotalLine extends StatelessWidget {
  const _TotalLine({required this.label, required this.amount});

  final String label;
  final Money amount;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Row(
        children: [
          Expanded(child: Text(label, style: context.text.bodyMedium)),
          AmountText(amount),
        ],
      ),
    );
  }
}
