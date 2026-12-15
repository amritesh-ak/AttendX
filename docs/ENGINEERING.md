# Engineering notes

These notes describe the decisions behind AttendX v1.6.3, rather than a list of hypothetical future features.

## Attendance engine

Let `P` and `A` be confirmed present and absent classes (including known earlier totals), `U` unresolved earlier classes, `F` remaining scheduled classes and `R` the integer attendance threshold in percent (e.g. 75). Cancelled classes are excluded.

| Quantity | Model |
| --- | --- |
| Confirmed attendance | `100P / (P + A)`; N/A when the denominator is zero |
| Earned safe bunks | `max(0, floor(100P/R) - (P + A + U))` |
| Conditional semester budget | `max(0, min(F, floor((100-R)(P+A+U+F)/100) - A - U))` |

The formulas describe the positive-threshold, known-history case. The implementation also handles unavailable history, zero classes, timing boundaries, recovery and impossible recovery. The safety decision uses integer inequalities, not rounded display percentages. For example, `100P >= R(P+A+U+x)` determines whether `x` additional absences still meet the requirement.

With 16 present and 4 absent, no unresolved history and a 75% threshold, one additional absence yields 76.19% and two yield 72.73%. If ten future classes remain, the conditional semester budget is three absences, assuming every other future lecture is attended and the forecasted classes occur. If the remaining schedule changes, that budget changes. The two budgets answer different questions.

## Selected engineering problems

| Problem discovered | Design response | Why it matters |
| --- | --- | --- |
| A holiday could remove a historical-pattern class permanently after a timetable revision | Date-scoped weekly patterns; regression tests for holiday removal and history preservation | Recurring schedule edits no longer depend solely on the currently active pattern |
| Mid-semester setup could create misleading historical attendance | Tracking cutoff, known/unknown earlier totals, explicit backfill and historical schedule markers | Students can begin late without fabricating attendance |
| Future classes could become Present by the passage of time | Limit bulk Present to eligible started classes | The ledger records attendance rather than intent |
| Restoring a backup could encounter inconsistent data | Validate records before transactional replacement; compare exports during upgrade QA | Invalid data must not silently replace valid history |
| Timetable scroll and expansion state collided | Separate storage identities for scrolling and expandable sections; regression test with a simulated clock | Prevents a runtime type-cast error during navigation |
| APK publication could advertise a wrong or incomplete file | Compare remote artifact size and SHA-256 with verified local release metadata before manifest publication | Users receive the intended signed artifact |
| Public catalog needs to change independently of app code | Separate data branch with schema validation and clearly labelled practice dataset | New compatible timetables do not require reinstalling the app |

## Testing strategy

The Flutter suite combines unit checks of calculations, repository tests with SQLite, widget tests of interaction flows, and targeted regressions. Python tests support the publication utilities. A real-device smoke check, backup comparison across signed upgrades, and an internet-based update exercise complement automated tests. CI tests the app and validates the published catalog, but does not hold the private release signing key.

Tests should reproduce the original failure before a fix where possible. A test warning or a passing suite does not establish that every screen or Android behavior has been validated. See [QA evidence](RELEASE_EVIDENCE.md) for the measured scope.

## Trade-offs

- Flutter and Riverpod allow reactive, cross-screen state updates; Android-specific scheduling and package information are handled natively through Kotlin.
- SQLite and Drift provide local persistence and typed queries without requiring an account or server. Device loss or uninstallation can still cause data loss without a backup.
- A static JSON data branch is simpler than a custom backend for a small campus catalog. Freshness depends on network and caching; it is not a real-time university attendance feed.
- A universal APK simplifies beta distribution at the cost of size. The release packages three processor architectures. Public download speed depends on network conditions.
- Versioned schedule patterns protect history but cannot reconstruct already missing information with certainty. Earlier aggregate totals are intentionally not assigned to arbitrary dates.

## Code reading guide

Start with [main.dart](../lib/main.dart), then [database.dart](../lib/core/database.dart), [repository.dart](../lib/core/repository.dart) and [planning.dart](../lib/core/planning.dart). The [update checker](../lib/core/app_updates.dart) and [release tools](../tools/final_release/README.md) show the separation between the app binary and remote data. The [tests](../test/) illustrate expected behavior at boundaries and after bug fixes.
