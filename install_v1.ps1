param([switch]$Run, [switch]$Release, [string]$Device = 'bee2100a', [string]$CatalogUrl = '')
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
function Check-Exit($message) { if ($LASTEXITCODE -ne 0) { throw "$message (exit $LASTEXITCODE)" } }
$main = 'android/app/src/main'
$kotlin = "$main/kotlin/in/attendx/attendx"
$manifest = "$main/AndroidManifest.xml"
if (!(Test-Path 'pubspec.yaml') -or !(Test-Path "$kotlin/MainActivity.kt") -or !(Test-Path $manifest)) { throw 'Expected the existing AttendX Android project (in.attendx.attendx). Do not create a new Flutter project.' }
$existingActivity = Get-Content "$kotlin/MainActivity.kt" -Raw
if ($existingActivity -notmatch 'package\s+`?in`?\.attendx\.attendx' -or ($existingActivity -notmatch 'in\.attendx\.attendx/device' -and $existingActivity -notmatch 'class\s+MainActivity\s*:\s*FlutterActivity\(\)\s*(?:\{\s*\})?\s*$')) { throw 'MainActivity is not the expected original or AttendX refinement version. Merge native code manually.' }
$backup = Join-Path (Split-Path $PSScriptRoot -Parent) ("AttendX_Native_Backup_" + (Get-Date -Format yyyyMMdd_HHmmss))
New-Item -ItemType Directory -Path $backup -Force | Out-Null
Copy-Item $manifest -Destination $backup
Copy-Item "$kotlin/MainActivity.kt" -Destination $backup
[xml]$doc = Get-Content $manifest -Raw
$ns = 'http://schemas.android.com/apk/res/android'
$root = $doc.DocumentElement
$app = $root.SelectSingleNode('application')
if ($null -eq $app) { throw 'Missing Android application manifest node.' }
function Set-AndroidAttr($node, $name, $value) {
    $attr = $doc.CreateAttribute('android', $name, $ns)
    $attr.Value = $value
    [void]$node.Attributes.SetNamedItem($attr)
}
foreach ($permission in @('android.permission.INTERNET','android.permission.POST_NOTIFICATIONS','android.permission.RECEIVE_BOOT_COMPLETED')) {
    $found = @($root.SelectNodes('uses-permission') | Where-Object { $_.GetAttribute('name', $ns) -eq $permission })
    if ($found.Count -eq 0) {
        $node = $doc.CreateElement('uses-permission'); Set-AndroidAttr $node 'name' $permission; [void]$root.InsertBefore($node, $app)
    }
}
Set-AndroidAttr $app 'allowBackup' 'false'
Set-AndroidAttr $app 'label' 'AttendX'
Set-AndroidAttr $app 'icon' '@drawable/attendx_icon'
function Add-Receiver($name, $exported, $actions, $widget) {
    $existing = @($app.SelectNodes('receiver') | Where-Object { $_.GetAttribute('name', $ns) -eq $name })
    foreach ($old in $existing) { [void]$app.RemoveChild($old) }
    $receiver = $doc.CreateElement('receiver'); Set-AndroidAttr $receiver 'name' $name; Set-AndroidAttr $receiver 'exported' $exported
    $filter = $doc.CreateElement('intent-filter')
    foreach ($action in $actions) { $node = $doc.CreateElement('action'); Set-AndroidAttr $node 'name' $action; [void]$filter.AppendChild($node) }
    [void]$receiver.AppendChild($filter)
    if ($widget) { $meta = $doc.CreateElement('meta-data'); Set-AndroidAttr $meta 'name' 'android.appwidget.provider'; Set-AndroidAttr $meta 'resource' '@xml/attendx_widget_info'; [void]$receiver.AppendChild($meta) }
    [void]$app.AppendChild($receiver)
}
foreach ($old in @($app.SelectNodes('receiver') | Where-Object { $_.GetAttribute('name', $ns) -eq '.AttendXWidget' })) { [void]$app.RemoveChild($old) }
Add-Receiver '.AttendXReminder' 'false' @('android.intent.action.BOOT_COMPLETED','android.intent.action.TIME_SET','android.intent.action.TIMEZONE_CHANGED') $false
$doc.Save((Resolve-Path $manifest).Path)
Copy-Item 'android_patch/kotlin/*.kt' -Destination $kotlin -Force
if (Test-Path "$kotlin/AttendXWidget.kt") { Remove-Item "$kotlin/AttendXWidget.kt" -Force }
foreach ($folder in @('layout','xml','drawable')) {
    if (Test-Path "android_patch/res/$folder") {
        New-Item -ItemType Directory -Path "$main/res/$folder" -Force | Out-Null
        Copy-Item "android_patch/res/$folder/*" -Destination "$main/res/$folder" -Force
    }
}
flutter pub get
Check-Exit 'Dependency resolution failed'
# Schema v2 adds only SubjectPreferences. Generated code MUST be regenerated.
dart run build_runner build --delete-conflicting-outputs
Check-Exit 'Drift code generation failed'
dart format lib test
Check-Exit 'Formatting failed'
# Apply safe automated fixes for minor style lints introduced in this update.
dart fix --apply --code=curly_braces_in_flow_control_structures
Check-Exit 'Dart fix failed'
dart format lib test
Check-Exit 'Formatting failed'
flutter analyze
Check-Exit 'Static analysis failed'
flutter test
Check-Exit 'Automated tests failed'
$catalogArgs = @()
if ($CatalogUrl) { $catalogArgs += "--dart-define=ATTENDX_CATALOG_URL=$CatalogUrl" }
flutter build apk --debug @catalogArgs
Check-Exit 'Android APK build failed'
if ($Release) {
    if (!(Test-Path 'android/key.properties')) { throw 'Configure your release keystore first (see RELEASE.md). Do not distribute a debug-signed APK.' }
    if ((Get-Content 'android/app/build.gradle.kts' -Raw) -notmatch 'signingConfigs.getByName\("release"\)') { throw 'Configure release signing in build.gradle.kts first.' }
    flutter build apk --release @catalogArgs
    Check-Exit 'Release APK build failed'
}
Write-Host 'AttendX functional verification completed. Existing application ID and Gradle setup were preserved.' -ForegroundColor Green
if ($Run) { flutter run -d $Device @catalogArgs; Check-Exit 'Android run failed' }
