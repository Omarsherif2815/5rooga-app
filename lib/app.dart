import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'providers/outings_provider.dart';
import 'providers/payments_provider.dart';
import 'providers/settings_provider.dart';
import 'providers/user_provider.dart';
import 'providers/venues_provider.dart';
import 'router.dart';
import 'theme/app_theme.dart';

/// Every provider the app uses, created once above MaterialApp.
///
/// Tests can pass their own instances (e.g. with changed data) or a fixed
/// [clock].
class AppProviders extends StatelessWidget {
  const AppProviders({
    super.key,
    required this.child,
    this.settings,
    this.user,
    this.outings,
    this.venues,
    this.clock = const Clock(),
  });

  final Widget child;
  final SettingsProvider? settings;
  final UserProvider? user;
  final OutingsProvider? outings;
  final VenuesProvider? venues;
  final Clock clock;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => settings ?? SettingsProvider()),
        ChangeNotifierProvider(create: (_) => user ?? UserProvider()),
        ChangeNotifierProvider(create: (_) => outings ?? OutingsProvider()),
        ChangeNotifierProvider(create: (_) => venues ?? VenuesProvider()),
        // Payments use the outings and the user's points.
        ChangeNotifierProxyProvider2<
          OutingsProvider,
          UserProvider,
          PaymentsProvider
        >(
          create: (context) => PaymentsProvider(
            outings: context.read<OutingsProvider>(),
            user: context.read<UserProvider>(),
          ),
          update: (context, outings, user, previous) =>
              previous ?? PaymentsProvider(outings: outings, user: user),
        ),
        Provider<Clock>.value(value: clock),
      ],
      child: child,
    );
  }
}

class RoogaApp extends StatelessWidget {
  const RoogaApp({super.key, this.initialRoute = Routes.auth});

  final String initialRoute;

  @override
  Widget build(BuildContext context) {
    return AppProviders(
      child: Builder(
        builder: (context) => MaterialApp(
          title: '5rooga',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: context.watch<SettingsProvider>().themeMode,
          initialRoute: initialRoute,
          onGenerateRoute: onGenerateRoute,
        ),
      ),
    );
  }
}
