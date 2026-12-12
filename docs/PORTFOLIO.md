# Portfolio checklist

The repository is public. Use the real device build, not UI generation mockups, when showing how AttendX works. Use fictional QA data only, crop private notifications and review every image before adding it to Git.

With the app open on the relevant screen and phone attached:

```powershell
powershell -ExecutionPolicy Bypass -File .\tools\capture_demo.ps1 -Screen home
powershell -ExecutionPolicy Bypass -File .\tools\capture_demo.ps1 -Screen subjects
powershell -ExecutionPolicy Bypass -File .\tools\capture_demo.ps1 -Screen subject-details
powershell -ExecutionPolicy Bypass -File .\tools\capture_demo.ps1 -Screen timetable
```

After reviewing images, insert a screenshots section in README using relative paths. Example: `![Home dashboard](docs/screenshots/home.png)`. Add only files that actually exist. A short real screen recording can be attached later; no fake download link.

Suggested repository topics: `flutter`, `dart`, `android`, `sqlite`, `offline-first`, `attendance-tracker`, `riverpod`, `timetable`.

Resume positioning (adjust to work you personally understand and can explain):

- Built an offline-first Flutter attendance tracker with subject-level SQLite persistence and a versioned GitHub timetable catalog.
- Implemented exact attendance/bunk calculations with date-wise semester forecasts, cancellations, pending-record safeguards and recovery warnings.
- Integrated native Android reminders, validated imports and automated CI; report test counts and release status only after verification.

Public source is not automatically open-source licensed. A license affects reuse rights; confirm ownership and preferred terms before adding one. MIT is a common permissive option if you want broad reuse. Keep third-party dependency licenses intact.
