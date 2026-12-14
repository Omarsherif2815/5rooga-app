import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'providers/auth_provider.dart';
import 'providers/notifications_provider.dart';
import 'providers/outings_provider.dart';
import 'providers/payments_provider.dart';
import 'providers/theme_mode_provider.dart';
import 'providers/user_provider.dart';
import 'providers/venues_provider.dart';
import 'router.dart';
import 'services/services.dart';
import 'theme/app_theme.dart';
import 'widgets/error_snack_listener.dart';
import 'widgets/lifecycle_watcher.dart';

/// Every provider the app uses, created once above MaterialApp.
///
/// [services] are the real backends `.env` allows (none by default, so the
/// app and widget tests run on fake data). [auth] says who is signed in; by
/// default it is [AuthProvider.demo] (always Youssef). Tests can pass their
/// own instances (e.g. with changed data) or a fixed [clock].
///
/// The providers that hold someone's data follow the session through a
/// proxy: when the user signs in or out they load or clear (in a microtask,
/// never during a build). The user, venues, outings and the Notifications
/// updates do so.
class AppProviders extends StatelessWidget {
  const AppProviders({
    super.key,
    required this.child,
    this.services = const Services.demo(),
    this.auth,
    this.user,
    this.outings,
    this.venues,
    this.notifications,
    this.themeMode,
    this.clock = const Clock(),
  });

  final Widget child;
  final Services services;
  final AuthProvider? auth;
  final UserProvider? user;
  final OutingsProvider? outings;
  final VenuesProvider? venues;
  final NotificationsProvider? notifications;
  final ThemeModeProvider? themeMode;
  final Clock clock;

  @override
  Widget build(BuildContext context) {
    final auth = this.auth;
    return MultiProvider(
      providers: [
        Provider<Services>.value(value: services),
        // main() owns the real AuthProvider (it restores the session before
        // the first frame), so it is passed in, not created here.
        if (auth != null)
          ChangeNotifierProvider<AuthProvider>.value(value: auth)
        else
          ChangeNotifierProvider<AuthProvider>(
            create: (_) => AuthProvider.demo(clock: clock),
          ),
        // The user's profile, points and friends; demo (no users service, or
        // no sign-in set up) is always Youssef.
        ChangeNotifierProxyProvider<AuthProvider, UserProvider>(
          create: (_) =>
              user ??
              (services.isDemo
                  ? UserProvider()
                  : UserProvider(
                      services.users,
                      services.cloudinary,
                      services.backend,
                    )),
          update: (_, auth, previous) => previous!..useSession(auth.session),
        ),
        // Outings follow the session too (live: streamed from the
        // database); the user is the organizer of the outings they create.
        // Live, cart drafts are kept in the Hive cache.
        ChangeNotifierProxyProvider2<
          AuthProvider,
          UserProvider,
          OutingsProvider
        >(
          create: (_) =>
              outings ??
              (services.isDemo || services.outings == null
                  ? OutingsProvider()
                  : OutingsProvider(
                      null,
                      services.outings,
                      services.cache,
                      services.backend,
                    )),
          update: (_, auth, user, previous) =>
              previous!..useSession(auth.session, me: user.user.asMember),
        ),
        // The venues need a signed-in user to read (the rules), so the demo
        // keeps the fake venues even when a database is set up.
        ChangeNotifierProxyProvider<AuthProvider, VenuesProvider>(
          // Both modes get the phone's location for "Near me".
          create: (_) =>
              venues ??
              (services.isDemo
                  ? VenuesProvider(null, null, null, null, services.location)
                  : VenuesProvider(
                      null,
                      services.venues,
                      services.cloudinary,
                      services.cache,
                      services.location,
                    )),
          update: (_, auth, previous) => previous!..useSession(auth.session),
        ),
        // Payments use the outings and the user's points; live online
        // payments go to the backend (none: online pay is off).
        ChangeNotifierProxyProvider2<
          OutingsProvider,
          UserProvider,
          PaymentsProvider
        >(
          create: (context) => PaymentsProvider(
            outings: context.read<OutingsProvider>(),
            user: context.read<UserProvider>(),
            backend: services.backend,
          ),
          update: (context, outings, user, previous) =>
              previous ??
              PaymentsProvider(
                outings: outings,
                user: user,
                backend: services.backend,
              ),
        ),
        // The Notifications screen's updates from the backend (phase 5); the demo has none.
        ChangeNotifierProxyProvider<AuthProvider, NotificationsProvider>(
          create: (_) =>
              notifications ??
              NotificationsProvider(services.isDemo ? null : services.db),
          update: (_, auth, previous) => previous!..useSession(auth.session),
        ),
        // Light / Dark / System, chosen on Profile and remembered.
        ChangeNotifierProvider<ThemeModeProvider>(
          create: (_) => themeMode ?? (ThemeModeProvider()..load()),
        ),
        Provider<Clock>.value(value: clock),
      ],
      child: child,
    );
  }
}

/// The first page after startup, from the restored session:
/// signed out or no profile yet → the sign-in page; a venue manager →
/// their venue; a member → Home. Demo mode starts on the sign-in page,
/// with its two demo buttons.
String initialRouteFor(AuthProvider auth) {
  final session = auth.session;
  if (auth.isDemo || session == null || auth.needsProfile) return Routes.auth;
  return homeRouteFor(session);
}

/// Opens pages from outside a widget, e.g. a tapped push message
/// (`openFromPayload` in services/deep_links.dart).
final navigatorKey = GlobalKey<NavigatorState>();

/// Shows SnackBars from outside a page, e.g. a failed background save
/// ([ErrorSnackListener]) or, from phase 5, a push message.
final messengerKey = GlobalKey<ScaffoldMessengerState>();

class FiveRoogaApp extends StatefulWidget {
  const FiveRoogaApp({
    super.key,
    this.services = const Services.demo(),
    this.auth,
    this.themeMode,
    this.initialRoute = Routes.auth,
  });

  final Services services;
  final AuthProvider? auth;

  /// The saved Light / Dark / System choice, read before the first frame
  /// so a dark choice doesn't flash light at start-up.
  final ThemeModeProvider? themeMode;
  final String initialRoute;

  @override
  State<FiveRoogaApp> createState() => _FiveRoogaAppState();
}

class _FiveRoogaAppState extends State<FiveRoogaApp> {
  final _pages = PageObserver();

  @override
  Widget build(BuildContext context) {
    return AppProviders(
      services: widget.services,
      auth: widget.auth,
      themeMode: widget.themeMode,
      // Background → the live connections close; back → they reopen.
      child: LifecycleWatcher(
        child: Builder(
          builder: (context) => SessionRedirect(
            auth: context.read<AuthProvider>(),
            navigatorKey: navigatorKey,
            pages: _pages,
            // Rebuilds when the theme choice on Profile changes.
            child: Consumer<ThemeModeProvider>(
              builder: (context, theme, _) => MaterialApp(
                navigatorKey: navigatorKey,
                scaffoldMessengerKey: messengerKey,
                navigatorObservers: [_pages],
                title: '5rooga',
                debugShowCheckedModeBanner: false,
                // Match Day design: light by default; Profile › Theme can
                // pick Dark or System.
                theme: buildTheme(Brightness.light),
                darkTheme: buildTheme(Brightness.dark),
                themeMode: theme.mode,
                // A failed background save shows as a SnackBar on any page.
                builder: (context, child) => ErrorSnackListener(
                  messengerKey: messengerKey,
                  child: child ?? const SizedBox.shrink(),
                ),
                initialRoute: widget.initialRoute,
                // One page for the first route. Flutter's default would also
                // push '/' below it.
                onGenerateInitialRoutes: (name) => [
                  onGenerateRoute(
                    RouteSettings(name: name),
                    auth: context.read<AuthProvider>(),
                  ),
                ],
                // The route guards follow whoever is signed in right now.
                onGenerateRoute: (settings) => onGenerateRoute(
                  settings,
                  auth: context.read<AuthProvider>(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
