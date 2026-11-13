import 'auth_api.dart';
import 'backend_api.dart';
import 'cloudinary_api.dart';
import 'db_api.dart';
import 'env.dart';
import 'local_cache.dart';
import 'location_service.dart';
import 'outings_api.dart';
import 'users_api.dart';
import 'venues_api.dart';

/// Every service that talks to the outside world, built once in `main()`.
///
/// A null service means "not set up": the providers then use their fake
/// data, exactly as before. [Services.demo] has no services at all; widget
/// tests use it.
class Services {
  const Services({
    this.db,
    this.auth,
    this.users,
    this.venues,
    this.outings,
    this.backend,
    this.cloudinary,
    this.cache,
    this.location,
  });

  /// No services: the whole app runs on fake data.
  const Services.demo() : this();

  /// Builds what `.env` allows. Unless both `DATABASE_URL` and
  /// `FIREBASE_API_KEY` are set this is the demo (fake data, plus the
  /// [location] below): the rules only let signed-in users read, so a
  /// database without sign-in would show no venues at all. Photo uploads also need both
  /// `CLOUDINARY_*` values.
  ///
  /// [cache] is the Hive cache `main()` opened (live mode only); the demo
  /// never uses one.
  ///
  /// The phone's location needs no settings, so both the demo and live mode
  /// get [location] ("Near me" on Explore). [Services.demo] itself has none,
  /// so widget tests never touch the location plugin.
  factory Services.fromEnv({LocalCache? cache}) {
    if (!liveInEnv) return const Services(location: LocationService());
    final key = Env.firebaseApiKey;
    final db = DbApi(baseUrl: Env.databaseUrl);
    final cloud = Env.cloudinaryCloudName;
    final preset = Env.cloudinaryUploadPreset;
    final backendUrl = Env.backendUrl;
    return Services(
      db: db,
      auth: AuthApi(apiKey: key),
      users: UsersApi(db),
      venues: VenuesApi(db),
      outings: OutingsApi(db),
      backend: backendUrl.isEmpty ? null : BackendApi(baseUrl: backendUrl),
      cloudinary: cloud.isEmpty || preset.isEmpty
          ? null
          : CloudinaryApi(cloudName: cloud, uploadPreset: preset),
      cache: cache,
      location: const LocationService(),
    );
  }

  /// True when `.env` has both `DATABASE_URL` and `FIREBASE_API_KEY`, so
  /// [Services.fromEnv] builds a live app. `main()` opens the cache only
  /// then.
  static bool get liveInEnv => Env.hasDatabase && Env.firebaseApiKey.isNotEmpty;

  /// The one shared database connection; its token changes on sign-in.
  final DbApi? db;

  /// Firebase Auth (sign-up, sign-in, token refresh).
  final AuthApi? auth;

  /// Profiles, usernames, friend requests and points. Used only in live mode (the demo
  /// always shows Youssef).
  final UsersApi? users;
  final VenuesApi? venues;

  /// Outings, invites and bookings (phase 3).
  final OutingsApi? outings;

  /// Our Vercel backend (online payments, `BACKEND_URL`); null turns
  /// online payments off (cash still works).
  final BackendApi? backend;

  /// Photo uploads; null hides the photo buttons.
  final CloudinaryApi? cloudinary;

  /// What the app keeps on the phone for offline use (Hive). Null in demo
  /// mode and tests.
  final LocalCache? cache;

  /// The phone's position for "Near me"; null hides it (tests).
  final LocationService? location;

  /// True while the app can't sign anyone in, so it shows the fake users
  /// and outings. Live mode needs both the database and Auth.
  bool get isDemo => db == null || auth == null;

  /// Sends [token] with every request from now on (null when signed out).
  void setToken(String? token) {
    db?.token = token;
    backend?.token = token;
  }
}
