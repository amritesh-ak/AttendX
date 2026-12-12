# V1.3 campus catalog integration

The default catalog is `https://raw.githubusercontent.com/amritesh-ak/AttendX/timetable/catalog.json`. A development build can override it with `--dart-define=ATTENDX_CATALOG_URL=...`. The application fetches only public academic JSON; it does not send attendance records. The catalog picker supports retry, refresh, an empty publication, and returning to local setup. Department and academic year are derived from available catalog entries, and semester/section is requested only when multiple choices match. A separate existing preview allows course customization before saving a new semester. Imported schedules and attendance use the existing SQLite database and work offline; the online picker itself requires internet. No persistent cache of unimported remote catalogs is added.

The current public dataset is **TEST ONLY**, not official institutional data. No official academic calendar or rounding policy is asserted by this release. A compatible future dataset can be published on the `timetable` branch without rebuilding the app. Use UTF-8 without BOM; the picker also tolerates a leading BOM.

## Verification

Apply to the clean V1.2 main worktree, not the timetable worktree. Run `install_v13.ps1 -Run` to format, analyze, test and build. Five new tests cover the default endpoint, BOM/empty handling, duplicates, retry and picker navigation with fake downloads. The CI workflow runs analysis, tests and sample-data validation on main; it does not deploy or sign an APK. Verify the hosted timetable on a real phone, with no dart-define, and verify imported data in airplane mode. GitHub Actions must run successfully before reporting CI as passed. A separate official dataset, notification stress tests, signing, and beta testing remain outstanding.
