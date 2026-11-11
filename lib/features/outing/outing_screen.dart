import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/dates.dart';
import '../../data/models.dart';
import '../../data/outing_provider.dart';
import '../../router.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/person_avatar.dart';
import '../../widgets/status_chip.dart';
import '../../widgets/ticket_card.dart';
import 'outing_steps.dart';

/// "Outing": when and where, the stage it is at, and who paid a deposit.
class OutingScreen extends ConsumerWidget {
  const OutingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final outing = ref.watch(outingProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Outing'),
        actions: [
          IconButton(
            tooltip: 'Share outing',
            icon: const Icon(Icons.ios_share),
            onPressed: () => _comingSoon(context, 'Sharing'),
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          AppSpacing.sm,
          AppSpacing.screen,
          AppSpacing.xl,
        ),
        children: [
          _HeaderTicket(outing: outing),
          const SizedBox(height: AppSpacing.cardGap + 2),
          OutingSteps(
            current: outing.stage,
            // For the demo the bill can be opened from any stage.
            tappable: const {OutingStage.bill},
            onStepTap: (_) => context.push(Routes.bill),
          ),
          const SizedBox(height: AppSpacing.cardGap + 2),
          _DepositsCard(outing: outing),
        ],
      ),
      bottomNavigationBar: _BottomBar(outing: outing),
    );
  }
}

void _comingSoon(BuildContext context, String what) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('$what is coming soon.')));
}

/// Date box, name, venue and time above the cut; organiser below it.
class _HeaderTicket extends StatelessWidget {
  const _HeaderTicket({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final organizer = outing.organizerId == outing.currentUserId
        ? 'you'
        : outing.member(outing.organizerId).name;
    final secondary = context.text.bodyMedium?.copyWith(
      color: context.colors.onSurfaceVariant,
    );

    return TicketCard(
      first: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.sm,
        ),
        child: Row(
          children: [
            _DateBox(date: outing.date),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(outing.name, style: context.text.headlineSmall),
                  const SizedBox(height: 2),
                  Text(
                    '${outing.venueName} · ${outing.venueArea}',
                    style: secondary,
                  ),
                  Text(
                    '${Dates.weekdayAndTime(outing.date)} · '
                    'table for ${outing.tableSize}',
                    style: secondary,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      second: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.xs,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  text: 'Organised by ',
                  children: [
                    TextSpan(
                      text: organizer,
                      style: TextStyle(
                        color: context.colors.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                style: secondary,
              ),
            ),
            if (outing.isLive) const StatusChip(ChipStatus.live),
          ],
        ),
      ),
    );
  }
}

/// "THU / 12 / NOV" in a primary-coloured box.
class _DateBox extends StatelessWidget {
  const _DateBox({required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final onPrimary = context.colors.onPrimary;
    final small = context.text.labelSmall?.copyWith(color: onPrimary);

    return Semantics(
      label: Dates.short(date),
      excludeSemantics: true,
      child: Container(
        width: 64,
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        decoration: BoxDecoration(
          color: context.colors.primary,
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
        child: Column(
          children: [
            Text(Dates.weekdayShort(date).toUpperCase(), style: small),
            Text(
              '${date.day}',
              style: context.amountStyle(28, color: onPrimary),
            ),
            Text(Dates.monthShort(date).toUpperCase(), style: small),
          ],
        ),
      ),
    );
  }
}

/// Who has paid their deposit.
class _DepositsCard extends StatelessWidget {
  const _DepositsCard({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final paidCount = outing.depositsPaid.length;
    final total = outing.members.length;

    final segments = <Widget>[];
    for (final member in outing.members) {
      if (segments.isNotEmpty) {
        segments.add(const SizedBox(width: AppSpacing.xs));
      }
      segments.add(
        Expanded(
          child: Container(
            height: 8,
            decoration: BoxDecoration(
              color: outing.hasPaidDeposit(member.id)
                  ? scheme.primary
                  : scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg + 2,
          AppSpacing.lg,
          AppSpacing.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Deposits', style: context.text.titleMedium),
                ),
                Text(
                  '$paidCount of $total paid',
                  style: context.text.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md + 2),
            // The "x of y paid" text above says the same thing in words.
            ExcludeSemantics(child: Row(children: segments)),
            const SizedBox(height: AppSpacing.sm),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text:
                        '${outing.depositsCollected.formatNumber()} / '
                        '${outing.depositsTotal.formatNumber()}',
                    style: context.amountStyle(
                      15,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  TextSpan(
                    text:
                        ' EGP collected · '
                        '${outing.depositAmount.format()} each',
                  ),
                ],
              ),
              style: context.text.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final member in outing.members)
              _DepositRow(outing: outing, member: member),
          ],
        ),
      ),
    );
  }
}

class _DepositRow extends StatelessWidget {
  const _DepositRow({required this.outing, required this.member});

  final Outing outing;
  final Member member;

  @override
  Widget build(BuildContext context) {
    final app = context.appColors;
    final strong = context.text.bodyLarge?.copyWith(
      fontWeight: FontWeight.w600,
    );

    final Widget status = outing.hasPaidDeposit(member.id)
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.check, size: 20, color: app.success),
              const SizedBox(width: AppSpacing.sm),
              Text('Paid', style: strong?.copyWith(color: app.success)),
            ],
          )
        : Text(
            'Due · ${outing.depositAmount.format()}',
            style: strong?.copyWith(color: app.warning),
          );

    return MergeSemantics(
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        minTileHeight: 64,
        leading: PersonAvatar(name: member.name, colorIndex: member.colorIndex),
        title: Text(
          outing.displayName(member.id),
          style: context.text.bodyLarge?.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w400,
          ),
        ),
        trailing: status,
      ),
    );
  }
}

/// "Open the menu" and "Pay my deposit".
class _BottomBar extends ConsumerWidget {
  const _BottomBar({required this.outing});

  final Outing outing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasPaid = outing.hasPaidDeposit(outing.currentUserId);
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.button),
    );
    const buttonSize = Size.fromHeight(AppSizes.buttonHeight);
    // Less than the default 24 so "Open the menu" fits on one line.
    const buttonPadding = EdgeInsets.symmetric(horizontal: AppSpacing.md);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.colors.surface,
        border: Border(top: BorderSide(color: context.colors.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: buttonSize,
                    padding: buttonPadding,
                    shape: buttonShape,
                  ),
                  onPressed: () => _comingSoon(context, 'The menu'),
                  icon: const Icon(Icons.menu_book_outlined),
                  label: const Text('Open the menu'),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: buttonSize,
                    padding: buttonPadding,
                    shape: buttonShape,
                  ),
                  onPressed: hasPaid
                      ? null
                      : () {
                          ref.read(outingProvider.notifier).payMyDeposit();
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Deposit paid: '
                                  '${outing.depositAmount.format()}.',
                                ),
                              ),
                            );
                        },
                  child: Text(hasPaid ? 'Deposit paid' : 'Pay my deposit'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
