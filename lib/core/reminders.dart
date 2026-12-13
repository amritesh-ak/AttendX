import 'dart:convert';
import 'calendar.dart';
import 'planning.dart';
import 'repository.dart';

DateTime _at(String day, int minute) {
  final date = parseDay(day);
  return DateTime(date.year, date.month, date.day, minute ~/ 60, minute % 60);
}

/// A local notification queue. No database writes are made by Android alarms.
/// Pre-class advice is a conservative bound from the last recorded snapshot.
String reminderPlan(SemesterSnapshot? data, DateTime now) {
  if (data == null || data.term == null) {
    return '[]';
  }
  final term = data.term!;
  final events = <Map<String, Object>>[];
  final planned = <String, PlannedClass>{};
  for (final l in futureClasses(data, now, term.endDay)) {
    planned[l.key] = l;
  }
  final dailyEnd = <String, int>{};
  final pending = <String, int>{};
  void day(String d, int end, bool unmarked) {
    if (d.compareTo(dayKey(now)) < 0) {
      return;
    }
    if (end > (dailyEnd[d] ?? -1)) {
      dailyEnd[d] = end;
    }
    if (unmarked) {
      pending[d] = (pending[d] ?? 0) + 1;
    }
  }

  for (final row in data.lectures.where((l) => l.status != 'cancelled')) {
    day(row.day, row.endMinute, row.status == 'pending');
  }
  final rowKeys = data.lectures
      .map((l) => '${l.subjectId}/${l.day}/${l.startMinute}/${l.endMinute}')
      .toSet();
  final classes = planned.values.toList()
    ..sort((a, b) => _at(a.day, a.start).compareTo(_at(b.day, b.start)));
  final budgets = {
    for (final subject in data.subjects) subject.id: data.budget(subject, now),
  };
  final subjects = {for (final subject in data.subjects) subject.id: subject};
  final earlierCounts = <int, int>{};
  final sameStartCounts = <int, int>{};
  final groupSizes = <String, int>{};
  for (final item in classes) {
    final key = '${item.subjectId}/${item.day}/${item.start}';
    groupSizes.update(key, (n) => n + 1, ifAbsent: () => 1);
  }
  DateTime? previousStart;
  for (final l in classes) {
    if (!rowKeys.contains(l.key)) {
      day(l.day, l.end, true);
    }
    final subject = subjects[l.subjectId]!;
    final starts = _at(l.day, l.start);
    final alert = starts.subtract(const Duration(minutes: 10));
    if (!starts.isAfter(now)) {
      continue;
    }
    final budget = budgets[subject.id]!;
    if (previousStart != starts) {
      for (final entry in sameStartCounts.entries) {
        earlierCounts.update(
          entry.key,
          (n) => n + entry.value,
          ifAbsent: () => entry.value,
        );
      }
      sameStartCounts.clear();
      previousStart = starts;
    }
    final earlier = earlierCounts[subject.id] ?? 0;
    sameStartCounts.update(subject.id, (n) => n + 1, ifAbsent: () => 1);
    // Never assume earlier upcoming attendance. Treat each as a possible absence.
    final safe =
        budget.historyKnown &&
        budget.present * 100 >=
            subject.threshold *
                (budget.conservativeTotal +
                    earlier +
                    groupSizes['${l.subjectId}/${l.day}/${l.start}']!);
    events.add({
      'id': '${term.id}/pre/${l.key}',
      'at': alert.millisecondsSinceEpoch,
      'expires': starts.millisecondsSinceEpoch,
      'day': l.day,
      'minute': l.start,
      'kind': 'pre',
      'title': subject.name,
      'body':
          '${timeLabel(l.start)}${l.room.isEmpty ? '' : ' · ${l.room}'} · ${budget.percentage == null ? 'N/A' : '${budget.percentage!.toStringAsFixed(1)}%'} last recorded. ${safe ? 'Safe in last saved calculation; verify before bunking.' : 'Check bunk safety in AttendX.'}',
    });
  }
  for (final entry in pending.entries) {
    final end = _at(entry.key, dailyEnd[entry.key]!);
    final expiry = addDay(parseDay(entry.key));
    if (!expiry.isAfter(now)) {
      continue;
    }
    events.add({
      'id': '${term.id}/daily/${entry.key}',
      'at': end.millisecondsSinceEpoch,
      'expires': expiry.millisecondsSinceEpoch,
      'day': entry.key,
      'minute': dailyEnd[entry.key]!,
      'kind': 'daily',
      'title': 'Attendance check',
      'body': 'Review any unmarked classes from ${entry.key}.',
    });
  }
  for (final subject in data.subjects) {
    final b = budgets[subject.id]!;
    final critical = b.recoveryPossible == false;
    final low =
        b.historyKnown &&
        b.conducted > 0 &&
        b.present * 100 < subject.threshold * b.conducted;
    if (critical || low) {
      events.add({
        'id': '${term.id}/low/${subject.id}/${critical ? 'critical' : 'low'}',
        'at': now.millisecondsSinceEpoch,
        'expires': addDay(now).millisecondsSinceEpoch,
        'kind': 'low',
        'title': '${subject.code} · Attendance warning',
        'body': critical
            ? 'Recovery may be impossible under the current schedule. Review attendance.'
            : 'Recorded attendance is below ${subject.threshold}%.',
      });
    }
  }
  // Keep the nearest events if an unusually large semester exceeds the native queue.
  events.sort((a, b) => (a['at'] as int).compareTo(b['at'] as int));
  final encoded = <String>[];
  var size = 2; // JSON array delimiters.
  for (final event in events.take(5000)) {
    final row = jsonEncode(event);
    if (size + row.length + 1 > 1900000) {
      break;
    }
    encoded.add(row);
    size += row.length + 1;
  }
  return '[${encoded.join(',')}]';
}
