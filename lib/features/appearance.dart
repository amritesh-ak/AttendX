import 'package:flutter/material.dart';
import '../core/platform.dart';

final appThemeMode = ValueNotifier<ThemeMode>(ThemeMode.system);
Future<void> loadAppearance() async {
  try {
    final saved = await AttendXPlatform.readSetting(
      'theme',
    ).timeout(const Duration(seconds: 1));
    if (saved != null) {
      appThemeMode.value = ThemeMode.values.byName(saved);
    }
  } catch (_) {
    /* Non-Android previews use the system theme. */
  }
}

Future<void> setAppearance(ThemeMode mode) async {
  appThemeMode.value = mode;
  try {
    await AttendXPlatform.writeSetting('theme', mode.name);
  } catch (_) {
    /* Session-only on unsupported platforms. */
  }
}
