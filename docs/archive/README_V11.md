# AttendX V1.1 — Minimal dashboard and attendance workflow

Overlay for the existing Functional V1 Flutter project. No database schema changes, new dependencies, native code changes, or Gradle changes. Existing attendance, dummy semester, imported subjects and settings are retained when updating the same app. Not a standalone Flutter project or compiled APK.

## What's changed
- Minimal white/green design in light mode, dark counterpart follows the system theme. Flat surfaces, compact typography, restrained borders, no background artwork.
- Home: compact semester context, recorded attendance overview (weighted marked attendance, explicitly flags incomplete data), previous pending count and review, direct today's-class attendance actions, today-only bulk action, Extra Class, and each subject's separate earned safe-bunk count and estimated semester allowance. No aggregate safe-bunk count; the mockup's numbers were illustrative, not source data.
- Home / Subjects / Timetable navigation. No global History destination; the old route redirects to Subjects. Review opens a subject chooser, and each subject's Previous attendance page supports marking, correcting and filtering old records.
- Previous-day bulk marking is explicit, with confirmation and Undo, both from Home and a single subject. Mark exceptions first; the bulk action only affects selected pending records in the active semester before today. Today, future, previously marked records and archived semesters remain unchanged. A correction made after a bulk action is not overwritten by undo. Large batches are written in chunks inside one transaction.
- Transient attendance feedback replaces any queued snackbar, supports horizontal dismissal, and is explicitly removed after 3 seconds even when Android accessibility settings would keep action snackbars visible. Undo is available for those 3 seconds; manual correction is always possible in subject history.
- Subject details now focus on the two independent bunk budgets, recovery and course management; history is a separate subpage. Timetable retains add/edit/retire operations and supports a subject-filtered view.
- Strict attendance calculations, advance marking rules and original semester forecast are unchanged. No new timetable source, no synthetic official data, no third cancellation forecast.

## Install
First export an attendance backup from the existing app's Settings. Stop an active Flutter session using `q` only when the interactive Flutter run is still active (or Ctrl+C). Do not uninstall or clear application storage.

```powershell
cd D:\AttendX_Learning\attendx
$backup = "..\AttendX_Backup_$(Get-Date -Format yyyyMMdd_HHmmss)"
New-Item -ItemType Directory -Path $backup | Out-Null
Copy-Item lib,test -Destination $backup -Recurse
Expand-Archive -LiteralPath "D:\AttendX_GPT codes\AttendX_V1_1_UI_Upgrade.zip" -DestinationPath "." -Force
powershell -ExecutionPolicy Bypass -File .\install_v11.ps1 -Run
```

The installer formats and analyzes Dart, runs tests, then launches the Android app. It intentionally does not regenerate Drift or modify native files or dependencies. Pass `-CatalogUrl` if your existing build used a custom catalog URL; otherwise the existing default applies. To see the approved white layout, select light mode in Android settings. System dark mode is also supported.

## Acceptance on dummy semester
1. Home contains one compact previous-pending section and all subjects with their own computed safe bunks and estimated semester counts. No History/More tab or combined safe-bunk total. Scroll to see all subjects on a small phone.
2. In Review, select one subject, mark a few old records Absent or Cancelled, then use that subject's bulk button. Other subjects, today and future rows remain unchanged. Undo within 3 seconds restores only records touched by that batch.
3. Use global Mark previous present after recording exceptions. Confirm, then check each subject. Correct any mistaken mark using subject Previous attendance. Confirm both budgets recalculate. Test the action once in airplane mode.
4. Mark a class today; notice vanishes after about 3 seconds. Rapid successive marks replace the old notice. Swipe dismissal works. After an early bulk mark, present only counts once a class starts. Cancelled remains available before class starts through the quick controls or correction sheet.
5. Open Subjects, then a subject, then Previous attendance: no other subject's records appear. Use All records/Unmarked filters. Edit a subject's weekly timetable and verify old records preserved.
6. Verify light and dark layouts, scrolling, larger Android font size, notifications, backup and actual device behaviour. Official catalog hosting and release verification are outside this patch.

## Verification evidence
Source changes were reviewed against the actual Functional V1 ZIP, lexical delimiter checks passed, and the independent existing arithmetic checker passed 3,225,600 cases. Added repository tests for previous bulk scope and undo, and updated widget tests for navigation, subject-specific history and feedback expiry. Flutter/Dart SDK and physical Android device are not available in the development container, so the Dart analyzer, tests and APK runtime have NOT been executed here. The installation script stops if any of these local gates fail.
