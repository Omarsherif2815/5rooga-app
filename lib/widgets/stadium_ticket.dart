import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'dashed_line.dart';

/// One of the three fields on a [StadiumTicket], e.g. ("Table", "T7").
class TicketField {
  const TicketField(this.label, this.value);

  final String label;
  final String value;
}

/// The stadium ticket, the design's fourth signature: a coloured strip, the
/// title, three fields (TABLE · ADMIT · KICK-OFF), and a perforated stub with
/// notches and a decorative barcode. Used for invites, bookings and the
/// paid stub.
///
/// [scoreboard] is the navy ticket with an amber strip (a booked outing);
/// otherwise it is a card with a green strip (an invite).
class StadiumTicket extends StatelessWidget {
  const StadiumTicket({
    super.key,
    required this.stripStart,
    this.stripEnd,
    required this.title,
    required this.fields,
    required this.stubLabel,
    required this.stubValue,
    this.scoreboard = false,
    this.onTap,
  });

  /// Strip text on the start side, e.g. "Invite · Mariam".
  final String stripStart;

  /// Strip text on the end side, e.g. "Pay at venue".
  final String? stripEnd;
  final String title;

  /// Usually three fields.
  final List<TicketField> fields;

  /// Stub text above the big value, e.g. the weekday "Sat".
  final String stubLabel;

  /// The big stub value, e.g. the day "14".
  final String stubValue;
  final bool scoreboard;
  final VoidCallback? onTap;

  static const _stubWidth = 92.0;
  static const _notch = 22.0;

  @override
  Widget build(BuildContext context) {
    final md = context.matchDay;
    final scheme = context.colors;
    final background = scoreboard
        ? md.scoreboard
        : scheme.surfaceContainerLowest;
    final foreground = scoreboard ? md.onScoreboard : scheme.onSurface;
    final muted = scoreboard ? md.scoreboardMuted : md.muted;
    final stripColor = scoreboard ? md.amber : scheme.primary;
    final onStrip = scoreboard ? MatchDayColors.ink : scheme.onPrimary;
    final perforation = scoreboard
        ? md.onScoreboard.withValues(alpha: .3)
        : (Theme.of(context).brightness == Brightness.dark
              ? const Color(0xFF4A5662)
              : const Color(0xFFD3CEC4));
    final stripStyle = context
        .amountStyle(12, color: onStrip, weight: FontWeight.w600)
        .copyWith(letterSpacing: 12 * .14);
    final stripEnd = this.stripEnd;
    final notchColor = Theme.of(context).scaffoldBackgroundColor;

    final ticket = Container(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scoreboard ? md.scoreboard : md.line),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: stripColor,
                      borderRadius: const BorderRadiusDirectional.only(
                        topStart: Radius.circular(15),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            stripStart.toUpperCase(),
                            semanticsLabel: stripStart,
                            style: stripStyle,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (stripEnd != null)
                          Text(
                            stripEnd.toUpperCase(),
                            semanticsLabel: stripEnd,
                            style: stripStyle,
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title.toUpperCase(),
                          semanticsLabel: title,
                          style: context
                              .amountStyle(30, color: foreground)
                              .copyWith(height: 1),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (var i = 0; i < fields.length; i++) ...[
                              if (i > 0) const SizedBox(width: 6),
                              Expanded(
                                child: _Field(
                                  field: fields[i],
                                  color: foreground,
                                  muted: muted,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            // Room for the perforation, drawn on top in the Stack below
            // (a dashed line can't take part in IntrinsicHeight).
            const SizedBox(width: 2),
            SizedBox(
              width: _stubWidth - 2,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 12,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      stubLabel.toUpperCase(),
                      semanticsLabel: stubLabel,
                      style: context.overline(color: muted),
                    ),
                    Text(
                      stubValue,
                      style: context
                          .amountStyle(
                            38,
                            color: scoreboard ? md.amber : foreground,
                          )
                          .copyWith(height: 1),
                    ),
                    ExcludeSemantics(child: _Barcode(color: foreground)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );

    final onTap = this.onTap;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        onTap == null
            ? ticket
            : Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(16),
                  child: ticket,
                ),
              ),
        // The perforation between the ticket and the stub.
        PositionedDirectional(
          end: _stubWidth - 2,
          top: _notch / 2,
          bottom: _notch / 2,
          width: 2,
          child: DashedLine(color: perforation, vertical: true, thickness: 2),
        ),
        // The two notches where the stub tears off.
        for (final atTop in [true, false])
          PositionedDirectional(
            end: _stubWidth - _notch / 2,
            top: atTop ? -_notch / 2 - 1 : null,
            bottom: atTop ? null : -_notch / 2 - 1,
            child: Container(
              width: _notch,
              height: _notch,
              decoration: BoxDecoration(
                color: notchColor,
                shape: BoxShape.circle,
              ),
            ),
          ),
      ],
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({required this.field, required this.color, required this.muted});

  final TicketField field;
  final Color color;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          field.label.toUpperCase(),
          semanticsLabel: field.label,
          style: context.overline(color: muted),
        ),
        // A long value ("Strike Alley") shrinks to fit instead of being cut.
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            field.value.toUpperCase(),
            semanticsLabel: field.value,
            maxLines: 1,
            style: context.amountStyle(20, color: color).copyWith(height: 1.05),
          ),
        ),
      ],
    );
  }
}

/// A decorative barcode, 52 × 46: a repeating pattern of thin and thick
/// bars.
class _Barcode extends StatelessWidget {
  const _Barcode({required this.color});

  final Color color;

  // Bar and gap widths of one repeat, in dp.
  static const _pattern = [2.0, 2.0, 1.0, 3.0, 3.0, 2.0];

  @override
  Widget build(BuildContext context) {
    final bars = <Widget>[];
    var x = 0.0;
    var i = 0;
    while (x < 52) {
      final width = _pattern[i % _pattern.length];
      final isBar = i.isEven;
      final w = (x + width > 52) ? 52 - x : width;
      bars.add(
        SizedBox(
          width: w,
          child: isBar ? ColoredBox(color: color.withValues(alpha: .85)) : null,
        ),
      );
      x += w;
      i++;
    }
    return SizedBox(
      width: 52,
      height: 46,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: bars,
      ),
    );
  }
}
