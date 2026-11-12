import 'package:flutter/material.dart';

import '../models/models.dart';
import '../theme/app_theme.dart';
import 'person_avatar.dart';

/// Small overlapping avatars of who's going, e.g. on cards. Shows up to
/// [max] people and a "+N" for the rest. Screen readers hear the names.
class AvatarStack extends StatelessWidget {
  const AvatarStack({
    super.key,
    required this.members,
    this.size = 28,
    this.max = 4,
  });

  final List<Member> members;
  final double size;
  final int max;

  @override
  Widget build(BuildContext context) {
    final shown = members.take(max).toList();
    final more = members.length - shown.length;
    final step = size * 0.7;
    final ring = context.colors.surface;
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
              Positioned(
                left: step * i,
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
              Positioned(
                left: step * shown.length,
                child: _Ring(
                  color: ring,
                  child: Container(
                    width: size - 4,
                    height: size - 4,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: context.colors.surfaceContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '+$more',
                      style: context.text.labelMedium?.copyWith(
                        color: context.colors.onSurfaceVariant,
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
