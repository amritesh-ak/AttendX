param([Parameter(Mandatory=$true)][string]$CatalogUrl, [Parameter(Mandatory=$true)][string]$ExpectedSha256)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
function Check-Exit($message) { if ($LASTEXITCODE -ne 0) { throw "$message (exit $LASTEXITCODE)" } }
if ($CatalogUrl -notmatch '^https://') { throw 'Use the published, verified HTTPS timetable catalog.' }
$expected = ($ExpectedSha256 -replace '[:\s]', '').ToLowerInvariant()
if ($expected -notmatch '^[0-9a-f]{64}$') { throw 'Provide the SHA-256 certificate fingerprint of your intended release key (not a password or private key).' }
if (!(Test-Path 'android/key.properties')) { throw 'Configure release signing privately first; see RELEASE_V12.md.' }
$gradle = Get-Content 'android/app/build.gradle.kts' -Raw
if ($gradle -notmatch 'signingConfigs.getByName\("release"\)' -or $gradle -match 'signingConfig\s*=\s*signingConfigs.getByName\("debug"\)') { throw 'Configure release signing in Gradle. Debug signing is not accepted by this script.' }
$sdk = $env:ANDROID_HOME
if (!$sdk) { $sdk = $env:ANDROID_SDK_ROOT }
if (!$sdk) { $sdk = "$env:LOCALAPPDATA\Android\Sdk" }
$signer = Get-ChildItem "$sdk/build-tools" -Filter 'apksigner.bat' -Recurse | Sort-Object LastWriteTime -Descending | Select-Object -First 1
if (!$signer) { throw 'Android SDK apksigner not found.' }
flutter analyze
Check-Exit 'Static analysis failed'
flutter test
Check-Exit 'Tests failed'
flutter build apk --release "--dart-define=ATTENDX_CATALOG_URL=$CatalogUrl"
Check-Exit 'Release build failed'
$apk = 'build/app/outputs/flutter-apk/app-release.apk'
$cert = & $signer.FullName verify --verbose --print-certs $apk
Check-Exit 'APK signature verification failed'
$cert | Write-Host
$actual = @($cert | ForEach-Object { if ($_ -match 'Signer #\d+ certificate SHA-256 digest:\s*([a-fA-F0-9:]+)') { ($Matches[1] -replace ':', '').ToLowerInvariant() } })
if ($actual.Count -ne 1 -or $actual[0] -ne $expected) { throw 'Signer fingerprint does not match the intended release certificate. Do not distribute this APK.' }
Get-FileHash $apk -Algorithm SHA256
Write-Host 'Signature verified against the supplied certificate. Beta/QA and actual catalog approval remain required before distribution.' -ForegroundColor Green
