param([string]$ExpectedSha256, [string]$Project = 'D:\AttendX_Learning\attendx', [string]$Output = 'D:\AttendX_Learning\AttendX_Releases', [switch]$QaBaseline)
$ErrorActionPreference = 'Stop'
$Project = (Resolve-Path -LiteralPath $Project).Path
Set-Location $Project
if (!$ExpectedSha256) {
    $fp = Join-Path $HOME '.attendx-signing\attendx-certificate-sha256.txt'
    if (!(Test-Path -LiteralPath $fp)) { throw 'Run configure_signing.ps1 first, or pass the public SHA-256 fingerprint.' }
    $ExpectedSha256 = (Get-Content -LiteralPath $fp -Raw).Trim()
}
$branch = git branch --show-current
if ($LASTEXITCODE -ne 0 -or $branch -ne 'main') { throw 'Use the main worktree.' }
$dirty = @(git status --porcelain)
if ($LASTEXITCODE -ne 0 -or $dirty.Count -ne 0) { throw 'Commit and review source changes before building a release.' }
$commit = (git rev-parse HEAD).Trim()
if ($LASTEXITCODE -ne 0) { throw 'Cannot determine release source commit.' }
$pub = [IO.File]::ReadAllText((Join-Path $Project 'pubspec.yaml'))
$v = [regex]::Match($pub, '(?m)^version:[ \t]*(\d+\.\d+\.\d+)\+(\d+)[ \t]*(?=\r?$)')
if (!$v.Success) { throw 'Expected explicit version and build number.' }
$outRoot = [IO.Path]::GetFullPath($Output)
if ($outRoot.StartsWith($Project.TrimEnd('\') + '\',[StringComparison]::OrdinalIgnoreCase) -or $outRoot -eq $Project) { throw 'Release assets must be outside the repository.' }
$expectedVersion = $v.Groups[1].Value
$expectedBuild = [int]$v.Groups[2].Value
if ($QaBaseline) {
    if ($expectedBuild -lt 2) { throw 'No lower valid build number for QA baseline.' }
    $expectedBuild -= 1
    $outDir = Join-Path $outRoot ("QA-BASELINE-$expectedVersion+$expectedBuild")
} else { $outDir = Join-Path $outRoot ("$expectedVersion+$expectedBuild") }
if (Test-Path -LiteralPath $outDir) { throw 'That release output already exists. Do not overwrite an existing release; use a new build number or separate QA output.' }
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
flutter build apk --release --target-platform "android-arm,android-arm64,android-x64" --build-name $expectedVersion --build-number $expectedBuild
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
if ([int]$version.Groups[1].Value -ne $expectedBuild -or $version.Groups[2].Value -ne $expectedVersion) { throw 'APK version differs from pubspec. Do not distribute.' }
if (@(git status --porcelain).Count -ne 0) { throw 'Source changed during build. Review and recommit before release.' }
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
$asset = Join-Path $outDir 'AttendX.apk'
Copy-Item -LiteralPath $apk -Destination $asset
$hash = (Get-FileHash -LiteralPath $asset -Algorithm SHA256).Hash.ToLowerInvariant()
$metadata = [ordered]@{schema=1; package='in.attendx.attendx'; version=$version.Groups[2].Value; qaOnly=[bool]$QaBaseline; build=[int]$version.Groups[1].Value; certificateSha256=$actual[0]; apkSha256=$hash; bytes=(Get-Item -LiteralPath $asset).Length; commit=$commit; abis=@('armeabi-v7a','arm64-v8a','x86_64')}
[IO.File]::WriteAllText((Join-Path $outDir 'release-report.json'),($metadata | ConvertTo-Json -Depth 5),[Text.UTF8Encoding]::new($false))
Write-Host "Verified release assets: $outDir"
Write-Host "Verified package in.attendx.attendx version $($version.Groups[2].Value) build $($version.Groups[1].Value)"
Get-Item $apk | Select-Object Name,Length
Get-FileHash $apk -Algorithm SHA256
if ($QaBaseline) { Write-Warning 'QA BASELINE ONLY. Never publish this APK or manifest.' }
Write-Host 'Signature, package and three ABIs verified. Device QA and release publication remain separate.' -ForegroundColor Green
