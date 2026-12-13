import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'database.g.dart';

@DataClassName('TermRow')
class Semesters extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  TextColumn get startDay => text()();
  TextColumn get endDay => text()();
  BoolColumn get active => boolean().withDefault(const Constant(false))();
}

@DataClassName('SubjectRow')
class Subjects extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get semesterId =>
      integer().references(Semesters, #id, onDelete: KeyAction.cascade)();
  TextColumn get code => text()();
  TextColumn get name => text()();
  TextColumn get teachingStart => text().nullable()();
  TextColumn get teachingEnd => text().nullable()();
  IntColumn get threshold => integer().withDefault(const Constant(75))();
  @override
  List<Set<Column>> get uniqueKeys => [
    {semesterId, code},
  ];
}

@DataClassName('SlotRow')
class TimetableSlots extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get subjectId =>
      integer().references(Subjects, #id, onDelete: KeyAction.cascade)();
  IntColumn get weekday => integer()();
  IntColumn get startMinute => integer()();
  IntColumn get endMinute => integer()();
  TextColumn get room => text().withDefault(const Constant(''))();
  TextColumn get effectiveDay => text()();
  TextColumn get untilDay => text().nullable()(); // exclusive retirement date
  BoolColumn get active => boolean().withDefault(const Constant(true))();
}

@DataClassName('LectureRow')
class LectureInstances extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get subjectId =>
      integer().references(Subjects, #id, onDelete: KeyAction.cascade)();
  IntColumn get slotId => integer().nullable().references(
    TimetableSlots,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get day => text()();
  IntColumn get startMinute => integer()();
  IntColumn get endMinute => integer()();
  TextColumn get room => text().withDefault(const Constant(''))();
  TextColumn get status => text().withDefault(const Constant('pending'))();
  @override
  List<Set<Column>> get uniqueKeys => [
    {slotId, day},
    {subjectId, day, startMinute, endMinute},
  ];
}

@DataClassName('HolidayRow')
class Holidays extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get semesterId =>
      integer().references(Semesters, #id, onDelete: KeyAction.cascade)();
  TextColumn get day => text()();
  TextColumn get label => text()();
  @override
  List<Set<Column>> get uniqueKeys => [
    {semesterId, day},
  ];
}

@DataClassName('PreferenceRow')
class SubjectPreferences extends Table {
  IntColumn get subjectId =>
      integer().references(Subjects, #id, onDelete: KeyAction.cascade)();
  TextColumn get cutoff => text().withDefault(const Constant(''))();
  IntColumn get priorPresent => integer().withDefault(const Constant(0))();
  IntColumn get priorAbsent => integer().withDefault(const Constant(0))();
  BoolColumn get historyKnown => boolean().withDefault(const Constant(true))();
  IntColumn get target => integer().withDefault(const Constant(0))();
  @override
  Set<Column> get primaryKey => {subjectId};
}

@DriftDatabase(
  tables: [
    Semesters,
    Subjects,
    TimetableSlots,
    LectureInstances,
    Holidays,
    SubjectPreferences,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(driftDatabase(name: 'attendx_v1'));
  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (m, from, to) => transaction(() async {
      if (from < 2) {
        await m.createTable(subjectPreferences);
      }
      if (from < 3) {
        await m.addColumn(timetableSlots, timetableSlots.untilDay);
        await m.addColumn(subjects, subjects.teachingStart);
        await m.addColumn(subjects, subjects.teachingEnd);
        final now = DateTime.now();
        final today =
            '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
        await customStatement(
          "UPDATE lecture_instances SET status = 'pending' WHERE status = 'present' AND (day > ? OR (day = ? AND start_minute > ?))",
          [today, today, now.hour * 60 + now.minute],
        );
      }
    }),
    beforeOpen: (_) async => customStatement('PRAGMA foreign_keys = ON'),
  );
}
