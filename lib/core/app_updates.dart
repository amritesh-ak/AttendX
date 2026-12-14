import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'catalog.dart';
import 'download.dart';
import 'platform.dart';

const updateManifestUrl =
    'https://raw.githubusercontent.com/amritesh-ak/AttendX/timetable/app-update.json';

class AppRelease {
  const AppRelease(this.version, this.build, this.url, this.notes);
  final String version, url, notes;
  final int build;
  static AppRelease? parse(String raw) {
    final value = jsonDecode(stripJsonBom(raw));
    if (value is! Map<String, dynamic> || value['schema'] != 1) {
      throw const FormatException('Invalid app update manifest.');
    }
    if (!value.containsKey('release')) {
      throw const FormatException('Missing release field.');
    }
    final release = value['release'];
    if (release == null) {
      return null;
    }
    if (release is! Map<String, dynamic>) {
      throw const FormatException('Invalid release details.');
    }
    final version = release['version'],
        build = release['build'],
        url = release['url'],
        notes = release['notes'];
    if (version is! String ||
        !RegExp(r'^\d+\.\d+\.\d+$').hasMatch(version) ||
        build is! int ||
        build < 1 ||
        build > 2100000000 ||
        url is! String ||
        notes is! String ||
        notes.length > 4000) {
      throw const FormatException('Invalid release fields.');
    }
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'github.com' ||
        uri.hasPort ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        !uri.path.startsWith('/amritesh-ak/AttendX/releases/download/') ||
        !uri.path.endsWith('.apk') ||
        uri.pathSegments.length != 6) {
      throw const FormatException('Untrusted update link.');
    }
    return AppRelease(version, build, url, notes);
  }
}

class InstalledApp {
  const InstalledApp(this.version, this.build, this.debug);
  final String version;
  final int build;
  final bool debug;
  static Future<InstalledApp> read() async {
    final data = await AttendXPlatform.appInfo();
    return InstalledApp(
      data['version'] as String,
      data['build'] as int,
      data['debug'] as bool,
    );
  }
}

class AppUpdateResult {
  const AppUpdateResult(this.installed, this.release);
  final InstalledApp installed;
  final AppRelease? release;
  bool get available => release != null && release!.build > installed.build;
}

// Keep release channel errors distinct from device connectivity failures.
String appUpdateErrorMessage(Object error) {
  if (error is DownloadHttpException) {
    if (error.statusCode == 404) {
      return 'The official update channel has not been published yet (HTTP 404).';
    }
    return 'The update server returned HTTP ${error.statusCode}. Try again later.';
  }
  if (error is TimeoutException) {
    return 'The update check timed out. Try again.';
  }
  if (error is SocketException || error is HandshakeException) {
    return 'Could not connect to the update server. Check your connection.';
  }
  if (error is FormatException) {
    return 'The update channel returned invalid data. Please report this issue.';
  }
  return 'Could not check for updates. Try again or report this issue.';
}

AppUpdateResult? lastAppUpdate;

Future<AppUpdateResult> checkAppUpdate() async {
  final installed = await InstalledApp.read();
  final release = AppRelease.parse(await downloadJson(updateManifestUrl));
  final result = AppUpdateResult(installed, release);
  lastAppUpdate = result;
  return result;
}
