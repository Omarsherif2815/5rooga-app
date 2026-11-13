// A placeholder until `flutterfire configure` is run (see
// docs/live-checks.md, P5-T5). flutterfire overwrites this file with the real
// one. Until then main() catches the error below and push is simply off;
// everything else works.

import 'package:firebase_core/firebase_core.dart';

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform => throw UnsupportedError(
    'Firebase is not set up yet: run `flutterfire configure`.',
  );
}
