import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:rooga/theme/app_theme.dart';

/// Runs before every test file: loads the bundled IBM Plex fonts up front.
///
/// Otherwise google_fonts loads them in the background while a test is
/// running, and a font arriving mid-frame trips a text layout assertion.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  // Creating the styles starts loading every font the app uses.
  AppTheme.light;
  AppTheme.dark;
  GoogleFonts.ibmPlexMono(fontWeight: FontWeight.w600);
  await GoogleFonts.pendingFonts();

  await testMain();
}
