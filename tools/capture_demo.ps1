param([ValidateSet('home','subjects','subject-details','timetable','dark-home')][string]$Screen, [string]$Device = 'bee2100a')
$ErrorActionPreference = 'Stop'
if (!$Screen) { throw 'Specify a screen name, for example -Screen home.' }
Set-Location (Split-Path $PSScriptRoot -Parent)
$adb = "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
if (!(Test-Path $adb)) { throw 'ADB not found. Connect the Android SDK device.' }
$remote = '/sdcard/attendx-qa-' + [guid]::NewGuid().ToString('N') + '.png'
$outDir = Join-Path $PWD 'docs/screenshots'
New-Item -ItemType Directory -Force $outDir | Out-Null
$out = Join-Path $outDir "$Screen.png"
if (Test-Path $out) { throw 'Screenshot already exists. Review or rename it first.' }
Write-Host 'Show the desired AttendX screen using fictional QA data. Hide private data and notifications.'
if ((Read-Host 'Type CAPTURE to confirm') -cne 'CAPTURE') { return }
try {
    & $adb -s $Device shell screencap -p $remote
    if ($LASTEXITCODE -ne 0) { throw 'Screen capture failed' }
    & $adb -s $Device pull $remote $out
    if ($LASTEXITCODE -ne 0) { throw 'Screen copy failed' }
} finally {
    & $adb -s $Device shell rm -f $remote | Out-Null
}
Write-Host "Captured $out. Inspect the image before committing; nothing was uploaded."
