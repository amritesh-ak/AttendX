# AttendX V1.6.1 - Release candidate and verification guide

## What changed

The cumulative candidate includes the V1.6 RC1 and Calendar/Timetable Polish baseline plus the previously uninstalled Scroll & Update hotfix. It applies narrow guarded patches; it is not a fresh project or a database migration. The app version becomes 1.6.1 with a build number one greater than the previous 1.6.0 build (normally 17). Preserve the package `in.attendx.attendx`, AX branding, light/dark themes, offline attendance, strict subject-specific threshold and separate effective/semester bunk budgets. No new Flutter dependencies.

- Independent vertical/horizontal scroll and expandable-section storage keys; schedule selection retained while scrolling. The reported double/bool exception is addressed at the storage-key level. New widget regression exercises the full timetable.
- Explicit unpublished/missing/invalid/offline/timeout update results, and a strict release manifest. Timetable catalog and binary release channel remain independent.
- Cross-subject extra-class clash warning (confirm or cancel, without closing the form on rejection). Same-subject overlapping records remain prohibited by the repository. Adjacent classes are allowed.
- Cached catalog file modification time shown as the saved-copy timestamp; this is persistent local metadata, not the university's publication date. Catalog still refreshes from the network when opened. A missing cache timestamp is nonfatal.
- Release tools, automated tests and documentation. Fixture catalog entries are removed only from the local public catalog on explicit staging; QA fixtures remain in source and previously imported semesters are not deleted.

## Gate 1: install and verify source

Export attendance backup to a location outside the repository. Stop the running Flutter session. Extract the whole ZIP and run `install_final.ps1 -Run`. The script checks V1.6 schema 3, applies the source patches only if each pattern matches uniquely or its marker already exists, and backs up changed existing files outside the repository. It runs `flutter pub get`, format, analyze, targeted widget/logic regression tests, full Flutter tests and debug build. `-Run` launches the debug app only after all gates pass. No automatic commit, push, uninstall, signing or publication.

Review the timetable by switching days, Day/Week, scrolling to the bottom, opening each expandable section and revisiting the tab. A green test suite alone is not physical UI verification. If source differs, stop and share the failing file/error; do not bypass the source check. Local release helper syntax is checked using Windows PowerShell before source changes.

## Gate 2: initialize the public channel, no production APK advertised

From the project root:

```powershell
powershell -ExecutionPolicy Bypass -File .\tools\final_release\prepare_channel.ps1
powershell -ExecutionPolicy Bypass -File .\tools\final_release\prepare_channel.ps1 -Apply
```

Review the timetable worktree `git status --short` and diff. This PowerShell helper removes explicitly labeled demo entries (not the dataset files), preserves any existing manifest, and creates `{"schema":1,"release":null}` only if absent. It does not validate the full referenced official datasets; the Python tool below and existing CI do that. For stricter validation with Python 3.9+ (use `python` instead of `py -3` if that is your installed command):

```powershell
py -3 .\tools\final_release\publication.py --publication D:\AttendX_Learning\attendx_timetable
```

Use the Python dry run on a clean branch; choose either preparation method, not both on an uncommitted worktree. Commit/push the reviewed `catalog.json` and `app-update.json` on `timetable`. The application should now show `No public release has been published yet.` Check again online after GitHub raw cache refresh. Existing imported demo semester remains on your device; delete it only if you intentionally want to remove that semester. Never replace live attendance automatically.

## Gate 3: permanent signing and release build

Review `git status --short`; make sure no backup, secret, key, credential or unrelated file is staged. Commit source, push `main`, and confirm CI. The installer adds the Python release-tool tests to the existing CI if it recognizes the old test step; otherwise run them explicitly:

```powershell
py -3 -m unittest discover -s tools/final_release -p 'test_*.py'
```

Configure the owner-managed signing key (interactive; do not use PowerShell transcription when entering credentials):

```powershell
powershell -ExecutionPolicy Bypass -File .\tools\final_release\configure_signing.ps1
```

If you already generated a key at the default location, it will be reused. For a different original key pass `-KeyStore` and `-Alias`. Never generate a replacement if you already released a signed app. The script checks `key.properties` is ignored and untracked, does not overwrite it if present, uses keytool to create only after explicit first-key confirmation, and records the public certificate SHA-256. The local `android/key.properties` contains plaintext-equivalent credentials required by Gradle; keep it private. Securely back up the original keystore and passwords. Do not send them to a chat, friend or GitHub. Unicode escapes are Java Properties syntax, not encryption.

```powershell
powershell -ExecutionPolicy Bypass -File .\tools\final_release\build_release.ps1
```

This requires a clean source checkout, runs analysis and all Flutter tests, builds a universal release APK, verifies package ID, actual version/build, one expected signer, non-debuggable manifest, absence of debug kernel, and presence of Flutter engine/AOT library for ARM32, ARM64 and x86_64. These are packaging checks, not a guarantee that every device runs the APK. The output outside the repository is `D:\AttendX_Learning\AttendX_Releases\1.6.1+17\AttendX.apk` and `release-report.json` (folder name reflects actual build number). Report includes public signer fingerprint, APK SHA-256, file size, source commit, ABIs and version. Never overwrite a verified release asset with different bytes.

## Gate 4: safe signed upgrade test (disposable installation only)

Use a spare device/emulator or a disposable test profile. Debug-to-release certificate change cannot normally update in place. Before uninstalling any existing debug installation, export and separately verify a readable backup. Do not uninstall your only copy of attendance. First verify backup restore with a disposable fixture. A release-to-release update can retain data when package/signing identity match and build number increases.

Build a lower-build-number QA baseline from the same source and permanent key:

```powershell
powershell -ExecutionPolicy Bypass -File .\tools\final_release\build_release.ps1 -QaBaseline
```

Install that QA-only APK on the disposable device; populate a small semester with multiple attendance statuses, cancellation and earlier totals, and export `before.json` outside the repository. The baseline exercises the update mechanism, not an old schema migration. It must never be published. Then run the script below with actual paths and correct device ID. Omit `-Install` first for a read-only identity check. It pulls only the installed base APK to check its hash; it never reads the app database or uninstalls anything.

```powershell
$releaseRoot='D:\AttendX_Learning\AttendX_Releases'
powershell -ExecutionPolicy Bypass -File .\tools\final_release\verify_device_upgrade.ps1 -BaselineReport "$releaseRoot\QA-BASELINE-1.6.1+16\release-report.json" -CandidateReport "$releaseRoot\1.6.1+17\release-report.json" -Device bee2100a -Install -Measure
```

The script verifies same signer and increasing build from local reports, verifies installed baseline APK identity, requires explicit UPGRADE confirmation, uses `adb install -r` and checks the new version/process. ADB rejection is a stop, never an instruction to uninstall. Export `after.json` immediately on the same date, with no attendance changes, then compare locally:

```powershell
py -3 .\tools\final_release\compare_backups.py D:\private-qa\before.json D:\private-qa\after.json
```

The backup comparison ignores row ordering but compares all six tables. It prints only differing table names, never attendance rows. New date-boundary generated records can legitimately differ; investigate rather than declaring an automatic pass. The upgrade smoke test's memory/frame outputs are snapshots, not controlled benchmarks. Test actual notifications, permission, clock/timezone change, restart, offline behavior, Day/Week rendering and back navigation on physical devices. Old schema migration from actual V1.5 records remains a separate test. Legacy lost historical classes cannot be reconstructed reliably; historical advance-marked Present cannot be distinguished from genuine attendance. Full legacy removal and predictive-back opt-in are deferred because they require compatibility/device testing.

## Gate 5: publish the verified signed APK and update channel

Only after the release tests and beta approval, create an actual GitHub Release tagged for the verified source commit (e.g. `v1.6.1`) and attach the verified `AttendX.apk` asset. Do not upload QA baseline or debug APK. Tag must not already point elsewhere. Keep backup records private. Publish the actual asset before advertising it. Do not infer a release has been published from a source tag.

From a clean timetable worktree, prepare the manifest from the generated metadata. This Python tool verifies the exact APK hash locally, enforces increasing published build numbers, rejects QA reports, validates catalog entries and official calendar files, checks the public remote APK bytes against the verified local report when applying, and preserves the existing manifest if no report is supplied. It needs Python 3.9+; no additional packages.

```powershell
py -3 .\tools\final_release\publication.py --publication D:\AttendX_Learning\attendx_timetable --report 'D:\AttendX_Learning\AttendX_Releases\1.6.1+17\release-report.json'
# Only after signed upgrade, backup comparison, and physical verification:
py -3 .\tools\final_release\publication.py --publication D:\AttendX_Learning\attendx_timetable --report 'D:\AttendX_Learning\AttendX_Releases\1.6.1+17\release-report.json' --device-verified --apply
```

Review and explicitly commit/push timetable changes. Check the update-aware older build on another disposable device: manual Check for updates should offer the actual higher build, current build should report up-to-date, offline use should remain available. Android user must approve installation. No silent update. If an older APK was not built with the checker, it needs a one-time replacement.

## Acceptance checklist and honest remaining dependencies

- Source and Python tooling: test results must be green; UI regression tests must actually run on your SDK.
- Verified release artifact: size/signature/ABIs/debug flags and source commit; not present in the ZIP.
- Real-device signed migration, data preservation, notifications, accessibility, performance and beta feedback: not proven by archive inspection or desktop tests.
- Public update manifest: requires actual network publication and live checks.
- Official timetable and institutional attendance rule: external inputs; no fictional timetable represented as official. Once compatible data is published, catalog refresh works without replacing the APK. Active semesters are not overwritten automatically.
- No personal attendance data, key or password goes to GitHub. No remote writes were performed by the archive.

References: Flutter Android deployment documentation (https://docs.flutter.dev/deployment/android); Android app updates (https://developer.android.com/google/play/app-updates); Android app signing (https://developer.android.com/studio/publish/app-signing).
