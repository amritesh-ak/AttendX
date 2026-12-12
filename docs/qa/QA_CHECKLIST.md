# Functional V1 acceptance checklist

Record actual result (pass/fail), device/Android version, date, and any screenshot/log for each test. Do not mark passed based solely on source review.

## Build and migration
- [ ] Export RC2 data; record known existing subjects, statuses and totals. Install over RC2 without uninstalling. Verify existing records and settings are retained.
- [ ] Installer reports successful code generation, formatting, `flutter analyze`, `flutter test`, debug APK build, and phone launch.
- [ ] Reopen after closing app, restart phone, use airplane mode: core attendance and stored timetable still work.

## Core daily workflow
- [ ] Fresh setup with fictional timetable; code and name mandatory; duplicate code in same semester rejected; same code in separate semester allowed.
- [ ] Default imported courses only lectures; add optional tutorial/practical with distinct code, verify separate budget.
- [ ] Today shows all scheduled classes; before start Present/Absent unavailable and Cancelled available; after start Present/Absent unlocked.
- [ ] Early Mark All Remaining Present prompts confirmation; dismiss leaves everything unchanged; confirm records only today's unmarked classes, with percentage unchanged until each starts.
- [ ] Finished day bulk action has no confirmation. Already absent/cancelled/present entries and earlier dates unaffected. Undo reverts only affected rows, not later corrections.
- [ ] Mid-semester history generated from teaching start; mark/correct past dates without mandatory bulk totals. Unmarked records remain unconfirmed.
- [ ] Add extra class (today, historical, future; holiday included), cancel scheduled class, reschedule by cancel + extra. Reject duplicate exact slot. Edit regular slot and verify historical and today's records remain, future days/times change.
- [ ] Archive then create new semester; original records accessible and independent.

## Arithmetic and forecasting
- [ ] Confirm 16 present / 20 conducted, 10 remaining, no pending at 75% → 80% current, 1 effective safe bunk, 3 estimated semester bunks.
- [ ] Cancel 5 future classes from that example → still 80% current, 1 effective, 2 estimated. Add extra expected lecture → update forecast. Mark a cancellation as present only after its class starts.
- [ ] Two same-course classes share one budget; marking one absent reduces remaining budget. Different courses unaffected.
- [ ] Pending historical classes count as possible absences for recommendations but do not enter displayed confirmed percentage.
- [ ] Zero confirmed records → N/A. Boundary exactly 75% passes; rounded display does not decide safety. 100% threshold, impossible recovery, no remaining classes and unknown legacy history handled without division errors or false guarantees.

## Reminders and backup
- [ ] Grant notification permission explicitly. Check pre-class alert around 10 minutes before, cancellation suppresses queued alert, last class reminder only if unmarked, low/recovery warnings, disable stops future alerts.
- [ ] Test Android background restrictions, reboot, clock change and app resume. Inexact notifications may be late; note observed behavior. No notification silently marks attendance.
- [ ] Export file, restore into separate test data after preview, compare all records. Reject corrupt file; no partial data loss. No personal attendance sent to network.

## Catalog and UI
- [ ] Verify complete official current timetable and academic calendar; publish HTTPS catalog; choose department/year/optional variant; import and cache offline; manual fallback on unavailable catalog.
- [ ] Screen-by-screen review on narrow and wide Android displays; dark mode, large text, accessibility, no clipped controls, smooth daily flow. Finalize visual polish after core passes.

## Beta and release gate
- [ ] Real student beta using verified catalog with different departments/years and varied schedules. Collect permission-based feedback, not private attendance data. Resolve calculation and data-loss defects before distribution.
- [ ] Production signing, APK signature verification, upgrade/backup test, version/update plan and release artifact reviewed. See RELEASE.md.
