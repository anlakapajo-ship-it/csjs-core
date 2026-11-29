#Requires -Version 5.1
<#
Builds the native (non-browser) Xash3D FWGS client, the Counter-Strike 1.6
client/menu libraries and the ReGameDLL_CS game library for Windows, 32-bit,
which is what Steam Counter-Strike 1.6 data and the bundled engine expect.

Run it from the "x86 Native Tools Command Prompt for VS" (start powershell from
there), so MSVC targets x86. Requirements: Visual Studio with the C++ workload,
Python 3, CMake, and the SDL2 development package for Visual Studio
("SDL2-devel-2.x.y-VC.zip" from libsdl.org, extracted somewhere).

Output: game\dist\native (already ignored by git)

Example:
  powershell -ExecutionPolicy Bypass -File scripts\build-native.ps1 -Sdl2Path C:\libs\SDL2-2.30.0
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$Sdl2Path,

    # ON also builds YaPB and downloads its graphs (needs network access).
    [ValidateSet('ON', 'OFF')]
    [string]$Bots = 'OFF'
)

$ErrorActionPreference = 'Stop'

function Fail([string]$Message) {
    throw "error: $Message"
}

function Invoke-Native([string]$Executable, [string[]]$Arguments) {
    & $Executable @Arguments
    if ($LASTEXITCODE -ne 0) {
        Fail "$Executable exited with code $LASTEXITCODE"
    }
}

$ProjectRoot = Split-Path -Parent $PSScriptRoot
$EngineSrc = Join-Path $ProjectRoot 'game\engine'
$Cs16Src = Join-Path $ProjectRoot 'game\cs16-client'
$Dist = Join-Path $ProjectRoot 'game\dist'
$Out = Join-Path $Dist 'native'
$Build = Join-Path $Dist 'native-build'
$Jobs = [Environment]::ProcessorCount

foreach ($tool in 'python', 'cmake', 'cl') {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) {
        Fail "missing tool: $tool. Start PowerShell from the 'x86 Native Tools Command Prompt for VS' and make sure Python and CMake are on PATH."
    }
}

$clBanner = (cmd /c 'cl 2>&1' | Out-String)
if ($clBanner -notmatch 'for x86') {
    Fail "MSVC is not targeting x86. Open the 'x86 Native Tools Command Prompt for VS' and run powershell from there."
}

$Sdl2Path = (Resolve-Path -LiteralPath $Sdl2Path).Path
foreach ($required in 'include\SDL.h', 'lib\x86\SDL2.lib', 'lib\x86\SDL2.dll') {
    if (-not (Test-Path -LiteralPath (Join-Path $Sdl2Path $required))) {
        Fail "$required not found under $Sdl2Path. Point -Sdl2Path at the extracted SDL2 development package for Visual Studio."
    }
}

if (Test-Path -LiteralPath $Out) {
    Remove-Item -LiteralPath $Out -Recurse -Force
}
New-Item -ItemType Directory -Force -Path $Out, $Build | Out-Null

Write-Host '== Xash3D FWGS engine (client, 32-bit) =='
Push-Location $EngineSrc
try {
    Invoke-Native 'python' @('waf', 'configure', '-T', 'release', "--sdl2=$Sdl2Path", "--out=$(Join-Path $Build 'engine')")
    Invoke-Native 'python' @('waf', 'build', '-j', "$Jobs")
    Invoke-Native 'python' @('waf', 'install', "--destdir=$Out")
}
finally {
    Pop-Location
}

if (-not (Test-Path -LiteralPath (Join-Path $Out 'SDL2.dll'))) {
    Copy-Item -LiteralPath (Join-Path $Sdl2Path 'lib\x86\SDL2.dll') -Destination $Out
}

Write-Host '== Counter-Strike 1.6 client, menu and game library (32-bit) =='
$Cs16Build = Join-Path $Build 'cs16'
# Ninja with cl under the x86 environment is what the upstream CI uses; without
# Ninja, the Visual Studio generator targeting Win32 does the same job.
if (Get-Command ninja -ErrorAction SilentlyContinue) {
    $generatorArgs = @('-G', 'Ninja', '-DCMAKE_C_COMPILER=cl', '-DCMAKE_CXX_COMPILER=cl', '-DCMAKE_BUILD_TYPE=Release')
}
else {
    $generatorArgs = @('-A', 'Win32')
}
Invoke-Native 'cmake' (@('-S', $Cs16Src, '-B', $Cs16Build) + $generatorArgs + @(
    '-DBUILD_CLIENT=ON', '-DBUILD_MAINUI=ON', '-DBUILD_SERVER=ON', "-DBUILD_BOTS=$Bots"
))
Invoke-Native 'cmake' @('--build', $Cs16Build, '--config', 'Release', '--parallel', "$Jobs")
Invoke-Native 'cmake' @('--install', $Cs16Build, '--config', 'Release', '--prefix', $Out)

Write-Host '== Checking the result =='
$missing = @()
foreach ($file in 'xash3d.exe', 'xash.dll', 'filesystem_stdio.dll', 'SDL2.dll') {
    if (-not (Test-Path -LiteralPath (Join-Path $Out $file))) {
        $missing += $file
    }
}
if (-not (Get-ChildItem -Path (Join-Path $Out 'ref_gl*.dll') -ErrorAction SilentlyContinue)) {
    $missing += 'ref_gl*.dll (renderer)'
}
if (-not (Get-ChildItem -Path (Join-Path $Out 'cstrike\cl_dlls\*.dll') -ErrorAction SilentlyContinue)) {
    $missing += 'cstrike\cl_dlls\*.dll (client library)'
}
if (-not (Get-ChildItem -Path (Join-Path $Out 'cstrike\dlls\cs*.dll') -ErrorAction SilentlyContinue)) {
    $missing += 'cstrike\dlls\cs*.dll (game library)'
}

if ($missing.Count -gt 0) {
    Write-Host 'Installed files, for comparison:'
    Get-ChildItem -LiteralPath $Out -Recurse -File | ForEach-Object { $_.FullName.Substring($Out.Length + 1) }
    Fail "the build finished but these expected files are missing: $($missing -join ', '). scripts\run-native.ps1 needs them; compare against the list above."
}

Write-Host "Native build ready in $Out"
Write-Host 'Next: powershell -ExecutionPolicy Bypass -File scripts\run-native.ps1 -SteamHalfLife "C:\Program Files (x86)\Steam\steamapps\common\Half-Life"'
