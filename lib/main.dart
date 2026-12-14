import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app.dart';
import 'firebase_options.dart';
import 'providers/auth_provider.dart';
import 'providers/theme_mode_provider.dart';
import 'services/env.dart';
import 'services/local_cache.dart';
import 'services/push_service.dart';
import 'services/services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Settings such as the database URL (Lecture 6). Missing values keep the
  // app on its fake data.
  await Env.load();

  // The IBM Plex fonts are bundled in google_fonts/, never downloaded.
  GoogleFonts.config.allowRuntimeFetching = false;
  LicenseRegistry.addLicense(() async* {
    final license = await rootBundle.loadString('google_fonts/OFL.txt');
    yield LicenseEntryWithLineBreaks(['google_fonts'], license);
  });

  // The venues kept from last time, so Explore works offline (live mode
  // only; the demo has nothing to cache). If Hive can't open, the app
  // still starts, just without the offline copy.
  LocalCache? cache;
  if (Services.liveInEnv) {
    try {
      cache = await LocalCache.open();
    } on Object catch (e) {
      debugPrint('Opening the cache failed: $e');
    }
  }
  final services = Services.fromEnv(cache: cache);

  // Push notifications need Firebase set up with `flutterfire configure`
  // (live mode only). Until then firebase_options.dart throws and push is
  // simply off; everything else works.
  var pushReady = false;
  if (!services.isDemo && services.users != null) {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      FirebaseMessaging.onBackgroundMessage(pushInBackground);
      pushReady = true;
    } on Object catch (e) {
      debugPrint('Push notifications are off: $e');
    }
  }

  // Who was signed in last time, checked against their profile (role,
  // venue, or no profile yet). A slow network must not keep the app on the
  // splash screen: after 3 seconds it starts anyway, and the rest finishes
  // in the background. FiveRoogaApp then moves to the right page by itself
  // (SessionRedirect), e.g. back to sign in when the refresh is refused.
  final auth = AuthProvider(services);
  try {
    await auth
        .restore()
        .then((_) => auth.syncProfile())
        .timeout(const Duration(seconds: 3));
  } on TimeoutException {
    // Carry on; the providers follow the session when it arrives.
  } on Object catch (e) {
    // restore() and syncProfile() should never throw, but the app must
    // start even if something unexpected does (e.g. SharedPreferences).
    debugPrint('Restoring the session failed: $e');
  }

  // The theme choice, read now so the first frame already has it.
  final themeMode = ThemeModeProvider();
  await themeMode.load();

  runApp(
    FiveRoogaApp(
      services: services,
      auth: auth,
      themeMode: themeMode,
      initialRoute: initialRouteFor(auth),
    ),
  );

  // After the first frame, so a tapped notification that started the app
  // can open its page.
  final users = services.users;
  if (pushReady && users != null) {
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => PushService(auth, users).start(),
    );
  }
}
