# Architecture

AttendX uses a local-first data model: the device database is the source of truth. The network provides timetable datasets and application release metadata, not an attendance backend.

## Runtime boundaries

```mermaid
flowchart TD
    UI[Home / Subjects / Timetable / Settings] --> State[Riverpod state and providers]
    State --> Repo[AttendanceRepository]
    Repo -->|Validated transactional operations| DB[(Drift / SQLite)]
    DB -->|Semester snapshot| Logic[Schedule and attendance planning]
    Logic --> State
    Logic -->|Derived reminder plan| Platform[Flutter platform channels]
    Platform --> Kotlin[Android notification integration]
    DB -->|Export| Backup[Backup JSON]
    Backup -->|Validation before restore| Repo
    Remote[HTTPS campus catalog and timetable JSON] --> Import[Validated import and review]
    Import --> Repo
    Manifest[HTTPS update manifest] --> Update[Installed build comparison and URL validation]
    Update --> UI
```

## Data model (schema 3)

```mermaid
erDiagram
    SEMESTERS ||--o{ SUBJECTS : contains
    SEMESTERS ||--o{ HOLIDAYS : defines
    SUBJECTS ||--o{ TIMETABLE_SLOTS : schedules
    SUBJECTS ||--o{ LECTURE_INSTANCES : records
    SUBJECTS ||--o| SUBJECT_PREFERENCES : stores
    TIMETABLE_SLOTS o|--o{ LECTURE_INSTANCES : generates
```

| Entity | Responsibility | Important invariant |
| --- | --- | --- |
| Semesters | Teaching dates and selected term | Deletion is scoped to that semester |
| Subjects | Course identity, requirement, optional teaching dates | Unique `(semesterId, code)` |
| TimetableSlots | Weekly pattern, room, effective/retirement dates | Valid date/time range; edits preserve earlier history |
| LectureInstances | Date-specific class and status | Unique `(slotId, day)` for recurring classes and `(subjectId, day, startMinute, endMinute)` |
| Holidays | Date-specific exclusions | Unique `(semesterId, day)` |
| SubjectPreferences | Earlier attendance totals, cutoff, history-known flag | One row per subject |

The database enables foreign keys. Semester-to-subject and subject-to-dependent relationships cascade on deletion; a lecture may have no weekly slot (extra class), and deleting a slot need not delete its lecture history. Schema 3 introduces subject teaching dates and slot retirement dates. Existing records are protected by migration and backup validation rather than reconstructing unknown history.

See [database definitions](../lib/core/database.dart), [repository](../lib/core/repository.dart) and [planning](../lib/core/planning.dart).

## Recurring schedules versus recorded attendance

A recurring pattern describes a class on a weekday within its valid interval. The generator respects the semester and subject dates, holidays and the tracking cutoff. Actual rows record the state of a class; the forecast does not overwrite those rows. A cancelled lecture is not a conducted class. An extra lecture is not another weekly rule. Repeated schedule revisions use effective dates, with an exclusive retirement boundary.

For mid-semester setup, aggregate earlier totals may represent attendance whose exact dates are unknown. The history UI can show earlier scheduled classes, but does not invent date-specific Present or Absent records. Extending a weekly pattern backward requires an explicit date for existing patterns; newly added patterns use an applicable starting date. This distinction protects the attendance ledger while making earlier timetables visible.

## Two delivery channels

| Channel | Source | Client behavior |
| --- | --- | --- |
| Timetable data | `timetable` branch, `catalog.json` and versioned timetable JSON | Fetch, validate, review and import. Cached data can help when offline. Existing attendance is not silently replaced. |
| Application release | `timetable/app-update.json` + GitHub Releases | Compare installed build code with advertised build; validate the release URL; open the official APK download. The user confirms installation through Android. |

The release publisher verifies the remote APK against local release metadata before advertising it. Compatible app updates retain the package ID and signing identity, with increasing version codes. Signing material stays outside the public repository. The public manifest is not a personal data synchronization service.

## Engineering constraints

- Offline attendance tracking is a requirement, not an optional mode.
- A schedule forecast must never become a confirmed attendance record simply because time passes.
- Unknown history is not equivalent to zero attendance; uncertain advice is conservative or withheld.
- Android reminders are best-effort and can be affected by OS power policies.
- CI uses debug signing; the owner builds and verifies production APKs separately.

See [engineering notes](ENGINEERING.md) and [release evidence](RELEASE_EVIDENCE.md).
