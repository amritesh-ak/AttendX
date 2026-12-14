import 'dart:async';
import 'dart:convert';
import 'dart:io';

class DownloadHttpException extends FormatException {
  DownloadHttpException(this.statusCode)
    : super('Download failed (HTTP $statusCode).');
  final int statusCode;
}

class DownloadCancelled implements Exception {
  const DownloadCancelled();
  @override
  String toString() => 'Download cancelled.';
}

/// One request chain, including redirects, with a hard wall-clock deadline.
class DownloadCancellation {
  bool _cancelled = false;
  HttpClient? _client;
  bool get cancelled => _cancelled;
  void cancel() {
    _cancelled = true;
    _client?.close(force: true);
  }

  void check() {
    if (_cancelled) {
      throw const DownloadCancelled();
    }
  }
}

Future<String> downloadTimetable(String input) => downloadJson(input);

Future<String> downloadJson(
  String input, {
  DownloadCancellation? cancellation,
  Duration deadline = const Duration(seconds: 30),
}) async {
  final parsed = Uri.tryParse(input.trim());
  if (parsed == null ||
      parsed.scheme != 'https' ||
      parsed.host.isEmpty ||
      parsed.userInfo.isNotEmpty) {
    throw const FormatException('Enter a public HTTPS URL.');
  }
  cancellation?.check();
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  cancellation?._client = client;
  Future<String> read() async {
    Uri uri = parsed;
    for (var i = 0; i < 6; i++) {
      cancellation?.check();
      final request = await client.getUrl(uri);
      request.followRedirects = false;
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
      final response = await request.close();
      if ([301, 302, 303, 307, 308].contains(response.statusCode)) {
        final location = response.headers.value(HttpHeaders.locationHeader);
        if (location == null) {
          throw const FormatException('Invalid redirect.');
        }
        final next = uri.resolve(location);
        if (next.scheme != 'https' ||
            next.host.isEmpty ||
            next.userInfo.isNotEmpty) {
          throw const FormatException('Only HTTPS redirects are allowed.');
        }
        // Bound redirect bodies as well; do not drain an endless stream.
        final subscription = response.listen((_) {});
        await subscription.cancel();
        uri = next;
        continue;
      }
      if (response.statusCode != 200) {
        throw DownloadHttpException(response.statusCode);
      }
      if (response.contentLength > 500000) {
        throw const FormatException('JSON exceeds 500 KB.');
      }
      final bytes = <int>[];
      await for (final chunk in response) {
        cancellation?.check();
        if (bytes.length + chunk.length > 500000) {
          throw const FormatException('JSON exceeds 500 KB.');
        }
        bytes.addAll(chunk);
      }
      cancellation?.check();
      return utf8.decode(bytes);
    }
    throw const FormatException('Too many redirects.');
  }

  try {
    return await read().timeout(
      deadline,
      onTimeout: () {
        client.close(force: true);
        throw TimeoutException('Download timed out.', deadline);
      },
    );
  } catch (_) {
    cancellation?.check();
    rethrow;
  } finally {
    client.close(force: true);
    cancellation?._client = null;
  }
}
