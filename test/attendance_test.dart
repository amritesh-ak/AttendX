import 'package:attendx/attendance.dart';
import 'package:flutter_test/flutter_test.dart';

SubjectAttendance sample(int present, int absent, {int threshold = 75}) =>
    SubjectAttendance(
      code: 'TEST',
      name: 'Test',
      threshold: threshold,
      lectures: [
        ...List.filled(present, LectureStatus.present),
        ...List.filled(absent, LectureStatus.absent),
      ],
    );

void main() {
  test('safe bunks are consecutive absences that preserve threshold', () {
    final data = sample(18, 2);
    expect(data.percentage, 90);
    expect(data.safeBunks, 4);
    expect(data.canSkipNext, isTrue);
    var updated = data;
    for (var i = 0; i < 4; i++) {
      updated = updated.record(LectureStatus.absent);
    }
    expect(updated.percentage, 75);
    expect(updated.safeBunks, 0);
    expect(updated.canSkipNext, isFalse);
  });
  test('cancellation does not affect attendance; undo removes last record', () {
    final data = sample(12, 4);
    final updated = data.record(LectureStatus.cancelled);
    expect(updated.total, 16);
    expect(updated.cancelled, 1);
    expect(updated.percentage, 75);
    expect(updated.undoLast().lectures, data.lectures);
  });
  test('no lectures and below threshold', () {
    expect(sample(0, 0).percentage, isNull);
    expect(sample(0, 0).canSkipNext, isFalse);
    expect(sample(10, 5).safeBunks, 0);
  });
  test('recovery count is exact and handles impossible recovery', () {
    expect(sample(10, 5).classesToRecover, 5);
    expect(sample(2, 1).classesToRecover, 1);
    expect(sample(12, 4).classesToRecover, 0);
    expect(sample(10, 1, threshold: 100).classesToRecover, isNull);
    expect(sample(0, 0).classesToRecover, 0);
  });
  test('safe bunks and recovery agree with integer threshold checks', () {
    for (final threshold in [1, 50, 75, 80, 99, 100]) {
      for (var present = 0; present <= 10; present++) {
        for (var absent = 0; absent <= 10; absent++) {
          final stats = sample(present, absent, threshold: threshold);
          final deficit = threshold * stats.total - 100 * present;
          if (deficit <= 0) {
            expect(
              100 * present,
              greaterThanOrEqualTo(threshold * (stats.total + stats.safeBunks)),
            );
            expect(
              100 * present,
              lessThan(threshold * (stats.total + stats.safeBunks + 1)),
            );
          } else {
            expect(stats.safeBunks, 0);
          }
          final n = stats.classesToRecover;
          if (n == null) {
            expect(threshold, 100);
            expect(absent, greaterThan(0));
          } else {
            expect(
              100 * (present + n),
              greaterThanOrEqualTo(threshold * (stats.total + n)),
            );
            if (n > 0) {
              expect(
                100 * (present + n - 1),
                lessThan(threshold * (stats.total + n - 1)),
              );
            }
          }
        }
      }
    }
  });
  test('subject-specific threshold and 100 percent boundary', () {
    expect(sample(10, 5).withThreshold(50).safeBunks, 5);
    expect(sample(10, 0, threshold: 100).safeBunks, 0);
  });
}
