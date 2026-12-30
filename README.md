<div align="center">
  <img src="docs/branding/attendx-logo.svg" width="68" alt="AttendX logo" />
  <h1>AttendX</h1>
</div>

[![AttendX — Can I miss my next class? Offline attendance planning for Android. Example showing 16 of 20 classes attended.](docs/readme/attendx.png)](https://attendx-web.pages.dev/)

<p align="center">
  <a href="https://attendx-web.pages.dev/download"><strong>Download APK</strong></a> · <a href="https://attendx-web.pages.dev/timetables">Timetables</a> · <a href="https://attendx-web.pages.dev/#calculator">Calculator</a>
</p>
<p align="center">
  <a href="#architecture">Architecture</a> · <a href="#student-guide">Student guide</a> · <a href="#database-design">Database</a> · <a href="#verification">Tests</a> · <a href="#build-from-source">Build</a>
</p>

**[AttendX v1.6.5](https://github.com/amritesh-ak/AttendX/releases/tag/v1.6.5)** turns a weekly timetable into a daily attendance register for IIT (BHU) Varanasi students. Track each subject offline without an account.

At **16 of 20** classes attended and a 75% target, you can miss **one class now**. With ten classes left, you can miss **three in total** if you attend the other seven. [See the math](#attendance-math).

<a name="engineering-tour"></a>

## Architecture

**Flutter · Dart · Riverpod · Drift · SQLite · Kotlin** &nbsp; [Source](lib/main.dart) · [128 tests](#verification)

[![Android architecture. Flutter uses Riverpod and a repository backed by Drift and SQLite. The semester snapshot drives attendance forecasts and reminder plans. A platform channel passes the plan to Kotlin.](docs/readme/architecture.png)](docs/readme/architecture.png)

**What happens when you mark a class?** The [repository](lib/core/repository.dart) saves the change in SQLite. [Riverpod](lib/core/providers.dart) reloads the semester snapshot. The [forecast](lib/core/bunk_budget.dart) and [reminder plan](lib/core/reminders.dart) both use that snapshot, so marking the last pending class also clears the daily reminder.

The [Android notification handler](android/app/src/main/kotlin/in/attendx/attendx/AttendXReminder.kt) receives a schedule through a [platform channel](lib/core/platform.dart). An alarm can prompt you to mark a class, but only your input records attendance.

## Student guide

[Download the signed Android APK](https://attendx-web.pages.dev/download) and open it on your phone. **Updating?** Use **Settings → Export backup**, then install over your existing copy without uninstalling it. You can also use **Settings → About → Check for updates**.

<!-- PORTFOLIO_GALLERY_START -->
<p align="center">
  <a href="docs/screenshots/subjects.png"><img src="docs/screenshots/subjects.png" width="23%" alt="Home with 28 of 36 classes attended and three classes today" /></a>
  <a href="docs/screenshots/home.png"><img src="docs/screenshots/home.png" width="23%" alt="Subjects with immediate and semester absence allowances" /></a>
  <a href="docs/screenshots/attendance-calendar.png"><img src="docs/screenshots/attendance-calendar.png" width="23%" alt="Weekly timetable with 14 scheduled classes" /></a>
  <a href="docs/screenshots/timetable.png"><img src="docs/screenshots/timetable.png" width="23%" alt="Semester setup with campus catalog, JSON import and manual entry" /></a>
</p>
<p align="center"><sub>Home · Subjects · Weekly timetable · Semester setup<br />Android screenshots with practice data. Select any screen to enlarge it.</sub></p>
<!-- PORTFOLIO_GALLERY_END -->

### Import your timetable

1. **Find your batch.** Open **Settings → Semester & subjects → Choose from campus catalog**. Select your department and academic year.
2. **Match your registration.** Confirm the semester. If several entries match, select your **semester / section** and elective variant. For example, Mining Engineering Semester 6 has separate entries for MN-342 and MN-371.
3. **Review your courses.** Tap **Review timetable → Choose courses**. Uncheck department electives (DEs) you did not register for, then tap **Review selected**. If every course applies, choose **Review all**.
4. **Check the schedule.** Compare dates, section and class times with your registration, then tap **Create semester**.

### Complete your weekly schedule

Add missing open electives (OEs) under **Semester & subjects → Add subject**. Use **Timetable → Add weekly class** for each meeting. An OE on Tuesday and Friday needs two entries. Add your batch’s lab slots and check tutorials and PE, especially for entries marked **No labs**.

Starting mid-semester? Choose the first date to track individually and enter earlier present and absent totals for each subject. AttendX withholds forecasts for subjects whose earlier attendance is unknown.

### Missing timetable?

Tap **Refresh catalog**. If your batch is still missing, [request a timetable](https://attendx-web.pages.dev/contact#timetable). You can start immediately from **Semester & subjects**.

- **Create semester manually** — Enter semester dates, add subjects and [schedule each weekly class](#complete-your-weekly-schedule).
- **Import JSON file** — Select a compatible AttendX timetable file and review it before creating the semester.

For a demo, choose **Mining Engineering (Practice - NOT OFFICIAL) → Year 3 → Semester 5** or import the [practice JSON](https://raw.githubusercontent.com/amritesh-ak/AttendX/timetable/timetables/practice/mining-sem5.json). Use your registered timetable for actual attendance.

### Daily reminders

Mark classes present, absent or cancelled on **Home**. AttendX schedules a single **10 PM local time** reminder if any of today’s completed classes remain unmarked. It clears when you finish marking them. Allow Android notifications and open the app after updating. Upcoming class alerts have a separate switch.

## Attendance math

The **Subjects** screen answers two questions. **Safe bunks** tells you how many classes you can miss consecutively right now. **Sem. est.** tells you how many of the remaining classes you can miss if you attend all the others.

Each scenario starts with **16 present, 4 absent, no pending classes and a 75% target**.

| Scenario | Attendance after the change | Result |
| --- | --- | --- |
| Miss the next class | 16 / 21 = 76.19% | Still above target |
| Miss the next two | 16 / 22 = 72.73% | Below target |
| Attend 7 of the 10 remaining classes | 23 / 30 = 76.67% | 3 absences available |
| Five classes are cancelled and you attend 3 of the remaining 5 | 19 / 25 = 76% | 2 absences available |

Cancellations reduce the semester estimate while recorded attendance stays at **80%**. Unmarked past classes count as possible absences when planning. Only confirmed present and absent classes contribute to the recorded percentage.

The [Dart calculation](lib/core/bunk_budget.dart) compares integer counts before rounding for display. One [regression test](test/v1_budget_test.dart) checks **38,610 input combinations** across six targets. For each case, it tries every possible number of future absences and compares the result with the formula.

## Database design

A weekly slot describes a recurring class. A lecture instance records one meeting. Moving a Tuesday lab to Thursday next week preserves attendance for the Tuesdays already marked.

[![Schema 3. Semesters contain subjects and holidays. Each subject can own weekly slots, lecture instances and one preferences row. A lecture can optionally refer to a weekly slot.](docs/readme/database.png)](docs/readme/database.png)

| Case | How AttendX handles it | Regression tests |
| --- | --- | --- |
| A course changes its weekly schedule twice | Effective and retirement dates keep each slot valid for the right period. | [Schedule revisions](test/v16_readiness_test.dart) |
| An instructor adds a one-off lecture | A lecture can exist without a weekly slot. | [Repository behavior](test/repository_test.dart) |
| Only earlier attendance totals are available | A cutoff separates aggregate counts from daily records. | [Historical attendance](test/v162_history_fix_test.dart) |
| A backup contains conflicting records | Validation and a database transaction prevent a partial restore. | [Backup and migration](test/refinement_test.dart) |

[Drift schema](lib/core/database.dart) · [Backup implementation](lib/core/backup.dart) · [Architecture notes](docs/ARCHITECTURE.md)

## Network services and privacy

Attendance stays on the phone. Catalog downloads and update checks do not send attendance history. The website stores the information you choose to submit through its support form.

[![The campus catalog feeds a reviewed local import. The app checks the update manifest before opening GitHub Releases. The website sends submitted support forms to a Cloudflare Pages Worker and private D1 database.](docs/readme/network.png)](docs/readme/network.png)

- **Timetables** can change independently of app releases. The [2026–27 even semester catalog](https://github.com/amritesh-ak/AttendX/blob/70a216bca4202d76df63892af4c004c9c2ce3aec/catalog.json) contains 41 campus entries across 10 departments and one practice timetable.
- **Updates** use a [versioned manifest](https://github.com/amritesh-ak/AttendX/blob/timetable/app-update.json). The [client](lib/core/app_updates.dart) compares build numbers and accepts the exact GitHub release URL for the advertised version.

## Verification

[![AttendX CI](https://github.com/amritesh-ak/AttendX/actions/workflows/attendx-ci.yml/badge.svg?branch=main)](https://github.com/amritesh-ak/AttendX/actions/workflows/attendx-ci.yml)

[**v1.6.5 stable · build 21**](https://github.com/amritesh-ak/AttendX/releases/tag/v1.6.5) passed **110 Flutter tests** and **18 Python tests**. On a physical Android phone, the 10 PM reminder appeared for an unmarked class and cleared after marking it.

| Check | Scope |
| --- | --- |
| [Continuous integration](https://github.com/amritesh-ak/AttendX/actions/runs/52597938001) | Static analysis, Flutter and Python tests, catalog validation and a debug APK build |
| [Release verification](tools/final_release/build_release.ps1) | Package identity, signing certificate and three Android architectures |
| [Update publication](tools/final_release/publication.py) | Hosted APK size and SHA-256 compared with the verified local release report |
| [Weekly checks](.github/workflows/catalog-health.yml) | Published timetable data and update metadata |

## Build from source

Use Flutter 3.44.6, JDK 21 and the Android SDK to match CI. Start an Android emulator or connect a development device. Use an emulator if your phone already has the signed release.

```bash
git clone https://github.com/amritesh-ak/AttendX.git
cd AttendX
flutter doctor
flutter pub get --enforce-lockfile
flutter analyze
flutter test
flutter run
```

Run the attendance calculation tests in isolation or check the Python publishing tools from the repository root.

```bash
flutter test test/v1_budget_test.dart
python -m unittest discover -s tools -p "test_*.py"
python -m unittest discover -s tools/final_release -p "test_*.py"
```

[Engineering notes](docs/ENGINEERING.md) · [Catalog maintenance](catalog/README.md) · [Release process](tools/final_release/README.md) · [Changelog](CHANGELOG.md)

## Support

[Report a bug privately](https://attendx-web.pages.dev/contact#bug) with your app version, device and steps to reproduce. Keep backups and personal attendance records private.

AttendX is an independent student project. Confirm official attendance and course requirements with your instructor.

[Website](https://attendx-web.pages.dev/) · [Feedback](https://attendx-web.pages.dev/contact) · [Privacy policy](https://attendx-web.pages.dev/privacy) · [Back to architecture](#architecture)
