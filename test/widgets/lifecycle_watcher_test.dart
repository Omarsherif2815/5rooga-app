import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:rooga/providers/auth_provider.dart';
import 'package:rooga/providers/notifications_provider.dart';
import 'package:rooga/providers/outings_provider.dart';
import 'package:rooga/providers/venues_provider.dart';
import 'package:rooga/services/outings_api.dart';
import 'package:rooga/widgets/lifecycle_watcher.dart';

import '../providers/outings_live_test.dart'
    show FakeOutingsApi, seeded, session, voteJson;

/// Records the token refresh.
class _Auth extends AuthProvider {
  _Auth(this.log) : super.demo();

  final List<String> log;

  @override
  Future<bool> refreshIfNeeded({bool force = false}) async {
    log.add('refresh token');
    return true;
  }
}

/// Records pausing and resuming (and still does them).
class _Outings extends OutingsProvider {
  _Outings(this.log, [OutingsApi? api]) : super(null, api);

  final List<String> log;

  @override
  void pauseLive() {
    log.add('pause');
    super.pauseLive();
  }

  @override
  void resumeLive() {
    log.add('resume');
    super.resumeLive();
  }
}

/// Records the venues refresh.
class _Venues extends VenuesProvider {
  _Venues(this.log);

  final List<String> log;

  @override
  Future<void> refreshIfStale({
    Duration maxAge = const Duration(minutes: 10),
  }) async {
    log.add('venues');
  }
}

/// Records the Inbox updates reload.
class _Notifications extends NotificationsProvider {
  _Notifications(this.log);

  final List<String> log;

  @override
  Future<void> load() async => log.add('updates');
}

Future<void> pumpWatcher(
  WidgetTester tester, {
  required List<String> log,
  required OutingsProvider outings,
}) async {
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>(create: (_) => _Auth(log)),
        ChangeNotifierProvider<OutingsProvider>.value(value: outings),
        ChangeNotifierProvider<VenuesProvider>(create: (_) => _Venues(log)),
        ChangeNotifierProvider<NotificationsProvider>(
          create: (_) => _Notifications(log),
        ),
      ],
      child: const LifecycleWatcher(
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(),
        ),
      ),
    ),
  );
}

/// The phone goes to the background, as Android and iOS report it.
void toBackground(WidgetTester tester) {
  for (final state in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}

/// The phone comes back to the front.
void toFront(WidgetTester tester) {
  for (final state in [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}

Future<void> settleLive(WidgetTester tester) async {
  // Zero-length timers too (the fake database answers after one).
  for (var i = 0; i < 10; i++) {
    await tester.pump(Duration.zero);
  }
}

void main() {
  testWidgets('paused closes the streams; resumed refreshes, then reopens', (
    tester,
  ) async {
    final log = <String>[];
    final outings = _Outings(log);
    addTearDown(outings.dispose);
    await pumpWatcher(tester, log: log, outings: outings);

    toBackground(tester);
    expect(log, ['pause']);

    toFront(tester);
    await tester.pump();
    expect(log, ['pause', 'refresh token', 'resume', 'updates', 'venues']);
  });

  testWidgets('resumed without a pause (e.g. a system dialog) does nothing', (
    tester,
  ) async {
    final log = <String>[];
    final outings = _Outings(log);
    addTearDown(outings.dispose);
    await pumpWatcher(tester, log: log, outings: outings);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(log, isEmpty);
  });

  testWidgets('live: changes made while away arrive after resuming', (
    tester,
  ) async {
    final db = seeded('-N1', voteJson());
    final log = <String>[];
    final outings = _Outings(log, FakeOutingsApi(db))
      ..useSession(session('youssef'));
    addTearDown(outings.dispose);
    await pumpWatcher(tester, log: log, outings: outings);
    await settleLive(tester);
    expect(outings.byId('-N1').name, 'Friday dinner');

    toBackground(tester);
    db.apply({'outings/-N1/name': 'Changed while away'});
    await settleLive(tester);
    expect(
      outings.byId('-N1').name,
      'Friday dinner',
      reason: 'no stream while paused',
    );

    toFront(tester);
    await settleLive(tester);
    expect(outings.byId('-N1').name, 'Changed while away');
    expect(log, ['pause', 'refresh token', 'resume', 'updates', 'venues']);
  });
}
