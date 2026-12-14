param([string]$Project = 'D:\AttendX_Learning\attendx', [string]$KeyStore = (Join-Path $HOME '.attendx-signing\attendx-release.jks'), [string]$Alias = 'attendx', [string]$KeyTool = 'D:\Studio Setup\jbr\bin\keytool.exe')
$ErrorActionPreference = 'Stop'
$Project = (Resolve-Path -LiteralPath $Project).Path
$KeyStore = [IO.Path]::GetFullPath($KeyStore)
if ($KeyStore.StartsWith($Project.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Use a keystore outside the repository.' }
if (!(Test-Path -LiteralPath $KeyTool)) { $KeyTool = (Get-Command keytool -ErrorAction Stop).Source }
$prop = Join-Path $Project 'android\key.properties'
git -C $Project check-ignore -q -- android/key.properties
if ($LASTEXITCODE -ne 0) { throw 'android/key.properties is not gitignored. Stop before entering credentials.' }
if (git -C $Project ls-files -- android/key.properties) { throw 'Signing properties are tracked. Stop.' }
if (!(Test-Path -LiteralPath $KeyStore)) {
    if ((Test-Path -LiteralPath $prop) -or (Test-Path -LiteralPath (Join-Path (Split-Path $KeyStore -Parent) 'attendx-certificate-sha256.txt'))) { throw 'Existing signing configuration or fingerprint found. Locate its original key; do not generate a replacement.' }
    $answer = Read-Host 'Only if this is your FIRST permanent AttendX key, type CREATE'
    if ($answer -cne 'CREATE') { throw 'No key created.' }
    New-Item -ItemType Directory -Force -Path (Split-Path $KeyStore -Parent) | Out-Null
    & $KeyTool -genkeypair -keystore $KeyStore -storetype JKS -alias $Alias -keyalg RSA -keysize 2048 -validity 10000 -dname 'CN=AttendX'
    if ($LASTEXITCODE -ne 0) { throw 'Key generation failed.' }
}
function JavaValue([string]$value) {
    # Unicode escapes protect Java Properties from whitespace, backslashes and delimiters.
    $builder = New-Object Text.StringBuilder
    foreach ($ch in $value.ToCharArray()) { [void]$builder.Append(('\u{0:x4}' -f [int]$ch)) }
    return $builder.ToString()
}
function ReadSecret([string]$prompt) {
    $secret = Read-Host -Prompt $prompt -AsSecureString
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secret)
    try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr); $secret.Dispose() }
}
# Export the public certificate only; keytool prompts for store password locally.
$cert = Join-Path ([IO.Path]::GetTempPath()) ('attendx-cert-' + [guid]::NewGuid().ToString('N') + '.der')
try {
    & $KeyTool -exportcert -keystore $KeyStore -alias $Alias -file $cert
    if ($LASTEXITCODE -ne 0 -or !(Test-Path $cert)) { throw 'Certificate export failed.' }
    $fingerprint = (Get-FileHash -LiteralPath $cert -Algorithm SHA256).Hash.ToLowerInvariant()
} finally { if (Test-Path $cert) { Remove-Item -LiteralPath $cert -Force } }
$fpFile = Join-Path (Split-Path $KeyStore -Parent) 'attendx-certificate-sha256.txt'
if (Test-Path $fpFile) {
    if ((Get-Content -LiteralPath $fpFile -Raw).Trim().ToLowerInvariant() -ne $fingerprint) { throw 'Stored signing fingerprint differs. Stop and locate the original signing key.' }
} else { [IO.File]::WriteAllText($fpFile, $fingerprint, [Text.Encoding]::ASCII) }
if (!(Test-Path -LiteralPath $prop)) {
    $storePass = ReadSecret 'Enter keystore password for local Gradle signing'
    $keyPass = ReadSecret 'Enter key password (Enter to use the keystore password)'
    if (!$storePass) { throw 'Keystore password required.' }
    if (!$keyPass) { $keyPass = $storePass }
    try {
        $content = "storeFile=$(JavaValue $KeyStore)`nstorePassword=$(JavaValue $storePass)`nkeyAlias=$(JavaValue $Alias)`nkeyPassword=$(JavaValue $keyPass)`n"
        [IO.File]::WriteAllText($prop, $content, [Text.Encoding]::ASCII)
    } finally { Remove-Variable storePass,keyPass,content -ErrorAction SilentlyContinue }
} else { Write-Host 'Existing key.properties preserved. It must refer to this key; release verification will enforce the fingerprint.' }
Write-Host "Public certificate SHA-256: $fingerprint"
Write-Host "Fingerprint file: $fpFile"
Write-Host 'Keep secure backups of the private key and password. Do not commit key.properties or share the keystore.'
