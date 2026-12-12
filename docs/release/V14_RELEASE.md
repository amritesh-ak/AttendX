# V1.4 release candidate — Android

A successful debug build or CI artifact is not a production-signed app. The default catalog currently contains a fictional QA timetable, and the official calendar is incomplete. Do not describe it as an official IIT (BHU) app.

## Local checks and QA APK

Run `flutter analyze`, `flutter test`, and `flutter build apk --debug`. CI produces the same kind of debug APK for QA. It uses the runner's debug certificate; it may not update an app installed with a different certificate. Never ask a tester to uninstall without first exporting attendance.

## Private signing — one-time owner step

Android must use the same release signing identity for future updates. Keep the key outside Git and back it up securely. If you already own a release key for this application, reuse it; do not generate a replacement. If you have not created one, use a local JDK's `keytool` interactively (do not put passwords in commands):

```powershell
$keyDir = Join-Path $HOME '.attendx-signing'
New-Item -ItemType Directory -Force $keyDir
& 'D:\Studio Setup\jbr\bin\keytool.exe' -genkeypair -v -keystore "$keyDir\attendx-release.jks" -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 -alias attendx
```

Create `android/key.properties` privately using forward slashes in Windows paths, with the actual locally entered values (no quotes):

```properties
storeFile=C:/Users/YOUR_USER/.attendx-signing/attendx-release.jks
storePassword=YOUR_LOCAL_VALUE
keyAlias=attendx
keyPassword=YOUR_LOCAL_VALUE
```

Check `git check-ignore android/key.properties`. Never commit this file or the keystore. Java properties treats backslashes as escapes; use forward slashes or properly escaped backslashes. See https://docs.flutter.dev/deployment/android#sign-the-app.

Obtain the certificate SHA-256 fingerprint locally:

```powershell
& 'D:\Studio Setup\jbr\bin\keytool.exe' -list -v -keystore "$keyDir\attendx-release.jks" -alias attendx
```

Run the release gate with the certificate fingerprint (not a key or password):

```powershell
powershell -ExecutionPolicy Bypass -File .\release_v14.ps1 -ExpectedSha256 'YOUR_CERTIFICATE_SHA256' -SplitPerAbi
```

Omit `-SplitPerAbi` for a universal APK. The script checks the intended signer and reports sizes and file SHA-256 hashes. The separate arm64 build is usually smaller and matches the development phone. Actual sizes must be measured, not inferred.

The release configuration is unsigned if no key is present; `release_v14.ps1` refuses to run without the private config. Do not distribute unsigned or debug-signed APKs as production. A debug-installed app cannot be upgraded in place using a different release certificate: export a backup, verify the file, then test restoration in a controlled migration. Do not delete live records just to test.

## Publication gates

- Green CI and locally verified signed release APK.
- Physical Android reminder, data backup/restore, offline and navigation tests completed (see QA checklist).
- Official catalog reviewed against original sources; fictional fixtures must stay clearly labelled and never masquerade as official data.
- Applicable attendance rule confirmed; until then strict configurable threshold is a planning rule, not an institutional eligibility guarantee.
- Beta with consenting testers; record issues, fixes and retest. No private attendance data in issue reports.
- Publish a prerelease with version, device compatibility and known limitations; production tag only after real-data and beta approval.

GitHub Actions artifacts are temporary debug QA builds. Never upload private signing keys to GitHub or to a chat.
