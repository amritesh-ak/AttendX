import 'dart:convert';
import 'dart:io';

/// Only public HTTPS URLs are accepted. No student records are uploaded.
Future<String> downloadTimetable(String input) async {
  final parsedUri = Uri.tryParse(input.trim());
  if (parsedUri == null ||
      parsedUri.scheme != 'https' ||
      parsedUri.host.isEmpty ||
      parsedUri.userInfo.isNotEmpty) {
    throw const FormatException('Enter a public HTTPS timetable URL.');
  }
  Uri uri = parsedUri;
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    for (var i = 0; i < 6; i++) {
      final request = await client
          .getUrl(uri)
          .timeout(const Duration(seconds: 20));
      request.followRedirects = false;
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      if ([301, 302, 303, 307, 308].contains(response.statusCode)) {
        final location = response.headers.value(HttpHeaders.locationHeader);
        if (location == null) {
          throw const FormatException('Invalid download redirect.');
        }
        final next = uri.resolve(location);
        if (next.scheme != 'https' ||
            next.host.isEmpty ||
            next.userInfo.isNotEmpty) {
          throw const FormatException('Only HTTPS redirects are allowed.');
        }
        await response.drain<void>().timeout(const Duration(seconds: 10));
        uri = next;
        continue;
      }
      if (response.statusCode != 200) {
        throw FormatException('Download failed (HTTP ${response.statusCode}).');
      }
      final bytes = <int>[];
      await for (final chunk in response.timeout(const Duration(seconds: 15))) {
        bytes.addAll(chunk);
        if (bytes.length > 500000) {
          throw const FormatException('Timetable exceeds 500 KB.');
        }
      }
      return utf8.decode(bytes);
    }
    throw const FormatException('Too many redirects.');
  } finally {
    client.close(force: true);
  }
}
