# AttendX V1.2 release gate

The current build is a development update, not a production release. Finish the device QA, official timetable and applicable attendance-policy verification, and beta feedback before distribution.

Use the existing Flutter Android signing workflow to configure a release keystore privately. Never share keystore files or passwords. Keep `android/key.properties` and keystores out of Git. Verify that `android/app/build.gradle.kts` uses `signingConfigs.getByName("release")` for the release build, not the debug key. See https://docs.flutter.dev/deployment/android#sign-the-app for official guidance.

The new `release_v12.ps1` runs analysis, tests, release build and signature verification. It requires your published verified catalog URL and the expected SHA-256 signing certificate fingerprint. It refuses a known debug signing configuration or certificate mismatch. It does not create keys, approve official data, or publish an APK.

```powershell
powershell -ExecutionPolicy Bypass -File .\release_v12.ps1 -CatalogUrl 'https://raw.githubusercontent.com/OWNER/REPO/main/catalog.json' -ExpectedSha256 'YOUR_CERTIFICATE_SHA256'
```

Replace both placeholders. The output APK is `build/app/outputs/flutter-apk/app-release.apk`. A release certificate generally cannot update a debug-signed app; use a separate device/profile and verified attendance backup before any necessary uninstall. Preserve the application ID, increment the build number for every production update, and retain the same signing identity. The script checks the fingerprint you provide; it cannot determine whether your key is securely held or whether the external data was correctly approved.
