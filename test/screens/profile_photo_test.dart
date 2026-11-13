import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';
import 'package:rooga/app.dart';
import 'package:rooga/models/models.dart';
import 'package:rooga/providers/auth_provider.dart';
import 'package:rooga/providers/user_provider.dart';
import 'package:rooga/screens/profile/profile_screen.dart';
import 'package:rooga/screens/venue/venue_settings_screen.dart';
import 'package:rooga/services/auth_api.dart';
import 'package:rooga/services/cloudinary_api.dart';
import 'package:rooga/services/db_api.dart';
import 'package:rooga/services/services.dart';
import 'package:rooga/services/users_api.dart';
import 'package:rooga/theme/app_theme.dart';
import 'package:rooga/widgets/person_avatar.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

const dbUrl = 'https://rooga-test.firebaseio.com';
const photoUrl =
    'https://res.cloudinary.com/demo-cloud/image/upload/v1/rooga/profiles/a.jpg';
final now = DateTime(2026, 11, 15, 20);

final session = Session(
  uid: 'uid-sara',
  email: 'sara@5rooga.test',
  idToken: 'tok',
  refreshToken: 'refresh',
  expiresAt: now.add(const Duration(hours: 1)),
);

http.Response json(Object? body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

String dbPath(http.Request r) =>
    r.url.path.replaceAll(RegExp(r'^/|\.json$'), '');

/// Sara's profile; PATCHes are recorded in [patches].
MockClient database(List<http.Request> patches, {int patchStatus = 200}) =>
    MockClient((request) async {
      if (request.method == 'PATCH') {
        patches.add(request);
        return json(jsonDecode(request.body), patchStatus);
      }
      return json(switch (dbPath(request)) {
        'users/uid-sara' => {
          'name': 'Sara Hassan',
          'email': 'sara@5rooga.test',
          'role': 'member',
        },
        _ => null,
      });
    });

/// Cloudinary without the network: returns [url] or throws [error].
class FakeCloudinary extends CloudinaryApi {
  FakeCloudinary({this.url = photoUrl, this.error})
    : super(cloudName: 'demo-cloud', uploadPreset: 'rooga_unsigned');

  final String url;
  final Exception? error;
  final uploads = <(String, String)>[];

  @override
  Future<String> upload(String filePath, {required String folder}) async {
    uploads.add((filePath, folder));
    final error = this.error;
    if (error != null) throw error;
    return url;
  }
}

Future<void> settle() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group('Venue settings photo (managers)', () {
    /// Opens Venue settings signed in as Mariam, Café Nile's manager.
    Future<List<http.Request>> pumpSettings(
      WidgetTester tester, {
      CloudinaryApi? cloudinary,
      ThemeMode mode = ThemeMode.light,
    }) async {
      usePhoneScreen(tester);
      final manager = Session(
        uid: 'uid-mariam',
        email: 'mariam@5rooga.test',
        idToken: 'tok',
        refreshToken: 'refresh',
        expiresAt: now.add(const Duration(hours: 1)),
        role: UserRole.venueManager,
        venueId: 'cafe-nile',
      );
      SharedPreferences.setMockInitialValues({
        AuthProvider.prefsKey: jsonEncode(manager.toJson()),
      });
      final patches = <http.Request>[];
      final client = MockClient((request) async {
        if (request.method == 'PATCH') {
          patches.add(request);
          return json(jsonDecode(request.body));
        }
        return json(switch (dbPath(request)) {
          'users/uid-mariam' => {
            'name': 'Mariam Adel',
            'email': 'mariam@5rooga.test',
            'role': 'venueManager',
            'venueId': 'cafe-nile',
          },
          _ => null,
        });
      });
      final db = DbApi(baseUrl: dbUrl, client: client);
      final services = Services(
        db: db,
        auth: AuthApi(apiKey: 'test-key', client: client, now: () => now),
        users: UsersApi(db),
        cloudinary: cloudinary,
      );
      final auth = AuthProvider(services, clock: FixedClock(now));
      addTearDown(auth.dispose);
      await tester.runAsync(auth.restore);

      await tester.pumpWidget(
        AppProviders(
          services: services,
          auth: auth,
          clock: FixedClock(now),
          child: MaterialApp(
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: mode,
            home: VenueSettingsScreen(
              pickPhoto: (_) async => '/tmp/manager.jpg',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return patches;
    }

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('a manager adds a profile photo (${mode.name})', (
        tester,
      ) async {
        final cloudinary = FakeCloudinary();
        final patches = await pumpSettings(
          tester,
          cloudinary: cloudinary,
          mode: mode,
        );
        expect(find.text('Your account'), findsOneWidget);
        expect(find.text('Mariam Adel'), findsOneWidget);

        await tester.ensureVisible(find.text('Add photo'));
        await tester.tap(find.text('Add photo'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Choose from gallery'));
        await tester.pumpAndSettle();

        expect(cloudinary.uploads, [('/tmp/manager.jpg', 'rooga/profiles')]);
        expect(patches.single.url.path, '/users/uid-mariam.json');
        expect(jsonDecode(patches.single.body), {'photoUrl': photoUrl});
        expect(find.text('Profile photo updated.'), findsOneWidget);
        expect(find.text('Change photo'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a manager edits their name (P4-T12)', (tester) async {
      final patches = await pumpSettings(tester);

      await tester.ensureVisible(find.text('Edit profile'));
      await tester.tap(find.text('Edit profile'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), ' Mariam Fawzy ');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(patches.single.url.path, '/users/uid-mariam.json');
      expect(jsonDecode(patches.single.body), {'name': 'Mariam Fawzy'});
      expect(find.text('Name saved.'), findsOneWidget);
      expect(find.text('Mariam Fawzy'), findsOneWidget);
    });

    testWidgets('demo Venue settings has no account section', (tester) async {
      usePhoneScreen(tester);
      await tester.pumpWidget(
        AppProviders(
          child: MaterialApp(
            theme: AppTheme.light,
            home: VenueSettingsScreen(pickPhoto: (_) async => null),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Rules for guests'), findsOneWidget);
      expect(find.text('Your account'), findsNothing);
      expect(find.text('Add photo'), findsNothing);
    });
  });

  group('UserProvider.setPhoto', () {
    test('demo has no photos and setPhoto does nothing', () async {
      final user = UserProvider();
      expect(user.photosEnabled, isFalse);
      await user.setPhoto('/tmp/me.jpg');
      expect(user.user.photoUrl, isNull);
    });

    test('without Cloudinary photos are off', () {
      final users = UsersApi(DbApi(baseUrl: dbUrl, client: database([])));
      expect(UserProvider(users).photosEnabled, isFalse);
    });

    test(
      'uploads to rooga/profiles, then saves users/{uid}/photoUrl',
      () async {
        final patches = <http.Request>[];
        final cloudinary = FakeCloudinary();
        final user = UserProvider(
          UsersApi(DbApi(baseUrl: dbUrl, client: database(patches))),
          cloudinary,
        )..useSession(session);
        await settle();
        expect(user.photosEnabled, isTrue);

        var notified = 0;
        user.addListener(() => notified++);
        final saving = user.setPhoto('/tmp/me.jpg');
        expect(user.uploadingPhoto, isTrue);
        await saving;

        expect(user.uploadingPhoto, isFalse);
        expect(user.user.photoUrl, photoUrl);
        expect(user.user.name, 'Sara Hassan');
        expect(cloudinary.uploads, [('/tmp/me.jpg', 'rooga/profiles')]);
        expect(patches, hasLength(1));
        expect(dbPath(patches.single), 'users/uid-sara');
        expect(jsonDecode(patches.single.body), {'photoUrl': photoUrl});
        expect(notified, 2);
      },
    );

    test('a failed upload throws and saves nothing', () async {
      final patches = <http.Request>[];
      final user = UserProvider(
        UsersApi(DbApi(baseUrl: dbUrl, client: database(patches))),
        FakeCloudinary(error: const CloudinaryException(400, 'Bad preset')),
      )..useSession(session);
      await settle();

      await expectLater(
        user.setPhoto('/tmp/me.jpg'),
        throwsA(isA<CloudinaryException>()),
      );
      expect(user.uploadingPhoto, isFalse);
      expect(user.user.photoUrl, isNull);
      expect(patches, isEmpty);
    });

    test('a refused save keeps the old photo', () async {
      final user = UserProvider(
        UsersApi(DbApi(baseUrl: dbUrl, client: database([], patchStatus: 403))),
        FakeCloudinary(),
      )..useSession(session);
      await settle();

      await expectLater(
        user.setPhoto('/tmp/me.jpg'),
        throwsA(isA<DbException>()),
      );
      expect(user.user.photoUrl, isNull);
    });
  });

  group('PersonAvatar', () {
    testWidgets('shows the letter when the photo cannot load', (tester) async {
      await pumpThemed(
        tester,
        const Scaffold(
          body: PersonAvatar(name: 'Sara', colorIndex: 1, photoUrl: photoUrl),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('S'), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);
      final image = tester.widget<Image>(find.byType(Image));
      expect(
        (image.image as NetworkImage).url,
        contains('/upload/c_fill,w_108,h_108,q_auto,f_auto/v1/'),
      );
    });

    testWidgets('no photo is just the letter', (tester) async {
      await pumpThemed(
        tester,
        const Scaffold(body: PersonAvatar(name: 'Omar', colorIndex: 2)),
      );
      expect(find.text('O'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });
  });

  group('Profile photo', () {
    /// Opens Profile signed in as Sara. [cloudinary] null means Cloudinary
    /// isn't set up.
    Future<List<http.Request>> pumpProfile(
      WidgetTester tester, {
      CloudinaryApi? cloudinary,
      PhotoPicker? pick,
      ThemeMode mode = ThemeMode.light,
    }) async {
      usePhoneScreen(tester);
      SharedPreferences.setMockInitialValues({
        AuthProvider.prefsKey: jsonEncode(session.toJson()),
      });
      final patches = <http.Request>[];
      final client = database(patches);
      final db = DbApi(baseUrl: dbUrl, client: client);
      final services = Services(
        db: db,
        auth: AuthApi(apiKey: 'test-key', client: client, now: () => now),
        users: UsersApi(db),
        cloudinary: cloudinary,
      );
      final auth = AuthProvider(services, clock: FixedClock(now));
      addTearDown(auth.dispose);
      await tester.runAsync(auth.restore);

      await tester.pumpWidget(
        AppProviders(
          services: services,
          auth: auth,
          clock: FixedClock(now),
          child: MaterialApp(
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: mode,
            home: ProfileScreen(
              pickPhoto: pick ?? (_) async => '/tmp/picked.jpg',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return patches;
    }

    Future<void> chooseFromGallery(WidgetTester tester) async {
      await tester.tap(find.text('Add photo'));
      await tester.pumpAndSettle();
      expect(find.text('Take a photo'), findsOneWidget);
      await tester.tap(find.text('Choose from gallery'));
      await tester.pumpAndSettle();
    }

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('gallery photo uploads and is saved (${mode.name})', (
        tester,
      ) async {
        final cloudinary = FakeCloudinary();
        ImageSource? asked;
        final patches = await pumpProfile(
          tester,
          cloudinary: cloudinary,
          mode: mode,
          pick: (source) async {
            asked = source;
            return '/tmp/picked.jpg';
          },
        );
        expect(find.text('Sara Hassan'), findsOneWidget);

        await chooseFromGallery(tester);

        expect(asked, ImageSource.gallery);
        expect(cloudinary.uploads, [('/tmp/picked.jpg', 'rooga/profiles')]);
        expect(jsonDecode(patches.single.body), {'photoUrl': photoUrl});
        expect(find.text('Profile photo updated.'), findsOneWidget);
        expect(find.text('Change photo'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a failed upload says so and keeps "Add photo"', (
      tester,
    ) async {
      await pumpProfile(
        tester,
        cloudinary: FakeCloudinary(
          error: const CloudinaryException(400, 'Bad preset'),
        ),
      );
      await chooseFromGallery(tester);
      expect(
        find.text('Couldn\'t upload the photo. Try again.'),
        findsOneWidget,
      );
      expect(find.text('Add photo'), findsOneWidget);
    });

    testWidgets('no connection says so', (tester) async {
      await pumpProfile(
        tester,
        cloudinary: FakeCloudinary(error: http.ClientException('offline')),
      );
      await chooseFromGallery(tester);
      expect(find.text('No internet connection.'), findsOneWidget);
    });

    testWidgets('a cancelled pick uploads nothing', (tester) async {
      final cloudinary = FakeCloudinary();
      await pumpProfile(
        tester,
        cloudinary: cloudinary,
        pick: (_) async => null,
      );
      await chooseFromGallery(tester);
      expect(cloudinary.uploads, isEmpty);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('a blocked camera explains the permissions', (tester) async {
      await pumpProfile(
        tester,
        cloudinary: FakeCloudinary(),
        pick: (_) async =>
            throw PlatformException(code: 'camera_access_denied'),
      );
      await chooseFromGallery(tester);
      expect(find.textContaining('permissions'), findsOneWidget);
    });

    testWidgets('without Cloudinary a note replaces the button', (
      tester,
    ) async {
      await pumpProfile(tester);
      expect(find.text('Add photo'), findsNothing);
      expect(find.text('Profile photos aren\'t set up yet.'), findsOneWidget);
    });

    testWidgets('demo Profile has no photo button or note', (tester) async {
      await pumpRoute(tester, '/profile');
      expect(find.text('Youssef'), findsOneWidget);
      expect(find.text('Add photo'), findsNothing);
      expect(find.text('Profile photos aren\'t set up yet.'), findsNothing);
    });
  });
}
