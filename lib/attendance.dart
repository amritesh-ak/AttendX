enum LectureStatus { present, absent, cancelled }

class SubjectAttendance {
  SubjectAttendance({
    required this.code,
    required this.name,
    this.threshold = 75,
    this.priorPresent = 0,
    this.priorAbsent = 0,
    Iterable<LectureStatus> lectures = const [],
  }) : assert(threshold > 0 && threshold <= 100),
       lectures = List.unmodifiable(lectures);

  final String code;
  final String name;
  final int threshold, priorPresent, priorAbsent;
  final List<LectureStatus> lectures;

  int get present =>
      priorPresent + lectures.where((s) => s == LectureStatus.present).length;
  int get absent =>
      priorAbsent + lectures.where((s) => s == LectureStatus.absent).length;
  int get cancelled =>
      lectures.where((s) => s == LectureStatus.cancelled).length;
  int get total => present + absent;
  double? get percentage => total == 0 ? null : present * 100 / total;

  // Use integer arithmetic so exact threshold boundaries are handled correctly.
  int get safeBunks {
    final remaining = (present * 100 ~/ threshold) - total;
    return remaining > 0 ? remaining : 0;
  }

  bool get canSkipNext => present * 100 >= threshold * (total + 1);

  /// Number of consecutive present classes needed to reach the threshold.
  /// Null means recovery is impossible without correcting past records.
  int? get classesToRecover {
    final deficit = threshold * total - present * 100;
    if (deficit <= 0) {
      return 0;
    }
    if (threshold == 100) {
      return null;
    }
    final gain = 100 - threshold;
    return (deficit + gain - 1) ~/ gain;
  }

  SubjectAttendance record(LectureStatus status) => SubjectAttendance(
    code: code,
    name: name,
    threshold: threshold,
    priorPresent: priorPresent,
    priorAbsent: priorAbsent,
    lectures: [...lectures, status],
  );

  SubjectAttendance undoLast() => lectures.isEmpty
      ? this
      : SubjectAttendance(
          code: code,
          name: name,
          threshold: threshold,
          priorPresent: priorPresent,
          priorAbsent: priorAbsent,
          lectures: lectures.take(lectures.length - 1),
        );

  SubjectAttendance withThreshold(int value) => SubjectAttendance(
    code: code,
    name: name,
    threshold: value,
    priorPresent: priorPresent,
    priorAbsent: priorAbsent,
    lectures: lectures,
  );
}
