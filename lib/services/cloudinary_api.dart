import 'dart:convert';

import 'package:http/http.dart' as http;

/// A failed Cloudinary upload, e.g. 400 "Upload preset not found".
class CloudinaryException implements Exception {
  const CloudinaryException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  @override
  String toString() => 'CloudinaryException($statusCode): $message';
}

/// Photo uploads to Cloudinary with an **unsigned** upload preset.
///
/// The app holds no secret: the preset (set up in the Cloudinary console)
/// decides what may be uploaded. Uploaded images are never deleted, since
/// that needs a signed request.
class CloudinaryApi {
  CloudinaryApi({
    required this.cloudName,
    required this.uploadPreset,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String cloudName;
  final String uploadPreset;
  final http.Client _client;

  /// The folder for profile photos.
  static const profilesFolder = 'rooga/profiles';

  /// The folder for dish photos (phase 2).
  static const dishesFolder = 'rooga/dishes';

  /// The folder for venue cover photos.
  static const venuesFolder = 'rooga/venues';

  Uri get uploadUrl =>
      Uri.parse('https://api.cloudinary.com/v1_1/$cloudName/image/upload');

  /// Uploads the image at [filePath] into [folder] and returns its
  /// `https://` address (`secure_url`).
  ///
  /// Throws a [CloudinaryException] when Cloudinary refuses it, and an
  /// `http.ClientException` when there is no connection.
  Future<String> upload(String filePath, {required String folder}) async {
    final request = http.MultipartRequest('POST', uploadUrl)
      ..fields['upload_preset'] = uploadPreset
      ..fields['folder'] = folder
      ..files.add(await http.MultipartFile.fromPath('file', filePath));
    final response = await http.Response.fromStream(
      await _client.send(request),
    );

    Object? body;
    try {
      body = jsonDecode(response.body);
    } on FormatException {
      body = null;
    }
    final url = body is Map ? body['secure_url'] : null;
    if (response.statusCode == 200 && url is String) return url;
    throw CloudinaryException(response.statusCode, _errorMessage(body));
  }

  /// Cloudinary errors look like `{"error": {"message": "..."}}`.
  static String _errorMessage(Object? body) {
    final error = body is Map ? body['error'] : null;
    final message = error is Map ? error['message'] : null;
    return message is String ? message : 'Upload failed';
  }

  /// A small square copy of the Cloudinary image [url], [px] pixels wide:
  /// `.../upload/v1/x.jpg` becomes
  /// `.../upload/c_fill,w_96,h_96,q_auto,f_auto/v1/x.jpg`.
  /// Any other address comes back unchanged.
  static String thumb(String url, int px) {
    const marker = '/upload/';
    final at = url.indexOf(marker);
    if (at < 0) return url;
    final end = at + marker.length;
    return '${url.substring(0, end)}c_fill,w_$px,h_$px,q_auto,f_auto/'
        '${url.substring(end)}';
  }
}
