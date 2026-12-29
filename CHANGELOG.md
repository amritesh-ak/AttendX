# V1.6.5 - Daily attendance reminders

- Remind students at 10 PM local time when a completed class is still unmarked. Clear the reminder once all pending classes are marked.
- Keep upcoming class alerts independent of the daily reminder.
- Link to the private bug report form from the app.
- Validate release downloads and check the published timetable catalog in GitHub Actions.

# V1.6.4 - Campus timetable review

- Show a checklist after a successful campus fetch or a confirmed saved copy.
- Open course selection directly to exclude extra department electives and their weekly classes, or review the full timetable first.
- Remind students to add open electives, weekly meetings and labs, and to check section timings, tutorials and PE.
- Keep manual JSON import, the attendance calculation and the database schema unchanged.

# V1.6.1 - final release candidate

- Independent timetable scroll and expansion state; stable calendar selection.
- Specific update-channel errors and strict manifest validation.
- Cross-subject extra-lecture warnings and persistent offline catalog timestamp.
- Automated release, update verification and publication tooling.
- No database schema or attendance formula changes. Signed release and physical QA remain required.

# V1.6.0 — Production-readiness candidate

- Date-versioned timetable history, subject dates, safe semester deletion and mid-semester tracking.
- Started-only bulk attendance, overlap checks, form retention and import normalization.
- Bounded cancellable networking, wall-clock reminder queue and official app update channel.
- Schema 3 / v3 backups with v2 compatibility; local build and device QA required.

# Changelog

## 1.5.0 — smart and reliable development candidate

- Next-class highlighting, attendance projections, subject sorting and calculation explanations.
- Subject history calendar/list filters, selected attendance corrections and conditional undo.
- Dated weekly edits, teaching-end adjustment, special working days and overlap warnings.
- Local validated catalog cache, theme preference, notification test, reduced repeated low warnings.
- Stronger duplicate backup checks, database fixture disposal, mutation guard and regression tests.
- Requires local Flutter and Android verification. Per-subject teaching-end windows and full screen decomposition remain follow-up work.

## 1.4.0 — release candidate

- Conditional private Android release-signing configuration; no debug signing fallback for release builds.
- Release signature, APK checksum and per-ABI size verification script.
- Pause reminder scheduling when notification permission or the notification channel is blocked; do not falsely record undelivered alerts.
- CI now includes Android debug APK, published timetable-branch validation and Python tool tests.
- Calendar-to-timetable builder and stricter JSON validation; partial calendars require explicit QA override.
- Additional Dart regression tests; updated architecture, QA, publishing and release docs.
- New user-approved monochrome AX logo: launcher (adaptive and legacy), splash, Home header and repository branding.
- Core attendance math, database schema, dashboard layout and app identifier unchanged.

## 1.3.0

- Public catalog default, department/year picker, retry and empty state handling; CI added.

## 1.2.0

- UI polish, branding, local reminders and verified Android debug checkpoint (51 passing tests).
