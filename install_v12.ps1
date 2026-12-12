param([switch]$Run, [string]$Device = 'bee2100a', [string]$CatalogUrl = '')
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
function Check-Exit($message) { if ($LASTEXITCODE -ne 0) { throw "$message (exit $LASTEXITCODE)" } }
$main = 'android/app/src/main'
$kotlin = "$main/kotlin/in/attendx/attendx"
$manifest = "$main/AndroidManifest.xml"
if (!(Test-Path 'pubspec.yaml') -or !(Test-Path 'lib/core/database.g.dart') -or !(Test-Path "$kotlin/MainActivity.kt") -or !(Test-Path $manifest)) {
    throw 'Apply to the existing working AttendX V1.1 project with generated Drift code.'
}
if ((Get-Content "$kotlin/MainActivity.kt" -Raw) -notmatch 'in\.attendx\.attendx/device') { throw 'Unexpected native activity. Do not overwrite a different Android project.' }
$backup = Join-Path (Split-Path $PSScriptRoot -Parent) ("AttendX_V12_Native_Backup_" + (Get-Date -Format yyyyMMdd_HHmmss))
New-Item -ItemType Directory -Path $backup -Force | Out-Null
Copy-Item $main -Destination $backup -Recurse
Copy-Item 'pubspec.yaml' -Destination $backup
[xml]$doc = Get-Content $manifest -Raw
$ns = 'http://schemas.android.com/apk/res/android'
$root = $doc.DocumentElement
$app = $root.SelectSingleNode('application')
if ($null -eq $app) { throw 'Missing application manifest node.' }
function Set-AndroidAttr($node, $name, $value) {
    $attr = $doc.CreateAttribute('android', $name, $ns)
    $attr.Value = $value
    [void]$node.Attributes.SetNamedItem($attr)
}
foreach ($permission in @('android.permission.INTERNET','android.permission.POST_NOTIFICATIONS','android.permission.RECEIVE_BOOT_COMPLETED')) {
    if (@($root.SelectNodes('uses-permission') | Where-Object { $_.GetAttribute('name', $ns) -eq $permission }).Count -eq 0) {
        $node = $doc.CreateElement('uses-permission'); Set-AndroidAttr $node 'name' $permission; [void]$root.InsertBefore($node, $app)
    }
}
Set-AndroidAttr $app 'label' 'AttendX'
Set-AndroidAttr $app 'icon' '@drawable/attendx_icon'
Set-AndroidAttr $app 'allowBackup' 'false'
foreach ($old in @($app.SelectNodes('receiver') | Where-Object { $_.GetAttribute('name', $ns) -in @('.AttendXReminder','.AttendXWidget') })) { [void]$app.RemoveChild($old) }
$receiver = $doc.CreateElement('receiver')
Set-AndroidAttr $receiver 'name' '.AttendXReminder'
Set-AndroidAttr $receiver 'exported' 'false'
$filter = $doc.CreateElement('intent-filter')
foreach ($action in @('android.intent.action.BOOT_COMPLETED','android.intent.action.TIME_SET','android.intent.action.TIMEZONE_CHANGED','android.intent.action.MY_PACKAGE_REPLACED')) {
    $node = $doc.CreateElement('action'); Set-AndroidAttr $node 'name' $action; [void]$filter.AppendChild($node)
}
[void]$receiver.AppendChild($filter); [void]$app.AppendChild($receiver)
$doc.Save((Resolve-Path $manifest).Path)
Copy-Item 'android_patch/kotlin/*.kt' -Destination $kotlin -Force
foreach ($folder in @('drawable','drawable-night')) {
    New-Item -ItemType Directory -Path "$main/res/$folder" -Force | Out-Null
    Copy-Item "android_patch/res/$folder/*" -Destination "$main/res/$folder" -Force
}
# Preserve the project's existing launch theme and change only its background.
foreach ($file in Get-ChildItem "$main/res" -Filter 'styles.xml' -Recurse) {
    [xml]$styles = Get-Content $file.FullName -Raw
    $launch = $styles.SelectSingleNode('/resources/style[@name="LaunchTheme"]')
    if ($null -ne $launch) {
        $item = $launch.SelectSingleNode('item[@name="android:windowBackground"]')
        if ($null -ne $item) { $item.InnerText = '@drawable/attendx_launch_background' }
        $splash = $launch.SelectSingleNode('item[@name="android:windowSplashScreenAnimatedIcon"]')
        if ($null -ne $splash) { $splash.InnerText = '@drawable/attendx_icon' }
        $styles.Save($file.FullName)
    }
}
# Update conventional Flutter version only once; never downgrade a newer project.
$pub = Get-Content 'pubspec.yaml' -Raw
$match = [regex]::Match($pub, '(?m)^version:[ \t]*(\d+\.\d+\.\d+)\+(\d+)[ \t]*(?=\r?$)')
if ($match.Success -and [version]$match.Groups[1].Value -lt [version]'1.2.0') {
    $build = [Math]::Max(12, ([int]$match.Groups[2].Value + 1))
    $pub = $pub.Substring(0, $match.Index) + "version: 1.2.0+$build" + $pub.Substring($match.Index + $match.Length)
    [System.IO.File]::WriteAllText((Resolve-Path 'pubspec.yaml').Path, $pub, (New-Object System.Text.UTF8Encoding($false)))
}
# No dependency or schema change. Generated Drift code and Gradle are retained.
dart format lib test
Check-Exit 'Formatting failed'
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
Check-Exit 'Android build failed'
Write-Host 'AttendX V1.2 local analysis, tests and debug build passed.' -ForegroundColor Green
if ($Run) { flutter run -d $Device @catalogArgs; Check-Exit 'Android run failed' }
