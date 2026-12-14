import 'package:flutter/services.dart';

/// Android-only integration. The SQLite database remains exclusively Dart-owned.
class AttendXPlatform {
  static const channel = MethodChannel('in.attendx.attendx/device');
  static Future<Map<String, dynamic>> appInfo() async =>
      (await channel.invokeMapMethod<String, dynamic>('appInfo')) ??
      <String, dynamic>{};
  static Future<void> openPublicLink(String url) =>
      channel.invokeMethod<void>('openPublicLink', url);
  static Future<bool> claimDailyUpdateCheck() async =>
      await channel.invokeMethod<bool>('claimDailyUpdateCheck') ?? false;
  static Future<bool> saveFile(String name, String contents) async =>
      await channel.invokeMethod<bool>('saveFile', {
        'name': name,
        'contents': contents,
      }) ??
      false;
  static Future<String?> openFile() => channel.invokeMethod<String>('openFile');
  static Future<ReminderOptions> reminderOptions() async {
    final value = await channel.invokeMapMethod<String, dynamic>(
      'reminderOptions',
    );
    return ReminderOptions(
      mask: value?['mask'] as int? ?? 0,
      lead: value?['lead'] as int? ?? 10,
    );
  }

  static Future<bool> setReminderOptions(ReminderOptions options) async =>
      await channel.invokeMethod<bool>('setReminderOptions', {
        'mask': options.mask,
        'lead': options.lead,
      }) ??
      false;
  static Future<String?> readSetting(String key) =>
      channel.invokeMethod<String>('readSetting', key);
  static Future<void> writeSetting(String key, String value) =>
      channel.invokeMethod<void>('writeSetting', {'key': key, 'value': value});
  static Future<String?> readCatalogCache(String url) =>
      channel.invokeMethod<String>('readCatalogCache', url);
  static Future<int?> catalogCacheTime(String url) =>
      channel.invokeMethod<int>('catalogCacheTime', url);
  static Future<void> writeCatalogCache(String url, String value) => channel
      .invokeMethod<void>('writeCatalogCache', {'url': url, 'value': value});
  static Future<bool> testNotification() async =>
      await channel.invokeMethod<bool>('testNotification') ?? false;
  static Future<void> syncReminders(String plan) =>
      channel.invokeMethod<void>('syncReminders', plan);
}

/// Local notification preferences, independent of the attendance database.
class ReminderOptions {
  const ReminderOptions({this.mask = 0, this.lead = 10});
  final int mask, lead;
  bool enabled(int flag) => (mask & flag) != 0;
  ReminderOptions toggle(int flag, bool value) =>
      ReminderOptions(mask: value ? mask | flag : mask & ~flag, lead: lead);
  ReminderOptions withLead(int minutes) =>
      ReminderOptions(mask: mask, lead: minutes);
}
