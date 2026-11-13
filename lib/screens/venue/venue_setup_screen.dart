import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/auth_provider.dart';
import '../../providers/venues_provider.dart';
import '../../router.dart';
import '../../services/db_api.dart';
import '../../services/push_id.dart';
import '../../services/services.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../widgets/venue_icon.dart';

/// Where a venue manager without a venue lands (`/manage/setup`).
///
/// It lists the venues that have no manager yet ("Claim Café Nile"), and
/// has a short form for a venue that isn't listed ("My venue isn't
/// listed"). Either way the manager then goes to `/manage`. Each venue has
/// one manager, and the first to claim it gets it.
class VenueSetupScreen extends StatefulWidget {
  const VenueSetupScreen({super.key});

  static const maxName = 60;
  static const maxArea = 40;

  @override
  State<VenueSetupScreen> createState() => _VenueSetupScreenState();
}

class _VenueSetupScreenState extends State<VenueSetupScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _area = TextEditingController();
  var _kind = VenueKind.restaurant;

  /// Ids of the venues that already have a manager; null while loading.
  Set<String>? _claimed;
  String? _claimsError;
  bool _creating = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadClaims();
  }

  @override
  void dispose() {
    _name.dispose();
    _area.dispose();
    super.dispose();
  }

  /// Reads `venueManagers`. Without a database (the demo) nothing is
  /// claimed.
  Future<void> _loadClaims() async {
    final api = context.read<Services>().venues;
    if (api == null) {
      _claimed = const {};
      return;
    }
    try {
      final claimed = await api.fetchClaims();
      if (mounted) setState(() => _claimed = claimed);
    } on Exception catch (e) {
      if (!mounted) return;
      setState(
        () => _claimsError = e is http.ClientException
            ? 'No internet connection.'
            : "Couldn't load the venues. Try again.",
      );
    }
  }

  /// Loads the claims again (Retry, or after a refused claim).
  void _reloadClaims() {
    setState(() {
      _claimed = null;
      _claimsError = null;
    });
    _loadClaims();
  }

  Future<void> _claim(Venue venue) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Claim ${venue.name}?'),
        content: const Text(
          'You become its manager: you see its bookings and edit its menu. '
          'Each venue has one manager, and your account runs one venue.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Claim ${venue.name}'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    final auth = context.read<AuthProvider>();
    await _link(
      () => auth.claimVenue(venue.id),
      refused: '${venue.name} already has a manager.',
    );
  }

  Future<void> _create() async {
    if (!_form.currentState!.validate()) return;
    final venue = Venue(
      id: newPushId(),
      name: _name.text.trim(),
      area: _area.text.trim(),
      kind: _kind,
    );
    final auth = context.read<AuthProvider>();
    final venues = context.read<VenuesProvider>();
    await _link(() async {
      if (await auth.createVenue(venue)) venues.addVenue(venue);
    }, refused: "This account can't add a venue.");
  }

  /// Runs [write], then opens the venue's pages. On an error shows a
  /// SnackBar ([refused] when the rules said no) and stays.
  ///
  /// The account may turn out to run a venue already (an earlier claim
  /// landed but its answer was lost): AuthProvider then links that one, and
  /// it opens the same way.
  Future<void> _link(
    Future<void> Function() write, {
    required String refused,
  }) async {
    final auth = context.read<AuthProvider>();
    final venues = context.read<VenuesProvider>();
    setState(() => _busy = true);
    try {
      await write();
      if (!mounted) return;
      final venueId = auth.session?.venueId;
      if (venueId != null && venues.tryById(venueId) == null) {
        // Linked to a venue this list doesn't have yet: read them again.
        venues.load();
      }
      Navigator.of(context)
          .pushNamedAndRemoveUntil(Routes.manage, (_) => false);
      return;
    } on DbException catch (e) {
      final isRefused = e.statusCode == 401 || e.statusCode == 403;
      // No profile behind the account: the app moves to the name and role
      // step by itself (SessionRedirect), so there is nothing to say here.
      if (!(isRefused && auth.needsProfile)) {
        _showError(isRefused ? refused : 'Something went wrong. Try again.');
      }
      // Someone may have claimed a venue meanwhile: show the list as it is.
      if (isRefused && mounted) _reloadClaims();
    } on http.ClientException {
      _showError('No internet connection.');
    } on Exception {
      _showError('Something went wrong. Try again.');
    }
    if (mounted) setState(() => _busy = false);
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String? _validateName(String? value) {
    final name = value?.trim() ?? '';
    if (name.isEmpty) return "Enter your venue's name.";
    if (name.length > VenueSetupScreen.maxName) {
      return 'Use at most ${VenueSetupScreen.maxName} characters.';
    }
    return null;
  }

  String? _validateArea(String? value) {
    final area = value?.trim() ?? '';
    if (area.isEmpty) return 'Enter the area, e.g. Zamalek.';
    if (area.length > VenueSetupScreen.maxArea) {
      return 'Use at most ${VenueSetupScreen.maxArea} characters.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Your venue')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          AppSpacing.sm,
          AppSpacing.screen,
          AppSpacing.xl,
        ),
        children: [
          const _Intro(),
          const SizedBox(height: AppSpacing.xl),
          if (_creating) ..._createForm(context) else ..._venueList(context),
          const SizedBox(height: AppSpacing.xl),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(AppSizes.buttonHeight),
            ),
            onPressed: _busy ? null : () => signOutAndLeave(context),
            icon: const Icon(Icons.logout),
            label: const Text('Sign out'),
          ),
        ],
      ),
    );
  }

  List<Widget> _venueList(BuildContext context) {
    final venues = context.watch<VenuesProvider>();
    final claimed = _claimed;
    final open = [
      for (final v in venues.venues)
        if (claimed != null && !claimed.contains(v.id)) v,
    ];

    final Widget content;
    final error =
        _claimsError ??
        (venues.loadError != null && !venues.loading
            ? "Couldn't load the venues. Check your connection."
            : null);
    if (error != null) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(error, style: context.text.bodyMedium),
          const SizedBox(height: AppSpacing.sm),
          FilledButton.tonal(
            onPressed: () {
              if (venues.loadError != null) venues.load();
              if (_claimsError != null) _reloadClaims();
            },
            child: const Text('Retry'),
          ),
        ],
      );
    } else if (claimed == null || venues.loading || !venues.loaded) {
      content = const Padding(
        padding: EdgeInsets.all(AppSpacing.xl),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (open.isEmpty) {
      content = Text(
        venues.venues.isEmpty
            ? 'No venues are listed yet. Add yours below.'
            : 'Every listed venue already has a manager.',
        style: context.text.bodyMedium,
      );
    } else {
      content = Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (final (i, venue) in open.indexed) ...[
              if (i > 0) const Divider(),
              ListTile(
                enabled: !_busy,
                leading: Icon(venueIcon(venue.kind)),
                title: Text(venue.name),
                subtitle: Text('${venue.kind.label} · ${venue.area}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _claim(venue),
              ),
            ],
          ],
        ),
      );
    }

    return [
      Text('Venues without a manager', style: context.text.titleMedium),
      const SizedBox(height: AppSpacing.sm),
      content,
      const SizedBox(height: AppSpacing.lg),
      FilledButton.tonalIcon(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(AppSizes.buttonHeight),
        ),
        onPressed: _busy ? null : () => setState(() => _creating = true),
        icon: const Icon(Icons.add_business_outlined),
        label: const Text("My venue isn't listed"),
      ),
    ];
  }

  List<Widget> _createForm(BuildContext context) {
    return [
      Text('Add your venue', style: context.text.titleMedium),
      const SizedBox(height: AppSpacing.sm),
      Form(
        key: _form,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  key: const Key('venueName'),
                  controller: _name,
                  enabled: !_busy,
                  decoration: const InputDecoration(labelText: 'Venue name'),
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  validator: _validateName,
                ),
                const SizedBox(height: AppSpacing.lg),
                TextFormField(
                  key: const Key('venueArea'),
                  controller: _area,
                  enabled: !_busy,
                  decoration: const InputDecoration(
                    labelText: 'Area',
                    hintText: 'e.g. Zamalek',
                  ),
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.done,
                  validator: _validateArea,
                ),
                const SizedBox(height: AppSpacing.lg),
                Text('Kind of place', style: context.text.titleSmall),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    for (final kind in VenueKind.values)
                      FilterChip(
                        label: Text(kind.label),
                        selected: _kind == kind,
                        onSelected: _busy
                            ? null
                            : (_) => setState(() => _kind = kind),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      const SizedBox(height: AppSpacing.xs),
      Text(
        'You can add the menu and the deposit after this.',
        style: context.text.bodySmall,
      ),
      const SizedBox(height: AppSpacing.xl),
      SizedBox(
        width: double.infinity,
        height: AppSizes.buttonHeight,
        child: FilledButton(
          onPressed: _busy ? null : _create,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_busy) ...[
                SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
              ],
              Flexible(child: Text(_busy ? 'Adding…' : 'Add venue')),
            ],
          ),
        ),
      ),
      const SizedBox(height: AppSpacing.sm),
      TextButton(
        style: TextButton.styleFrom(
          minimumSize: const Size.fromHeight(AppSizes.minTouchTarget),
        ),
        onPressed: _busy ? null : () => setState(() => _creating = false),
        child: const Text('Back to the list'),
      ),
    ];
  }
}

/// "No venue linked yet" and what to do about it.
class _Intro extends StatelessWidget {
  const _Intro();

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Row(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: context.colors.primaryContainer,
              foregroundColor: context.colors.onPrimaryContainer,
              child: const Icon(Icons.storefront_outlined),
            ),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('No venue linked yet', style: context.text.titleMedium),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Claim your venue from the list, or add it if it is not '
                    'there. Then you see its bookings and edit its menu.',
                    style: context.text.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
