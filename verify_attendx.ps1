param([switch]$Run, [string]$Device = 'bee2100a')
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
function Check-Exit($message) {
    if ($LASTEXITCODE -ne 0) { throw "$message (exit $LASTEXITCODE)" }
}
if (!(Test-Path 'pubspec.yaml') -or !(Test-Path 'android/app/src/main/AndroidManifest.xml')) {
    throw 'Extract this update into your existing AttendX Flutter project first.'
}
if (!(Test-Path '.dart_tool/package_config.json')) {
    flutter pub get
    Check-Exit 'Dependency resolution failed'
}
if (!(Test-Path 'lib/core/database.g.dart')) {
    dart run build_runner build
    Check-Exit 'Drift code generation failed'
}
dart format lib test
Check-Exit 'Formatting failed'
flutter analyze
Check-Exit 'Static analysis failed'
flutter test
Check-Exit 'Automated tests failed'
Write-Host 'Static analysis and automated tests passed.' -ForegroundColor Green
if ($Run) {
    flutter run -d $Device
    Check-Exit 'Android build or run failed'
} else {
    Write-Host "Next: flutter run -d $Device"
}
