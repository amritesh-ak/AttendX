param([string]$Publication='D:\AttendX_Learning\attendx_timetable',[switch]$Apply)
$ErrorActionPreference='Stop'
$Publication=(Resolve-Path -LiteralPath $Publication).Path
function Check([string]$Message) { if ($LASTEXITCODE -ne 0) { throw "$Message (exit $LASTEXITCODE)" } }
$branch=git -C $Publication branch --show-current; Check 'Could not identify branch'
if ($branch -ne 'timetable') { throw 'Use the timetable worktree.' }
$dirty=@(git -C $Publication status --porcelain); Check 'Git status failed'
if ($dirty.Count -ne 0) { throw 'Timetable worktree must be clean. Review existing changes.' }
if ($Apply) { git -C $Publication pull --ff-only origin timetable; Check 'Could not synchronize timetable branch' }
$catPath=Join-Path $Publication 'catalog.json'
$manifestPath=Join-Path $Publication 'app-update.json'
$cat=[IO.File]::ReadAllText($catPath) | ConvertFrom-Json
if ($cat.version -ne 1 -or $null -eq $cat.PSObject.Properties['timetables'] -or $null -eq $cat.timetables) { throw 'Invalid catalog structure.' }
$kept=@(); $removed=0
foreach ($entry in @($cat.timetables)) {
    if (!$entry.branch -or !$entry.url) { throw 'Invalid catalog entry.' }
    if ((($entry.branch + ' ' + $entry.section + ' ' + $entry.label) -match '(?i)\b(test only|fictional|demo)\b') -or ($entry.url -match '(?i)/demo/')) { $removed++ } else { $kept += $entry }
}
if (Test-Path -LiteralPath $manifestPath) {
    $m=[IO.File]::ReadAllText($manifestPath) | ConvertFrom-Json
    if ($m.schema -ne 1 -or $null -eq $m.PSObject.Properties['release']) { throw 'Existing update manifest invalid. Do not overwrite it.' }
    Write-Host 'Existing update manifest will be preserved.'
} else { Write-Host 'Initialize an unpublished update channel (no APK advertised).' }
Write-Host "Remove $removed explicitly labelled fictional entries; preserve $($kept.Count) others. Dataset files are not deleted."
if (!$Apply) { Write-Host 'Dry run only. Add -Apply for local staging.'; return }
$utf8=[Text.UTF8Encoding]::new($false)
if ($removed -gt 0) {
    $cat.timetables=@($kept)
    [IO.File]::WriteAllText($catPath,($cat | ConvertTo-Json -Depth 12)+"`n",$utf8)
}
if (!(Test-Path -LiteralPath $manifestPath)) { [IO.File]::WriteAllText($manifestPath,'{"schema":1,"release":null}'+"`n",$utf8) }
git -C $Publication diff -- catalog.json app-update.json; Check 'Git diff failed'
git -C $Publication status --short; Check 'Git status failed'
Write-Host 'Local channel prepared. Review and push explicitly. CI validates published data; use publication.py for full data/asset validation.'
