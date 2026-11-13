import 'dart:io';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:rooga/services/local_cache.dart';
import 'package:rooga/services/services.dart';

void main() {
  tearDown(dotenv.clean);

  test('Services.demo has no services and is demo', () {
    const services = Services.demo();
    expect(services.isDemo, isTrue);
    expect(services.db, isNull);
    expect(services.auth, isNull);
    expect(services.users, isNull);
    expect(services.venues, isNull);
    expect(services.outings, isNull);
    expect(services.cloudinary, isNull);
    expect(services.location, isNull, reason: 'tests never use the plugin');
    services.setToken('abc'); // no database: nothing to do, no error
  });

  test('no .env means demo', () {
    final services = Services.fromEnv();
    expect(services.isDemo, isTrue);
    expect(services.db, isNull);
    expect(services.venues, isNull);
  });

  test('an empty DATABASE_URL means demo', () {
    dotenv.loadFromString(envString: 'DATABASE_URL=\nFIREBASE_API_KEY=k');
    final services = Services.fromEnv();
    expect(services.isDemo, isTrue);
    expect(services.db, isNull);
  });

  test('a DATABASE_URL without FIREBASE_API_KEY is the plain demo', () {
    // The rules only let signed-in users read venues, so a half-live build
    // would show no venues. It runs on the fake data instead.
    dotenv.loadFromString(
      envString: 'DATABASE_URL=https://rooga-test.firebaseio.com/',
    );
    final services = Services.fromEnv();
    expect(services.isDemo, isTrue);
    expect(services.db, isNull);
    expect(services.auth, isNull);
    expect(services.users, isNull);
    expect(services.venues, isNull);
  });

  test('DATABASE_URL and FIREBASE_API_KEY build every service and go live', () {
    dotenv.loadFromString(
      envString:
          'DATABASE_URL=https://rooga-test.firebaseio.com/\n'
          'FIREBASE_API_KEY=test-key',
    );
    final services = Services.fromEnv();
    expect(services.db?.baseUrl, 'https://rooga-test.firebaseio.com');
    expect(services.auth?.apiKey, 'test-key');
    expect(services.users, isNotNull);
    expect(services.venues, isNotNull);
    expect(services.outings, isNotNull);
    expect(services.isDemo, isFalse);

    services.setToken('abc');
    expect(services.db?.token, 'abc');
    services.setToken(null);
    expect(services.db?.token, isNull);
  });

  test('both CLOUDINARY_* values build the photo uploads', () {
    dotenv.loadFromString(
      envString:
          'DATABASE_URL=https://rooga-test.firebaseio.com\n'
          'FIREBASE_API_KEY=test-key\n'
          'CLOUDINARY_CLOUD_NAME=demo-cloud\n'
          'CLOUDINARY_UPLOAD_PRESET=rooga_unsigned',
    );
    final cloudinary = Services.fromEnv().cloudinary;
    expect(cloudinary?.cloudName, 'demo-cloud');
    expect(cloudinary?.uploadPreset, 'rooga_unsigned');
  });

  test('a missing upload preset means no photo uploads', () {
    dotenv.loadFromString(
      envString:
          'DATABASE_URL=https://rooga-test.firebaseio.com\n'
          'FIREBASE_API_KEY=test-key\n'
          'CLOUDINARY_CLOUD_NAME=demo-cloud',
    );
    expect(Services.fromEnv().cloudinary, isNull);
  });

  const liveEnv =
      'DATABASE_URL=https://rooga-test.firebaseio.com\n'
      'FIREBASE_API_KEY=test-key';

  test('liveInEnv needs both DATABASE_URL and FIREBASE_API_KEY', () {
    expect(Services.liveInEnv, isFalse);
    dotenv.loadFromString(
      envString: 'DATABASE_URL=https://rooga-test.firebaseio.com',
    );
    expect(Services.liveInEnv, isFalse);
    dotenv.loadFromString(envString: liveEnv);
    expect(Services.liveInEnv, isTrue);
  });

  test('the cache is kept in live mode and dropped in the demo', () async {
    final dir = await Directory.systemTemp.createTemp('rooga_services');
    addTearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });
    Hive.init(dir.path);
    final cache = await LocalCache.openBox();

    expect(Services.fromEnv(cache: cache).cache, isNull);
    dotenv.loadFromString(envString: liveEnv);
    expect(Services.fromEnv(cache: cache).cache, same(cache));
  });

  test('the demo and live mode both get the location for Near me', () {
    expect(Services.fromEnv().location, isNotNull);
    dotenv.loadFromString(envString: liveEnv);
    expect(Services.fromEnv().location, isNotNull);
  });
}
