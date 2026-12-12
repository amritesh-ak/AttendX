import 'dart:convert';

import 'package:attendx/core/bunk_budget.dart';
import 'package:attendx/core/catalog.dart';
import 'package:attendx/core/database.dart';
import 'package:attendx/core/reminders.dart';
import 'package:attendx/core/repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('strict 75 percent cannot spend eight absences in thirty classes', () {
    const planned = BunkBudget(
      present: 0,
      absent: 0,
      pending: 0,
      future: 30,
      threshold: 75,
    );
    const actual = BunkBudget(
      present: 18,
      absent: 7,
      pending: 0,
      future: 0,
      threshold: 75,
    );
    expect(planned.semester, 7);
    expect(actual.percentage, 72);
    expect(actual.recoveryPossible, false);
  });
  test('100 percent requirement cannot recover a recorded absence', () {
    const b = BunkBudget(
      present: 9,
      absent: 1,
      pending: 0,
      future: 50,
      threshold: 100,
    );
    expect(b.effective, 0);
    expect(b.semester, 0);
    expect(b.recovery, isNull);
    expect(b.recoveryPossible, false);
  });
  test('catalog can be deliberately empty before official publication', () {
    expect(parseCatalog('{"version":1,"timetables":[]}'), isEmpty);
    expect(
      () => parseCatalog(
        '{"version":1,"timetables":[{"branch":"Mining","semester":6,"url":"http://example.invalid"}]}',
      ),
      throwsFormatException,
    );
  });
  test('no active semester has no reminder queue', () {
    expect(reminderPlan(null, DateTime(2027, 1, 5)), '[]');
  });
  test('finished classes cannot produce late pre-class alerts', () {
    const term = TermRow(
      id: 1,
      title: 'QA',
      startDay: '2027-01-05',
      endDay: '2027-01-05',
      active: true,
    );
    const subject = SubjectRow(
      id: 1,
      semesterId: 1,
      code: 'X1',
      name: 'Fixture',
      threshold: 75,
    );
    const lecture = LectureRow(
      id: 1,
      subjectId: 1,
      slotId: null,
      day: '2027-01-05',
      startMinute: 540,
      endMinute: 600,
      room: '',
      status: 'pending',
    );
    final now = DateTime(2027, 1, 5, 10, 30);
    final data = SemesterSnapshot(
      [term],
      term,
      [subject],
      [],
      [lecture],
      [],
      {},
      now,
    );
    final events = jsonDecode(reminderPlan(data, now)) as List<dynamic>;
    expect(events.where((e) => e['kind'] == 'pre'), isEmpty);
    expect(events.where((e) => e['kind'] == 'daily'), hasLength(1));
  });
}
