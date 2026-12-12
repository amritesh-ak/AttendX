param([switch]$Run, [string]$Device = 'bee2100a')
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
function Check-Exit($message) { if ($LASTEXITCODE -ne 0) { throw "$message (exit $LASTEXITCODE)" } }
$encoding = [System.Text.UTF8Encoding]::new($false)
$file = (Resolve-Path 'lib/features/screens.dart').Path
$source = [System.IO.File]::ReadAllText($file)
# Replace only the V1.2 catalog flow, leaving all other UI and local edits intact.
if ($source -notmatch 'CampusCatalogScreen\(') {
    $pattern = '(?s)  Future<String\?> _download\(.*?(?=  Future<void> _importTable\()'
    $catalogRegions = [regex]::Matches($source, $pattern)
    if ($catalogRegions.Count -ne 1 -or $catalogRegions[0].Value -notmatch 'ATTENDX_CATALOG_URL' -or $catalogRegions[0].Value -notmatch 'Future<void> _catalog') {
        throw 'Unexpected screens.dart version. No screen source was replaced.'
    }
    $replacement = @'
  Future<void> _catalog(BuildContext context, WidgetRef ref) async {
    final input = await Navigator.of(context).push<TimetableImport>(
      MaterialPageRoute(builder: (_) => const CampusCatalogScreen()),
    );
    if (input != null && context.mounted) {
      await _previewAndSave(context, ref, input);
    }
  }

'@
    $source = $source.Substring(0,$catalogRegions[0].Index) + $replacement + "`r`n" + $source.Substring($catalogRegions[0].Index + $catalogRegions[0].Length)
    $oldImport = "import '../core/catalog.dart';"
    if (!$source.Contains($oldImport)) { throw 'Expected catalog import not found.' }
    $source = $source.Replace($oldImport, "import 'catalog_picker.dart';")
    [System.IO.File]::WriteAllText($file, $source, $encoding)
}
# Align version with the new checkpoint, retaining a monotonically increasing build number.
$pubPath = (Resolve-Path 'pubspec.yaml').Path
$pub = [System.IO.File]::ReadAllText($pubPath)
$m = [regex]::Match($pub, '(?m)^version:[ \t]*(\d+\.\d+\.\d+)\+(\d+)[ \t]*(?=\r?$)')
if (!$m.Success) { throw 'Expected Flutter version with build number in pubspec.yaml.' }
if ([version]$m.Groups[1].Value -lt [version]'1.3.0') {
    $build = [Math]::Max(13, ([int]$m.Groups[2].Value + 1))
    $pub = $pub.Substring(0,$m.Index) + "version: 1.3.0+$build" + $pub.Substring($m.Index+$m.Length)
    [System.IO.File]::WriteAllText($pubPath,$pub,$encoding)
}
# Update only the existing README milestone and demo configuration descriptions.
$readmePath = (Resolve-Path 'README.md').Path
$readme = [System.IO.File]::ReadAllText($readmePath)
$readme = $readme.Replace('v1.2.0 — functional prototype, tested on Android. Official timetable integration and production release are pending.', 'v1.3.0 — public campus catalog integration (fictional QA dataset). Official timetable publication and production release are pending.')
$readme = $readme.Replace('The application supports a static timetable catalog via the optional `ATTENDX_CATALOG_URL` build definition. See `catalog/README.md` for the expected dataset format and publishing workflow. A live official catalog has not yet been provisioned.', 'The app uses the public `timetable` branch catalog by default. An optional `ATTENDX_CATALOG_URL` build definition overrides it for development. The hosted dataset is fictional QA data; official IIT (BHU) timetables are not yet published. See `catalog/README.md` and `docs/V13_CATALOG.md`.')
[System.IO.File]::WriteAllText($readmePath,$readme,$encoding)
dart format lib/core/catalog.dart lib/features/catalog_picker.dart lib/features/screens.dart test/v13_catalog_test.dart
Check-Exit 'Formatting failed'
flutter analyze
Check-Exit 'Static analysis failed'
flutter test
Check-Exit 'Automated tests failed'
flutter build apk --debug
Check-Exit 'Android build failed'
Write-Host 'V1.3 local verification passed.' -ForegroundColor Green
if ($Run) { flutter run -d $Device; Check-Exit 'Android run failed' }
