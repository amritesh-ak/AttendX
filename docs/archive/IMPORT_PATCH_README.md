# AttendX — timetable onboarding patch

Apply over the integrated MVP + Hotfix 01. Stop Flutter, back up lib and test, extract into the project root. No dependency, Gradle, schema or generated-code changes. Run `dart format lib test`, `flutter analyze`, `flutter test`, `flutter run -d bee2100a`.

Semester settings now supports pasting timetable rows from a spreadsheet (tabs) or pipe-separated text, without headers. All input goes through the existing version-1 JSON validator. JSON and HTTPS import now preview the semester, classes, attendance thresholds, holidays and overlapping times before writing. Overlaps are advisory because electives/sections can differ; import only your actual classes. Import creates a new active semester and retains previous semesters. The included example is fictional. No official timetable or academic portal credentials are included. No new dependencies. Source review only; run Flutter tests on your machine.
