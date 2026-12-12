# AttendX 1.2 device acceptance — record actual pass/fail

Use a backup and the existing fictional test semester; do not clear real attendance. Prior V1 QA still applies. A successful build alone is not acceptance.

| Gate | Expected |
|---|---|
| Install/analyze/test/build | All commands pass; existing dummy semester and marks preserved |
| Home, Subjects, Timetable | Same green/white style, no global history, separate subject safe and semester estimates |
| Narrow display and larger system text | Subject rows wrap; no clipped controls; dark mode readable |
| Subject history and bulk marks | Past-only and today-only flows; exceptions preserved; Undo; snackbar gone after 3 seconds |
| Extra class and slot edit | Dropdowns work, no future Present/Absent individually, past records unchanged |
| Strict calculation fixture | 16/20, 10 future at 75% -> 80%, safe 1, estimated 3; five cancellations -> estimate 2; pending worst case, no fake cancellation factor |
| Reminder permissions | Enable one type at a time; denied permission does not falsely enable; persist after restart |
| Pre-class | Try 5 minute lead with a near-future dummy class; check room and last-recorded warning; cancellation removes notice |
| Daily reminder | Last noncancelled class, only if unmarked; mark all -> remove outstanding reminder |
| Low/recovery warning | Test below threshold and impossible recovery; wording reflects unresolved records |
| OS lifecycle | Reboot and foreground refresh; test screen off, battery saver, time change and permission denial; record delay, no claim of exact delivery |
| Offline + backup | Airplane mode; restart; export and restore in a test profile; compare records; corrupt backup rejected |
| Branding | Launcher icon and splash light/dark; correct AttendX app label |
| Import | Dummy file preview/create -> Home; advanced import options collapsed; manual fallback |
| Production | Official source verification, signed APK certificate, student beta, real device sizes and APK size/startup/battery measurements |

## Independent timetable QA (optional Python 3 on a machine with it installed)

`python tools/qa_timetable.py examples/timetable.qa-dummy.json`

The included report was generated in the development container. No Python is required to use AttendX or its Windows installer. Expected fictional totals: 204 overall, DEMO301 30, DEMO302 45, DEMO303 43, DEMO304 45, DEMO305 41. Use this tool to independently compare verified future official JSON before publishing. No official dates are inferred by the tool.
