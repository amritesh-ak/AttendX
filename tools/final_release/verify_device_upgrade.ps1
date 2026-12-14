param([Parameter(Mandatory=$true)][string]$BaselineReport,[Parameter(Mandatory=$true)][string]$CandidateReport,[string]$Device='bee2100a',[switch]$Install,[switch]$Measure)
$ErrorActionPreference='Stop'
function Check([string]$message) { if ($LASTEXITCODE -ne 0) { throw "$message (exit $LASTEXITCODE)" } }
function ReadReport([string]$path) {
    $path=(Resolve-Path -LiteralPath $path).Path
    $r=Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
    $apk=Join-Path (Split-Path $path -Parent) 'AttendX.apk'
    if ($r.package -ne 'in.attendx.attendx' -or !(Test-Path -LiteralPath $apk) -or (Get-FileHash -LiteralPath $apk -Algorithm SHA256).Hash -ne $r.apkSha256) { throw 'Invalid report or changed APK.' }
    return @{report=$r;apk=$apk}
}
$a=ReadReport $BaselineReport; $b=ReadReport $CandidateReport
if ($a.report.certificateSha256 -ne $b.report.certificateSha256 -or [int]$a.report.build -ge [int]$b.report.build -or $b.report.qaOnly -ne $false) { throw 'Expected same signer, increasing build and verified production candidate.' }
$adb=Get-Command adb -ErrorAction SilentlyContinue
if ($adb) { $exe=$adb.Source } else {
    $sdk=$env:ANDROID_HOME; if (!$sdk) { $sdk=$env:ANDROID_SDK_ROOT }; if (!$sdk) { $sdk=Join-Path $env:LOCALAPPDATA 'Android\Sdk' }
    $exe=Join-Path $sdk 'platform-tools\adb.exe'
}
if (!(Test-Path -LiteralPath $exe)) { throw 'adb not found.' }
& $exe -s $Device get-state; Check 'Device unavailable'
function InstalledBuild {
    $text=(& $exe -s $Device shell dumpsys package in.attendx.attendx) -join "`n"; Check 'Package query failed'
    $m=[regex]::Match($text,'versionCode=(\d+)')
    if (!$m.Success) { throw 'AttendX baseline not installed.' }
    return [int]$m.Groups[1].Value
}
$installed=InstalledBuild
if ($installed -ne [int]$a.report.build) { throw 'Installed build is not the expected signed baseline.' }
# Read only the installed APK, not the app database. Prove it is exactly the baseline.
$paths=@(& $exe -s $Device shell pm path in.attendx.attendx); Check 'Package path query failed'
$base=@($paths | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '^package:.*/base\.apk$' })
if ($base.Count -ne 1) { throw 'Expected one universal installed base APK.' }
$temp=Join-Path ([IO.Path]::GetTempPath()) ('attendx-installed-'+[guid]::NewGuid().ToString('N')+'.apk')
try {
    & $exe -s $Device pull ($base[0].Substring(8)) $temp; Check 'Could not inspect installed baseline APK'
    if ((Get-FileHash -LiteralPath $temp -Algorithm SHA256).Hash -ne $a.report.apkSha256) { throw 'Installed APK is not the verified signed baseline. No install attempted.' }
} finally { if (Test-Path $temp) { Remove-Item -LiteralPath $temp -Force } }
if (!$Install) { Write-Host 'Verified baseline identity and candidate. Dry run; no installation performed.'; return }
$answer=Read-Host 'On a disposable signed QA installation, export the populated backup first. Type UPGRADE to install in place'
if ($answer -cne 'UPGRADE') { throw 'No install performed.' }
& $exe -s $Device install -r $b.apk; Check 'In-place update failed; DO NOT uninstall automatically'
if ((InstalledBuild) -ne [int]$b.report.build) { throw 'Installed build does not match candidate.' }
& $exe -s $Device shell am start -W -n in.attendx.attendx/.MainActivity; Check 'Launch failed'
Start-Sleep -Seconds 3
$proc=(& $exe -s $Device shell pidof in.attendx.attendx | Out-String).Trim(); Check 'Process check failed'
if ($proc -notmatch '^\d+(\s+\d+)*$') { throw 'Process not alive.' }
Write-Host 'PASS: verified signed baseline upgraded in place and candidate launched. Export another backup and compare before claiming data preservation.'
if ($Measure) {
    & $exe -s $Device shell dumpsys meminfo in.attendx.attendx; Check 'Memory snapshot failed'
    & $exe -s $Device shell dumpsys gfxinfo in.attendx.attendx; Check 'Frame stats failed'
    Write-Host 'These are one-device snapshots, not a controlled performance benchmark.'
}
