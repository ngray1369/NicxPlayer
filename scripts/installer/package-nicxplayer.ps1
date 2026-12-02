<#
NicxPlayer Setup builder. Run it through Package-NicxPlayer-Installer.cmd.

Assembles a self-contained copy of NicxPlayer exactly as the tested development
run loads it (build folder first, then Qt, then the FFmpeg/vcpkg DLLs, plus the
runtime components of C:\veyra-dev\app), checks that it is complete, then
compiles scripts\installer\NicxPlayer.iss with Inno Setup.

Nothing outside <source>\out\installer-work and <source>\out\installer is written.
#>
[CmdletBinding()]
param(
    [string]$Build   = '',   # default: <source>\out\build\nicx
    [string]$AppDir  = 'C:\veyra-dev\app',
    [string]$QtBin   = 'C:\veyra-dev\qt\6.8.3\msvc2022_64\bin',
    [string]$FfBin   = 'C:\veyra-dev\v\installed\x64-windows\bin',
    [string]$WorkDir = ''    # default: <source>\out\installer-work
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 3
$Source = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
# Windows PowerShell 5.1 leaves $PSScriptRoot empty while it evaluates parameter
# defaults, so the in-repo defaults are filled in here.
if (-not $Build)   { $Build   = Join-Path $Source 'out\build\nicx' }
if (-not $WorkDir) { $WorkDir = Join-Path $Source 'out\installer-work' }
$Stage  = Join-Path $WorkDir 'stage'
$Output = Join-Path $Source 'out\installer'
$Marker = 'nicxplayer-installation.txt'
$problems = [System.Collections.Generic.List[string]]::new()
$warnings = [System.Collections.Generic.List[string]]::new()

function Invoke-Logged($log, [scriptblock]$command) {
    $saved = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try { & $command *> $log; return $LASTEXITCODE } finally { $ErrorActionPreference = $saved }
}
function Step($text) { Write-Host "[nicx-setup] $text" -ForegroundColor Cyan }
function Fail($text) { throw "[nicx-setup] $text" }

# Robocopy returns 0-7 on success.
function Copy-Tree($from, $to, [string[]]$extra = @()) {
    & robocopy $from $to /E /XJ /NFL /NDL /NJH /NJS /NP /R:1 /W:1 @extra | Out-Null
    if ($LASTEXITCODE -ge 8) { Fail "Copy failed ($LASTEXITCODE): $from -> $to" }
}
function Copy-Dlls($from, [switch]$OnlyMissing) {
    foreach ($dll in Get-ChildItem -LiteralPath $from -Filter *.dll -File) {
        $target = Join-Path $Stage $dll.Name
        if ($OnlyMissing -and (Test-Path -LiteralPath $target)) { continue }
        Copy-Item -LiteralPath $dll.FullName -Destination $target -Force
    }
}

# ---------------------------------------------------------------- inputs
Step 'Checking inputs'
$exe = Join-Path $Build 'veyra_qml_ui.exe'
if (-not (Test-Path -LiteralPath $exe)) { Fail "No build found at $exe. Run Build-and-Run-NicxPlayer.cmd first." }
foreach ($p in $QtBin, $FfBin, $AppDir) { if (-not (Test-Path -LiteralPath $p)) { Fail "Missing folder: $p" } }
if (Get-Process -Name veyra_qml_ui -ErrorAction SilentlyContinue) { Fail 'NicxPlayer is running. Close it and run this again.' }
$newest = Get-ChildItem -LiteralPath (Join-Path $Source 'src'), (Join-Path $Source 'qml'), (Join-Path $Source 'include') -Recurse -File |
    Sort-Object LastWriteTime -Descending | Select-Object -First 1
if ($newest.LastWriteTime -gt (Get-Item -LiteralPath $exe).LastWriteTime) {
    $warnings.Add("Source file $($newest.Name) is newer than the build. Run Build-and-Run-NicxPlayer.cmd first if you want that change in the installer.")
}

$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
$vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (-not $vs) { Fail 'Visual Studio C++ tools not found (needed for dumpbin and the VC++ runtime DLLs).' }
$dumpbin = Get-ChildItem -Path (Join-Path $vs 'VC\Tools\MSVC\*\bin\Hostx64\x64\dumpbin.exe') | Sort-Object FullName | Select-Object -Last 1
$crt = Get-ChildItem -Path (Join-Path $vs 'VC\Redist\MSVC\*\x64\Microsoft.VC143.CRT') -Directory | Sort-Object FullName | Select-Object -Last 1
if (-not $dumpbin) { Fail 'dumpbin.exe not found in Visual Studio.' }

$iscc = @(
    (Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe'),
    (Join-Path $env:ProgramFiles 'Inno Setup 6\ISCC.exe'),
    (Join-Path $env:LOCALAPPDATA 'Programs\Inno Setup 6\ISCC.exe')
) | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if (-not $iscc) { Fail 'Inno Setup 6 is not installed. Install it with:  winget install --id JRSoftware.InnoSetup -e   then run this again.' }

# The tested app folder may be flat (veyra_qml_ui.exe at its root) or a Veyra
# installation (versions\<current>\...). Use whichever holds the program files.
$appBase = $AppDir
if (-not (Test-Path -LiteralPath (Join-Path $AppDir 'veyra_qml_ui.exe'))) {
    $state = Join-Path $AppDir 'current-version.txt'
    if (-not (Test-Path -LiteralPath $state)) { Fail "$AppDir is neither a flat app folder nor a Veyra installation." }
    $current = (Get-Content -LiteralPath $state -TotalCount 1).Trim()
    $appBase = Join-Path $AppDir "versions\$current"
    if (-not (Test-Path -LiteralPath (Join-Path $appBase 'veyra_qml_ui.exe'))) { Fail "Cannot find the app files of $AppDir." }
}

$version = ([regex]::Match((Get-Content -LiteralPath (Join-Path $Source 'CMakeLists.txt') -Raw), 'project\(veyra VERSION (\d+\.\d+\.\d+)')).Groups[1].Value
if (-not $version) { Fail 'Cannot read the version from CMakeLists.txt.' }

# ---------------------------------------------------------------- stage
Step "Staging NicxPlayer $version in $Stage"
New-Item -ItemType Directory -Force -Path $WorkDir, $Output | Out-Null
if (Test-Path -LiteralPath $Stage) {
    if (-not (Test-Path -LiteralPath (Join-Path $Stage $Marker))) { Fail "$Stage exists but was not made by this script; remove it yourself." }
    Remove-Item -LiteralPath $Stage -Recurse -Force
}
New-Item -ItemType Directory -Path $Stage | Out-Null

# Never package personal data, logs, caches or the Veyra updater/launcher state.
$excludeDirs  = @('logs', 'captures', 'versions', '.veyra-update', 'qml-tests', '__pycache__')
$excludeFiles = @('*.pdb', '*.ilk', '*.lib', '*.exp', '*.log', '*.dmp', '.veyra-running.lock', 'current-version.txt*',
                  'portable-package.txt', 'veyra-installation.txt', 'portable-update-trust.json', 'package-manifest.json',
                  'Veyra.exe', 'veyra_portable_update_worker.exe', 'trophies.ini', 'map-popup.ini')

# 1. Lowest priority: the previously working app (runtime components, media, licenses).
Copy-Tree $appBase $Stage (@('/XD') + $excludeDirs + @((Join-Path $appBase 'runtime_local'), (Join-Path $appBase 'runtime')) + @('/XF') + $excludeFiles)
foreach ($folder in 'runtime', 'runtime_local') {
    $from = Join-Path $AppDir $folder
    if (-not (Test-Path -LiteralPath $from)) { $from = Join-Path $appBase $folder }
    if (Test-Path -LiteralPath $from) {
        # runtime_local also holds each copy's settings (user-data*); leave those behind.
        $skip = Get-ChildItem -LiteralPath $from -Directory | Where-Object { $_.Name -like 'user-data*' -or $_.Name -eq 'logs' } |
            ForEach-Object { $_.FullName }
        Copy-Tree $from (Join-Path $Stage $folder) (@('/XD') + $excludeDirs + @($skip) + @('/XF') + $excludeFiles)
    }
}
# 2. FFmpeg and vcpkg DLLs (on PATH during the development run).
Copy-Dlls $FfBin
# 3. Qt, deployed for this exact executable (includes the TLS plugin the PlayStation sign-in needs).
Copy-Item -LiteralPath $exe -Destination $Stage -Force
$env:PATH = "$QtBin;$env:PATH"
$deployLog = Join-Path $WorkDir 'windeployqt.log'
$code = Invoke-Logged $deployLog { & (Join-Path $QtBin 'windeployqt.exe') --release --qmldir (Join-Path $Source 'qml') --no-compiler-runtime `
    --no-translations --no-opengl-sw --skip-plugin-types qmltooling,generic (Join-Path $Stage 'veyra_qml_ui.exe') }
if ($code -ne 0) { Fail "windeployqt failed; see $deployLog" }
Set-Content -LiteralPath (Join-Path $Stage 'qt.conf') -Encoding ascii -Value "[Paths]`r`nPrefix=.`r`nPlugins=.`r`nQmlImports=qml`r`nTranslations=translations"
# 4. Highest priority: this build's own outputs.
Copy-Dlls $Build
foreach ($folder in 'qml', 'shaders', 'virtualcam') {
    $from = Join-Path $Build $folder
    if (Test-Path -LiteralPath $from) { Copy-Tree $from (Join-Path $Stage $folder) (@('/XD', 'qml-tests', '/XF') + $excludeFiles) }
}
# 5. VC++ runtime beside the program, so users do not need the redistributable.
if ($crt) { Copy-Dlls $crt.FullName } else { $warnings.Add('VC++ runtime folder not found in Visual Studio; relying on the copies from the app folder.') }
# 6. Notices and the install marker.
New-Item -ItemType Directory -Force -Path (Join-Path $Stage 'licenses') | Out-Null
Copy-Tree (Join-Path $Source 'licenses') (Join-Path $Stage 'licenses')
foreach ($f in 'LICENSE', 'THIRD_PARTY_NOTICES.md') { Copy-Item -LiteralPath (Join-Path $Source $f) -Destination $Stage -Force }
Set-Content -LiteralPath (Join-Path $Stage $Marker) -Encoding ascii -NoNewline -Value 'NicxPlayer.Win64'

# Qt prefers its OpenSSL TLS plugin; without OpenSSL beside it, drop that plugin so
# HTTPS uses the Windows (Schannel) one instead of failing to load.
$openssl = Join-Path $Stage 'tls\qopensslbackend.dll'
if ((Test-Path -LiteralPath $openssl) -and -not (Test-Path -LiteralPath (Join-Path $Stage 'libssl-3-x64.dll'))) {
    Remove-Item -LiteralPath $openssl -Force
    $warnings.Add('OpenSSL is not in the package, so HTTPS uses the Windows TLS plugin (fine for PlayStation sign-in).')
}

# ---------------------------------------------------------------- checks
Step 'Checking the staged app'
$required = @{
    'veyra_qml_ui.exe'               = 'the program'
    'qt.conf'                        = 'Qt paths'
    'platforms\qwindows.dll'         = 'the Qt window plugin'
    'Qt6Network.dll'                 = 'network access (PlayStation sign-in)'
    'qml\Veyra\Main.qml'             = 'the interface'
    'qml\Veyra\TrophiesPage.qml'     = 'the Trophies page'
    'vcruntime140.dll'               = 'the VC++ runtime'
    'msvcp140.dll'                   = 'the VC++ runtime'
}
foreach ($item in $required.GetEnumerator()) {
    if (-not (Test-Path -LiteralPath (Join-Path $Stage $item.Key))) { $problems.Add("Missing $($item.Key) ($($item.Value)).") }
}
if (-not (Get-ChildItem -LiteralPath (Join-Path $Stage 'tls') -Filter 'qschannelbackend.dll' -ErrorAction SilentlyContinue)) {
    $problems.Add('Missing tls\qschannelbackend.dll: HTTPS would not work, so PlayStation sign-in and trophies would fail.')
}
if (-not (Get-ChildItem -LiteralPath (Join-Path $Stage 'shaders') -Recurse -Filter *.dxil -ErrorAction SilentlyContinue)) {
    $problems.Add('No shaders (*.dxil) staged.')
}
# Map Genie sign-in happens inside the app only when the WebView2 loader is compiled in.
$bytes = [IO.File]::ReadAllBytes((Join-Path $Stage 'veyra_qml_ui.exe'))
$hasWebView2 = ([Text.Encoding]::Unicode.GetString($bytes).Contains('EmbeddedBrowserWebView')) -or
               ([Text.Encoding]::ASCII.GetString($bytes).Contains('EmbeddedBrowserWebView'))
if (-not $hasWebView2) {
    $problems.Add('This build has no WebView2 support, so the map and Map Genie sign-in would open in the web browser. Set VEYRA_WEBVIEW2_ROOT to the vcpkg webview2 (x64-windows-static) install and rebuild.')
}

# Every DLL the program and its Qt plugins need must ship with it or be part of Windows.
$system = [Environment]::SystemDirectory
function Get-Imports($file) {
    $text = & $dumpbin.FullName /nologo /dependents $file
    $imports = @(); $inNormal = $false
    foreach ($line in $text) {
        if ($line -match 'Image has the following dependencies') { $inNormal = $true; continue }
        if ($line -match 'delay load dependencies|Summary') { $inNormal = $false; continue }
        if ($inNormal -and $line -match '^\s+(\S+\.dll)\s*$') { $imports += $Matches[1] }
    }
    $imports
}
$queue = [System.Collections.Generic.Queue[string]]::new()
$seen = @{}
$roots = @(Join-Path $Stage 'veyra_qml_ui.exe') +
         @(Get-ChildItem -LiteralPath (Join-Path $Stage 'platforms'), (Join-Path $Stage 'tls') -Filter *.dll -ErrorAction SilentlyContinue | ForEach-Object FullName) +
         @(Get-ChildItem -LiteralPath (Join-Path $Stage 'qml') -Recurse -Filter *.dll -ErrorAction SilentlyContinue | ForEach-Object FullName)
foreach ($r in $roots) { $queue.Enqueue($r) }
while ($queue.Count) {
    $file = $queue.Dequeue()
    if ($seen.ContainsKey($file.ToLowerInvariant())) { continue }
    $seen[$file.ToLowerInvariant()] = $true
    foreach ($dll in Get-Imports $file) {
        if ($dll -match '^(api|ext)-ms-') { continue }
        $local = Join-Path $Stage $dll
        $beside = Join-Path (Split-Path $file) $dll
        if (Test-Path -LiteralPath $local) { $queue.Enqueue($local) }
        elseif (Test-Path -LiteralPath $beside) { $queue.Enqueue($beside) }
        elseif (-not (Test-Path -LiteralPath (Join-Path $system $dll))) {
            $problems.Add("$dll is needed by $(Split-Path $file -Leaf) but is not in the package or in Windows.")
        }
    }
}
Step "Checked $($seen.Count) program files and their dependencies"

$size = (Get-ChildItem -LiteralPath $Stage -Recurse -File | Measure-Object Length -Sum).Sum
Step ('Staged {0:N0} files, {1:N1} GB' -f (Get-ChildItem -LiteralPath $Stage -Recurse -File).Count, ($size / 1GB))
foreach ($w in $warnings) { Write-Host "[nicx-setup] WARNING: $w" -ForegroundColor Yellow }
if ($problems.Count) {
    foreach ($p in $problems | Select-Object -Unique) { Write-Host "[nicx-setup] PROBLEM: $p" -ForegroundColor Red }
    Fail 'The package is not complete; no installer was made.'
}

# ---------------------------------------------------------------- WebView2 bootstrapper
$bootstrapper = Join-Path $WorkDir 'MicrosoftEdgeWebview2Setup.exe'
if (-not (Test-Path -LiteralPath $bootstrapper)) {
    Step 'Downloading the Microsoft Edge WebView2 bootstrapper'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Invoke-WebRequest -Uri 'https://go.microsoft.com/fwlink/p/?LinkId=2124703' -OutFile $bootstrapper -UseBasicParsing
}
$signature = Get-AuthenticodeSignature -LiteralPath $bootstrapper
if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch 'O=Microsoft Corporation') {
    Remove-Item -LiteralPath $bootstrapper -Force
    Fail 'The WebView2 bootstrapper is not validly signed by Microsoft; deleted it. Run this again.'
}

# ---------------------------------------------------------------- compile
Step 'Compiling the installer (this takes a few minutes)'
$isccLog = Join-Path $WorkDir 'iscc.log'
$code = Invoke-Logged $isccLog { & $iscc /Qp "/DStageDir=$Stage" "/DAppVersion=$version" "/DOutputDir=$Output" `
    "/DAppIcon=$(Join-Path $Source 'assets\nicx.ico')" "/DWebView2Bootstrapper=$bootstrapper" `
    (Join-Path $Source 'scripts\installer\NicxPlayer.iss') }
if ($code -ne 0) { Fail "Inno Setup failed; see $isccLog" }
$setup = Join-Path $Output "NicxPlayer-$version-win64-setup.exe"
if (-not (Test-Path -LiteralPath $setup)) { Fail "Inno Setup finished but $setup is missing; see $isccLog" }
Step ('Done: {0} ({1:N0} MB)' -f $setup, ((Get-Item -LiteralPath $setup).Length / 1MB))
