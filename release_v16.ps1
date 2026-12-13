param([Parameter(Mandatory=$true)][string]$ExpectedSha256)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
function Check-Exit($message) { if ($LASTEXITCODE -ne 0) { throw "$message (exit $LASTEXITCODE)" } }
$expected = ($ExpectedSha256 -replace '[:\s]', '').ToLowerInvariant()
if ($expected -notmatch '^[0-9a-f]{64}$') { throw 'Provide your release certificate SHA-256 fingerprint.' }
if (!(Test-Path 'android/key.properties')) { throw 'Configure the permanent release key locally first. See docs/release/V16_RELEASE.md.' }
git check-ignore -q android/key.properties
Check-Exit 'Signing configuration is not gitignored. Do not commit credentials.'
if (git ls-files -- android/key.properties) { throw 'Signing configuration is tracked. Stop and secure your credentials.' }
$sdk = $env:ANDROID_HOME
if (!$sdk) { $sdk = $env:ANDROID_SDK_ROOT }
if (!$sdk) { $sdk = "$env:LOCALAPPDATA\Android\Sdk" }
$signer = Get-ChildItem "$sdk/build-tools" -Filter 'apksigner.bat' -Recurse | Sort-Object LastWriteTime -Descending | Select-Object -First 1
$aapt = Get-ChildItem "$sdk/build-tools" -Filter 'aapt.exe' -Recurse | Sort-Object LastWriteTime -Descending | Select-Object -First 1
if (!$signer -or !$aapt) { throw 'Android SDK apksigner and aapt are required.' }
flutter analyze
Check-Exit 'Static analysis failed'
flutter test
Check-Exit 'Tests failed'
# A single canonical universal APK avoids per-ABI version-code differences.
flutter build apk --release --target-platform android-arm,android-arm64,android-x64
Check-Exit 'Release build failed'
$apk = (Resolve-Path 'build/app/outputs/flutter-apk/app-release.apk').Path
$cert = & $signer.FullName verify --verbose --print-certs $apk
Check-Exit 'APK signature verification failed'
$actual = @($cert | ForEach-Object { if ($_ -match 'Signer #\d+ certificate SHA-256 digest:\s*([a-fA-F0-9:]+)') { ($Matches[1] -replace ':', '').ToLowerInvariant() } })
if ($actual.Count -ne 1 -or $actual[0] -ne $expected) { throw 'Unexpected signer. Do not distribute.' }
$badging = (& $aapt.FullName dump badging $apk) -join "`n"
Check-Exit 'Could not inspect Android package metadata'
if ($badging -match 'application-debuggable' -or $badging -notmatch "package: name='in\.attendx\.attendx'") { throw 'Debuggable or incorrect package. Do not distribute.' }
$version = [regex]::Match($badging, "versionCode='(\d+)'\s+versionName='([^']+)'")
if (!$version.Success) { throw 'Could not verify version.' }
Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [IO.Compression.ZipFile]::OpenRead($apk)
try {
    foreach ($abi in @('armeabi-v7a','arm64-v8a','x86_64')) {
        foreach ($lib in @('libflutter.so','libapp.so')) {
            if (!$archive.GetEntry("lib/$abi/$lib")) { throw "Missing $abi/$lib. Do not distribute." }
        }
    }
    if (@($archive.Entries | Where-Object { $_.FullName -match '(^|/)(kernel_blob\.bin|kernel_blob\.bin\.dill)$' }).Count) { throw 'Debug kernel found in release APK.' }
} finally { $archive.Dispose() }
Write-Host "Verified package in.attendx.attendx version $($version.Groups[2].Value) build $($version.Groups[1].Value)"
Get-Item $apk | Select-Object Name,Length
Get-FileHash $apk -Algorithm SHA256
Write-Host 'Signature, package and three ABIs verified. Device QA and release publication remain separate.' -ForegroundColor Green
