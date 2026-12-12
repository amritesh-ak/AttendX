$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
if (!(Test-Path 'pubspec.yaml') -or !(Test-Path 'android/app/src/main/AndroidManifest.xml')) {
    throw 'Run this script inside the existing AttendX Flutter project.'
}
function Check-Exit($message) { if ($LASTEXITCODE -ne 0) { throw "$message (exit $LASTEXITCODE)" } }

# Keep the existing Gradle workaround, SDK config and application ID unchanged.
# Internet is used only when the user explicitly downloads a public timetable.
$manifest = 'android/app/src/main/AndroidManifest.xml'
$xml = Get-Content -LiteralPath $manifest -Raw
if ($xml -notmatch 'android:name\s*=\s*"android\.permission\.INTERNET"') {
    $xml = $xml -replace '(<application\b)', ('<uses-permission android:name="android.permission.INTERNET" />' + "`r`n    " + '$1')
}
# Disable standard Android automatic app-data backup to align with local-only records.
if ($xml -match 'android:allowBackup\s*=\s*"[^"]*"') {
    $xml = $xml -replace 'android:allowBackup\s*=\s*"[^"]*"', 'android:allowBackup="false"'
} else {
    $xml = $xml -replace '<application\b', '<application android:allowBackup="false"'
}
[System.IO.File]::WriteAllText((Resolve-Path $manifest).Path, $xml, [System.Text.UTF8Encoding]::new($false))

flutter pub add drift drift_flutter path_provider flutter_riverpod go_router dev:drift_dev dev:build_runner
Check-Exit 'Dependency installation failed'
dart run build_runner build
Check-Exit 'Drift code generation failed'
dart format lib test
Check-Exit 'Formatting failed'
flutter analyze
Check-Exit 'Analysis reported issues'
flutter test
Check-Exit 'Tests failed'
Write-Host 'AttendX local verification completed. Run flutter run -d bee2100a.' -ForegroundColor Green
