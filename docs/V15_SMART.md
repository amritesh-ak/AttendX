# AttendX 1.5.0 — implementation and verification notes

Development candidate based on the V1.4 successful CI commit `324357a`. No APK distribution, release signing, official-data changes, CI rewrite, database schema change or new Flutter dependencies. Existing AX resources remain intact.

## Scope

| IDs | Source change |
|---|---|
| D01,D02,D05 | Highlight next upcoming lecture inside existing Home list; minute countdown; recorded-only present/absent projections; caught-up state. |
| D03,D04,D06 | Subjects sorting, attendance haptics and subtle status animation, persistent Android theme setting. |
| A01–A06 | Subject calendar/list, status filtering, selected corrections on history and today, bulk absence/cancellation, confirmation and transaction-scoped undo. Existing mark-all-present flows retained. |
| S01–S05 | Effective-date weekly edits, protected semester end adjustment, existing manual holidays, one-day weekday copy, overlap confirmation. |
| S06 | Deferred: independent subject-specific teaching end windows need durable scheduling metadata and migration/backup coverage. Existing per-slot effective start remains available. |
| C01–C07 | Explanation sheet, pending and forecast context, shared budget for same-subject upcoming classes, time-aware calculations, precise threshold display. Existing strict arithmetic untouched. |
| N01–N06 | Last-recorded/conservative advice preserved, cancellation and daily reminder suppression preserved, warning episode identity, test notification. Permission/restart/battery delivery requires physical-device verification. |
| E01–E06 | Subject lecture index, scroll storage for primary screens, atomic optimistic corrections and mutation guard, close unused database fixtures, clock jump handling, duplicate backup validation. No measured speed claim. |
| E07 | New reusable widgets/services extracted; comprehensive decomposition of legacy screen files deferred. |
| E08 | Ten additional Dart regression tests prepared; local execution required. |
| E09 | Predictive-back manifest change deferred until route/dialog behaviour can be verified on Android; existing navigation retained. |
| E10 | Bounded private Android cache for validated catalog/timetable JSON, with offline/stale warning and confirmation. |

## Schedule decisions and limitations

- Future-effective weekly changes materialize occurrences before the cutover and retire the old active pattern. Started records are preserved; marked upcoming occurrences must be reset before moving. A second edit cannot be backdated before the new pattern's effective date. Previously materialized retired-pattern dates can be viewed as lecture records. Reversing complex overlapping future revisions or restoring a holiday over a retired pattern is not a fully supported workflow; review the dates and add a missing extra lecture if needed. 
- Semester end can be adjusted within the existing 366-day limit; shrinking refuses to delete marked, started or manually added lectures outside the new range. A special working date copies currently applicable slots as extras and excludes the original weekday. To reverse, explicitly delete the future extras first, then remove the special-day holiday.
- Class projections are conditional recorded-only values, not a forecast of all preceding lectures. Safety uses pending possible absences and prior upcoming same-subject misses. Semester estimate remains conditional; no assumed cancellation percentage.
- Cache is Android-only, at most 12 validated documents, max 500 KB each. No private attendance is stored in catalog cache. Android may delay alarms. No guarantee about notification delivery when the app is force-stopped.
- The app does not automatically mark attendance, publish release APKs, or change institute attendance policy.

## Device QA (use a disposable QA semester and back up real data first)

1. Check clean build, all tests and CI. Open dashboard and confirm AX icon and three tabs. Test light/dark/system; close/reopen.
2. Select one and multiple historical records, cancel confirmation, confirm, undo; verify mixed original statuses. Repeat with today's started classes and pre-start cancellation. Verify early individual Present/Absent unavailable.
3. Set one earned safe bunk and two same-subject classes today; later class must not independently advertise another. Check recorded percentages, pending and threshold display. Confirm advance-present counts only when start time passes.
4. Choose calendar dates with mixed statuses and multiple same-day classes; filter and select rows. Test narrow screen and large font.
5. Edit timetable effective next week, check preceding dates remain; reject changing marked upcoming lecture until reset. Extend/shrink semester and inspect forecast. Copy a future weekday; verify no duplicates, then explicitly delete extras before removing exclusion.
6. Test notification action, permission denied, airplane mode, cancellation, end-of-day, low/recovery transitions, restart, battery saver and time/date change. Notifications use last recorded information, not live certainty.
7. Import online, then try cached catalog and timetable offline; verify stale confirmation. Try invalid backup and round-trip a valid one; verify records. Existing previous attendance must remain.

## Validation limits

The source was reconstructed from the supplied V1–V1.4 packages and guarded against the known committed baseline. No access to the user's Windows build/device; no Flutter/Dart, Kotlin Android or PowerShell runtime here. Source delimiter checks and independent arithmetic checks are not a substitute for analyzer, unit tests, build or device QA. Run the installer and do not tag or push until local verification passes. Keep V1.4 tag available as rollback.
