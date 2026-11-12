import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../logic/money.dart';
import '../../router.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../providers/settings_provider.dart';
import '../../widgets/amount_text.dart';
import '../../widgets/person_avatar.dart';
import '../../widgets/split_bar.dart';
import '../../widgets/status_chip.dart';
import '../../widgets/ticket_card.dart';

/// TEMPORARY: shows the theme and shared widgets so they can be checked in
/// light and dark. Remove once the real screens exist.
class ThemePreviewScreen extends StatefulWidget {
  const ThemePreviewScreen({super.key});

  @override
  State<ThemePreviewScreen> createState() => _ThemePreviewScreenState();
}

class _ThemePreviewScreenState extends State<ThemePreviewScreen> {
  bool _switchOn = true;
  String _segment = 'online';

  @override
  Widget build(BuildContext context) {
    final isDark = context.theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Theme preview'),
        actions: [
          IconButton(
            tooltip: isDark ? 'Switch to light mode' : 'Switch to dark mode',
            icon: Icon(
              isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            ),
            onPressed: () => context.read<SettingsProvider>().toggle(
              context.theme.brightness,
            ),
          ),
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
          FilledButton.tonal(
            onPressed: () => Navigator.pushNamed(
              context,
              Routes.outing,
              arguments: 'friday-dinner',
            ),
            child: const Text('Open the outing screen'),
          ),
          const SizedBox(height: AppSpacing.sm),
          FilledButton.tonal(
            onPressed: () => Navigator.pushNamed(
              context,
              Routes.bill,
              arguments: 'friday-dinner',
            ),
            child: const Text('Open the bill screen'),
          ),
          _Section(
            title: 'Colours',
            child: _ColourGrid(isDark: isDark),
          ),
          _Section(title: 'Text styles', child: const _TextStyles()),
          _Section(
            title: 'Buttons and controls',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton(onPressed: () {}, child: const Text('Filled')),
                const SizedBox(height: AppSpacing.sm),
                FilledButton.tonal(
                  onPressed: () {},
                  child: const Text('Filled tonal'),
                ),
                const SizedBox(height: AppSpacing.sm),
                OutlinedButton(onPressed: () {}, child: const Text('Outlined')),
                const SizedBox(height: AppSpacing.sm),
                TextButton(onPressed: () {}, child: const Text('Text button')),
                const SizedBox(height: AppSpacing.sm),
                const FilledButton(onPressed: null, child: Text('Disabled')),
                const SizedBox(height: AppSpacing.md),
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: 'online',
                      label: Text('Online'),
                      icon: Icon(Icons.credit_card_outlined),
                    ),
                    ButtonSegment(
                      value: 'cash',
                      label: Text('Cash'),
                      icon: Icon(Icons.payments_outlined),
                    ),
                  ],
                  selected: {_segment},
                  onSelectionChanged: (value) =>
                      setState(() => _segment = value.first),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('A switch'),
                  subtitle: Text(_switchOn ? 'On' : 'Off'),
                  value: _switchOn,
                  onChanged: (value) => setState(() => _switchOn = value),
                ),
              ],
            ),
          ),
          _Section(title: 'Shared widgets', child: const _SharedWidgets()),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title.toUpperCase(), style: context.text.labelSmall),
          const SizedBox(height: AppSpacing.sm),
          child,
        ],
      ),
    );
  }
}

class _ColourGrid extends StatelessWidget {
  const _ColourGrid({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final s = context.colors;
    final a = context.appColors;
    final swatches = <(String, Color, Color)>[
      ('primary', s.primary, s.onPrimary),
      ('primaryContainer', s.primaryContainer, s.onPrimaryContainer),
      ('surface', s.surface, s.onSurface),
      ('surfaceContainer', s.surfaceContainer, s.onSurfaceVariant),
      ('outline', s.outline, s.surface),
      ('outlineVariant', s.outlineVariant, s.onSurface),
      ('error', s.error, s.onError),
      ('success', a.successContainer, a.onSuccessContainer),
      ('warning', a.warningContainer, a.onWarningContainer),
      ('brass', a.brassContainer, a.onBrassContainer),
      ('pointsCard', a.pointsCard, a.onPointsCard),
      ('person1', a.person1, a.onPerson1),
      ('person2', a.person2, a.onPerson2),
      ('person3', a.person3, a.onPerson3),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(isDark ? 'Dark' : 'Light', style: context.text.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final (name, background, foreground) in swatches)
                  Container(
                    width: 148,
                    height: 48,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                    ),
                    alignment: Alignment.centerLeft,
                    decoration: BoxDecoration(
                      color: background,
                      borderRadius: BorderRadius.circular(AppRadius.small),
                      border: Border.all(color: s.outlineVariant),
                    ),
                    child: Text(
                      name,
                      style: context.text.bodySmall?.copyWith(
                        color: foreground,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Text colours: warning, success',
              style: context.text.bodySmall,
            ),
            Row(
              children: [
                Text(
                  'Not paid',
                  style: context.text.bodyLarge?.copyWith(color: a.warning),
                ),
                const SizedBox(width: AppSpacing.lg),
                Text(
                  'Paid online',
                  style: context.text.bodyLarge?.copyWith(color: a.success),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TextStyles extends StatelessWidget {
  const _TextStyles();

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Page heading 24', style: t.headlineSmall),
            Text('App bar title 18', style: t.titleLarge),
            Text('Section title 16', style: t.titleMedium),
            Text('Body 15 / 500', style: t.bodyLarge),
            Text('Body 15 / 400', style: t.bodyMedium),
            Text('Secondary 13', style: t.bodySmall),
            Text('Overline 12'.toUpperCase(), style: t.labelSmall),
            Text('Nav label 12', style: t.labelMedium),
            const SizedBox(height: AppSpacing.sm),
            AmountText(
              const Money.egp(2333),
              size: 34,
              color: context.colors.primary,
            ),
            const AmountText(Money.egp(240), size: 44),
            const AmountText(Money.egp(-400)),
          ],
        ),
      ),
    );
  }
}

class _SharedWidgets extends StatelessWidget {
  const _SharedWidgets();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TicketCard(
          first: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'TicketCard'.toUpperCase(),
                    style: context.text.labelSmall,
                  ),
                ),
                AmountText(
                  const Money.egp(2333),
                  size: 24,
                  color: context.colors.primary,
                ),
              ],
            ),
          ),
          second: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Text(
              'Two background-coloured circles and a dashed line.',
              style: context.text.bodySmall,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.cardGap),
        TicketCard.sideways(
          first: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Bowling night', style: context.text.titleMedium),
                Text('Strike Alley Maadi', style: context.text.bodySmall),
              ],
            ),
          ),
          second: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Center(
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(64, AppSizes.minTouchTarget),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.control),
                  ),
                ),
                onPressed: () {},
                child: const Text('Join'),
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.cardGap),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('SplitBar', style: context.text.titleMedium),
                const SizedBox(height: AppSpacing.sm),
                const SplitBar(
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
                      label: 'Omar',
                      amount: Money.zero,
                      colorIndex: 3,
                    ),
                    SplitBarSegment(
                      label: 'Ali',
                      amount: Money.egp(908),
                      colorIndex: 2,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                Text('StatusChip', style: context.text.titleMedium),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    for (final status in ChipStatus.values) StatusChip(status),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                Text('PersonAvatar', style: context.text.titleMedium),
                const SizedBox(height: AppSpacing.sm),
                const Wrap(
                  spacing: AppSpacing.sm,
                  children: [
                    PersonAvatar(name: 'Youssef', colorIndex: 0),
                    PersonAvatar(name: 'Sara', colorIndex: 1),
                    PersonAvatar(name: 'Ali', colorIndex: 2),
                    PersonAvatar(name: 'Mariam', colorIndex: 3),
                    PersonAvatar.icon(icon: Icons.card_giftcard_outlined),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                Text('AmountText', style: context.text.titleMedium),
                const SizedBox(height: AppSpacing.sm),
                const AmountText(Money.egp(780)),
                const AmountText(Money.egp(2333), size: 20),
                AmountText(
                  const Money.egp(-400),
                  color: context.appColors.success,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
