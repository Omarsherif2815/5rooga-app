import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/outings_provider.dart';
import '../../providers/payments_provider.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/amount_text.dart';
import '../../widgets/outing_row.dart';
import '../../widgets/state_message.dart';

/// The Outings tab: all your outings, Upcoming or Past, with a search by
/// outing or place name. Past outings (everyone paid, or cancelled) show
/// what you paid, so the tab doubles as a history.
class OutingsScreen extends StatefulWidget {
  const OutingsScreen({super.key});

  @override
  State<OutingsScreen> createState() => _OutingsScreenState();
}

class _OutingsScreenState extends State<OutingsScreen> {
  final _search = TextEditingController();
  var _showPast = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(Outing o) {
    final query = _search.text.trim().toLowerCase();
    return query.isEmpty ||
        o.name.toLowerCase().contains(query) ||
        o.venueName.toLowerCase().contains(query);
  }

  @override
  Widget build(BuildContext context) {
    final outings = context.watch<OutingsProvider>();
    final all = _showPast ? outings.past : outings.upcoming;
    final shown = all.where(_matches).toList();
    final listError = outings.listError;

    return Scaffold(
      appBar: AppBar(title: const Text('Outings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          AppSpacing.sm,
          AppSpacing.screen,
          AppSpacing.xl,
        ),
        children: [
          SearchBar(
            controller: _search,
            hintText: 'Search outings or places',
            leading: const Icon(Icons.search),
            elevation: const WidgetStatePropertyAll(0),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: AppSpacing.md),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Upcoming')),
              ButtonSegment(value: true, label: Text('Past')),
            ],
            selected: {_showPast},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => _showPast = s.first),
          ),
          const SizedBox(height: AppSpacing.md),
          if (all.isEmpty && outings.listLoading)
            const LoadingMessage('Loading your outings')
          else if (all.isEmpty && listError != null)
            StateMessage(
              icon: Icons.cloud_off_outlined,
              title: listError,
              onRetry: outings.retryList,
            )
          else if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Text(
                all.isNotEmpty
                    ? 'No outings match your search.'
                    : _showPast
                    ? 'No past outings yet.'
                    : 'No upcoming outings. Plan one from Home.',
                style: context.text.bodySmall,
                textAlign: TextAlign.center,
              ),
            )
          else
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < shown.length; i++) ...[
                    if (i > 0) const Divider(),
                    OutingRow(
                      outing: shown[i],
                      extra: _showPast ? _YourShare(outing: shown[i]) : null,
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// "Your share 780 EGP" under a settled outing: the bill's share after
/// deposits, before any points. Nothing for a cancelled one.
class _YourShare extends StatelessWidget {
  const _YourShare({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    if (outing.status != OutingStatus.settled) return const SizedBox.shrink();
    final share = context.read<PaymentsProvider>().myShare(outing.id);
    final muted = context.colors.onSurfaceVariant;
    return Row(
      children: [
        Text(
          'Your share ',
          style: context.text.bodySmall?.copyWith(color: muted),
        ),
        AmountText(share, size: 13, color: muted),
      ],
    );
  }
}
