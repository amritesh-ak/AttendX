param([switch]$Run, [string]$Device = 'bee2100a', [string]$CatalogUrl = '')
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
function Check-Exit($message) { if ($LASTEXITCODE -ne 0) { throw "$message (exit $LASTEXITCODE)" } }
if (!(Test-Path 'pubspec.yaml') -or !(Test-Path 'lib/core/database.g.dart')) {
    throw 'Apply this patch to the working AttendX Functional V1 project with generated Drift code. Do not create a new project.'
}
dart format lib test
Check-Exit 'Dart formatting failed'
flutter analyze
Check-Exit 'Static analysis failed'
flutter test
Check-Exit 'Automated tests failed'
Write-Host 'AttendX V1.1 analysis and tests passed.' -ForegroundColor Green
if ($Run) {
    $catalogArgs = @()
    if ($CatalogUrl) { $catalogArgs += "--dart-define=ATTENDX_CATALOG_URL=$CatalogUrl" }
    flutter run -d $Device @catalogArgs
    Check-Exit 'Android run failed'
}
