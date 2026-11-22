import 'package:flutter/material.dart';

import '../models/models.dart';

/// An icon for each kind of place.
IconData venueIcon(VenueKind kind) => switch (kind) {
  VenueKind.restaurant => Icons.restaurant,
  VenueKind.cafe => Icons.local_cafe_outlined,
  VenueKind.padel => Icons.sports_tennis,
  VenueKind.bowling => Icons.sports_score,
  VenueKind.escapeRoom => Icons.lock_outline,
};
