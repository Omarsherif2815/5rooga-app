import 'package:flutter/material.dart';

import '../../logic/money.dart';
import '../../router.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/amount_text.dart';
import '../../widgets/split_bar.dart';
import '../../widgets/ticket_card.dart';

/// The first screen: what 5rooga does, and how you want to use it.
///
/// There is no real sign-in yet (Firebase Auth comes later), so the two
/// buttons go straight in as the demo member or the demo venue.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screen,
            AppSpacing.xl,
            AppSpacing.screen,
            AppSpacing.xl,
          ),
          children: [
            Text(
              '5rooga',
              style: context.text.displaySmall?.copyWith(
                color: context.colors.primary,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Go out together. Order in the app, and the bill splits '
              'itself, exact to the pound.',
              style: context.text.bodyLarge?.copyWith(
                fontWeight: FontWeight.w400,
                color: context.colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            const _ExampleTicket(),
            const SizedBox(height: AppSpacing.xl),
            Text('How will you use 5rooga?', style: context.text.titleMedium),
            const SizedBox(height: AppSpacing.md),
            _Choice(
              icon: Icons.groups_outlined,
              title: 'I\'m going out with friends',
              subtitle: 'Plan outings, vote, order and split the bill',
              primary: true,
              onTap: () => Navigator.pushReplacementNamed(context, Routes.home),
            ),
            const SizedBox(height: AppSpacing.md),
            _Choice(
              icon: Icons.storefront_outlined,
              title: 'I manage a venue',
              subtitle: 'See bookings, confirm cash and edit your menu',
              onTap: () =>
                  Navigator.pushReplacementNamed(context, Routes.manage),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Demo version: you enter as Youssef or as Café Nile. Sign-in '
              'with your phone number comes later.',
              style: context.text.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// A small example of a split bill, cut like a ticket.
class _ExampleTicket extends StatelessWidget {
  const _ExampleTicket();

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: TicketCard(
        first: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.sm,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Left to pay'.toUpperCase(), style: context.text.labelSmall),
              const SizedBox(height: AppSpacing.xs),
              AmountText(
                const Money.egp(2333),
                size: 28,
                color: context.colors.primary,
              ),
            ],
          ),
        ),
        second: const Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.xs,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: SplitBar(
            segments: [
              SplitBarSegment(
                label: 'You',
                amount: Money.egp(780),
                colorIndex: 0,
              ),
              SplitBarSegment(
                label: 'Sara',
                amount: Money.egp(645),
                colorIndex: 1,
              ),
              SplitBarSegment(
                label: 'Ali',
                amount: Money.egp(908),
                colorIndex: 2,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.primary = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final background = primary ? scheme.primary : scheme.surface;
    final foreground = primary ? scheme.onPrimary : scheme.onSurface;
    final secondary = primary ? scheme.onPrimary : scheme.onSurfaceVariant;

    return Material(
      color: background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: primary ? BorderSide.none : BorderSide(color: scheme.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
            children: [
              Icon(icon, color: foreground),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: context.text.titleMedium?.copyWith(
                        color: foreground,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: context.text.bodySmall?.copyWith(color: secondary),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: foreground),
            ],
          ),
        ),
      ),
    );
  }
}
