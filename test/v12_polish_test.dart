import 'dart:convert';
import 'package:attendx/core/database.dart';
import 'package:attendx/core/platform.dart';
import 'package:attendx/core/reminders.dart';
import 'package:attendx/core/repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const term = TermRow(
    id: 1,
    title: 'Fixture',
    startDay: '2026-12-01',
    endDay: '2026-12-31',
    active: true,
  );
  const subject = SubjectRow(
    id: 1,
    semesterId: 1,
    code: 'QA1',
    name: 'Fixture course',
    threshold: 75,
  );
  const other = SubjectRow(
    id: 2,
    semesterId: 1,
    code: 'QA2',
    name: 'Other course',
    threshold: 75,
  );
  const prefs = PreferenceRow(
    subjectId: 1,
    cutoff: '2026-12-11',
    priorPresent: 16,
    priorAbsent: 4,
    historyKnown: true,
    target: 0,
  );
  final now = DateTime(2026, 12, 11, 8);
  LectureRow lecture(
    int id,
    int subjectId,
    int start,
    String status, {
    int? end,
  }) => LectureRow(
    id: id,
    subjectId: subjectId,
    slotId: null,
    day: '2026-12-11',
    startMinute: start,
    endMinute: end ?? start + 60,
    room: 'QA room',
    status: status,
  );
  SemesterSnapshot snapshot(List<LectureRow> rows) => SemesterSnapshot(
    [term],
    term,
    [subject, other],
    [],
    rows,
    [],
    {1: prefs},
    now,
  );
  List<Map<String, dynamic>> events(SemesterSnapshot data, DateTime time) =>
      (jsonDecode(reminderPlan(data, time)) as List)
          .cast<Map<String, dynamic>>();

  test('notification flags are independent and lead time is preserved', () {
    const initial = ReminderOptions();
    final selected = initial.toggle(1, true).toggle(2, true).withLead(15);
    expect(selected.mask, 3);
    expect(selected.enabled(4), isFalse);
    expect(selected.toggle(1, false).mask, 2);
    expect(selected.toggle(1, false).lead, 15);
    expect(initial.mask, 0);
  });
  test('pre-class advice does not spend the same earned bunk twice', () {
    final data = snapshot([
      lecture(1, 1, 540, 'pending'),
      lecture(2, 2, 600, 'pending'),
      lecture(3, 1, 660, 'pending'),
    ]);
    final pre = events(
      data,
      now,
    ).where((e) => e['kind'] == 'pre' && e['title'] == subject.name).toList();
    expect(pre, hasLength(2));
    expect(pre.first['body'], contains('Safe in last saved calculation'));
    expect(pre.last['body'], contains('Check bunk safety'));
    expect(
      pre.first['expires'],
      DateTime(2026, 12, 11, 9).millisecondsSinceEpoch,
    );
  });
  test(
    'simultaneous same-subject slots cannot each advertise the single shared bunk',
    () {
      final data = snapshot([
        lecture(1, 1, 540, 'pending'),
        lecture(2, 1, 540, 'pending', end: 630),
      ]);
      final pre = events(data, now).where((e) => e['kind'] == 'pre');
      expect(pre, hasLength(2));
      expect(
        pre.every((e) => (e['body'] as String).contains('Check bunk safety')),
        isTrue,
      );
    },
  );
  test(
    'daily reminder uses last noncancelled lecture and disappears after marking',
    () {
      final data = snapshot([
        lecture(1, 1, 540, 'pending'),
        lecture(2, 2, 600, 'present'),
        lecture(3, 1, 660, 'cancelled'),
      ]);
      final daily = events(data, now).singleWhere((e) => e['kind'] == 'daily');
      expect(daily['at'], DateTime(2026, 12, 11, 11).millisecondsSinceEpoch);
      expect(
        events(
          data,
          now,
        ).any((e) => (e['id'] as String).contains('/pre/1/2026-12-11/660/720')),
        isFalse,
      );
      final allMarked = snapshot([
        lecture(1, 1, 540, 'present'),
        lecture(2, 2, 600, 'present'),
        lecture(3, 1, 660, 'cancelled'),
      ]);
      expect(events(allMarked, now).any((e) => e['kind'] == 'daily'), isFalse);
    },
  );
  test('budget cache changes when a planned present begins', () {
    final data = snapshot([lecture(1, 1, 540, 'present')]);
    expect(data.budget(subject, now).present, 16);
    expect(data.budget(subject, now).future, 1);
    final starts = DateTime(2026, 12, 11, 9);
    expect(data.budget(subject, starts).present, 17);
    expect(data.budget(subject, starts).future, 0);
  });
}
