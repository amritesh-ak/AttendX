# AttendX 1.2 — Product polish update

Apply to the working 1.1 Flutter project. This is a source overlay, not a standalone app, signed APK, or official IIT (BHU) data package. No new dependency, schema, package ID or Gradle change. Keep the existing generated Drift code and data. Export an attendance backup before upgrading.

## Changes

- Preserves the approved white/green dashboard and dark counterpart, independent subject-wise safe bunks and estimated semester budgets. No combined allowance, invented cancellation rate, or rejected features added.
- Subject summary rows stack on narrow displays or larger font sizes; dashboard percentage scales down inside the ring. Better pending-state and conditional recovery wording. Timetable rows show course name/code/time/room. Advanced imports are collapsed; a successful timetable import returns to the dashboard.
- Weekday and extra-class attendance selection use dropdowns instead of free text. Existing date/time pickers and repository validation remain. All error and attendance notices use the existing transient feedback helper; removed the unused `_message` declaration (the previous manual lint fix).
- Settings grouped into Academic, Notifications, Your data and About. Separate notification switches for pre-class, end-of-day and low/recovery warnings, with 5/10/15/30 minute lead time. Existing enabled/disabled preference is respected (old on = all three enabled; old off = all disabled). New installs do not request permission until enabled. All attendance remains local and user-marked.
- Native reminders use last saved snapshot, inexact Android alarms, deduplicated delivery, expiry and cancellation of superseded notices. Rebuild after attendance/schedule changes, app resume, day change and class boundaries while foreground. Queue is capped at nearest 5,000 events and 1.9 million UTF-16 units; reopening replenishes it. Alarms are restored on reboot/package replacement where Android permits; after time/zone change the queue is cleared until app reopen. Android may delay or suppress alarms (force-stop, battery saver, permission, manufacturer restrictions). No exact-alarm permission or notification-based marking.
- Budget memoization per snapshot, subject and minute; pre-class calculations compute subject budgets once and count earlier/simultaneous class risks without scanning all future events for each event. Existing strict attendance formulas unchanged.
- Green A/check launcher icon, monochrome reminder icon, light/dark launch background using the existing Android theme. Android 12+ may use the system-controlled icon splash. Update conventional pubspec version to 1.2.0 with increasing build number once; do not downgrade newer versions.
- Added five Dart tests (notification flags, shared/simultaneous bunk advice, daily reminder timing, advance-present cache boundary). Retain legacy data compatibility methods and tests deliberately; no speculative dependency or database removal.
- Independent local timetable QA utility and fixture report. Fictional test data only. Signed release script checks intended certificate fingerprint; not run here.

## Install (Windows)

Export a backup from AttendX Settings first. Stop the interactive Flutter run with `q` if active, or Ctrl+C during a build. Do not uninstall or clear data. From PowerShell:

```powershell
cd D:\AttendX_Learning\attendx
$backup = "..\AttendX_Backup_$(Get-Date -Format yyyyMMdd_HHmmss)"
New-Item -ItemType Directory -Path $backup | Out-Null
Copy-Item lib,test,android_patch,pubspec.yaml,pubspec.lock -Destination $backup -Recurse
Copy-Item android\app\src\main -Destination $backup -Recurse
Expand-Archive -LiteralPath "D:\AttendX_GPT codes\AttendX_V1_2_Product_Polish.zip" -DestinationPath "." -Force
powershell -ExecutionPolicy Bypass -File .\install_v12.ps1 -Run
```

Installer checks expected project, backs up native sources, installs matching native Kotlin and XML assets, changes only relevant manifest/theme metadata, preserves Gradle and existing generated Drift files, formats/analyzes, runs Flutter tests, builds a debug APK and launches on the connected phone. If an existing optional custom catalog URL is in use, add `-CatalogUrl 'https://...'` to the installer. No additional packages needed. If a gate fails, retain complete output, do not disable lint/tests or clear app data.

## Evidence and remaining gates

Container: independent exhaustive integer arithmetic checker passed 3,225,600 combinations; source delimiter scan, local import existence, XML/JSON parsing and ZIP integrity checks; dummy timetable date-wise report confirms 204 classes (30,45,43,45,41) and no overlaps. The checker is not Dart execution. Flutter/Dart/Android SDK and physical device are not available here, so analyzer, Dart tests, Android/Kotlin build, splash appearance, reminder delivery and performance measurements require local execution. Test checklist `QA_V12.md`. Official timetable and complete academic calendar, attendance rule verification, real catalog hosting, beta testing and signing are still pending. See `RELEASE_V12.md`. No APK or signing credentials are included.
