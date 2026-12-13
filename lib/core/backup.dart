import 'dart:convert';
import 'calendar.dart';
import 'database.dart';

class BackupData {
  BackupData(
    this.terms,
    this.subjects,
    this.slots,
    this.lectures,
    this.holidays,
    this.preferences, {
    this.legacy = false,
  });
  final List<TermRow> terms;
  final List<SubjectRow> subjects;
  final List<SlotRow> slots;
  final List<LectureRow> lectures;
  final List<HolidayRow> holidays;
  final List<PreferenceRow> preferences;
  final bool legacy;

  static Future<String> export(AppDatabase db) => db.transaction(
    () async => jsonEncode({
      'format': 'attendx-backup',
      'version': 3,
      'semesters': (await db.select(db.semesters).get())
          .map((r) => r.toJson())
          .toList(),
      'subjects': (await db.select(db.subjects).get())
          .map((r) => r.toJson())
          .toList(),
      'slots': (await db.select(db.timetableSlots).get())
          .map((r) => r.toJson())
          .toList(),
      'lectures': (await db.select(db.lectureInstances).get())
          .map((r) => r.toJson())
          .toList(),
      'holidays': (await db.select(db.holidays).get())
          .map((r) => r.toJson())
          .toList(),
      'preferences': (await db.select(db.subjectPreferences).get())
          .map((r) => r.toJson())
          .toList(),
    }),
  );

  factory BackupData.parse(String input) {
    if (input.length > 12000000) {
      throw const FormatException('Backup is too large.');
    }
    try {
      final decoded = jsonDecode(
        input.startsWith('\uFEFF') ? input.substring(1) : input,
      );
      if (decoded is! Map<String, dynamic> ||
          decoded['format'] != 'attendx-backup' ||
          ![2, 3].contains(decoded['version'])) {
        throw const FormatException('Not a supported AttendX backup.');
      }
      List<T> rows<T>(String key, T Function(Map<String, dynamic>) decode) {
        final values = decoded[key];
        if (values is! List || values.length > 100000) {
          throw const FormatException('Invalid backup rows.');
        }
        return values.map((v) => decode(v as Map<String, dynamic>)).toList();
      }

      final backup = BackupData(
        rows('semesters', TermRow.fromJson),
        rows('subjects', SubjectRow.fromJson),
        rows('slots', SlotRow.fromJson),
        rows('lectures', LectureRow.fromJson),
        rows('holidays', HolidayRow.fromJson),
        rows('preferences', PreferenceRow.fromJson),
        legacy: decoded['version'] == 2,
      );
      backup.validate();
      return backup;
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('Backup contains invalid or missing fields.');
    }
  }

  void validate() {
    final termMap = {for (final t in terms) t.id: t};
    final subjectMap = {for (final s in subjects) s.id: s};
    final slotMap = {for (final s in slots) s.id: s};
    void require(bool valid) {
      if (!valid) {
        throw const FormatException(
          'Backup contains inconsistent attendance data.',
        );
      }
    }

    require(
      termMap.length == terms.length &&
          subjectMap.length == subjects.length &&
          slotMap.length == slots.length &&
          terms.where((t) => t.active).length <= 1,
    );
    bool within(TermRow? term, String day) {
      parseDay(day);
      return term != null &&
          day.compareTo(term.startDay) >= 0 &&
          day.compareTo(term.endDay) <= 0;
    }

    require(
      subjects
              .map((s) => '${s.semesterId}/${s.code.trim().toUpperCase()}')
              .toSet()
              .length ==
          subjects.length,
    );
    require(lectures.map((l) => l.id).toSet().length == lectures.length);
    require(
      lectures
              .map(
                (l) =>
                    '${l.subjectId}/${l.day}/${l.startMinute}/${l.endMinute}',
              )
              .toSet()
              .length ==
          lectures.length,
    );
    final recurring = lectures.where((l) => l.slotId != null).toList();
    require(
      recurring.map((l) => '${l.slotId}/${l.day}').toSet().length ==
          recurring.length,
    );
    require(
      holidays.map((h) => h.id).toSet().length == holidays.length &&
          holidays.map((h) => '${h.semesterId}/${h.day}').toSet().length ==
              holidays.length,
    );
    require(
      preferences.map((p) => p.subjectId).toSet().length == preferences.length,
    );
    for (final t in terms) {
      validateTerm(t.startDay, t.endDay);
      require(t.id > 0 && t.title.trim().isNotEmpty);
    }
    for (final s in subjects) {
      if (s.teachingStart != null) {
        require(within(termMap[s.semesterId], s.teachingStart!));
      }
      if (s.teachingEnd != null) {
        require(within(termMap[s.semesterId], s.teachingEnd!));
      }
      require(
        s.teachingStart == null ||
            s.teachingEnd == null ||
            s.teachingStart!.compareTo(s.teachingEnd!) <= 0,
      );
      require(
        s.id > 0 &&
            termMap.containsKey(s.semesterId) &&
            s.threshold >= 1 &&
            s.threshold <= 100 &&
            s.code.trim().isNotEmpty &&
            s.name.trim().isNotEmpty,
      );
    }
    for (final s in slots) {
      validateSlot(s.weekday, s.startMinute, s.endMinute);
      require(
        s.id > 0 &&
            within(
              termMap[subjectMap[s.subjectId]?.semesterId],
              s.effectiveDay,
            ),
      );
      if (s.untilDay != null) {
        parseDay(s.untilDay!);
        require(!s.active && s.untilDay!.compareTo(s.effectiveDay) >= 0);
      }
    }
    for (final l in lectures) {
      validateSlot(1, l.startMinute, l.endMinute);
      require(
        l.id > 0 &&
            within(termMap[subjectMap[l.subjectId]?.semesterId], l.day) &&
            ['pending', 'present', 'absent', 'cancelled'].contains(l.status) &&
            (l.slotId == null || slotMap[l.slotId]?.subjectId == l.subjectId),
      );
    }
    for (final h in holidays) {
      require(
        h.id > 0 &&
            within(termMap[h.semesterId], h.day) &&
            h.label.trim().isNotEmpty,
      );
    }
    for (final p in preferences) {
      require(
        subjectMap.containsKey(p.subjectId) &&
            p.priorPresent >= 0 &&
            p.priorAbsent >= 0 &&
            p.priorPresent + p.priorAbsent <= 10000 &&
            p.target >= 0 &&
            p.target <= 100 &&
            (p.historyKnown || (p.priorPresent == 0 && p.priorAbsent == 0)),
      );
      if (p.cutoff.isNotEmpty) {
        require(
          within(termMap[subjectMap[p.subjectId]?.semesterId], p.cutoff) &&
              !lectures.any(
                (l) =>
                    l.subjectId == p.subjectId && l.day.compareTo(p.cutoff) < 0,
              ),
        );
      } else {
        require(p.historyKnown && p.priorPresent == 0 && p.priorAbsent == 0);
      }
    }
  }

  Future<void> restore(AppDatabase db) => db.transaction(() async {
    validate();
    // Explicit deletes keep behavior independent of cascade ordering.
    await db.delete(db.subjectPreferences).go();
    await db.delete(db.lectureInstances).go();
    await db.delete(db.timetableSlots).go();
    await db.delete(db.holidays).go();
    await db.delete(db.subjects).go();
    await db.delete(db.semesters).go();
    await db.batch((b) {
      b.insertAll(db.semesters, terms);
      b.insertAll(db.subjects, subjects);
      b.insertAll(db.timetableSlots, slots);
      b.insertAll(db.lectureInstances, lectures);
      b.insertAll(db.holidays, holidays);
      b.insertAll(db.subjectPreferences, preferences);
    });
    if (legacy) {
      final now = DateTime.now();
      final today = dayKey(now);
      await db.customStatement(
        "UPDATE lecture_instances SET status = 'pending' WHERE status = 'present' AND (day > ? OR (day = ? AND start_minute > ?))",
        [today, today, now.hour * 60 + now.minute],
      );
    }
    final errors = await db.customSelect('PRAGMA foreign_key_check').get();
    if (errors.isNotEmpty) {
      throw const FormatException('Backup failed database integrity checks.');
    }
  });
}
