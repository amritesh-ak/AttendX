# AttendX | MVP release candidate 1

This cumulative source update combines the integrated MVP, Hotfix 01 and timetable onboarding patches, plus final MVP improvements. Install it over the existing Android Flutter project, not a new project. It does not include an APK, pubspec, generated Drift bindings, or any Android/Gradle files. Existing SQLite schema version 1 and database name attendx_v1 are unchanged.

## Install and verify

1. Stop the running Flutter session (`q`). Back up lib and test outside the project. Keep your existing pubspec.yaml, pubspec.lock, Android files and Gradle configuration.
2. Extract AttendX_MVP_RC1.zip into D:\AttendX_Learning\attendx, allowing source files to be overwritten. It includes all previous source patches; do not reapply them afterward.
3. Run `powershell -ExecutionPolicy Bypass -File .\verify_attendx.ps1 -Run` in the existing project root. The script formats source, analyzes it, runs tests, and only then launches on the connected phone. If the generated database file is missing, the script generates it. It does not upgrade packages or alter Gradle. The older `setup_attendx.ps1` is provided solely for an existing starter project that has not installed the integrated MVP dependencies/manifest yet; do not rerun it on an already configured project.
4. If any command fails, stop and provide its complete error output. If it passes, perform the device acceptance checks below. Avoid clearing data or uninstalling.

## MVP functionality

- Manual semester setup, subjects, 1–100% subject-specific threshold, and preserved previous semesters.
- Weekly timetable, extra lectures, holidays, and cancellation; today's instances are generated once with unique keys.
- Optional version 1 JSON, HTTPS, or pasted spreadsheet-row timetable import with review. Sample data is fictional; no official IIT (BHU) timetable endpoint is configured.
- Present, absent, cancelled and reset; only present and absent contribute to attendance. Marking present/absent is restricted until lecture end.
- Home cards with subject-wise next-class advice. Advice is withheld while an earlier or ongoing unmarked lecture exists; empty history is not treated as safe.
- New cross-subject pending attendance queue (oldest first) and number of consecutive present classes needed to recover the subject threshold. Safe bunks are hidden when records are unresolved or absent. 100% requirement with existing absences cannot be recovered by future attendance alone.
- Local SQLite records with Drift, Riverpod, GoRouter, Material 3 light/dark themes. No login, cloud attendance data or notifications. Manual entry and already-downloaded timetable work offline.

## Device acceptance checks (use a test semester)

| Test | Expected |
| --- | --- |
| First launch / setup | Can create semester, add subject and timetable; no login required. |
| Pending queue | Add an ended extra lecture; home shows Mark pending attendance, queue shows that lecture. |
| Record and correct | Mark three ended classes present and one absent. At 75%, attendance is 75%, safe bunks 0. Change absence to cancelled: 100%, safe bunks 1. |
| Unresolved records | Add an ended unmarked class: advice is withheld, safe-bunks count is hidden. Resolve the record and advice becomes available for upcoming classes. |
| Recovery | Four present and two absent at 75% yields 66.7%; two consecutive present classes are needed to reach 75%. |
| Future protection | Add a lecture later today or tomorrow. Present/Absent options unavailable until end time. Cancellation is available. |
| Recurring timetable | Add weekly class with a valid effective date; reload twice; no duplicated instances. |
| Holidays | Add/remove holiday; pending recurring lectures suppressed/regenerated, marked and extra records preserved. |
| Persistence | Close/reopen app and verify recorded attendance remains. |
| Offline | Airplane mode: marking attendance, opening details, manual timetable setup all work. |
| Import | Paste example JSON/rows with adjusted dates; preview; import; verify original semester remains available. |
| Semester switch | Switch to previous semester and back; records retained. |
| Device UI | Check scrolling, keyboard, dark theme and narrow-screen layouts. |

## Scope and verification

This is the MVP code freeze candidate, not a verified release. The archive has 22 Dart/Flutter test declarations. The code-authoring environment does not have Dart/Flutter, so analyzer, code generation, automated tests and Android execution must be performed on the target machine. Code review, archive integrity, and an independent arithmetic cross-check are not substitutes for those tests.

No schema migration, new package, or actual college credentials were introduced. The project continues to use the already installed package versions. No public official timetable data is included; manual entry/import is the MVP data path. Advanced UX, app branding, explicit export/restore, automatic official timetable distribution and release signing are postponed until the functional MVP is accepted. No automatic backup/restore feature is provided; clearing app data or uninstalling can remove records. The local Gradle distribution workaround remains machine-specific and should be replaced by a portable configuration before publishing the source.
