import 'package:attendx/core/tabular_import.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('tab and pipe rows use the same validation and default threshold', () {
    final data = parseTabularTimetable(
      title: 'Demo',
      start: '2027-01-05',
      end: '2027-04-30',
      subjects: 'A\tCourse A\t80\r\nB | Course B',
      slots: 'A | Monday | 09:00 | 10:00 | R1\nB\tWed\t10:00\t11:00',
      holidays: '2027-01-26 | Example holiday',
    );
    expect(data.subjects.map((s) => s.threshold), [80, 75]);
    expect(data.slots.map((s) => s.weekday), [1, 3]);
    expect(data.slots.last.room, '');
    expect(data.holidays.single.day, '2027-01-26');
    expect(timetableConflicts(data), isEmpty);
  });
  test('overlapping classes warned, adjacent classes accepted', () {
    final data = parseTabularTimetable(
      title: 'Demo',
      start: '2027-01-05',
      end: '2027-04-30',
      subjects: 'A | Course A\nB | Course B',
      slots:
          'A | 1 | 09:00 | 10:00\nB | Mon | 09:30 | 10:00\nB | Mon | 10:00 | 11:00',
    );
    expect(timetableConflicts(data), hasLength(1));
  });
  test('reject invalid rows, unknown codes and times', () {
    for (final slot in [
      'A | Funday | 09:00 | 10:00',
      'B | Mon | 09:00 | 10:00',
      'A | Mon | 10:00 | 09:00',
      'A | Mon',
    ]) {
      expect(
        () => parseTabularTimetable(
          title: 'Demo',
          start: '2027-01-05',
          end: '2027-04-30',
          subjects: 'A | Course A',
          slots: slot,
        ),
        throwsFormatException,
      );
    }
    expect(
      () => parseTabularTimetable(
        title: 'Demo',
        start: '2027-01-05',
        end: '2027-04-30',
        subjects: 'A | Course A | bad',
        slots: '',
      ),
      throwsFormatException,
    );
  });
}
