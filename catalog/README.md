# AttendX timetable publishing

The application defaults to the public catalog in the `timetable` branch of this repository. The current catalog is fictional QA data. Calendar metadata is separate from timetable entries and must not be imported as a timetable.

## Prepare a real timetable when the college publishes it

1. Obtain the official department/year/semester schedule. Extract regular lectures and actual subject codes/names. For conflicting elective or section variants, create distinct reviewed entries or omit optional slots until student selection. Do not include personal data or authenticated URLs.
2. Prepare a version-1 schedule JSON with `semester` (display name), `subjects`, `slots` as in `examples/timetable.sample.json`. Each weekday is 1 (Monday) to 7 (Sunday); time format is HH:mm. Use `threshold` 75 unless a verified subject criterion differs.
3. Review `academic-calendar/iitbhu-2026-27-even.json` on the timetable branch. The current snapshot is partial: official holiday list and exam-period teaching suspension still require confirmation. Keep unverified dates out of holidays. Update the source metadata and `pendingVerification` after review; set status to `verified_calendar` only when fully verified.
4. From main, with both worktrees on disk, use the builder:

```powershell
python tools/build_timetable.py path/to/reviewed-schedule.json ../attendx_timetable/academic-calendar/iitbhu-2026-27-even.json --out ../attendx_timetable/timetables/2026-27/even/mining-year3.json
```

The builder refuses demo data, unreviewed partial calendars by default, and overlapping slots. It merges dates, explicit holidays and exam periods only when `excludeFromTeachingForecast` is true. Its optional `--allow-partial-calendar` is for local QA only. The report gives date-wise counts and strict maximum absences; review all counts before publication.

5. Add a row to `catalog.json` (branch, integer semester, optional section, public raw HTTPS URL). Use URLs rooted at `https://raw.githubusercontent.com/amritesh-ak/AttendX/timetable/timetables/`.
6. Run `python tools/validate_catalog.py --publication ../attendx_timetable`. This checks all referenced files and calendars. An empty catalog is valid if no timetables are published. Structural validation does not certify official provenance.
7. Commit only reviewed data on `timetable` and push. Keep demo entries visibly labelled TEST ONLY or remove them before real student release. Existing students' imported schedules remain local and are not overwritten by a catalog update.

For CI: the main workflow validates the published timetable branch on main pushes or manual runs. If publishing data without a main change, manually run AttendX CI from Actions after the timetable push. No rebuild is needed to publish compatible JSON.
