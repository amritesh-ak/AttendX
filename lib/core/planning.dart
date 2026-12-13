import 'dart:convert';
import 'calendar.dart';
import 'database.dart';
import 'repository.dart';

class PlannedClass {
  const PlannedClass(this.subjectId, this.day, this.start, this.end, this.room);
  final int subjectId, start, end;
  final String day, room;
  String get key => '$subjectId/$day/$start/$end';
}

/// Read-only forecast. Existing lecture rows override recurring slots, including cancellations.
List<PlannedClass> futureClasses(
  SemesterSnapshot data,
  DateTime now,
  String through,
) {
  final term = data.term;
  if (term == null) {
    return [];
  }
  parseDay(through);
  final actual = <String, LectureRow>{};
  final result = <String, PlannedClass>{};
  for (final row in data.lectures) {
    final item = PlannedClass(
      row.subjectId,
      row.day,
      row.startMinute,
      row.endMinute,
      row.room,
    );
    actual[item.key] = row;
    if ((row.status == 'pending' || row.status == 'present') &&
        row.day.compareTo(through) <= 0 &&
        !hasStarted(row.day, row.startMinute, now)) {
      result[item.key] = item;
    }
  }
  final holidays = data.holidays.map((h) => h.day).toSet();
  final today = dayKey(now);
  for (
    var date = parseDay(
      today.compareTo(term.startDay) < 0 ? term.startDay : today,
    );
    ;
    date = addDay(date)
  ) {
    final day = dayKey(date);
    if (day.compareTo(through) > 0 || day.compareTo(term.endDay) > 0) {
      break;
    }
    if (holidays.contains(day)) {
      continue;
    }
    for (final slot in data.patterns.where(
      (s) =>
          s.weekday == date.weekday &&
          slotApplies(s, day) &&
          data.subjects.any(
            (subject) =>
                subject.id == s.subjectId && subjectApplies(subject, day),
          ),
    )) {
      if (day.compareTo(data.preferences[slot.subjectId]?.cutoff ?? '') < 0 ||
          hasStarted(day, slot.startMinute, now)) {
        continue;
      }
      final item = PlannedClass(
        slot.subjectId,
        day,
        slot.startMinute,
        slot.endMinute,
        slot.room,
      );
      if (!actual.containsKey(item.key)) {
        result[item.key] = item;
      }
    }
  }
  return result.values.toList()..sort((a, b) {
    final day = a.day.compareTo(b.day);
    return day != 0 ? day : a.start.compareTo(b.start);
  });
}

class Forecast {
  const Forecast(
    this.subject,
    this.missed,
    this.attended,
    this.before,
    this.after,
    this.meetsTarget,
    this.meetsRequirement,
  );
  final SubjectRow subject;
  final int missed, attended;
  final double? before, after;
  final bool? meetsTarget, meetsRequirement;
}

/// Assumes every scheduled class before the selected window is attended;
/// all classes within the selected window are missed. Never mutates data.
List<Forecast> simulateAbsence(
  SemesterSnapshot data,
  DateTime now,
  String from,
  String through,
) {
  final a = parseDay(from), b = parseDay(through);
  if (a.isBefore(parseDay(dayKey(now))) ||
      b.isBefore(a) ||
      data.term == null ||
      through.compareTo(data.term!.endDay) > 0 ||
      from.compareTo(data.term!.startDay) < 0) {
    throw const FormatException(
      'Choose a future date range inside your semester.',
    );
  }
  final classes = futureClasses(data, now, through);
  return data.subjects.map((subject) {
    final stats = data.stats(subject);
    final planned = classes.where((l) => l.subjectId == subject.id);
    final missed = planned.where((l) => l.day.compareTo(from) >= 0).length;
    final attended = planned.length - missed;
    final total = stats.total + planned.length;
    final present = stats.present + attended;
    final reliable =
        data.historyKnown(subject.id) &&
        !data.hasUnresolved(subject.id, now) &&
        total > 0;
    return Forecast(
      subject,
      missed,
      attended,
      stats.percentage,
      reliable ? present * 100 / total : null,
      reliable ? present * 100 >= data.target(subject) * total : null,
      reliable ? present * 100 >= subject.threshold * total : null,
    );
  }).toList();
}

String shareTimetable(SemesterSnapshot data) {
  final term = data.term;
  if (term == null || data.subjects.isEmpty) {
    throw const FormatException('Set up a semester and subjects first.');
  }
  return const JsonEncoder.withIndent('  ').convert({
    'version': 1,
    'semester': term.title,
    'start': term.startDay,
    'end': term.endDay,
    'subjects': [
      for (final s in data.subjects)
        {'code': s.code, 'name': s.name, 'threshold': s.threshold},
    ],
    'slots': [
      for (final s in data.slots)
        {
          'code': data.subjects.firstWhere((x) => x.id == s.subjectId).code,
          'weekday': s.weekday,
          'start': timeLabel(s.startMinute),
          'end': timeLabel(s.endMinute),
          'room': s.room,
        },
    ],
    'holidays': [
      for (final h in data.holidays) {'date': h.day, 'label': h.label},
    ],
  });
}
