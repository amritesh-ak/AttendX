# Release QA evidence — v1.6.3 (build 19)

Recorded by the project maintainer during development and release verification on 15 December 2026. This is a reproducible summary of the reported terminal/device results, not an independent benchmark or a certification.

## Build and correctness

- Flutter release build completed; Android package `in.attendx.attendx`, version 1.6.3, version code 19, minimum SDK 24.
- Full automated Flutter test suite: **102 passed**.
- Verified release signature, package identity and native ABI coverage (`arm64-v8a`, `armeabi-v7a`, `x86_64`).
- Release APK: **62,679,493 bytes** (~59.8 MiB). This is the universal APK file size, not installed storage.
- Two physical Android devices were used over the project QA cycle. Historical timetable correction was checked on a second phone; the maintainer confirmed the internet-based update to 1.6.3 and continued operation on the primary phone.
- The signed 1.6.1 → 1.6.2 test compared six schema-3 backup tables: semesters, subjects, slots, lectures, holidays and preferences. All were identical. The later 1.6.2 → 1.6.3 update was checked by the maintainer, but an exact backup-table comparison was not recorded for that transition.
- Notification delivery was reported working by the maintainer. This is not a comprehensive test of reboot, clock changes or all battery restrictions.

## Cold activity launch measurement

Five Android `am start -W` measurements were recorded on the primary physical Android device (model CPH2707) using the signed release, with a force-stop before each launch.

| Run | Android `TotalTime` (ms) |
| --- | ---: |
| 1 | 372 |
| 2 | 456 |
| 3 | 380 |
| 4 | 336 |
| 5 | 305 |
| Mean | **369.8** |
| Median | **372** |
| Range | 305–456 |

Reproduction (connect a dedicated Android QA device with the signed APK installed and ADB configured):

```powershell
$pkg = 'in.attendx.attendx'
1..5 | ForEach-Object {
    adb shell am force-stop $pkg
    adb shell am start -W -n "$pkg/.MainActivity"
    Start-Sleep -Seconds 3
}
adb shell dumpsys meminfo $pkg
```

This measures Android activity launch timing, not the time to a fully populated dashboard. Do not force-stop the app immediately before testing scheduled notifications; reopen and use normal backgrounding for that test.

## Memory snapshot

| Metric | Reported KiB | MiB |
| --- | ---: | ---: |
| Total PSS | 59,190 | 57.80 |
| Total RSS | 178,984 | 174.79 |
| Native heap PSS (table row) | 14,934 | 14.58 |
| Graphics (Gfx dev row) | 1,096 | 1.07 |
| Total swap PSS | 357 | 0.35 |

PSS apportions shared pages; RSS includes resident shared pages in full. They are not interchangeable. This is a single snapshot under the tested workload, not a maximum, a leak analysis or a battery benchmark.

## Reproduce source checks

```bash
flutter pub get
flutter analyze
flutter test
python -m unittest discover -s tools -p 'test_*.py'
python -m unittest discover -s tools/final_release -p 'test_*.py'
```

For release verification and private signing configuration see [the release guide](../tools/final_release/README.md). For automated upgrade comparisons use its `compare_backups.py` utility with non-empty before and after backup files. Do not upload the private backups to GitHub.

## Remaining QA scope

- A known catalog widget-test tap warning appeared even with the passing suite. It remains a test-quality follow-up.
- Long-duration memory use, battery impact, dashboard-ready time and frame-rate measurements have not been established.
- Wider Android device coverage, official timetable correctness and actual student feedback remain beta/campus launch work.

These boundaries are important: no fabricated user counts, uptime guarantees or institution endorsement are claimed.
