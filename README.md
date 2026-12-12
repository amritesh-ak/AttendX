# AttendX Timetables

Static JSON catalog for the offline-first AttendX Android application. This repository is currently **TEST ONLY**: it contains fictional course schedules, not official IIT (BHU) data. Do not use these schedules to plan real attendance.

## Catalog

`catalog.json` is the version-1 index consumed by AttendX. Each entry contains a department (`branch`), integer `semester`, optional `section`, and public HTTPS `url` pointing to a version-1 timetable. The app derives academic year from the semester number.

The current entry uses semester 6 to exercise the Year 3 selector. Its fictional teaching period (19 October 2026 to 31 January 2027) is intentionally designed for testing previous, current and future lecture handling; it is not an official semester calendar.

## Publishing real data later

Manually extract and verify schedules and teaching dates from official institute sources. Include only verified holidays and teaching suspensions; default to lecture-only tracking. Use actual course codes, names, weekday 1–7 (Monday–Sunday), 24-hour times, and no personal information. Add JSON files for each department and year under the applicable academic session, update `catalog.json`, and remove the test entry from the live catalog before student rollout. Validate all files using the AttendX application's `tools/validate_catalog.py` and review for overlapping classes. Commit both the timetable and catalog changes together.

Do not publish attendance records, student credentials, or private institute documents. This is a student project, not an official institute attendance system.
