# AttendX architecture

```mermaid
flowchart TD
    G[Public GitHub timetable branch] -->|HTTPS JSON| C[Catalog and import validation]
    C -->|User reviews subjects| R[Attendance repository]
    U[Flutter Home / Subjects / Timetable] -->|Mark, edit, undo| R
    R -->|Transactions| D[(Local SQLite / Drift)]
    D -->|Semester snapshot| P[Attendance and schedule planning]
    P -->|Independent subject budgets| U
    P -->|Best-effort local reminder queue| K[Kotlin / Android AlarmManager]
    K --> N[Android notifications]
    D -->|User initiated export| B[Local backup JSON]
    B -->|Validated restore| R
```

## Design decisions

- Department and year identify a catalog entry; subject code identifies a course within a semester. Internal numeric keys preserve relationships. Tutorial/practical tracks use independent identities.
- Timetable and calendar create date-wise occurrences. Explicit attendance and cancellations override generated schedule. Prior unmarked classes are not automatically counted as absences in confirmed percentage, but are treated as possible absences for safe-bunk advice.
- Earned and estimated semester budgets are separate. Advance-marked Present counts only at start. Forecasts are conditional and are recomputed as actual data changes.
- SQLite is the source of truth. Android notifications receive a derived queue and never modify attendance records. Advice in reminders is a last-recorded snapshot; open the app for a fresh calculation.
- No login, mandatory cloud sync or personal information collection. Online catalog retrieval is isolated from the local attendance database. Backups are user-managed and may contain attendance history; keep private.
- CI verifies source, sample data, published catalog cross-references and Android debug packaging. Signing is intentionally local and private.
