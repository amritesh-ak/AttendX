# AttendX — Product Refinement RC2

This source update builds on the working MVP RC1. It is NOT a signed APK or a tested production release. Extract it into the existing `D:\AttendX_Learning\attendx` project (not a new Flutter project).

## Install

1. Stop `flutter run` with `q`.
2. Back up the existing project source and Android configuration (the commands in the chat create a backup before extraction). Do not uninstall AttendX or clear its data. Existing local attendance is kept by the v1 → v2 migration. Test on a disposable dataset/device before depending on the migration for irreplaceable data.
3. Extract this ZIP at the project root.
4. Run `powershell -ExecutionPolicy Bypass -File .\install_refinement.ps1 -Run` from the project root. The script preserves the Gradle wrapper, Android application ID, existing pubspec and database filename. It validates the expected MainActivity, backs up its original manifest and source, installs the native resources, regenerates Drift code, applies the curly-braces style fix, formats, analyzes, runs tests, builds the debug APK, and then runs the application if `-Run` is supplied. It stops on failures. If your MainActivity contains custom changes, merge the native bridge manually instead.

No new Dart packages are required; the original RC1 dependencies are reused. Native Android source is included because notifications, file pickers, sharing and launcher widgets require Android integration.

## Implementation decisions

- Offline-first. No account or cloud backend. Public HTTPS timetable downloads are user-initiated. Android's standard automatic app-data backup is disabled; explicit export/restore is available.
- Schema version 2 adds `subject_preferences` only. It holds optional historical aggregate counts and a fixed tracking cutoff, a known/unknown history flag, and an optional personal attendance target. Previous tables, records, DB name and application ID are unchanged. Historical totals are distinct from individual lecture history. The cutoff locks after setup; only earlier pending recurring rows can be replaced. Earlier marked and extra lectures are protected.
- A configurable personal target never reduces the required subject threshold. Exact integer comparisons determine whether a class can be skipped. Unknown historical totals or unresolved earlier/ongoing classes withhold recommendations. One class recommendation is not a blanket authorization to miss every class of that subject.
- Home has next-class advice, room, projected attendance, today's classes, quick present/absent/cancelled buttons, remaining-present batch action, subject summaries and a weekly summary. Home/Timetable/History use the primary navigation; settings and subject details remain contextual. Dark mode follows the device.
- Pending attendance is grouped by day. Batch actions apply only to ended, still-pending records of the active semester; previously marked exceptions remain untouched. Undo is available immediately; longer-term corrections use History.
- The what-if simulator assumes remaining classes before the selected absence window are attended, and classes inside it are missed. It uses existing dated records, holidays, extras, cancellations and active recurring slots. It does not mutate attendance. Future schedule changes are not predictable.
- Rescheduling cancels the original dated class and creates a replacement. Both records are visible in History/subject views. This is deliberately explicit, so if you reverse a reschedule manually you must also remove/cancel the replacement. Recurring timetable import can update the active semester from tomorrow, preserving today's records, past records, existing thresholds, explicit extras/cancellations and manually added holidays. Semester dates must match; old subjects are retained for history. Separate lecture/tutorial/lab attendance can be represented with distinct course codes.
- Setup supports JSON file, pasted JSON/rows, public HTTPS timetable, a configurable campus catalog, course selection, and manual fallback. Campus catalog entries must be prepared for the actual branch/semester/section/lab combination. No verified official IIT BHU dataset or hosted URL is supplied. `examples/catalog.sample.json` is deliberately fictional and its `.invalid` URL is not a working service. Host a verified JSON catalog and timetable files using public HTTPS before campus onboarding is advertised as automatic. Timetable sharing exports the current weekly pattern without personal attendance, not the complete revision history.
- Backup uses versioned JSON through the Android document picker; restore previews counts and requires confirmation. Restore replaces all local semesters in a transaction. Backups include retired slots and historical totals, but not device-specific reminder settings. Export before replacing data. Treat backup files as private; they are not encrypted by AttendX.
- Optional inexact daily reminder requests Android notification permission only when enabled. Review opens pending attendance. “All remaining present” is an explicit action that opens AttendX and applies only still-pending classes on the notification's same date that ended by the notification time, and only if the active semester matches. It is not silent background database editing. Notification timing is subject to Android battery controls; there may be reminders even when no classes need marking. Device testing is needed for permission, cold-start routing and manufacturer-specific behavior. Reminders are generic; no live pending count is promised when the app is closed.
- The Android launcher widget caches the last calculated next-class summary and displays its validity cutoff. It requests an inexact refresh at expiry, but Android can delay it. Do not rely on a summary past its printed cutoff; tapping it opens the app and refreshes. This is not a continuously running background attendance engine.
- App label and a basic vector launcher icon are included; the existing native splash configuration is retained. No signing credentials, Play Store publish operation or actual beta participant testing is included.

## Local test gate (do not skip)

The installer runs all RC1 tests plus the refinement tests. Verify that `flutter analyze`, `flutter test` and `flutter build apk --debug` succeed before the app is used with real attendance. No Flutter/Dart SDK or Android SDK was available in the source preparation environment; these commands have not been run there.

Device smoke tests:

- Existing semester: compare counts before and after updating; relaunch twice.
- Fresh or disposable semester: import example rows/file, select courses, reject invalid JSON, create a term, enter known and unknown historical counts. Verify the unknown-history warning and correct counts.
- Mark an absence/cancellation, then bulk mark remaining ended classes. Confirm the exceptions stay unchanged; undo; verify future classes remain pending. Test individual undo and History corrections.
- Set a personal target above the minimum. Check next-class projections and a multi-day what-if range with a holiday, extra class and reschedule. Verify no attendance records changed because of simulation.
- Update a timetable for the active semester; check existing attendance and today's classes, then tomorrow's recurring pattern. Archive and reactivate a semester.
- Export backup through Android Files, make a disposable change, restore the exported file, reject an invalid backup, confirm data and counts are intact. Share a timetable and verify it contains no attendance.
- Enable reminder for a near-future time, allow permission, background the app; test Review and All remaining present. Verify no future/other-semester lectures are marked. Disable reminder. Repeat after restarting phone; allow for inexact delivery.
- Add the AttendX widget from the Android launcher, open app, verify current summary and printed expiry; check that it stops being trusted after expiry. Verify dark theme, narrow screens and larger system text size.

Beta/release gate: validate actual campus timetables, use a small group of consenting students on disposable/verified data, record defects, confirm migration and restore, perform performance/accessibility checks on real devices, and configure a release signing key privately. A production APK cannot be declared ready before these steps. `flutter build apk --release` can produce a local release-mode build once tests pass, but inspect Android signing configuration before distributing it.
