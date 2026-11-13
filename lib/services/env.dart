import 'package:flutter_dotenv/flutter_dotenv.dart';

/// The app's settings from `.env` (see `.env.example`). Empty strings mean
/// "not set up yet": the app then keeps using its fake data.
abstract final class Env {
  /// Loads `.env`. Call once in `main()` before `runApp`.
  static Future<void> load() => dotenv.load(isOptional: true);

  static String _get(String name) {
    if (!dotenv.isInitialized) return '';
    return (dotenv.maybeGet(name) ?? '').trim();
  }

  /// Realtime Database URL, without a trailing slash.
  static String get databaseUrl {
    final url = _get('DATABASE_URL');
    return url.endsWith('/') ? url.substring(0, url.length - 1) : url;
  }

  static String get firebaseApiKey => _get('FIREBASE_API_KEY');
  static String get backendUrl => _get('BACKEND_URL');
  static String get cloudinaryCloudName => _get('CLOUDINARY_CLOUD_NAME');
  static String get cloudinaryUploadPreset => _get('CLOUDINARY_UPLOAD_PRESET');

  static bool get hasDatabase => databaseUrl.isNotEmpty;
}
