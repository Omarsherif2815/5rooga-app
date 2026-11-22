import 'package:flutter/material.dart';

import '../models/models.dart';
import '../theme/app_theme.dart';
import 'person_avatar.dart';

/// Small overlapping avatars of who's going, e.g. on cards. Shows up to
/// 4 people and a "+N" for the rest. Screen readers hear the names.
class AvatarStack extends StatelessWidget {
  const AvatarStack({
    super.key,
    required this.members,
    this.size = 28,
    this.ring,
  });

  final List<Member> members;
  final double size;

  /// The ring between avatars: the colour behind the stack (the card by
  /// default, the navy on a scoreboard).
  final Color? ring;

  @override
  Widget build(BuildContext context) {
    final shown = members.take(4).toList();
    final more = members.length - shown.length;
    final step = size * 0.7;
    final ring = this.ring ?? context.colors.surfaceContainerLowest;
    final names = members.map((m) => m.name).toList();
    final label = names.length <= 3
        ? names.join(', ')
        : '${names.take(2).join(', ')} and ${names.length - 2} more';

    return Semantics(
      label: label,
      excludeSemantics: true,
      child: SizedBox(
        height: size,
        width: step * (shown.length - 1) + size + (more > 0 ? step : 0),
        child: Stack(
          children: [
            for (var i = 0; i < shown.length; i++)
              PositionedDirectional(
                start: step * i,
                child: _Ring(
                  color: ring,
                  child: PersonAvatar(
                    name: shown[i].name,
                    colorIndex: shown[i].colorIndex,
                    size: size - 4,
                  ),
                ),
              ),
            if (more > 0)
              PositionedDirectional(
                start: step * shown.length,
                child: _Ring(
                  color: ring,
                  child: Container(
                    width: size - 4,
                    height: size - 4,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: context.matchDay.fill,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '+$more',
                      style: context.amountStyle(
                        size * .4,
                        color: context.matchDay.muted,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Ring extends StatelessWidget {
  const _Ring({required this.color, required this.child});

  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: child,
    );
  }
}
