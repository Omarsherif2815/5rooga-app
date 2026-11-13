import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rooga/services/cloudinary_api.dart';

const photoUrl =
    'https://res.cloudinary.com/demo-cloud/image/upload/v1731400000/'
    'rooga/profiles/abc.jpg';

http.Response json(Object? body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

/// A small file standing in for a picked photo.
Future<String> photoFile() async {
  final dir = await Directory.systemTemp.createTemp('rooga_cloudinary_test');
  addTearDown(() => dir.delete(recursive: true));
  final file = File('${dir.path}${Platform.pathSeparator}me.jpg');
  await file.writeAsString('fake-jpeg-bytes');
  return file.path;
}

/// The `name="..."` parts of a multipart [body] and their values.
Map<String, String> formFields(String body) {
  final fields = <String, String>{};
  final pattern = RegExp(
    r'name="([^"]+)"(?:; filename="[^"]*")?\r\n(?:[^\r\n]+\r\n)*\r\n([^\r]*)\r\n',
  );
  for (final m in pattern.allMatches(body)) {
    fields[m.group(1)!] = m.group(2)!;
  }
  return fields;
}

void main() {
  group('upload', () {
    test('posts the preset, folder and file, and returns secure_url', () async {
      late http.Request sent;
      final api = CloudinaryApi(
        cloudName: 'demo-cloud',
        uploadPreset: 'rooga_unsigned',
        client: MockClient((request) async {
          sent = request;
          return json({'secure_url': photoUrl, 'public_id': 'abc'});
        }),
      );

      final url = await api.upload(
        await photoFile(),
        folder: CloudinaryApi.profilesFolder,
      );

      expect(url, photoUrl);
      expect(sent.method, 'POST');
      expect(
        sent.url.toString(),
        'https://api.cloudinary.com/v1_1/demo-cloud/image/upload',
      );
      expect(sent.headers['content-type'], startsWith('multipart/form-data'));
      final body = latin1.decode(sent.bodyBytes);
      expect(formFields(body), {
        'upload_preset': 'rooga_unsigned',
        'folder': 'rooga/profiles',
        'file': 'fake-jpeg-bytes',
      });
      expect(body, contains('filename="me.jpg"'));
    });

    test('a refusal becomes a CloudinaryException with its message', () async {
      final api = CloudinaryApi(
        cloudName: 'demo-cloud',
        uploadPreset: 'wrong',
        client: MockClient(
          (_) async => json({
            'error': {'message': 'Upload preset not found'},
          }, 400),
        ),
      );

      await expectLater(
        api.upload(await photoFile(), folder: CloudinaryApi.profilesFolder),
        throwsA(
          isA<CloudinaryException>()
              .having((e) => e.statusCode, 'statusCode', 400)
              .having((e) => e.message, 'message', 'Upload preset not found'),
        ),
      );
    });

    test('a response that is not JSON is an error too', () async {
      final api = CloudinaryApi(
        cloudName: 'demo-cloud',
        uploadPreset: 'rooga_unsigned',
        client: MockClient((_) async => http.Response('Bad gateway', 502)),
      );

      await expectLater(
        api.upload(await photoFile(), folder: CloudinaryApi.dishesFolder),
        throwsA(
          isA<CloudinaryException>()
              .having((e) => e.statusCode, 'statusCode', 502)
              .having((e) => e.message, 'message', 'Upload failed'),
        ),
      );
    });

    test('no connection is passed on as a ClientException', () async {
      final api = CloudinaryApi(
        cloudName: 'demo-cloud',
        uploadPreset: 'rooga_unsigned',
        client: MockClient((_) async => throw http.ClientException('offline')),
      );

      await expectLater(
        api.upload(await photoFile(), folder: CloudinaryApi.profilesFolder),
        throwsA(isA<http.ClientException>()),
      );
    });
  });

  group('thumb', () {
    test('adds a square fill transformation after /upload/', () {
      expect(
        CloudinaryApi.thumb(photoUrl, 96),
        'https://res.cloudinary.com/demo-cloud/image/upload/'
        'c_fill,w_96,h_96,q_auto,f_auto/v1731400000/rooga/profiles/abc.jpg',
      );
    });

    test('leaves other addresses unchanged', () {
      const other = 'https://example.com/photos/me.jpg';
      expect(CloudinaryApi.thumb(other, 96), other);
    });
  });
}
