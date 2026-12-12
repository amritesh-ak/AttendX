# AttendX — Integrated offline MVP (source candidate)

This patch replaces the Milestone 1 in-memory demo with real local data. It does not replace the existing Android project, Gradle wrapper, or pubspec.yaml. There are no Milestone 1 records to migrate: they existed only in RAM.

## Install (Windows / existing project)

Stop `flutter run` with `q`. Back up the entire existing project or at least lib, test, pubspec.yaml, pubspec.lock and AndroidManifest.xml outside the project. Extract this ZIP at `D:\AttendX_Learning\attendx`, not into a nested folder. Run `powershell -ExecutionPolicy Bypass -File .\setup_attendx.ps1` (or perform the script's commands manually). The script adds dependencies, edits the main Android manifest, generates Drift bindings, formats, analyzes and runs tests. It stops on the first failing command. The generated `lib/core/database.g.dart` is deliberately not included. It is built from table definitions, not edited manually. Then run `flutter run -d bee2100a`.

## Use

1. Create a semester with correct start/end dates or import the sample JSON (adjust dates and replace the example subjects first; sample is NOT an official IIT BHU timetable).
2. Add subjects with the applicable attendance requirement (75% default, adjustable).
3. Add weekly slots with their correct effective date. Recurrences from that date through today are generated as pending, except holiday dates. Future recurring dates are generated on the day itself; future extra lectures can be entered in advance.
4. Tap a lecture after its end time to record attendance. Cancelled and pending lectures never enter the attendance denominator. You can correct or reset any status. Extra lectures can be deleted after confirmation.
5. To change a timetable, retire the existing slot and add a replacement. Retirement preserves started/past and marked records. Retiring stops future generation. Overlapping slots are allowed (the user must check for timetable conflicts); identical slots for a subject are rejected.
6. Add a holiday to suppress pending recurring lectures; manually recorded and extra classes are preserved. Removing a holiday regenerates occurrences of still-active slots. Past records are not automatically marked absent.
7. To start a new semester, create/import one. Previous semesters remain stored and can be reactivated.
8. Restart the app and verify records remain. Try airplane mode: manual workflows must continue to work. Do not clear app data or uninstall if you want to keep attendance history.

## Architecture and caveats

- Drift relational SQLite tables: semesters, subjects, weekly slots, dated lecture instances, holidays. Foreign key cascades and unique constraints are used. Date-only keys stored as ISO `YYYY-MM-DD` text and time as minutes since midnight avoid the prior converter mismatch. A single repository currently owns DAO-like operations rather than separate DAO classes; generation is idempotent and bounded by semester dates, without a cursor table. Repository mutations invalidate Riverpod's snapshot provider; GoRouter defines routes. Material 3 light/dark themes follow the device.
- Attendance statistics only use marked, conducted records. Pending ended classes require reconciliation; advice is withheld for a subject if there are earlier unmarked or ongoing classes. The safe-bunks figure is provisional until such classes are reconciled. The app trusts the phone's local date/time and user-entered timetable.
- Public HTTPS timetable download is optional. It accepts version 1 JSON as in examples/timetable.sample.json. It does not scrape or automatically synchronize academic services; no official timetable endpoint or verified schedule was provided. Import creates a new semester, not a destructive overwrite. Device-side student attendance is not uploaded. Standard Android automatic app-data backup is disabled by the setup script; OEM device-transfer behavior can vary.
- First run with new dependencies needs internet and disk space. No Flutter SDK is available in the code-authoring environment; Dart code generation, compilation, analysis, tests and on-device behavior remain unverified until run on the target machine. Source is not a signed release or a verified APK. M1 demo subjects are intentionally removed.

## Verification checklist

- [ ] `flutter analyze` clean, `flutter test` passes.
- [ ] Create a semester with today's date included, add a subject, add an earlier completed extra lecture, mark present, reopen the app and see the same record.
- [ ] Add another ended lecture, mark absent, verify the displayed percentage, change to cancelled and verify denominator changes.
- [ ] Add a future lecture; Present/Absent must not be offered until end time.
- [ ] Add a weekly slot, reopen twice, check generated rows are not duplicated.
- [ ] Add/remove a holiday; marked/extra rows stay intact; pending recurring rows disappear/reappear for active slots.
- [ ] Switch semester and back; existing attendance remains.
- [ ] Paste valid sample JSON, reject malformed JSON; verify HTTPS download when a real JSON URL exists.
- [ ] Enable airplane mode and repeat manual attendance flow.
- [ ] Review UI on physical device; release signing, verified IIT BHU data publication and distribution remain separate tasks.
