import 'dart:convert';
import 'calendar.dart';

class ImportSubject {
  const ImportSubject(this.code, this.name, this.threshold);
  final String code, name;
  final int threshold;
}

class ImportSlot {
  const ImportSlot(this.code, this.weekday, this.start, this.end, this.room);
  final String code, room;
  final int weekday, start, end;
}

class ImportHoliday {
  const ImportHoliday(this.day, this.label);
  final String day, label;
}

class TimetableImport {
  const TimetableImport(
    this.title,
    this.start,
    this.end,
    this.subjects,
    this.slots,
    this.holidays,
  );
  final String title, start, end;
  final List<ImportSubject> subjects;
  final List<ImportSlot> slots;
  final List<ImportHoliday> holidays;

  factory TimetableImport.parse(String input) {
    if (input.length > 500000) {
      throw const FormatException('JSON is too large.');
    }
    final data = jsonDecode(
      input.startsWith('\uFEFF') ? input.substring(1) : input,
    );
    if (data is! Map<String, dynamic> || data['version'] != 1) {
      throw const FormatException(
        'Expected a version 1 timetable JSON object.',
      );
    }
    String text(Map<String, dynamic> row, String key, {bool optional = false}) {
      final value = row[key];
      if (optional && value == null) {
        return '';
      }
      if (value is! String || (!optional && value.trim().isEmpty)) {
        throw FormatException('Invalid or missing $key.');
      }
      return value.trim();
    }

    int integer(Map<String, dynamic> row, String key, {int? fallback}) {
      final raw = row[key] ?? fallback;
      final value = key == 'threshold' && raw is String
          ? int.tryParse(raw.trim().replaceFirst(RegExp(r'%$'), '').trim())
          : raw;
      if (value is! int) {
        throw FormatException('Expected integer $key.');
      }
      return value;
    }

    List<Map<String, dynamic>> rows(String key, {bool optional = false}) {
      final value = data[key];
      if (optional && value == null) {
        return [];
      }
      if (value is! List || value.any((row) => row is! Map<String, dynamic>)) {
        throw FormatException('Expected a list of objects for $key.');
      }
      return value.cast<Map<String, dynamic>>();
    }

    final title = text(data, 'semester');
    final start = text(data, 'start');
    final end = text(data, 'end');
    validateTerm(start, end);
    final subjects = <ImportSubject>[];
    final codes = <String>{};
    final subjectRows = rows('subjects');
    if (subjectRows.isEmpty || subjectRows.length > 60) {
      throw const FormatException('Provide 1–60 subjects.');
    }
    for (final row in subjectRows) {
      final code = text(row, 'code').toUpperCase();
      final threshold = integer(row, 'threshold', fallback: 75);
      if (!codes.add(code)) {
        throw FormatException('Duplicate subject code: $code.');
      }
      if (threshold < 1 || threshold > 100) {
        throw FormatException(
          'Invalid attendance threshold for $code (1–100).',
        );
      }
      subjects.add(ImportSubject(code, text(row, 'name'), threshold));
    }
    final slots = <ImportSlot>[];
    final slotRows = rows('slots');
    if (slotRows.length > 150) {
      throw const FormatException('At most 150 timetable slots.');
    }
    for (final row in slotRows) {
      final code = text(row, 'code').toUpperCase();
      final weekday = integer(row, 'weekday');
      final from = parseTime(text(row, 'start'));
      final to = parseTime(text(row, 'end'));
      validateSlot(weekday, from, to);
      if (!codes.contains(code)) {
        throw FormatException('Unknown subject $code.');
      }
      if (slots.any(
        (s) =>
            s.code == code &&
            s.weekday == weekday &&
            s.start < to &&
            from < s.end,
      )) {
        throw const FormatException('Duplicate timetable slot.');
      }
      slots.add(
        ImportSlot(code, weekday, from, to, text(row, 'room', optional: true)),
      );
    }
    final holidays = <ImportHoliday>[];
    final days = <String>{};
    for (final row in rows('holidays', optional: true)) {
      final day = text(row, 'date');
      parseDay(day);
      if (day.compareTo(start) < 0 ||
          day.compareTo(end) > 0 ||
          !days.add(day)) {
        throw const FormatException(
          'Holiday outside semester or duplicate holiday.',
        );
      }
      holidays.add(ImportHoliday(day, text(row, 'label')));
    }
    return TimetableImport(title, start, end, subjects, slots, holidays);
  }
}
