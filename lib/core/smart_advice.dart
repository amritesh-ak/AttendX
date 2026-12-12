import 'bunk_budget.dart';
import 'calendar.dart';
import 'database.dart';
import 'repository.dart';

/// Consecutive worst-case misses before/at this lecture; no double-spending.
int upcomingCost(SemesterSnapshot data, LectureRow row, DateTime now) => data
    .forSubject(row.subjectId)
    .where(
      (l) =>
          l.status != 'cancelled' &&
          !hasStarted(l.day, l.startMinute, now) &&
          (l.day.compareTo(row.day) < 0 ||
              (l.day == row.day && l.startMinute <= row.startMinute)),
    )
    .length;

bool safeForLecture(
  SemesterSnapshot data,
  SubjectRow subject,
  LectureRow row,
  DateTime now,
) {
  final b = data.budget(subject, now);
  final cost = upcomingCost(data, row, now);
  return b.historyKnown &&
      row.status != 'cancelled' &&
      !hasStarted(row.day, row.startMinute, now) &&
      cost > 0 &&
      (b.effective ?? 0) >= cost;
}

/// Conditional, confirmed-record-only projection for the next unmarked class.
(double, double) nextProjection(BunkBudget b) => (
  100 * (b.present + 1) / (b.conducted + 1),
  100 * b.present / (b.conducted + 1),
);

String precisePercentage(double? value, int threshold) {
  if (value == null) {
    return 'N/A';
  }
  if (value < threshold &&
      double.parse(value.toStringAsFixed(1)) >= threshold) {
    return '<$threshold%';
  }
  return '${value.toStringAsFixed(1)}%';
}
