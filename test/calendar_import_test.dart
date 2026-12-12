import 'package:attendx/core/calendar.dart';
import 'package:attendx/core/import_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('date validation rejects normalized impossible dates', () {
    expect(() => parseDay('2026-02-30'), throwsFormatException);
    expect(dayKey(parseDay('2028-02-29')), '2028-02-29');
    expect(dayKey(addDay(parseDay('2026-12-31'))), '2027-01-01');
  });
  test('time and exact lecture end boundary', () {
    expect(parseTime('09:30'), 570);
    expect(timeLabel(570), '09:30');
    expect(() => parseTime('24:00'), throwsFormatException);
    expect(hasEnded('2026-12-11', 570, DateTime(2026, 12, 11, 9, 29)), isFalse);
    expect(hasEnded('2026-12-11', 570, DateTime(2026, 12, 11, 9, 30)), isTrue);
    expect(hasEnded('2026-12-12', 0, DateTime(2026, 12, 11, 23, 59)), isFalse);
  });
  test('import rejects unknown versions and subject references', () {
    expect(() => TimetableImport.parse('{"version":2}'), throwsFormatException);
    expect(
      () => TimetableImport.parse(
        '''{"version":1,"semester":"Demo","start":"2026-12-01","end":"2026-12-31","subjects":[{"code":"A","name":"A"}],"slots":[{"code":"B","weekday":1,"start":"09:00","end":"10:00"}]}''',
      ),
      throwsFormatException,
    );
  });
}
