# V1.6 distribution procedure

Use the existing package `in.attendx.attendx` and one permanent private release signing key. Follow the one-time keytool and `android/key.properties` instructions in `docs/release/V14_RELEASE.md`. Never send the key or password to anyone or commit them. Back up the key securely. Do not make a second key if you already have one.

1. Export and verify a V1.5 backup on any existing debug installation. A debug certificate normally differs from the release certificate, so a debug-to-release transition requires uninstalling the old app, installing the signed release, and restoring the backup. Test this with a disposable dataset first. Do not uninstall your only copy of attendance.
2. Run `powershell -ExecutionPolicy Bypass -File .\release_v16.ps1 -ExpectedSha256 'YOUR_CERTIFICATE_FINGERPRINT'`. The gate runs analysis/tests and builds a universal release APK, checks all three Flutter native engines and AOT libraries, expected package, non-debuggable manifest, expected signer, and prints the APK SHA256 and actual version code. Physical installation/notification QA remains necessary.
3. Prefer the universal APK consistently for direct distribution. Do not mix ABI split builds with universal builds without reviewing Android version-code rules. Increase the actual Android versionCode every release. Retain the same certificate and package ID.
4. Publish the verified APK as a GitHub Release asset only when ready. Use a stable asset name, e.g. `AttendX.apk`. Test the download link. Publish the update manifest **after** the asset exists and after a signed in-place upgrade has been verified. Example structure below (illustrative values only):

```json
{"schema":1,"release":{"version":"1.6.0","build":16,"url":"https://github.com/amritesh-ak/AttendX/releases/download/v1.6.0/AttendX.apk","notes":"Production readiness and attendance fixes."}}
```

Replace build with the value verified from the real APK (not an assumed value), and the version and link with actual published values. The app checks the official manifest at `https://raw.githubusercontent.com/amritesh-ak/AttendX/timetable/app-update.json`, once per local day on launch/resume and manually from Settings. It opens the official release asset in the browser; it never silently installs, uploads attendance or bypasses Android signing checks. A null release means unpublished. A missing/offline manifest is nonfatal. Users must already have a compatible update-aware app installed to be notified. If no network is available during the automatic attempt, the manual check remains available.

5. The timetable catalog is independent: preserve `catalog.json` version 1 and its public branch URL. The separately supplied channel-preparation script removes explicitly TEST ONLY/demo entries from the publication catalog and initializes an unpublished app manifest, but never publishes an APK. Review the branch and push explicitly. The release app also hides catalog entries labelled TEST ONLY. Keep QA fixtures in source/test data. Publish official timetable JSON when available; no app rebuild required as long as schema stays compatible. Existing local semesters are never overwritten automatically.

References: https://docs.flutter.dev/deployment/android ; https://developer.android.com/google/play/app-updates ; https://drift.simonbinder.eu/migrations/ .
