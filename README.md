<div align="center">
  <img src="docs/branding/attendx-logo.svg" alt="AttendX logo" width="104" />
  <h1>AttendX</h1>
  <p><strong>Know your attendance. Plan your semester.</strong></p>
  <p>An offline-first Android application for subject-wise attendance tracking and reliable bunk planning, built for the college classroom.</p>
  <p>
    <a href="https://github.com/amritesh-ak/AttendX/releases/tag/v1.6.3"><img src="https://img.shields.io/badge/Download-Android%20APK-16834B?style=for-the-badge&logo=android&logoColor=white" alt="Download Android APK" /></a>
    <a href="https://github.com/amritesh-ak/AttendX/actions/workflows/attendx-ci.yml"><img src="https://github.com/amritesh-ak/AttendX/actions/workflows/attendx-ci.yml/badge.svg?branch=main" alt="AttendX CI status" /></a>
  </p>
  <p>
    <img src="https://img.shields.io/badge/Release-v1.6.3-16834B" alt="Release v1.6.3" />
    <img src="https://img.shields.io/badge/Flutter-Dart-02569B?logo=flutter" alt="Flutter and Dart" />
    <img src="https://img.shields.io/badge/SQLite-Drift-003B57?logo=sqlite" alt="SQLite and Drift" />
    <img src="https://img.shields.io/badge/Android-7.0%2B-3DDC84?logo=android&logoColor=white" alt="Android 7 or newer" />
  </p>
  <p><a href="#try-it-in-two-minutes">Try the app</a> · <a href="#engineering-highlights">Engineering</a> · <a href="#verification-and-performance">Quality</a> · <a href="#build-from-source">Build locally</a></p>
</div>

## The problem

A student's attendance spreadsheet rarely matches reality: classes get cancelled, lecturers change timings, extra sessions appear, and a semester's remaining attendance budget changes. A simple percentage cannot tell a student whether missing the next lecture would breach the attendance requirement.

AttendX combines a date-aware timetable, a local attendance ledger and two distinct attendance budgets. The result is a practical tool for daily use, rather than a static attendance calculator. It was developed with IIT (BHU) students in mind and does not require a login.

<!-- PORTFOLIO_GALLERY_START -->
## Screenshots

<div align="center">
<table>
<tr>
<td align="center"><strong>Home dashboard</strong></td>
<td align="center"><strong>Subject insights</strong></td>
</tr>
<tr>
<td><img src="docs/screenshots/home.png" alt="Home dashboard" width="260" /></td>
<td><img src="docs/screenshots/subjects.png" alt="Subject insights" width="260" /></td>
</tr>
<tr>
<td align="center"><strong>Attendance calendar</strong></td>
<td align="center"><strong>Weekly timetable</strong></td>
</tr>
<tr>
<td><img src="docs/screenshots/attendance-calendar.png" alt="Attendance calendar" width="260" /></td>
<td><img src="docs/screenshots/timetable.png" alt="Weekly timetable" width="260" /></td>
</tr>
</table>
</div>

Actual Android device captures using the practice dataset; sample attendance is for demonstration only.
<!-- PORTFOLIO_GALLERY_END -->

## Try it in two minutes

1. Download the signed **[AttendX.apk](https://github.com/amritesh-ak/AttendX/releases/download/v1.6.3/AttendX.apk)** from the v1.6.3 release. Install it on a compatible Android device. Android may ask permission to install apps from the download source.
2. Choose **Choose from campus catalog**, then **Mining Engineering (Practice - NOT OFFICIAL)**, year 3, semester 5. This practice dataset contains five courses and fourteen weekly class slots based on a previous timetable, with simulated semester dates (1 November 2026 – 31 January 2027).
3. Review the timetable, start tracking attendance, explore subject history, and compare your current safe-bunk budget with the estimated remaining-semester budget.

If the catalog is temporarily unavailable, download the [practice timetable JSON](https://raw.githubusercontent.com/amritesh-ak/AttendX/timetable/timetables/practice/mining-sem5.json) and select **Import JSON file**. Manual setup is also supported. Practice data is not the official timetable for a current semester. The full campus launch depends on official datasets.

> Existing users should install updates over the current signed app, not uninstall it. Export a backup before changing installations. The APK is distributed independently of Google Play.

## What the app does

| Daily tracking | Schedule and history | Reliability |
| --- | --- | --- |
| Automatically generated daily classes | Interactive daily and weekly timetable | Local SQLite database and backups |
| One-tap attendance, cancellations and extra classes | Subject-level attendance calendar and earlier totals | No registration or cloud attendance storage |
| Separate earned and forecast bunk budgets | Effective-date timetable revisions and historical backfill | Configurable Android reminders |
| Recovery warnings and bulk corrections | Semester and subject-specific schedule management | Remote timetable imports and signed APK updates |

## Engineering highlights

**1. Exact attendance decisions.** The engine checks the attendance threshold using integer comparisons. Unmarked past lectures are treated conservatively for bunk advice; cancellations are excluded. Forecasts are conditional, not permission to miss a class.

**2. Temporal scheduling.** Weekly patterns have effective dates and exclusive retirement dates. Schedule generation respects subject durations and holidays. Explicit lecture records, including cancellations and extra classes, take precedence over recurring patterns. Historical schedule visibility is separate from confirmed attendance totals.

**3. Local data integrity.** Drift provides a typed SQLite persistence layer. Composite uniqueness constraints, foreign keys, transactional writes and validated backups protect relationships and reduce duplicate records. Earlier aggregate attendance remains separate from date-specific records, so the app never fabricates which dates were attended.

**4. Independent data and app delivery.** Timetable JSON is published from a separate GitHub branch, so a compatible dataset can be updated without compiling another APK. Application updates use a versioned manifest, a GitHub release asset and Android's signing checks. No attendance records are sent to the catalog or update channel.

### Architecture

```mermaid
flowchart LR
    subgraph Android[Android device]
        UI[Flutter UI / Riverpod] --> Repo[Attendance repository]
        Repo <--> DB[(SQLite / Drift)]
        DB --> Logic[Schedule and attendance engine]
        Logic --> UI
        Logic --> Reminders[Kotlin / Android reminders]
        DB <--> Backup[Local backup JSON]
        Catalog[Catalog validation] --> Repo
        Updates[Update checker] --> UI
    end
    Git[GitHub timetable branch] -->|HTTPS JSON| Catalog
    Git -->|Version manifest| Updates
    Release[GitHub Releases] -->|Signed APK| Install[Android package installer]
    Updates --> Install
```

[Architecture, data model and engineering trade-offs](docs/ARCHITECTURE.md) · [Implementation notes and bug fixes](docs/ENGINEERING.md)

### How safe bunks are calculated

For each subject, recorded attendance is `P / (P + A) × 100`, where `P` is present and `A` is absent. With 16 present classes and 4 absent classes, attendance is 80%. At a strict 75% threshold, one more absence gives 76.19%, but two give 72.73%. Therefore the earned safe-bunk count is one, assuming no unresolved earlier attendance.

The semester forecast additionally uses the remaining scheduled classes. It changes when classes are cancelled, added or rescheduled. A forecast is not an earned allowance. [Full calculation and edge-case notes](docs/ENGINEERING.md#attendance-engine).

## Verification and performance

The following results were recorded during the **v1.6.3 release QA on 15 December 2026**. They are measurements, not guarantees for every device.

| Metric | Recorded result |
| --- | ---: |
| Flutter/Dart automated tests | **102 passed** |
| Physical Android devices used for project QA | **2** |
| Mean of five cold activity launches | **370 ms** |
| Memory PSS after launch (single snapshot) | **57.8 MiB** |
| Universal signed release APK | **59.8 MiB** |
| Packaged Android ABIs | **3** (ARM64, ARM32, x86_64) |

GitHub Actions runs analysis, automated tests, catalog validation and a debug QA build. Release builds are signed privately and checked for package identity and supported ABIs. A controlled v1.6.1 → v1.6.2 upgrade preserved all six exported backup tables; the v1.6.2 → v1.6.3 internet-based update was verified on-device by the project maintainer.

[Release QA evidence, measurement method and limitations](docs/RELEASE_EVIDENCE.md) · [CI runs](https://github.com/amritesh-ak/AttendX/actions)

## Technology stack

| Layer | Technology |
| --- | --- |
| Mobile UI | Flutter, Dart, Material 3 |
| State and navigation | Riverpod, GoRouter |
| Persistence | SQLite, Drift |
| Android integration | Kotlin, Android notification and alarm APIs, platform channels |
| Data delivery | Versioned JSON, HTTPS, GitHub data branch |
| Quality and distribution | Flutter tests, Python validation, GitHub Actions, Gradle, Android release signing |

## Build from source

The current target is Android. Install Flutter (project QA used 3.44.6), an Android SDK and JDK 21. Connect an Android device or use a compatible emulator.

```bash
git clone https://github.com/amritesh-ak/AttendX.git
cd AttendX
flutter doctor
flutter pub get
flutter analyze
flutter test
flutter run
```

If the Drift schema changes, regenerate its Dart bindings with `dart run build_runner build --delete-conflicting-outputs`. Use `flutter build apk --debug` for local QA. Do not distribute a debug-signed build as a production release.

```text
lib/core/          Database, repository, import and attendance logic
lib/features/      Screens, forms and user interaction
lib/main.dart      App entry point, routes and theme
android/           Kotlin integration and Android build configuration
test/              Unit, repository and widget regression tests
catalog/           Timetable publication instructions
examples/          Sample data
tools/             Validation, QA and release utilities
docs/              Architecture and engineering documentation
```

## Project status

The signed v1.6.3 (build 19) application is available for beta testing. The remaining campus work is collection and publication of verified official timetables. No APK rebuild is required to publish compatible new timetable data. Long-duration memory, battery and broad device compatibility testing remain useful future QA work.

- [Timetable publishing guide](catalog/README.md)
- [Release engineering guide](tools/final_release/README.md)
- [Changelog](CHANGELOG.md)
- [Report an issue](https://github.com/amritesh-ak/AttendX/issues)

## Privacy and academic disclaimer

AttendX is an independent student project, not an official IIT (BHU) system. The database stays on the device; network access supports catalog and application update retrieval. Backups may contain personal attendance records and should stay private. Attendance advice is only as reliable as the recorded data and the selected requirement. Verify official attendance with the instructor and applicable academic rules. Android battery policies can affect reminder delivery.
