param([Parameter(Mandatory=$true)][string]$ExpectedSha256, [switch]$SplitPerAbi)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
function Check-Exit($message) { if ($LASTEXITCODE -ne 0) { throw "$message (exit $LASTEXITCODE)" } }
$expected = ($ExpectedSha256 -replace '[:\s]', '').ToLowerInvariant()
if ($expected -notmatch '^[0-9a-f]{64}$') { throw 'Provide the SHA-256 fingerprint of the intended release certificate.' }
if (!(Test-Path 'android/key.properties')) { throw 'Configure your own release key locally; see docs/release/V14_RELEASE.md.' }
$gradle = Get-Content 'android/app/build.gradle.kts' -Raw
if ($gradle -notmatch 'signingConfigs.getByName\("release"\)' -or $gradle -match 'signingConfig\s*=\s*signingConfigs.getByName\("debug"\)') { throw 'Expected V1.4 release signing configuration.' }
$sdk = $env:ANDROID_HOME
if (!$sdk) { $sdk = $env:ANDROID_SDK_ROOT }
if (!$sdk) { $sdk = "$env:LOCALAPPDATA\Android\Sdk" }
$signer = Get-ChildItem "$sdk/build-tools" -Filter 'apksigner.bat' -Recurse | Sort-Object LastWriteTime -Descending | Select-Object -First 1
if (!$signer) { throw 'Android SDK apksigner not found.' }
flutter analyze
Check-Exit 'Static analysis failed'
flutter test
Check-Exit 'Tests failed'
if ($SplitPerAbi) {
    flutter build apk --release --split-per-abi
    Check-Exit 'Split release build failed'
    $apks = @('app-armeabi-v7a-release.apk','app-arm64-v8a-release.apk','app-x86_64-release.apk')
} else {
    flutter build apk --release
    Check-Exit 'Release build failed'
    $apks = @('app-release.apk')
}
foreach ($name in $apks) {
    $apk = Join-Path 'build/app/outputs/flutter-apk' $name
    if (!(Test-Path $apk)) { throw "Missing expected APK: $apk" }
    $cert = & $signer.FullName verify --verbose --print-certs $apk
    Check-Exit 'APK signature verification failed'
    $actual = @($cert | ForEach-Object { if ($_ -match 'Signer #\d+ certificate SHA-256 digest:\s*([a-fA-F0-9:]+)') { ($Matches[1] -replace ':', '').ToLowerInvariant() } })
    if ($actual.Count -ne 1 -or $actual[0] -ne $expected) { throw "Signer fingerprint mismatch: $apk. Do not distribute." }
    Get-Item $apk | Select-Object Name,Length
    Get-FileHash $apk -Algorithm SHA256
}
Write-Host 'Signed APK(s) verified. This is still a release candidate until official data and beta QA are approved.' -ForegroundColor Green
