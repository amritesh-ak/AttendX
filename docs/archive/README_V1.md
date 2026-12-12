# AttendX Functional V1 — integrated release candidate

This is an overlay for the existing, working AttendX RC2 project (including both RC2 hotfixes), not a new Flutter project. It retains the application ID, Drift schema v2, database filename, Gradle configuration, and current dependencies. It does not contain a compiled APK or generated Drift sources.

## Install and verify

Before updating, use RC2 Settings to export an attendance backup to a file outside the app, and verify that the file is accessible. Do not uninstall the existing app or clear its storage. Stop an active Flutter run with q.

```powershell
cd D:\AttendX_Learning\attendx
$backup = "..\AttendX_Backup_$(Get-Date -Format yyyyMMdd_HHmmss)"
New-Item -ItemType Directory -Path $backup | Out-Null
Copy-Item lib,test,pubspec.yaml,pubspec.lock -Destination $backup -Recurse
Copy-Item android\app\src\main -Destination $backup -Recurse
Expand-Archive -LiteralPath "D:\AttendX_GPT codes\AttendX_Functional_V1.zip" -DestinationPath "." -Force
powershell -ExecutionPolicy Bypass -File .\install_v1.ps1 -Run
```

The installer copies native Android files, updates the manifest, regenerates Drift code, formats Dart, applies minor automatic lint fixes, runs analysis and all tests, builds a debug APK, then launches it on the connected phone. It stops on the first failing command. If it fails, retain the full output; do not clear the database, uninstall, or delete Gradle caches. Repeat without `-Run` if you only want verification/build. `-Device` overrides the default phone ID.

## Functional specification

- Mandatory course code/name; uniqueness by semester and normalized course code. Existing numeric foreign keys remain stable; manually added tutorials/practicals use distinct course codes (e.g. MN321-T and MN321-P) so each has independent attendance. New historical aggregate input and personal attendance target UI removed. Legacy aggregate history is retained for existing records to prevent data loss; legacy incomplete history blocks reliable advice.
- Today’s classes generated from dates, timetable and holidays. Present/Absent unlocked at class start; Cancelled available on the scheduled day before class. Early bulk confirmation, immediate bulk marking after all classes end, undo of that operation only. Future advance-confirmed Present is stored but not counted until class start. Past unmarked classes remain unconfirmed and can be corrected through history. Extra Class is available on Home; rescheduling is cancel + extra. Editing a recurring slot applies from tomorrow and preserves today's and older records. Archived terms remain accessible.
- Two separate bunk budgets. Effective safety uses already recorded Present/Absent, treating started pending classes as possible absences. Semester estimate counts actual historical classes plus remaining date-wise schedule, including recorded cancellations and extras; no assumed cancellation percentage. Both use exact integer comparisons; no recorded attendance displays N/A. Forecasts are conditional. A recovery warning indicates when even attending all remaining scheduled lectures may not reach the criterion. Per-course editable threshold 1–100; strict 75% default pending official policy verification.
- Optional local pre-class (10 min target), end-of-day pending and low/recovery alerts. One enable/disable switch. Android schedules approximate alarms; delivery is affected by permissions, OS battery rules, force-stop and device clock changes. The notification contains a conservative last-saved result, not a live database calculation; reopen after time-zone or clock changes. No notification actions, widget, sharing or simulator in the active interface. Backup/restore retained; export a backup before replacing app data.
- Department/year catalog workflow, manual setup fallback. Real official timetable files, full verified calendar, public GitHub hosting and applicable rounding policy are not included. See catalog/README.md. Examples are fictional and must not be represented as IIT BHU data.
- Basic consistent Material 3 layout, light/dark theme and icon. Complete visual refinement and accessibility/usability sign-off require device review.

## Verification evidence and remaining gates

The container has no Flutter/Dart SDK or physical Android device. Static delimiter checks, JSON/XML parsing, local Dart import checks, ZIP integrity and independent Python arithmetic cross-checks are not equivalent to a successful Flutter build. The package contains 42 Dart test declarations; none were executed here. `tools/check_budget.py` checks 3,225,600 combinations using independent exhaustive enumeration. `tools/check_source.py` performs a lexical delimiter scan only. `tools/validate_catalog.py` checks local sample data structure only. Local installer executes actual Flutter verification.

See QA_CHECKLIST.md for physical-device and beta acceptance, RELEASE.md for signing and distribution. This package is not a verified production release. Do not distribute until these gates are complete.
