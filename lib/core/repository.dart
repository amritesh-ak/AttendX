import 'package:drift/drift.dart';
import '../attendance.dart';
import 'calendar.dart';
import 'bunk_budget.dart';
import 'database.dart';
import 'import_data.dart';

bool slotApplies(SlotRow s, String day) =>
    day.compareTo(s.effectiveDay) >= 0 &&
    (s.untilDay != null ? day.compareTo(s.untilDay!) < 0 : s.active);

bool subjectApplies(SubjectRow s, String day) =>
    day.compareTo(s.teachingStart ?? '') >= 0 &&
    (s.teachingEnd == null || day.compareTo(s.teachingEnd!) <= 0);

enum BunkAdvice { unresolved, noClass, noUpcoming, noRecords, safe, attend }

final _subjectRows = Expando<Map<int, List<LectureRow>>>();
final _snapshotBudgets = Expando<Map<int, BunkBudget>>();
final _snapshotBudgetMinutes = Expando<int>();
final _snapshotOverlaps = Expando<Map<int, bool>>();

class SemesterSnapshot {
  const SemesterSnapshot(
    this.terms,
    this.term,
    this.subjects,
    this.slots,
    this.lectures,
    this.holidays, [
    this.preferences = const {},
    this.asOf,
    this.scheduleHistory,
  ]);
  final List<TermRow> terms;
  final TermRow? term;
  final List<SubjectRow> subjects;
  final List<SlotRow> slots;
  final List<LectureRow> lectures;
  final List<HolidayRow> holidays;
  final Map<int, PreferenceRow> preferences;
  final DateTime? asOf;
  final List<SlotRow>? scheduleHistory;
  List<SlotRow> get patterns => scheduleHistory ?? slots;
  bool hasConflictingRecords(int id) {
    final cache = _snapshotOverlaps[this] ?? <int, bool>{};
    _snapshotOverlaps[this] = cache;
    return cache.putIfAbsent(id, () {
      final rows = forSubject(id).where((r) => r.status != 'cancelled').toList()
        ..sort((a, b) {
          final day = a.day.compareTo(b.day);
          return day != 0 ? day : a.startMinute.compareTo(b.startMinute);
        });
      String? day;
      var end = 0;
      for (final row in rows) {
        if (row.day != day) {
          day = row.day;
          end = 0;
        }
        if (row.startMinute < end) {
          return true;
        }
        if (row.endMinute > end) {
          end = row.endMinute;
        }
      }
      return false;
    });
  }

  bool historyKnown(int id) =>
      (preferences[id]?.historyKnown ?? true) && !hasConflictingRecords(id);
  int target(SubjectRow subject) {
    final value = preferences[subject.id]?.target ?? 0;
    return value > subject.threshold ? value : subject.threshold;
  }

  SubjectAttendance targetStats(SubjectRow subject) =>
      stats(subject).withThreshold(target(subject));

  List<LectureRow> forSubject(int id) {
    var index = _subjectRows[this];
    if (index == null) {
      index = <int, List<LectureRow>>{};
      for (final row in lectures) {
        (index[row.subjectId] ??= <LectureRow>[]).add(row);
      }
      index = index.map(
        (key, value) => MapEntry(key, List<LectureRow>.unmodifiable(value)),
      );
      _subjectRows[this] = index;
    }
    return index[id] ?? const <LectureRow>[];
  }

  List<LectureRow> endedPending(DateTime now) => lectures
      .where(
        (lecture) =>
            lecture.status == 'pending' &&
            hasEnded(lecture.day, lecture.endMinute, now),
      )
      .toList();

  /// Previous calendar days only: today's bulk flow is deliberately separate.
  List<LectureRow> previousPending(DateTime now, {int? subjectId}) => lectures
      .where(
        (l) =>
            l.status == 'pending' &&
            l.day.compareTo(dayKey(now)) < 0 &&
            (subjectId == null || l.subjectId == subjectId),
      )
      .toList();

  bool hasUnresolved(int subjectId, DateTime now) => forSubject(subjectId).any(
    (lecture) =>
        lecture.status == 'pending' &&
        hasStarted(lecture.day, lecture.startMinute, now),
  );

  int unresolvedCount(int id, DateTime now) => forSubject(id)
      .where(
        (l) => l.status == 'pending' && hasStarted(l.day, l.startMinute, now),
      )
      .length;

  // Date-wise forecast, with stored instances overriding timetable occurrences.
  int remainingCount(int id, DateTime now) {
    final t = term;
    if (t == null) {
      return 0;
    }
    final rows = forSubject(id);
    final keys = rows
        .map((l) => '${l.day}/${l.startMinute}/${l.endMinute}')
        .toSet();
    var count = rows
        .where(
          (l) =>
              l.status != 'cancelled' &&
              !hasStarted(l.day, l.startMinute, now) &&
              l.day.compareTo(t.endDay) <= 0,
        )
        .length;
    final excluded = holidays.map((h) => h.day).toSet();
    final subject = subjects.firstWhere((s) => s.id == id);
    final subjectPatterns = patterns.where((s) => s.subjectId == id).toList();
    final today = dayKey(now);
    for (
      var date = parseDay(today.compareTo(t.startDay) < 0 ? t.startDay : today);
      dayKey(date).compareTo(t.endDay) <= 0;
      date = addDay(date)
    ) {
      final day = dayKey(date);
      if (excluded.contains(day)) {
        continue;
      }
      for (final slot in subjectPatterns.where(
        (s) =>
            s.weekday == date.weekday &&
            slotApplies(s, day) &&
            subjectApplies(subject, day) &&
            day.compareTo(preferences[id]?.cutoff ?? '') >= 0 &&
            !hasStarted(day, s.startMinute, now),
      )) {
        if (keys.add('$day/${slot.startMinute}/${slot.endMinute}')) {
          count++;
        }
      }
    }
    return count;
  }

  BunkBudget budget(SubjectRow subject, DateTime now) {
    final minute = now.millisecondsSinceEpoch ~/ 60000;
    if (_snapshotBudgetMinutes[this] != minute) {
      _snapshotBudgetMinutes[this] = minute;
      _snapshotBudgets[this] = <int, BunkBudget>{};
    }
    return _snapshotBudgets[this]!.putIfAbsent(
      subject.id * 101 + subject.threshold,
      () {
        final a = stats(subject, now);
        return BunkBudget(
          present: a.present,
          absent: a.absent,
          pending: unresolvedCount(subject.id, now),
          future: remainingCount(subject.id, now),
          threshold: subject.threshold,
          historyKnown: historyKnown(subject.id),
        );
      },
    );
  }

  BunkAdvice advice(SubjectRow subject, DateTime now) {
    final today = forSubject(subject.id).where((l) => l.day == dayKey(now));
    if (today.isEmpty) {
      return BunkAdvice.noClass;
    }
    if (!today.any(
      (l) => l.status != 'cancelled' && !hasStarted(l.day, l.startMinute, now),
    )) {
      return BunkAdvice.noUpcoming;
    }
    final b = budget(subject, now);
    if (!b.historyKnown) {
      return BunkAdvice.unresolved;
    }
    if ((b.effective ?? 0) > 0) {
      return BunkAdvice.safe;
    }
    if (b.pending > 0) {
      return BunkAdvice.unresolved;
    }
    if (b.conducted == 0) {
      return BunkAdvice.noRecords;
    }
    return BunkAdvice.attend;
  }

  SubjectAttendance stats(SubjectRow subject, [DateTime? at]) {
    final now = at ?? asOf ?? DateTime.now();
    return SubjectAttendance(
      code: subject.code,
      name: subject.name,
      threshold: subject.threshold,
      priorPresent: preferences[subject.id]?.priorPresent ?? 0,
      priorAbsent: preferences[subject.id]?.priorAbsent ?? 0,
      lectures: forSubject(subject.id)
          .where(
            (l) =>
                l.status == 'cancelled' ||
                (l.status != 'pending' &&
                    hasStarted(l.day, l.startMinute, now)),
          )
          .map((l) => LectureStatus.values.byName(l.status)),
    );
  }
}

class AttendanceRepository {
  AttendanceRepository(this.db);
  final AppDatabase db;
  final Set<int> _undoable = {};
  List<int>? _lastBulk;
  Map<int, (String, String)>? _corrections;
  Object? _correctionToken;

  /// Explicit selection, optimistic concurrency check, atomic writes.
  /// Present and absent require a started lecture in all marking flows.
  Future<Object> correctSelected(
    Map<int, String> expected,
    String status,
    DateTime now,
  ) => db.transaction(() async {
    if (!['pending', 'present', 'absent', 'cancelled'].contains(status) ||
        expected.isEmpty) {
      throw const FormatException(
        'Select lectures and a valid attendance status.',
      );
    }
    final active = await (db.select(
      db.semesters,
    )..where((t) => t.active.equals(true))).getSingle();
    final subjects = await (db.select(
      db.subjects,
    )..where((s) => s.semesterId.equals(active.id))).get();
    final ids = subjects.map((s) => s.id).toSet();
    final changes = <int, (String, String)>{};
    for (final entry in expected.entries) {
      final row = await (db.select(
        db.lectureInstances,
      )..where((l) => l.id.equals(entry.key))).getSingleOrNull();
      if (row == null ||
          !ids.contains(row.subjectId) ||
          row.status != entry.value) {
        throw const FormatException(
          'Attendance changed. Refresh and select again.',
        );
      }
      if (row.day.compareTo(dayKey(now)) > 0 ||
          ((status == 'present' || status == 'absent') &&
              !hasStarted(row.day, row.startMinute, now))) {
        throw const FormatException(
          'Present/Absent require a started lecture; cancellation is available today.',
        );
      }
      if (row.status != status) {
        changes[row.id] = (row.status, status);
      }
    }
    for (final id in changes.keys) {
      await (db.update(db.lectureInstances)..where((l) => l.id.equals(id)))
          .write(LectureInstancesCompanion(status: Value(status)));
    }
    if (status != 'cancelled') {
      for (final entry in changes.entries.where(
        (e) => e.value.$1 == 'cancelled',
      )) {
        final row = await (db.select(
          db.lectureInstances,
        )..where((l) => l.id.equals(entry.key))).getSingle();
        final clashes =
            await (db.select(db.lectureInstances)..where(
                  (l) =>
                      l.subjectId.equals(row.subjectId) &
                      l.day.equals(row.day) &
                      l.id.equals(row.id).not() &
                      l.status.equals('cancelled').not() &
                      l.startMinute.isSmallerThanValue(row.endMinute) &
                      l.endMinute.isBiggerThanValue(row.startMinute),
                ))
                .get();
        if (clashes.isNotEmpty) {
          throw const FormatException(
            'Restoring selected classes would overlap another class.',
          );
        }
      }
    }
    clearUndo();
    _corrections = changes;
    return _correctionToken = Object();
  });

  Future<void> undoCorrection(Object token) => db.transaction(() async {
    if (!identical(token, _correctionToken)) {
      return;
    }
    for (final entry in (_corrections ?? <int, (String, String)>{}).entries) {
      await (db.update(db.lectureInstances)..where(
            (l) => l.id.equals(entry.key) & l.status.equals(entry.value.$2),
          ))
          .write(LectureInstancesCompanion(status: Value(entry.value.$1)));
    }
    clearUndo();
  });

  Future<void> createSemester(String title, String start, String end) async {
    clearUndo();
    if (title.trim().isEmpty) {
      throw const FormatException('Enter a semester name.');
    }
    validateTerm(start, end);
    await db.transaction(() async {
      await db
          .update(db.semesters)
          .write(const SemestersCompanion(active: Value(false)));
      await db
          .into(db.semesters)
          .insert(
            SemestersCompanion.insert(
              title: title.trim(),
              startDay: start,
              endDay: end,
              active: const Value(true),
            ),
          );
    });
  }

  Future<void> deleteSemester(int id) => db.transaction(() async {
    final term = await (db.select(
      db.semesters,
    )..where((t) => t.id.equals(id))).getSingle();
    if (term.active) {
      throw const FormatException(
        'Archive or switch the active semester before deleting it.',
      );
    }
    await (db.delete(db.semesters)..where((t) => t.id.equals(id))).go();
    clearUndo();
  });

  Future<void> archiveSemester(int id) async {
    clearUndo();
    await (db.update(db.semesters)..where((t) => t.id.equals(id))).write(
      const SemestersCompanion(active: Value(false)),
    );
  }

  Future<void> activateSemester(int id) => db.transaction(() async {
    clearUndo();
    final exists = await (db.select(
      db.semesters,
    )..where((t) => t.id.equals(id))).getSingle();
    await db
        .update(db.semesters)
        .write(const SemestersCompanion(active: Value(false)));
    await (db.update(db.semesters)..where((t) => t.id.equals(exists.id))).write(
      const SemestersCompanion(active: Value(true)),
    );
  });

  Future<void> saveSubject(
    int semesterId,
    String code,
    String name,
    int threshold, {
    int? id,
    String? teachingStart,
    String? teachingEnd,
  }) async {
    code = code.trim().toUpperCase();
    name = name.trim();
    if (code.isEmpty || name.isEmpty || threshold < 1 || threshold > 100) {
      throw const FormatException(
        'Enter a code, name and threshold from 1–100.',
      );
    }
    await db.transaction(() async {
      final term = await (db.select(
        db.semesters,
      )..where((t) => t.id.equals(semesterId))).getSingle();
      if (teachingStart != null) {
        _within(term, teachingStart);
      }
      if (teachingEnd != null) {
        _within(term, teachingEnd);
      }
      if ((teachingStart ?? term.startDay).compareTo(
            teachingEnd ?? term.endDay,
          ) >
          0) {
        throw const FormatException('Teaching start must be before end.');
      }
      if (id != null) {
        final owner =
            await (db.select(db.subjects)..where(
                  (s) => s.id.equals(id) & s.semesterId.equals(semesterId),
                ))
                .getSingleOrNull();
        if (owner == null) {
          throw const FormatException('Subject is not in this semester.');
        }
        final records = await (db.select(
          db.lectureInstances,
        )..where((l) => l.subjectId.equals(id))).get();
        final outside = records
            .where(
              (l) =>
                  l.day.compareTo(teachingStart ?? term.startDay) < 0 ||
                  l.day.compareTo(teachingEnd ?? term.endDay) > 0,
            )
            .toList();
        if (outside.any(
          (l) =>
              l.status != 'pending' ||
              l.slotId == null ||
              hasStarted(l.day, l.startMinute, DateTime.now()),
        )) {
          throw const FormatException(
            'Teaching dates would remove recorded, extra or started classes.',
          );
        }
        if (outside.isNotEmpty) {
          await (db.delete(
            db.lectureInstances,
          )..where((l) => l.id.isIn(outside.map((l) => l.id)))).go();
        }
      }
      final existing =
          await (db.select(db.subjects)..where(
                (s) => s.semesterId.equals(semesterId) & s.code.equals(code),
              ))
              .getSingleOrNull();
      if (existing != null && existing.id != id) {
        throw const FormatException('Subject code already exists.');
      }
      if (id == null) {
        await db
            .into(db.subjects)
            .insert(
              SubjectsCompanion.insert(
                semesterId: semesterId,
                code: code,
                name: name,
                threshold: Value(threshold),
                teachingStart: Value(teachingStart),
                teachingEnd: Value(teachingEnd),
              ),
            );
      } else {
        await (db.update(db.subjects)
              ..where((s) => s.id.equals(id) & s.semesterId.equals(semesterId)))
            .write(
              SubjectsCompanion(
                code: Value(code),
                name: Value(name),
                threshold: Value(threshold),
                teachingStart: Value(teachingStart),
                teachingEnd: Value(teachingEnd),
              ),
            );
      }
    });
  }

  void clearUndo() {
    _undoable.clear();
    _lastBulk = null;
    _corrections = null;
    _correctionToken = null;
  }

  Future<void> deleteSubject(int id) async {
    clearUndo();
    await (db.delete(db.subjects)..where((s) => s.id.equals(id))).go();
  }

  Future<void> addSlot(
    TermRow term,
    int subjectId,
    int weekday,
    int start,
    int end,
    String room,
    String effectiveDay,
  ) async {
    validateSlot(weekday, start, end);
    _within(term, effectiveDay);
    await db.transaction(() async {
      final subject = await (db.select(
        db.subjects,
      )..where((s) => s.id.equals(subjectId))).getSingle();
      if (subject.semesterId != term.id) {
        throw const FormatException('Subject is not in this semester.');
      }
      final existing = await (db.select(
        db.timetableSlots,
      )..where((s) => s.subjectId.equals(subjectId))).get();
      if (existing.any(
        (s) =>
            (s.active ||
                (s.untilDay != null &&
                    s.untilDay!.compareTo(effectiveDay) > 0 &&
                    s.untilDay!.compareTo(s.effectiveDay) > 0)) &&
            s.weekday == weekday &&
            s.startMinute < end &&
            start < s.endMinute,
      )) {
        throw const FormatException('This slot already exists.');
      }
      final extras =
          await (db.select(db.lectureInstances)..where(
                (l) =>
                    l.subjectId.equals(subjectId) &
                    l.slotId.isNull() &
                    l.status.equals('cancelled').not() &
                    l.day.isBiggerOrEqualValue(effectiveDay) &
                    l.startMinute.isSmallerThanValue(end) &
                    l.endMinute.isBiggerThanValue(start),
              ))
              .get();
      final holidays =
          (await (db.select(
                db.holidays,
              )..where((h) => h.semesterId.equals(term.id))).get())
              .map((h) => h.day)
              .toSet();
      if (extras.any(
        (l) =>
            parseDay(l.day).weekday == weekday &&
            !holidays.contains(l.day) &&
            subjectApplies(subject, l.day) &&
            (l.startMinute != start || l.endMinute != end),
      )) {
        throw const FormatException(
          'Weekly class overlaps an existing extra class. Review the extra first.',
        );
      }
      await db
          .into(db.timetableSlots)
          .insert(
            TimetableSlotsCompanion.insert(
              subjectId: subjectId,
              weekday: weekday,
              startMinute: start,
              endMinute: end,
              room: Value(room.trim()),
              effectiveDay: effectiveDay,
            ),
          );
    });
  }

  /// Explicit correction of the start date of an otherwise unchanged pattern.
  /// Earlier aggregate attendance is never expanded into dated attendance.
  Future<void> extendSlotHistory(
    TermRow term,
    SlotRow slot,
    String startDay,
    DateTime now,
  ) => db.transaction(() async {
    final fresh =
        await (db.select(db.semesters)
              ..where((t) => t.id.equals(term.id) & t.active.equals(true)))
            .getSingleOrNull();
    if (fresh == null) {
      throw const FormatException('Switch to the active semester first.');
    }
    _within(fresh, startDay);
    final current =
        await (db.select(db.timetableSlots)
              ..where((s) => s.id.equals(slot.id) & s.active.equals(true)))
            .getSingleOrNull();
    if (current == null || current != slot) {
      throw const FormatException(
        'Weekly pattern changed. Refresh and try again.',
      );
    }
    final subject = await (db.select(
      db.subjects,
    )..where((s) => s.id.equals(current.subjectId))).getSingle();
    if (subject.semesterId != fresh.id ||
        !subjectApplies(subject, startDay) ||
        startDay.compareTo(current.effectiveDay) >= 0) {
      throw const FormatException(
        'Choose an earlier date within this subject’s teaching period.',
      );
    }
    final others =
        await (db.select(db.timetableSlots)..where(
              (s) =>
                  s.subjectId.equals(subject.id) &
                  s.id.equals(current.id).not(),
            ))
            .get();
    final records =
        await (db.select(db.lectureInstances)..where(
              (l) =>
                  l.subjectId.equals(subject.id) &
                  l.day.isBiggerOrEqualValue(startDay) &
                  l.day.isSmallerThanValue(current.effectiveDay),
            ))
            .get();
    for (
      var date = parseDay(startDay);
      dayKey(date).compareTo(current.effectiveDay) < 0;
      date = addDay(date)
    ) {
      final day = dayKey(date);
      if (date.weekday != current.weekday || !subjectApplies(subject, day)) {
        continue;
      }
      // Even on holidays, reject overlapping patterns: a holiday may later be removed.
      if (others.any(
        (s) =>
            s.weekday == current.weekday &&
            s.startMinute < current.endMinute &&
            current.startMinute < s.endMinute &&
            (slotApplies(s, day) ||
                (!s.active &&
                    s.untilDay == null &&
                    day.compareTo(s.effectiveDay) >= 0)),
      )) {
        throw const FormatException(
          'Earlier timetable overlaps another or unknown historical pattern. Review timetable history first.',
        );
      }
      if (records.any(
        (r) =>
            r.day == day &&
            r.startMinute < current.endMinute &&
            current.startMinute < r.endMinute &&
            (r.startMinute != current.startMinute ||
                r.endMinute != current.endMinute),
      )) {
        throw const FormatException(
          'Earlier timetable overlaps an existing lecture. Review the historical record first.',
        );
      }
    }
    await (db.update(db.timetableSlots)..where((s) => s.id.equals(current.id)))
        .write(TimetableSlotsCompanion(effectiveDay: Value(startDay)));
    await load(now);
    clearUndo();
  });

  Future<void> retireSlot(int id, DateTime now) => db.transaction(() async {
    clearUndo();
    await load(now);
    final slot = await (db.select(
      db.timetableSlots,
    )..where((s) => s.id.equals(id))).getSingle();
    if (!slot.active) {
      return;
    }
    final cutover = dayKey(now);
    // Preserve today's started occurrence; end future generation from tomorrow in that case.
    final until =
        now.weekday == slot.weekday &&
            hasStarted(cutover, slot.startMinute, now)
        ? dayKey(addDay(now))
        : cutover;
    await (db.update(db.timetableSlots)..where((s) => s.id.equals(id))).write(
      TimetableSlotsCompanion(
        active: const Value(false),
        untilDay: Value(
          until.compareTo(slot.effectiveDay) < 0 ? slot.effectiveDay : until,
        ),
      ),
    );
    final rows =
        await (db.select(db.lectureInstances)..where(
              (l) =>
                  l.slotId.equals(id) &
                  (l.status.equals('pending') | l.status.equals('present')),
            ))
            .get();
    if (rows.any(
      (r) => r.status == 'present' && !hasStarted(r.day, r.startMinute, now),
    )) {
      throw const FormatException(
        'Reset planned attendance before retiring this slot.',
      );
    }
    for (final row in rows.where(
      (r) => !hasStarted(r.day, r.startMinute, now),
    )) {
      await (db.delete(
        db.lectureInstances,
      )..where((l) => l.id.equals(row.id))).go();
    }
  });

  Future<void> editSlot(
    TermRow term,
    SlotRow slot,
    int weekday,
    int start,
    int end,
    String room,
    DateTime now, {
    String? effectiveDay,
  }) => db.transaction(() async {
    validateSlot(weekday, start, end);
    final today = dayKey(now);
    final tomorrow = dayKey(addDay(now));
    final effective =
        effectiveDay ??
        (tomorrow.compareTo(term.startDay) < 0 ? term.startDay : tomorrow);
    _within(term, effective);
    if (effective.compareTo(today) < 0) {
      throw const FormatException('Use today or a future effective date.');
    }
    if (effective == today &&
        weekday == now.weekday &&
        hasStarted(today, start, now)) {
      throw const FormatException(
        'The new class would already have started. Choose a later date or time.',
      );
    }
    final current = await (db.select(
      db.timetableSlots,
    )..where((r) => r.id.equals(slot.id) & r.active.equals(true))).getSingle();
    final subject = await (db.select(
      db.subjects,
    )..where((r) => r.id.equals(current.subjectId))).getSingle();
    if (subject.semesterId != term.id) {
      throw const FormatException('Wrong semester.');
    }
    if (effective.compareTo(current.effectiveDay) < 0) {
      throw const FormatException(
        'Choose a date on or after this pattern starts. Earlier scheduled revisions are preserved.',
      );
    }
    if (effective == today &&
        current.weekday == now.weekday &&
        hasStarted(today, current.startMinute, now)) {
      throw const FormatException(
        'Today’s original class has started. Apply its weekly change from tomorrow.',
      );
    }
    await load(now);
    final old =
        await (db.select(db.lectureInstances)..where(
              (r) =>
                  r.slotId.equals(current.id) &
                  r.day.isBiggerOrEqualValue(effective),
            ))
            .get();
    for (final row in old) {
      if (hasStarted(row.day, row.startMinute, now)) {
        continue;
      }
      if (row.status != 'pending') {
        throw const FormatException(
          'Reset marked upcoming classes before changing their timetable.',
        );
      }
      await (db.delete(
        db.lectureInstances,
      )..where((r) => r.id.equals(row.id))).go();
    }
    await (db.update(
      db.timetableSlots,
    )..where((r) => r.id.equals(current.id))).write(
      TimetableSlotsCompanion(
        active: const Value(false),
        untilDay: Value(effective),
      ),
    );
    await addSlot(
      term,
      current.subjectId,
      weekday,
      start,
      end,
      room,
      effective,
    );
    clearUndo();
  });

  Future<void> changeSemesterEnd(
    TermRow term,
    String end,
    DateTime now,
  ) => db.transaction(() async {
    validateTerm(term.startDay, end);
    final fresh = await (db.select(
      db.semesters,
    )..where((r) => r.id.equals(term.id) & r.active.equals(true))).getSingle();
    if (fresh.endDay != term.endDay) {
      throw const FormatException('Semester changed. Refresh first.');
    }
    final subjects = await (db.select(
      db.subjects,
    )..where((r) => r.semesterId.equals(term.id))).get();
    final ids = subjects.map((r) => r.id).toList();
    if (ids.isNotEmpty) {
      final outside =
          await (db.select(db.lectureInstances)..where(
                (r) => r.subjectId.isIn(ids) & r.day.isBiggerThanValue(end),
              ))
              .get();
      if (outside.any(
        (r) =>
            r.status != 'pending' ||
            hasStarted(r.day, r.startMinute, now) ||
            r.slotId == null,
      )) {
        throw const FormatException(
          'The new end would remove existing attendance or extra classes. Correct those first.',
        );
      }
      final slots =
          await (db.select(db.timetableSlots)..where(
                (r) =>
                    r.subjectId.isIn(ids) &
                    r.effectiveDay.isBiggerThanValue(end) &
                    r.active.equals(true),
              ))
              .get();
      final prefs =
          await (db.select(db.subjectPreferences)..where(
                (r) => r.subjectId.isIn(ids) & r.cutoff.isBiggerThanValue(end),
              ))
              .get();
      if (slots.isNotEmpty || prefs.isNotEmpty) {
        throw const FormatException(
          'The new end is before a stored timetable or history start date.',
        );
      }
      await (db.delete(
            db.lectureInstances,
          )..where((r) => r.subjectId.isIn(ids) & r.day.isBiggerThanValue(end)))
          .go();
      await (db.delete(db.timetableSlots)..where(
            (r) =>
                r.subjectId.isIn(ids) &
                r.effectiveDay.isBiggerThanValue(end) &
                r.active.equals(false),
          ))
          .go();
      await (db.update(db.subjects)..where(
            (r) =>
                r.semesterId.equals(term.id) &
                r.teachingEnd.isBiggerThanValue(end),
          ))
          .write(SubjectsCompanion(teachingEnd: Value(end)));
      if (subjects.any(
        (s) => (s.teachingStart ?? term.startDay).compareTo(end) > 0,
      )) {
        throw const FormatException(
          'Adjust subject teaching start dates first.',
        );
      }
    }
    if (end.compareTo(dayKey(now)) < 0 && fresh.endDay.compareTo(end) > 0) {
      throw const FormatException(
        'Choose today or a future end date to avoid losing historical records.',
      );
    }
    await (db.delete(db.holidays)..where(
          (r) => r.semesterId.equals(term.id) & r.day.isBiggerThanValue(end),
        ))
        .go();
    await (db.update(db.semesters)..where((r) => r.id.equals(term.id))).write(
      SemestersCompanion(endDay: Value(end)),
    );
    clearUndo();
  });

  /// Copy a weekday's current pattern into one future day; the holiday
  /// exclusion prevents the original recurring pattern from being generated.
  Future<void> specialDay(
    TermRow term,
    String day,
    int weekday,
    DateTime now,
  ) => db.transaction(() async {
    _within(term, day);
    if (weekday < 1 || weekday > 7 || day.compareTo(dayKey(now)) <= 0) {
      throw const FormatException('Choose a future date and weekday.');
    }
    final data = await load(now);
    if (data.term?.id != term.id) {
      throw const FormatException('Wrong semester.');
    }
    if (data.lectures.any((r) => r.day == day)) {
      throw const FormatException(
        'This date already contains records. Review them before using an override.',
      );
    }
    final slots = data.patterns
        .where(
          (r) =>
              r.weekday == weekday &&
              slotApplies(r, day) &&
              data.subjects.any(
                (s) => s.id == r.subjectId && subjectApplies(s, day),
              ) &&
              day.compareTo(data.preferences[r.subjectId]?.cutoff ?? '') >= 0,
        )
        .toList();
    if (slots.isEmpty) {
      throw const FormatException('No applicable classes for this weekday.');
    }
    await addHoliday(
      term,
      day,
      'Special ${weekdays[weekday - 1]} schedule',
      now: now,
    );
    for (final slot in slots) {
      await addExtra(
        term,
        slot.subjectId,
        day,
        slot.startMinute,
        slot.endMinute,
        slot.room,
        now: now,
      );
    }
    clearUndo();
  });

  void _within(TermRow term, String day) {
    parseDay(day);
    if (day.compareTo(term.startDay) < 0 || day.compareTo(term.endDay) > 0) {
      throw const FormatException('Date must be within the semester.');
    }
  }

  Future<void> addExtra(
    TermRow term,
    int subjectId,
    String day,
    int start,
    int end,
    String room, {
    String status = 'pending',
    DateTime? now,
  }) async {
    _within(term, day);
    validateSlot(1, start, end);
    if (!['pending', 'present', 'absent'].contains(status) ||
        (status != 'pending' &&
            !hasStarted(day, start, now ?? DateTime.now()))) {
      throw const FormatException('Mark an extra class only after it starts.');
    }
    await db.transaction(() async {
      final subject = await (db.select(
        db.subjects,
      )..where((s) => s.id.equals(subjectId))).getSingle();
      final pref = await (db.select(
        db.subjectPreferences,
      )..where((p) => p.subjectId.equals(subjectId))).getSingleOrNull();
      if (subject.semesterId != term.id ||
          !subjectApplies(subject, day) ||
          day.compareTo(pref?.cutoff ?? '') < 0) {
        throw const FormatException(
          'Lecture must be in the tracked semester dates.',
        );
      }
      final existing =
          await (db.select(db.lectureInstances)..where(
                (l) =>
                    l.subjectId.equals(subjectId) &
                    l.day.equals(day) &
                    l.startMinute.isSmallerThanValue(end) &
                    l.endMinute.isBiggerThanValue(start),
              ))
              .get();
      if (existing.any(
        (l) =>
            l.status != 'cancelled' ||
            (l.startMinute == start && l.endMinute == end),
      )) {
        throw const FormatException('A lecture already exists at this time.');
      }
      final weekly =
          await (db.select(db.timetableSlots)..where(
                (s) =>
                    s.subjectId.equals(subjectId) &
                    s.weekday.equals(parseDay(day).weekday) &
                    s.startMinute.isSmallerThanValue(end) &
                    s.endMinute.isBiggerThanValue(start),
              ))
              .get();
      final holiday =
          await (db.select(
                db.holidays,
              )..where((h) => h.semesterId.equals(term.id) & h.day.equals(day)))
              .getSingleOrNull();
      if (holiday == null &&
          weekly.any(
            (s) =>
                slotApplies(s, day) &&
                !existing.any(
                  (l) => l.slotId == s.id && l.status == 'cancelled',
                ),
          )) {
        throw const FormatException(
          'This class is already in the weekly timetable.',
        );
      }

      await db
          .into(db.lectureInstances)
          .insert(
            LectureInstancesCompanion.insert(
              subjectId: subjectId,
              day: day,
              startMinute: start,
              endMinute: end,
              room: Value(room.trim()),
              status: Value(status),
            ),
          );
    });
  }

  Future<void> markLecture(int id, String status, DateTime now) =>
      db.transaction(() async {
        if (!['pending', 'present', 'absent', 'cancelled'].contains(status)) {
          throw const FormatException('Invalid status.');
        }
        final lecture = await (db.select(
          db.lectureInstances,
        )..where((l) => l.id.equals(id))).getSingle();
        if ((status == 'present' || status == 'absent') &&
            !hasStarted(lecture.day, lecture.startMinute, now)) {
          throw const FormatException(
            'Mark attendance once the lecture starts.',
          );
        }
        if (status == 'cancelled' && lecture.day.compareTo(dayKey(now)) > 0) {
          throw const FormatException(
            'Cancellation is available on the scheduled day.',
          );
        }
        if (lecture.status == 'cancelled' && status != 'cancelled') {
          final clashes =
              await (db.select(db.lectureInstances)..where(
                    (l) =>
                        l.id.equals(id).not() &
                        l.subjectId.equals(lecture.subjectId) &
                        l.day.equals(lecture.day) &
                        l.status.equals('cancelled').not() &
                        l.startMinute.isSmallerThanValue(lecture.endMinute) &
                        l.endMinute.isBiggerThanValue(lecture.startMinute),
                  ))
                  .get();
          if (clashes.isNotEmpty) {
            throw const FormatException(
              'Restoring this class would overlap another class.',
            );
          }
        }
        _undoable.remove(id);
        _corrections?.remove(id);
        await (db.update(db.lectureInstances)..where((l) => l.id.equals(id)))
            .write(LectureInstancesCompanion(status: Value(status)));
      });

  Future<void> deleteExtra(int id) async {
    _undoable.remove(id);
    _corrections?.remove(id);
    await (db.delete(
      db.lectureInstances,
    )..where((l) => l.id.equals(id) & l.slotId.isNull())).go();
  }

  Future<void> addHoliday(
    TermRow term,
    String day,
    String label, {
    DateTime? now,
  }) async {
    _within(term, day);
    if (label.trim().isEmpty) {
      throw const FormatException('Enter a holiday name.');
    }
    await db.transaction(() async {
      clearUndo();
      final existing =
          await (db.select(
                db.holidays,
              )..where((h) => h.semesterId.equals(term.id) & h.day.equals(day)))
              .getSingleOrNull();
      if (existing != null) {
        throw const FormatException('Holiday already exists.');
      }
      await db
          .into(db.holidays)
          .insert(
            HolidaysCompanion.insert(
              semesterId: term.id,
              day: day,
              label: label.trim(),
            ),
          );
      final subjects = await (db.select(
        db.subjects,
      )..where((s) => s.semesterId.equals(term.id))).get();
      if (subjects.isNotEmpty) {
        final patterns =
            await (db.select(db.timetableSlots)..where(
                  (s) =>
                      s.subjectId.isIn(subjects.map((s) => s.id)) &
                      (s.active.equals(true) | s.untilDay.isNotNull()),
                ))
                .get();
        if (patterns.isNotEmpty) {
          await (db.delete(db.lectureInstances)..where(
                (l) =>
                    l.slotId.isIn(patterns.map((s) => s.id)) &
                    l.day.equals(day) &
                    l.status.equals('pending'),
              ))
              .go();
        }
        final planned =
            await (db.select(db.lectureInstances)..where(
                  (l) =>
                      l.subjectId.isIn(subjects.map((s) => s.id)) &
                      l.day.equals(day) &
                      l.slotId.isNotNull() &
                      l.status.equals('present'),
                ))
                .get();
        for (final row in planned.where(
          (l) => !hasStarted(l.day, l.startMinute, now ?? DateTime.now()),
        )) {
          _undoable.remove(row.id);
          await (db.delete(
            db.lectureInstances,
          )..where((l) => l.id.equals(row.id))).go();
        }
      }
    });
  }

  Future<void> removeHoliday(int id) => db.transaction(() async {
    final holiday = await (db.select(
      db.holidays,
    )..where((h) => h.id.equals(id))).getSingle();
    if (holiday.label.startsWith('Special ') &&
        holiday.label.endsWith(' schedule')) {
      final subjects = await (db.select(
        db.subjects,
      )..where((s) => s.semesterId.equals(holiday.semesterId))).get();
      if (subjects.isNotEmpty) {
        final extras =
            await (db.select(db.lectureInstances)..where(
                  (l) =>
                      l.subjectId.isIn(subjects.map((s) => s.id)) &
                      l.day.equals(holiday.day) &
                      l.slotId.isNull(),
                ))
                .get();
        if (extras.isNotEmpty) {
          throw const FormatException(
            'Remove the special-day extra classes first to avoid duplicate lectures.',
          );
        }
      }
    }
    final subjects = await (db.select(
      db.subjects,
    )..where((s) => s.semesterId.equals(holiday.semesterId))).get();
    final ids = subjects.map((s) => s.id).toList();
    if (ids.isNotEmpty) {
      final patterns =
          await (db.select(db.timetableSlots)..where(
                (s) =>
                    s.subjectId.isIn(ids) &
                    s.weekday.equals(parseDay(holiday.day).weekday),
              ))
              .get();
      final rows = await (db.select(
        db.lectureInstances,
      )..where((l) => l.subjectId.isIn(ids) & l.day.equals(holiday.day))).get();
      for (final s in patterns.where(
        (s) => slotApplies(s, holiday.day) || rows.any((l) => l.slotId == s.id),
      )) {
        if (rows.any((l) => l.slotId == s.id && l.status == 'cancelled')) {
          continue;
        }
        if (rows.any(
          (l) =>
              l.subjectId == s.subjectId &&
              l.slotId == null &&
              l.status != 'cancelled' &&
              l.startMinute < s.endMinute &&
              s.startMinute < l.endMinute,
        )) {
          throw const FormatException(
            'An extra class overlaps the restored weekly schedule. Review it first.',
          );
        }
      }
    }
    clearUndo();
    await (db.delete(db.holidays)..where((h) => h.id.equals(id))).go();
  });

  Future<void> importTimetable(
    TimetableImport input, {
    String? trackingStart,
  }) => db.transaction(() async {
    if (trackingStart != null) {
      parseDay(trackingStart);
      if (trackingStart.compareTo(input.start) < 0 ||
          trackingStart.compareTo(input.end) > 0 ||
          trackingStart.compareTo(dayKey(DateTime.now())) > 0) {
        throw const FormatException(
          'Choose a tracking date inside the semester, no later than today.',
        );
      }
    }
    clearUndo();
    await db
        .update(db.semesters)
        .write(const SemestersCompanion(active: Value(false)));
    final termId = await db
        .into(db.semesters)
        .insert(
          SemestersCompanion.insert(
            title: input.title,
            startDay: input.start,
            endDay: input.end,
            active: const Value(true),
          ),
        );
    final ids = <String, int>{};
    for (final subject in input.subjects) {
      ids[subject.code] = await db
          .into(db.subjects)
          .insert(
            SubjectsCompanion.insert(
              semesterId: termId,
              code: subject.code,
              name: subject.name,
              threshold: Value(subject.threshold),
            ),
          );
    }
    if (trackingStart != null && trackingStart != input.start) {
      await db.batch(
        (b) => b.insertAll(
          db.subjectPreferences,
          ids.values.map(
            (id) => SubjectPreferencesCompanion.insert(
              subjectId: Value(id),
              cutoff: Value(trackingStart),
              historyKnown: const Value(false),
            ),
          ),
        ),
      );
    }
    await db.batch((batch) {
      batch.insertAll(
        db.timetableSlots,
        input.slots
            .map(
              (s) => TimetableSlotsCompanion.insert(
                subjectId: ids[s.code]!,
                weekday: s.weekday,
                startMinute: s.start,
                endMinute: s.end,
                room: Value(s.room),
                effectiveDay: input.start,
              ),
            )
            .toList(),
      );
      batch.insertAll(
        db.holidays,
        input.holidays
            .map(
              (h) => HolidaysCompanion.insert(
                semesterId: termId,
                day: h.day,
                label: h.label,
              ),
            )
            .toList(),
      );
    });
  });

  /// Replace the recurring pattern from tomorrow, not the recorded past.
  Future<void> updateTimetable(
    TimetableImport input,
    DateTime now,
  ) => db.transaction(() async {
    final current = await load(now);
    final term = current.term;
    final tomorrow = dayKey(addDay(now));
    if (term == null ||
        input.start != term.startDay ||
        input.end != term.endDay ||
        tomorrow.compareTo(term.endDay) > 0) {
      throw const FormatException(
        'For an update, use the active semester’s exact start/end dates and at least one remaining day.',
      );
    }
    final ids = {for (final s in current.subjects) s.code: s.id};
    for (final subject in input.subjects) {
      if (!ids.containsKey(subject.code)) {
        ids[subject.code] = await db
            .into(db.subjects)
            .insert(
              SubjectsCompanion.insert(
                semesterId: term.id,
                code: subject.code,
                name: subject.name,
                threshold: Value(subject.threshold),
              ),
            );
      }
    }
    final allIds = ids.values.toList();
    if (allIds.isNotEmpty) {
      final patterns = await (db.select(
        db.timetableSlots,
      )..where((s) => s.subjectId.isIn(allIds))).get();
      for (final pattern in patterns.where(
        (s) =>
            s.active ||
            (s.untilDay != null && s.untilDay!.compareTo(tomorrow) > 0),
      )) {
        final cutover = tomorrow.compareTo(pattern.effectiveDay) < 0
            ? pattern.effectiveDay
            : tomorrow;
        await (db.update(
          db.timetableSlots,
        )..where((s) => s.id.equals(pattern.id))).write(
          TimetableSlotsCompanion(
            active: const Value(false),
            untilDay: Value(cutover),
          ),
        );
      }
      final future =
          await (db.select(db.lectureInstances)..where(
                (l) =>
                    l.subjectId.isIn(allIds) &
                    l.slotId.isNotNull() &
                    l.day.isBiggerOrEqualValue(tomorrow),
              ))
              .get();
      if (future.any((l) => l.status != 'pending')) {
        throw const FormatException(
          'Review marked future classes before replacing the timetable.',
        );
      }
      if (future.isNotEmpty) {
        await (db.delete(
          db.lectureInstances,
        )..where((l) => l.id.isIn(future.map((l) => l.id)))).go();
      }
    }
    final effective = tomorrow.compareTo(term.startDay) < 0
        ? term.startDay
        : tomorrow;
    await db.batch((batch) {
      batch.insertAll(
        db.timetableSlots,
        input.slots
            .map(
              (s) => TimetableSlotsCompanion.insert(
                subjectId: ids[s.code]!,
                weekday: s.weekday,
                startMinute: s.start,
                endMinute: s.end,
                room: Value(s.room),
                effectiveDay: effective,
              ),
            )
            .toList(),
      );
    });
    // Merge new future holidays without removing user-entered holidays.
    final existingHolidays = current.holidays.map((h) => h.day).toSet();
    for (final holiday in input.holidays.where(
      (h) =>
          h.day.compareTo(tomorrow) >= 0 && !existingHolidays.contains(h.day),
    )) {
      await addHoliday(term, holiday.day, holiday.label);
    }
  });

  Future<void> setBaseline(
    int subjectId,
    String cutoff,
    int present,
    int absent,
    bool known,
    DateTime now,
  ) => db.transaction(() async {
    final subject = await (db.select(
      db.subjects,
    )..where((s) => s.id.equals(subjectId))).getSingle();
    final term = await (db.select(
      db.semesters,
    )..where((t) => t.id.equals(subject.semesterId))).getSingle();
    _within(term, cutoff);
    if (cutoff.compareTo(dayKey(now)) > 0 ||
        present < 0 ||
        absent < 0 ||
        present + absent > 10000 ||
        (!known && (present != 0 || absent != 0))) {
      throw const FormatException(
        'Invalid historical totals or tracking date.',
      );
    }
    final old = await (db.select(
      db.subjectPreferences,
    )..where((p) => p.subjectId.equals(subjectId))).getSingleOrNull();
    if (old != null && old.cutoff.isNotEmpty && old.cutoff != cutoff) {
      throw const FormatException(
        'Tracking date is locked after setup to prevent double counting.',
      );
    }
    final previous =
        await (db.select(db.lectureInstances)..where(
              (l) =>
                  l.subjectId.equals(subjectId) &
                  l.day.isSmallerThanValue(cutoff),
            ))
            .get();
    if (previous.any((l) => l.status != 'pending' || l.slotId == null)) {
      throw const FormatException(
        'Earlier recorded or extra lectures exist. Reconcile these individually instead.',
      );
    }
    await (db.delete(db.lectureInstances)..where(
          (l) =>
              l.subjectId.equals(subjectId) &
              l.day.isSmallerThanValue(cutoff) &
              l.status.equals('pending'),
        ))
        .go();
    await db
        .into(db.subjectPreferences)
        .insertOnConflictUpdate(
          SubjectPreferencesCompanion.insert(
            subjectId: Value(subjectId),
            cutoff: Value(cutoff),
            priorPresent: Value(present),
            priorAbsent: Value(absent),
            historyKnown: Value(known),
            target: Value(old?.target ?? 0),
          ),
        );
  });

  /// Allow date-wise tracking for a previously unknown aggregate period.
  /// Known totals must never be silently discarded or counted twice.
  Future<void> reopenUnknownHistory(
    int subjectId,
    String expectedCutoff,
    DateTime now,
  ) => db.transaction(() async {
    final subject = await (db.select(
      db.subjects,
    )..where((s) => s.id.equals(subjectId))).getSingle();
    final term = await (db.select(
      db.semesters,
    )..where((t) => t.id.equals(subject.semesterId))).getSingle();
    final pref = await (db.select(
      db.subjectPreferences,
    )..where((p) => p.subjectId.equals(subjectId))).getSingle();
    if (!term.active ||
        pref.cutoff != expectedCutoff ||
        pref.cutoff.isEmpty ||
        pref.historyKnown ||
        pref.priorPresent != 0 ||
        pref.priorAbsent != 0 ||
        expectedCutoff.compareTo(dayKey(now)) > 0) {
      throw const FormatException(
        'Earlier totals have changed or are already known. Refresh before editing.',
      );
    }
    final patterns = await (db.select(
      db.timetableSlots,
    )..where((s) => s.subjectId.equals(subjectId))).get();
    if (patterns.any(
      (s) =>
          !s.active &&
          s.untilDay == null &&
          s.effectiveDay.compareTo(expectedCutoff) < 0,
    )) {
      throw const FormatException(
        'An older timetable revision has an unknown end date. Enter exact totals instead.',
      );
    }
    final excluded =
        (await (db.select(
              db.holidays,
            )..where((h) => h.semesterId.equals(term.id))).get())
            .map((h) => h.day)
            .toSet();
    var count = 0;
    for (
      var date = parseDay(term.startDay);
      dayKey(date).compareTo(expectedCutoff) < 0;
      date = addDay(date)
    ) {
      final day = dayKey(date);
      if (excluded.contains(day) || !subjectApplies(subject, day)) {
        continue;
      }
      count += patterns
          .where((s) => s.weekday == date.weekday && slotApplies(s, day))
          .length;
    }
    if (count == 0) {
      throw const FormatException(
        'No earlier scheduled classes could be reconstructed. Enter exact totals instead.',
      );
    }
    await (db.update(
      db.subjectPreferences,
    )..where((p) => p.subjectId.equals(subjectId))).write(
      const SubjectPreferencesCompanion(
        cutoff: Value(''),
        historyKnown: Value(true),
      ),
    );
    await load(now);
    clearUndo();
  });

  Future<void> setBaselines(
    String cutoff,
    Map<int, (int, int, bool)> totals,
    DateTime now,
  ) => db.transaction(() async {
    for (final entry in totals.entries) {
      await setBaseline(
        entry.key,
        cutoff,
        entry.value.$1,
        entry.value.$2,
        entry.value.$3,
        now,
      );
    }
  });

  Future<void> moveRecurring(
    TermRow term,
    int subjectId,
    String originalDay,
    int originalStart,
    int originalEnd,
    String newDay,
    int newStart,
    int newEnd,
    String room,
    DateTime now,
  ) => db.transaction(() async {
    _within(term, originalDay);
    if (hasStarted(originalDay, originalStart, now)) {
      throw const FormatException('The original class must be in the future.');
    }
    final existing =
        await (db.select(db.lectureInstances)..where(
              (l) =>
                  l.subjectId.equals(subjectId) &
                  l.day.equals(originalDay) &
                  l.startMinute.equals(originalStart) &
                  l.endMinute.equals(originalEnd),
            ))
            .getSingleOrNull();
    int id;
    if (existing != null) {
      id = existing.id;
    } else {
      final slot =
          await (db.select(db.timetableSlots)..where(
                (s) =>
                    s.subjectId.equals(subjectId) &
                    s.weekday.equals(parseDay(originalDay).weekday) &
                    s.startMinute.equals(originalStart) &
                    s.endMinute.equals(originalEnd),
              ))
              .get();
      final validSlots = slot
          .where((s) => slotApplies(s, originalDay))
          .toList();
      if (validSlots.length != 1) {
        throw const FormatException(
          'The recurring slot has changed. Refresh the timetable.',
        );
      }
      final holiday =
          await (db.select(db.holidays)..where(
                (h) => h.semesterId.equals(term.id) & h.day.equals(originalDay),
              ))
              .getSingleOrNull();
      if (holiday != null) {
        throw const FormatException('The original date is a holiday.');
      }
      id = await db
          .into(db.lectureInstances)
          .insert(
            LectureInstancesCompanion.insert(
              subjectId: subjectId,
              slotId: Value(validSlots.single.id),
              day: originalDay,
              startMinute: originalStart,
              endMinute: originalEnd,
              room: Value(validSlots.single.room),
            ),
          );
    }
    await reschedule(term, id, newDay, newStart, newEnd, room, now);
  });

  Future<void> setTarget(int subjectId, int target) async {
    if (target < 0 || target > 100) {
      throw const FormatException('Enter a target between 0 and 100.');
    }
    await db.transaction(() async {
      final old = await (db.select(
        db.subjectPreferences,
      )..where((p) => p.subjectId.equals(subjectId))).getSingleOrNull();
      if (old == null) {
        await db
            .into(db.subjectPreferences)
            .insert(
              SubjectPreferencesCompanion.insert(
                subjectId: Value(subjectId),
                target: Value(target),
              ),
            );
      } else {
        await (db.update(db.subjectPreferences)
              ..where((p) => p.subjectId.equals(subjectId)))
            .write(SubjectPreferencesCompanion(target: Value(target)));
      }
    });
  }

  Future<List<int>> markRemainingPresent(
    List<int> ids,
    DateTime now, {
    bool allowAdvance = false,
  }) => db.transaction(() async {
    if (ids.isEmpty) {
      return <int>[];
    }
    final active = await (db.select(
      db.semesters,
    )..where((t) => t.active.equals(true))).getSingleOrNull();
    if (active == null) {
      return <int>[];
    }
    final subjects = await (db.select(
      db.subjects,
    )..where((s) => s.semesterId.equals(active.id))).get();
    if (subjects.isEmpty) {
      return <int>[];
    }
    final rows =
        await (db.select(db.lectureInstances)..where(
              (l) =>
                  l.id.isIn(ids) &
                  l.status.equals('pending') &
                  l.subjectId.isIn(subjects.map((s) => s.id)),
            ))
            .get();
    final today = rows
        .where(
          (l) => l.day == dayKey(now) && hasStarted(l.day, l.startMinute, now),
        )
        .toList();
    final eligible = today.map((l) => l.id).toList();
    if (eligible.isNotEmpty) {
      await (db.update(db.lectureInstances)..where((l) => l.id.isIn(eligible)))
          .write(const LectureInstancesCompanion(status: Value('present')));
    }
    clearUndo();
    _undoable.addAll(eligible);
    _lastBulk = eligible;
    return eligible;
  });

  /// Mark only explicitly selected, unmarked lectures on earlier dates in
  /// the active semester. Never touch today's or future attendance.
  Future<List<int>> markPreviousPresent(
    List<int> ids,
    DateTime now,
  ) => db.transaction(() async {
    if (ids.isEmpty) {
      return <int>[];
    }
    final active = await (db.select(
      db.semesters,
    )..where((t) => t.active.equals(true))).getSingleOrNull();
    if (active == null) {
      return <int>[];
    }
    final subjects = await (db.select(
      db.subjects,
    )..where((s) => s.semesterId.equals(active.id))).get();
    if (subjects.isEmpty) {
      return <int>[];
    }
    final rows =
        await (db.select(db.lectureInstances)..where(
              (l) =>
                  l.subjectId.isIn(subjects.map((s) => s.id)) &
                  l.status.equals('pending') &
                  l.day.isSmallerThanValue(dayKey(now)),
            ))
            .get();
    final allowed = rows.map((l) => l.id).toSet();
    final eligible = ids.where(allowed.contains).toSet().toList();
    // Chunk bound parameters to support large historical semesters on SQLite.
    for (var offset = 0; offset < eligible.length; offset += 400) {
      final chunk = eligible.skip(offset).take(400).toList();
      await (db.update(db.lectureInstances)
            ..where((l) => l.id.isIn(chunk) & l.status.equals('pending')))
          .write(const LectureInstancesCompanion(status: Value('present')));
    }
    clearUndo();
    _undoable.addAll(eligible);
    _lastBulk = eligible;
    return eligible;
  });

  Future<void> undoBulk(List<int> ids) => db.transaction(() async {
    if (!identical(ids, _lastBulk)) {
      return;
    }
    final valid = ids.where(_undoable.contains).toList();
    for (var offset = 0; offset < valid.length; offset += 400) {
      final chunk = valid.skip(offset).take(400).toList();
      await (db.update(db.lectureInstances)
            ..where((l) => l.id.isIn(chunk) & l.status.equals('present')))
          .write(const LectureInstancesCompanion(status: Value('pending')));
    }
    clearUndo();
  });

  Future<void> reschedule(
    TermRow term,
    int id,
    String day,
    int start,
    int end,
    String room,
    DateTime now,
  ) => db.transaction(() async {
    _within(term, day);
    validateSlot(1, start, end);
    final row = await (db.select(
      db.lectureInstances,
    )..where((l) => l.id.equals(id))).getSingle();
    final subject = await (db.select(
      db.subjects,
    )..where((s) => s.id.equals(row.subjectId))).getSingle();
    final pref = await (db.select(
      db.subjectPreferences,
    )..where((p) => p.subjectId.equals(row.subjectId))).getSingleOrNull();
    if (subject.semesterId != term.id ||
        row.status != 'pending' ||
        hasEnded(row.day, row.endMinute, now) ||
        hasStarted(day, start, now) ||
        day.compareTo(pref?.cutoff ?? '') < 0) {
      throw const FormatException(
        'Only unmarked, not-ended classes can move to a future tracked time.',
      );
    }
    // Cancel the original atomically before validating its replacement.
    await (db.update(db.lectureInstances)..where((l) => l.id.equals(id))).write(
      const LectureInstancesCompanion(status: Value('cancelled')),
    );
    await addExtra(term, row.subjectId, day, start, end, room, now: now);
  });

  Future<SemesterSnapshot> load(DateTime now) => db.transaction(() async {
    final terms = await (db.select(
      db.semesters,
    )..orderBy([(t) => OrderingTerm.desc(t.id)])).get();
    final activeTerms = terms.where((t) => t.active);
    final term = activeTerms.isEmpty ? null : activeTerms.first;
    if (term == null) {
      return SemesterSnapshot(terms, null, [], [], [], []);
    }
    final subjects =
        await (db.select(db.subjects)
              ..where((s) => s.semesterId.equals(term.id))
              ..orderBy([(s) => OrderingTerm.asc(s.code)]))
            .get();
    final holidays =
        await (db.select(db.holidays)
              ..where((h) => h.semesterId.equals(term.id))
              ..orderBy([(h) => OrderingTerm.asc(h.day)]))
            .get();
    if (subjects.isEmpty) {
      return SemesterSnapshot(terms, term, subjects, [], [], holidays);
    }
    final ids = subjects.map((s) => s.id).toList();
    final patterns =
        await (db.select(db.timetableSlots)
              ..where((s) => s.subjectId.isIn(ids))
              ..orderBy([
                (s) => OrderingTerm.asc(s.weekday),
                (s) => OrderingTerm.asc(s.startMinute),
              ]))
            .get();
    final slots = patterns.where((s) => s.active).toList();
    final existing = await (db.select(
      db.lectureInstances,
    )..where((l) => l.subjectId.isIn(ids))).get();
    final keys = existing
        .map((l) => '${l.subjectId}/${l.day}/${l.startMinute}/${l.endMinute}')
        .toSet();
    final preferences = {
      for (final p in await (db.select(
        db.subjectPreferences,
      )..where((p) => p.subjectId.isIn(ids))).get())
        p.subjectId: p,
    };
    final holidayDays = holidays.map((h) => h.day).toSet();
    final inserts = <LectureInstancesCompanion>[];
    final today = dayKey(now);
    // Deterministic generation is idempotent; no separate cursor to corrupt.
    for (var date = parseDay(term.startDay); ; date = addDay(date)) {
      final day = dayKey(date);
      if (day.compareTo(today) > 0 || day.compareTo(term.endDay) > 0) {
        break;
      }
      if (holidayDays.contains(day)) {
        continue;
      }
      for (final slot in patterns.where(
        (s) =>
            s.weekday == date.weekday &&
            slotApplies(s, day) &&
            subjects.any(
              (subject) =>
                  subject.id == s.subjectId && subjectApplies(subject, day),
            ) &&
            day.compareTo(preferences[s.subjectId]?.cutoff ?? '') >= 0,
      )) {
        if (!keys.add(
          '${slot.subjectId}/$day/${slot.startMinute}/${slot.endMinute}',
        )) {
          continue;
        }
        inserts.add(
          LectureInstancesCompanion.insert(
            subjectId: slot.subjectId,
            slotId: Value(slot.id),
            day: day,
            startMinute: slot.startMinute,
            endMinute: slot.endMinute,
            room: Value(slot.room),
          ),
        );
      }
    }
    if (inserts.isNotEmpty) {
      await db.batch(
        (b) => b.insertAll(
          db.lectureInstances,
          inserts,
          mode: InsertMode.insertOrIgnore,
        ),
      );
    }
    final lectures =
        await (db.select(db.lectureInstances)
              ..where((l) => l.subjectId.isIn(ids))
              ..orderBy([
                (l) => OrderingTerm.asc(l.day),
                (l) => OrderingTerm.asc(l.startMinute),
                (l) => OrderingTerm.asc(l.id),
              ]))
            .get();
    final legacy = patterns
        .where((s) => !s.active && s.untilDay == null)
        .map((s) => s.id)
        .toSet();
    final visible = lectures
        .where(
          (l) =>
              !(l.status == 'pending' &&
                  legacy.contains(l.slotId) &&
                  holidayDays.contains(l.day)),
        )
        .toList();
    return SemesterSnapshot(
      terms,
      term,
      subjects,
      slots,
      visible,
      holidays,
      preferences,
      now,
      patterns,
    );
  });
}
