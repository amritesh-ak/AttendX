# Release candidate QA

Record date, version, device/Android version, expected/actual and pass/fail for each row. V1.2 passed 51 Dart tests and a debug build; V1.3 online import was reported working. These are not evidence that V1.4 has passed device tests.

| Area | Test | Expected |
|---|---|---|
| Build | Analyze, test, debug build, CI artifact | All gates pass |
| Online | Import catalog with normal run, no build override | Correct department/year, fictional label, 5 subjects/14 weekly slots in fixture |
| Offline | Airplane mode after import; restart app | Attendance, history, safe/semester bunk calculation remain available |
| Timing | Advance bulk Present; inspect before and at class start | Future class not counted until start |
| Timing | Mark one class cancelled before start | No reminder for that class; forecast drops |
| History | Mark previous remaining Present then Undo | Only eligible unmarked past rows change; no overwrite |
| Bunk math | 16/20, 10 remaining, threshold 75 | 80%, 1 effective, 3 estimated |
| Cancellation | Remove 5 future classes from preceding scenario | 80%, 1 effective, 2 estimated |
| Pending | 18 present, 4 absent, 2 pending | 81.8% confirmed, zero effective safe bunks |
| Recovery | 13/20 and 5 remaining | Maximum 72%, recovery warning |
| Notification | Enable permission and pre-class reminder; background the app | At most one relevant notification within its valid window, subject to OS delay |
| Notification | Deny permission, then enable and reopen | No alarm retry storm; eligible future alerts resume; no stale expired alerts |
| Notification | Disable channel; reopen then enable channel/reopen | Queue pauses and resumes; no spam |
| Notification | Cancel class, archive term or resolve all pending | Old scheduled notifications cancelled; new plan valid |
| Notification | Reboot while app is enabled, battery saver, screen off | Record actual behaviour; inexact alarms may be delayed by Android/OEM |
| Notification | Change clock or time zone then reopen | Old plan discarded and regenerated |
| Data | Export backup; restore in isolated test install | Counts, term and records equal; malformed backup rejected |
| Navigation | System back, rapid switching, modal dismissal | No crash; note predictive-back warning if present |
| UI | Light/dark, narrow width, large text | No overflow or inaccessible controls |
| Performance | Record cold startup and 3 consecutive normal launches | Report measured timings, not estimates |
| Release | Verify APK signer, file hash, per-ABI size | Intended release certificate only |
| Upgrade | Update from earlier build with same signing key | Data preserved; different key requires explicit backup/migration |

Use a fictional test semester with dates covering today. Do not manipulate live attendance for testing. Android notifications are best effort; exact delivery is not promised. Do not claim all checks passed without recording the actual outcome.
