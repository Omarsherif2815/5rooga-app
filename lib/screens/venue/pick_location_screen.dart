import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../providers/venues_provider.dart';

/// The manager taps the map (OpenStreetMap) to put the venue's pin, then
/// saves. Opened from the venue settings with the venue id as argument.
class PickLocationScreen extends StatefulWidget {
  const PickLocationScreen({super.key});

  @override
  State<PickLocationScreen> createState() => _PickLocationScreenState();
}

class _PickLocationScreenState extends State<PickLocationScreen> {
  /// Cairo, when the venue has no location yet.
  static const _cairo = LatLng(30.0444, 31.2357);

  LatLng? _pin;

  @override
  Widget build(BuildContext context) {
    final venueId = ModalRoute.of(context)!.settings.arguments as String;
    final venues = context.watch<VenuesProvider>();
    final venue = venues.tryById(venueId);
    final lat = venue?.lat;
    final lng = venue?.lng;
    final saved = lat != null && lng != null ? LatLng(lat, lng) : null;
    final pin = _pin ?? saved;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Choose on map')),
      body: Stack(
        children: [
          FlutterMap(
            options: MapOptions(
              initialCenter: pin ?? _cairo,
              initialZoom: 15,
              onTap: (_, point) => setState(() => _pin = point),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.example.rooga',
              ),
              if (pin != null)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: pin,
                      width: 48,
                      height: 48,
                      alignment: Alignment.topCenter,
                      child: Icon(
                        Icons.location_on,
                        size: 48,
                        color: scheme.error,
                        semanticLabel: 'Venue pin',
                      ),
                    ),
                  ],
                ),
              SimpleAttributionLayer(
                builder: (_) => const Text('© OpenStreetMap contributors'),
              ),
            ],
          ),
          Positioned(
            left: 16,
            right: 16,
            top: 16,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  pin == null
                      ? 'Tap the map where your venue is.'
                      : 'Pin at ${pin.latitude.toStringAsFixed(4)}, '
                            '${pin.longitude.toStringAsFixed(4)}. Tap to move it.',
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
            onPressed: _pin == null
                ? null
                : () {
                    final p = _pin!;
                    final ok = venues.setLocationAt(
                      venueId,
                      p.latitude,
                      p.longitude,
                    );
                    Navigator.pop(context, ok);
                  },
            child: const Text('Save location'),
          ),
        ),
      ),
    );
  }
}
