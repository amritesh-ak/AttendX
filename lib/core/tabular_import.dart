import 'dart:convert';

import 'calendar.dart';
import 'import_data.dart';

/// Accepts tab-separated spreadsheet cells or pipe-separated text.
/// Existing JSON validation remains the single validation path.
TimetableImport parseTabularTimetable({
  required String title,
  required String start,
  required String end,
  required String subjects,
  required String slots,
  String holidays = '',
}) {
  if (subjects.length + slots.length + holidays.length > 500000) {
    throw const FormatException('Timetable text is too large.');
  }
  List<List<String>> rows(String input, String label, int min, int max) {
    final result = <List<String>>[];
    final lines = const LineSplitter().convert(input);
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (line.trim().isEmpty) {
        continue;
      }
      final cells = line
          .split(line.contains('\t') ? '\t' : '|')
          .map((cell) => cell.trim())
          .toList();
      while (cells.length > max && cells.last.isEmpty) {
        cells.removeLast();
      }
      if (cells.length < min || cells.length > max) {
        throw FormatException(
          '$label row ${i + 1}: expected $min–$max columns.',
        );
      }
      result.add(cells);
    }
    return result;
  }

  int weekday(String value) {
    const names = [
      'monday',
      'tuesday',
      'wednesday',
      'thursday',
      'friday',
      'saturday',
      'sunday',
    ];
    final raw = value.toLowerCase();
    final lower = raw == 'tues'
        ? 'tue'
        : raw == 'thurs' || raw == 'thur'
        ? 'thu'
        : raw;
    final numeric = int.tryParse(lower);
    if (numeric != null && numeric >= 1 && numeric <= 7) {
      return numeric;
    }
    final index = names.indexWhere(
      (name) => name == lower || name.substring(0, 3) == lower,
    );
    if (index < 0) {
      throw FormatException('Invalid weekday: $value. Use Mon–Sun or 1–7.');
    }
    return index + 1;
  }

  final subjectRows = rows(subjects, 'Subject', 2, 3);
  final slotRows = rows(slots, 'Class', 4, 5);
  final holidayRows = rows(holidays, 'Holiday', 2, 2);
  final data = <String, dynamic>{
    'version': 1,
    'semester': title.trim(),
    'start': start.trim(),
    'end': end.trim(),
    'subjects': [
      for (final row in subjectRows)
        {
          'code': row[0],
          'name': row[1],
          if (row.length == 3 && row[2].isNotEmpty)
            'threshold':
                int.tryParse(row[2].replaceFirst(RegExp(r'%$'), '').trim()) ??
                -1,
        },
    ],
    'slots': [
      for (final row in slotRows)
        {
          'code': row[0],
          'weekday': weekday(row[1]),
          'start': row[2],
          'end': row[3],
          if (row.length == 5) 'room': row[4],
        },
    ],
    'holidays': [
      for (final row in holidayRows) {'date': row[0], 'label': row[1]},
    ],
  };
  return TimetableImport.parse(jsonEncode(data));
}

/// Warn about clashes without rejecting legitimate alternate sections.
List<String> timetableConflicts(TimetableImport input) {
  final result = <String>[];
  for (var i = 0; i < input.slots.length; i++) {
    final a = input.slots[i];
    for (var j = i + 1; j < input.slots.length; j++) {
      final b = input.slots[j];
      if (a.weekday == b.weekday && a.start < b.end && b.start < a.end) {
        result.add(
          '${weekdays[a.weekday - 1]}: ${a.code} ${timeLabel(a.start)}–${timeLabel(a.end)} / ${b.code} ${timeLabel(b.start)}–${timeLabel(b.end)}',
        );
      }
    }
  }
  return result;
}
