<div align="center">
  <img src="docs/branding/attendx-logo.svg" width="76" alt="AttendX logo" />
  <h1>AttendX</h1>
  <p><strong>Track attendance offline. See what missing your next class would mean.</strong></p>
  <p><a href="https://github.com/amritesh-ak/AttendX/releases/download/v1.6.5/AttendX.apk"><strong>Download AttendX.apk</strong></a> · <a href="https://github.com/amritesh-ak/AttendX/releases/tag/v1.6.5">v1.6.5 stable</a> · Android 7.0+ · No account required</p>
  <p><a href="https://attendx-web.pages.dev/">Website</a> · <a href="#student-guide">Set up a semester</a> · <a href="#missing-timetable">Missing timetable?</a> · <a href="#engineering-tour">Engineering tour</a> · <a href="#build-from-source">Run locally</a></p>
</div>

AttendX turns a weekly timetable into a daily attendance register. Mark a class present, absent or cancelled, add an extra session, and see how the change affects each subject. It is an independent student project built for IIT (BHU) Varanasi.

**Can I miss the next class?** Suppose you’ve attended 16 of 20 classes and need 75%. You can miss **one** right now. If ten classes remain, you can miss **three in total** by attending the other seven. [See how cancellations change the answer](#attendance-math).

**Built with** Flutter, Dart, Riverpod, Drift (SQLite) and Kotlin. [110 Flutter tests passed for v1.6.5](#verification) · [Architecture](docs/ARCHITECTURE.md)

<!-- PORTFOLIO_GALLERY_START -->
## Screenshots

<div align="center">
  <a href="docs/screenshots/subjects.png"><img src="docs/screenshots/subjects.png" alt="Home dashboard showing 77.8% attendance and today’s classes" width="185" /></a>
  <a href="docs/screenshots/home.png"><img src="docs/screenshots/home.png" alt="Subject list with current and forecast absence allowances" width="185" /></a>
  <a href="docs/screenshots/attendance-calendar.png"><img src="docs/screenshots/attendance-calendar.png" alt="Weekly timetable with 14 scheduled classes" width="185" /></a>
  <a href="docs/screenshots/timetable.png"><img src="docs/screenshots/timetable.png" alt="Semester setup with catalog, JSON and manual options" width="185" /></a>
</div>

*Home · Subjects · Weekly timetable · Semester setup. Select a screenshot to enlarge it. These Android captures use fictional practice data.*
<!-- PORTFOLIO_GALLERY_END -->

## Student guide

Install the [signed Android APK](https://github.com/amritesh-ak/AttendX/releases/download/v1.6.5/AttendX.apk) from [GitHub Releases](https://github.com/amritesh-ak/AttendX/releases/tag/v1.6.5). Android may ask you to allow installation from your browser. **Updating?** Export a backup first, then install over the existing app without uninstalling it. You can also use **Settings → About → Check for updates**.

### Import your timetable

1. Open **Semester & subjects → Choose from campus catalog**. Select your department and academic year.
2. Check the semester shown. If several entries match, choose your **semester / section** and elective variant. For example, Electronics Engineering students in Year 3, Semester 6 should pick the entry for their registered elective (EC-314, EC-323 or EC-332).
3. Tap **Review timetable**. On the **Check your timetable** screen, tap **Choose courses**, uncheck department electives (DEs) you did not register for, then tap **Review selected**. If all courses apply, tap **Review all**.
4. Compare the dates, section and class times with your registration before tapping **Create semester**.

### Complete your weekly schedule

Campus entries labelled **No labs** leave out lab sessions. Check open electives (OEs), tutorials and PE against your own timetable.

- **Missing subject?** Use **Semester & subjects → Add subject** for each missing course, including any separately registered lab.
- **Missing class?** Use **Timetable → Add weekly class**. Pick the subject, day and times. Repeat for every meeting. An OE that meets Tuesday and Friday needs two weekly entries. If the subject already exists, just add the missing slots.

### Missing timetable?

| What you see | What to do |
| --- | --- |
| Your department, semester or section is missing | Tap **Refresh catalog**. If it is still missing, use **Create semester manually** in **Semester & subjects**. Enter the semester dates, then [add your subjects and weekly classes](#complete-your-weekly-schedule). |
| You have a compatible AttendX timetable JSON | Choose **Import JSON file** and check the schedule before creating the semester. |
| The catalog is offline | If offered, choose **Review saved timetable** and check its age. Otherwise retry when connected or use manual setup. |

[Request a missing timetable](https://attendx-web.pages.dev/contact#timetable) with your department, year, semester and section.

**Just exploring?** Select **Mining Engineering (Practice - NOT OFFICIAL) → Year 3 → Semester 5**, or import the [practice JSON](https://raw.githubusercontent.com/amritesh-ak/AttendX/timetable/timetables/practice/mining-sem5.json). Use this fictional semester for a demo only.

### Finish the day

Open AttendX once after updating and allow Android notifications. At **10 PM local time**, AttendX reminds you once if any of today’s completed classes are still unmarked. Review them on **Home**. The reminder clears when you finish marking them. Upcoming class alerts have their own switch.

**Privacy and limits.** Attendance stays on your device. Catalog downloads and update checks use the network. Keep exported backups private. Android battery settings can affect reminders. Check your records and attendance requirements with your instructor. AttendX is independent of the institute's official attendance system.

## Engineering tour

Flutter screens use Riverpod for state and GoRouter for navigation. A [repository](lib/core/repository.dart) applies schedule changes to a [local SQLite database](lib/core/database.dart) through Drift. Kotlin handles Android reminders. The [architecture diagram](docs/ARCHITECTURE.md) shows how the pieces connect.

### Attendance math

The [attendance engine](lib/core/bunk_budget.dart) compares integer counts against the threshold before rounding a percentage for display. The [forecast regression test](test/v1_budget_test.dart) starts at 16 present, 4 absent, no unmarked classes and a 75% minimum.

| Question | Calculation | Result |
| --- | --- | --- |
| How many can I miss immediately? | One absence leaves 16/21 (76.19%). Two leave 16/22 (72.73%). | **1** |
| How many can I miss across ten remaining classes? | Attending seven gives 23/30 (76.67%). | **3** |
| What if five of those ten classes are cancelled? | Attending three of the remaining five gives 19/25 (76%). | **2** |

Cancellations reduce the opportunities to earn attendance. The recorded percentage stays at **80%** and the immediate allowance stays at **one**. Each forecast assumes you attend every other remaining class. Unmarked past classes count as possible absences for planning and stay separate from confirmed totals.

### Code and regression tests

The [2026–27 even semester catalog snapshot](https://github.com/amritesh-ak/AttendX/blob/457edc637db8515590499fc906939045c727bf68/catalog.json) contains **41 timetable entries across 10 departments**, plus one practice entry. Several entries cover the same semester with different elective choices. The app keeps course selection separate from the download so students can check what belongs in their own register.

| Engineering problem | Design choice | Evidence |
| --- | --- | --- |
| A timetable changes halfway through a term | [Date ranges on weekly slots](lib/core/repository.dart) preserve history. Earlier aggregate totals stay separate from individual lecture records. | [Historical changes, holidays and overlap rollback](test/v162_history_fix_test.dart) |
| A department lists more electives than one student takes | The [pre-import checklist](lib/features/catalog_reminder.dart) lets the student review courses before the app creates a semester. | [Catalog review widget tests](test/catalog_reminder_test.dart) |
| A backup contains invalid data | [Restore validation and transactions](lib/core/backup.dart) protect the existing database from partial writes. | [Atomic restore and schema upgrade tests](test/refinement_test.dart) |
| Timetables change more often than the app | The [catalog reader](lib/core/catalog.dart) loads versioned JSON from a separate [timetable branch](https://github.com/amritesh-ak/AttendX/tree/timetable). Compatible data updates need no APK rebuild. | [Catalog tests](test/v13_catalog_test.dart) and [publication validator](tools/validate_catalog.py) |

### Verification

- **[v1.6.5 stable, build 21](https://github.com/amritesh-ak/AttendX/releases/tag/v1.6.5)** passed 110 Flutter tests. The signed APK was checked for package identity, signing certificate and three Android ABIs. On a physical phone, the 10 PM reminder appeared for an unmarked class and cleared after attendance was recorded.
- **[GitHub Actions](.github/workflows/attendx-ci.yml)** runs static analysis, Flutter and Python tests, catalog validation and a debug APK build. [View the passing run for the v1.6.5 source](https://github.com/amritesh-ak/AttendX/actions/runs/52597938001).
- **[Earlier device measurements](docs/RELEASE_EVIDENCE.md)** for v1.6.3 averaged 369.8 ms across five cold Android activity launches on one phone. This measures activity launch time only. See the report for test conditions and upgrade checks.

[Engineering notes](docs/ENGINEERING.md) · [Catalog publishing](catalog/README.md) · [Release process](tools/final_release/README.md) · [Changelog](CHANGELOG.md)

## Build from source

Use Flutter 3.44.6, JDK 21 and the Android SDK to match CI. Start an Android emulator or connect a development device. Use an emulator if your daily phone already has the signed release installed.

```bash
git clone https://github.com/amritesh-ak/AttendX.git
cd AttendX
flutter doctor
flutter pub get
flutter analyze
flutter test
flutter run
```

For a focused review, run `flutter test test/v1_budget_test.dart` or `flutter test test/catalog_reminder_test.dart`. If you change the Drift schema, regenerate the bindings with `dart run build_runner build --delete-conflicting-outputs`.

[Report a bug privately](https://attendx-web.pages.dev/contact#bug) with the app version, Android version and steps to reproduce. Remove personal records from screenshots and keep backup files private.
