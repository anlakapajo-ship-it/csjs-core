#Requires -Version 5.1
<#
Starts the native Xash3D FWGS Counter-Strike 1.6 client built by
scripts\build-native.ps1. Game data is read from your Steam installation
through -rodir, so nothing is copied and Steam files are never modified.

Modes:
  menu   open the main menu (default)
  play   start a local game on -Map (default de_dust2)
  join   join -Address (default 127.0.0.1:27015, the `make server-run` server)

Examples:
  scripts\run-native.ps1 -SteamHalfLife "C:\Program Files (x86)\Steam\steamapps\common\Half-Life" -Mode play -Map de_dust2
  scripts\run-native.ps1 -SteamHalfLife "D:\Steam\steamapps\common\Half-Life" -Mode join -Address 192.168.1.20:27015

-SteamHalfLife can also come from the STEAM_HALF_LIFE environment variable.
#>
[CmdletBinding()]
param(
    [string]$SteamHalfLife = $env:STEAM_HALF_LIFE,

    [ValidateSet('menu', 'play', 'join')]
    [string]$Mode = 'menu',

    [string]$Map = 'de_dust2',

    [string]$Address = '127.0.0.1:27015',

    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$ExtraArgs = @()
)

$ErrorActionPreference = 'Stop'

function Fail([string]$Message) {
    throw "error: $Message"
}

$ProjectRoot = Split-Path -Parent $PSScriptRoot
$Out = if ($env:CSJS_NATIVE_DIR) { $env:CSJS_NATIVE_DIR } else { Join-Path $ProjectRoot 'game\dist\native' }

if ([string]::IsNullOrWhiteSpace($SteamHalfLife)) {
    Fail 'pass -SteamHalfLife (the Half-Life directory containing valve and cstrike) or set STEAM_HALF_LIFE.'
}
$SteamHalfLife = (Resolve-Path -LiteralPath $SteamHalfLife).Path
if (-not (Test-Path -LiteralPath (Join-Path $SteamHalfLife 'valve\gfx.wad'))) {
    Fail "$SteamHalfLife\valve\gfx.wad not found; this is not a Half-Life installation."
}
if (-not (Test-Path -LiteralPath (Join-Path $SteamHalfLife 'cstrike\liblist.gam'))) {
    Fail "$SteamHalfLife\cstrike\liblist.gam not found; Counter-Strike 1.6 is missing from that installation."
}
$Launcher = Join-Path $Out 'xash3d.exe'
if (-not (Test-Path -LiteralPath $Launcher)) {
    Fail "no native build found at $Out; run scripts\build-native.ps1 first."
}

$engineArgs = @('-game', 'cstrike', '-rodir', $SteamHalfLife)

switch ($Mode) {
    'play' {
        if ($Map -notmatch '^[a-z0-9_-]+$') {
            Fail 'map name must use lowercase letters, numbers, hyphens or underscores.'
        }
        if (-not (Test-Path -LiteralPath (Join-Path $SteamHalfLife "cstrike\maps\$Map.bsp"))) {
            Fail "map $Map.bsp not found in $SteamHalfLife\cstrike\maps."
        }
        $gameLib = Get-ChildItem -Path (Join-Path $Out 'cstrike\dlls\cs*.dll') -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $gameLib) {
            Fail "no game library in $Out\cstrike\dlls; rebuild with scripts\build-native.ps1."
        }
        $engineArgs += @('-dll', $gameLib.FullName, '+maxplayers', '16', '+map', $Map)
    }
    'join' {
        if ($Address -notmatch '^[A-Za-z0-9.:_-]+$') {
            Fail 'unexpected characters in the server address.'
        }
        $engineArgs += @('+connect', $Address)
    }
}

Set-Location -LiteralPath $Out
& $Launcher @engineArgs @ExtraArgs
exit $LASTEXITCODE
