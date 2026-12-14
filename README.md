# AttendX

<img src="docs/branding/attendx-logo.svg" alt="AttendX AX logo" width="96" />

[![AttendX CI](https://github.com/amritesh-ak/AttendX/actions/workflows/attendx-ci.yml/badge.svg?branch=main)](https://github.com/amritesh-ak/AttendX/actions/workflows/attendx-ci.yml)

**An offline-first attendance and bunk-planning companion for college students.**

AttendX makes daily attendance tracking quick and turns subject-wise attendance records into actionable decisions. It is being developed for students at IIT (BHU), Varanasi, with an emphasis on accurate calculations, minimal input and local data ownership.

**Current milestone:** v1.6.1 release candidate — smarter attendance management and schedule flexibility. Local build, device and official-data verification are still required.

## Features

- **Daily dashboard:** automatically generated classes, one-tap attendance marking, cancellations and extra lectures.
- **Bulk attendance:** mark started classes present for today or resolve previous pending attendance, with confirmation and undo.
- **Subject-wise insights:** current attendance, effective safe bunks, estimated remaining semester bunks and recovery warnings.
- **Flexible timetables:** edit weekly class slots and subject-specific attendance requirements; track tutorials and practicals independently when needed.
- **Semester management:** preserve previous semester records and correct historical attendance.
- **Offline-first storage:** local SQLite database, backup and restore, no account required.
- **Reminders:** configurable pre-class, daily pending-attendance and low-attendance notifications, subject to Android delivery restrictions.
- **Interface:** compact Material 3 dashboard, subject details, timetable and light/dark themes.

See [V1.5 implementation and QA notes](docs/V15_SMART.md) for new features and limitations.

## Attendance logic

For each subject, let `P` be recorded present classes, `A` recorded absent classes, `U` earlier unresolved classes, `F` remaining scheduled classes, and `r` the attendance threshold as a fraction between zero and one.

- Confirmed attendance: `P / (P + A)` (displayed as a percentage; N/A when no classes are confirmed).
- Effective safe bunks: `max(0, floor(P / r) - (P + A + U))` for a positive threshold, treating unresolved past classes as possible absences.
- Estimated remaining semester bunks: `max(0, min(F, floor((1 - r) * (P + A + U + F)) - A - U))` under the same conservative treatment of unresolved past classes.

These formulas describe the core planning approach; the implementation handles boundary cases, timing and exact threshold comparisons. Cancelled classes are excluded; attendance may only be marked after the lecture starts. Semester estimates change as classes are cancelled, added or edited; they are not guarantees. AttendX uses a configurable strict threshold (75% by default), not an unverified institute rounding relaxation.

## Tech stack

| Layer | Technology |
| --- | --- |
| Application | Flutter, Dart, Material 3 |
| State management | Riverpod |
| Navigation | GoRouter |
| Persistence | SQLite, Drift |
| Android integration | Kotlin, Android notifications |
| Timetable data | Versioned JSON, HTTPS catalog and local import |
| Testing | Dart/Flutter unit, repository and widget tests |

## Getting started

The Android application is the current target. Install the Flutter SDK, Android SDK and a compatible JDK (the development environment uses Flutter 3.44.6 and JDK 21). Ensure the Android toolchain is ready with `flutter doctor`.

From the repository root:

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

To build a debug APK:

```bash
flutter build apk --debug
```

If the Drift schema changes, regenerate its Dart code with `dart run build_runner build --delete-conflicting-outputs`.

The Gradle wrapper uses a portable distribution URL. On restricted networks, Gradle may require a correctly populated local distribution cache; do not commit a machine-specific distribution path.

## Try the demo

Import `examples/timetable.qa-dummy.json` through the timetable file or JSON import option. This is fictional QA data, not an official IIT (BHU) timetable. For a new semester, configure a manual timetable or import a verified dataset.

Use Choose from Catalog to fetch the latest published campus timetable from the public `timetable` branch. An optional `ATTENDX_CATALOG_URL` build definition overrides the default for development. The release app hides explicitly labelled QA fixtures; prepare the public data branch before distribution. Official timetable publication is pending. See [catalog publishing](catalog/README.md).

## Architecture

See the [architecture diagram and engineering decisions](docs/ARCHITECTURE.md).

## Project layout

```text
lib/
  core/       Database, repositories, schedule generation and planning
  features/   Screens, forms and interaction feedback
  main.dart   Application entry point, routing and theme
android/      Native Android application and Gradle configuration
catalog/      Timetable catalog templates and documentation
examples/     Fictional test datasets
test/        Automated tests
tools/       Validation utilities
```

## Verification and roadmap

The v1.2 checkpoint passed static analysis, 51 automated Dart tests and an Android debug build. V1.3 online catalog import was verified on the development phone. The current CI workflow verifies tests, the published data branch and a debug QA APK. Current workflow results are shown by the badge above; debug artifacts are not signed production releases.

- [Release candidate device QA](docs/qa/QA_V14.md)
- [Private release signing and build instructions](docs/release/V14_RELEASE.md)
- [Attendance policy evidence and limitations](docs/ATTENDANCE_POLICY.md)
- [Timetable publishing pipeline](catalog/README.md)

Official dataset publication, final device QA, owner-managed signing and beta feedback remain release gates. App screenshots will be added from actual device captures, not design mockups.

## Privacy and disclaimer

Attendance records are stored locally. Internet access is used for online timetable imports; attendance tracking itself does not require an account or ongoing internet access. Do not commit attendance backups, credentials, signing keys or machine-specific configuration.

AttendX is an independent student project, not an official IIT (BHU) attendance system. Students should verify attendance against their instructor's official records and applicable academic rules.

## V1.6.1 release candidate

See [release and verification guide](tools/final_release/README.md). Distribution requires a verified signed APK and device checks.
