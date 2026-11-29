@echo off
setlocal EnableExtensions
cd /d "%~dp0"

rem Finds your Steam Half-Life folder (the one with "valve" and "cstrike"),
rem remembers it in steam-path.txt, and starts the game from the Steam files
rem without copying or changing them.

set "HL=%STEAM_HALF_LIFE%"
if defined HL goto check
if exist "%~dp0steam-path.txt" set /p HL=<"%~dp0steam-path.txt"
if defined HL goto check
set "HL=C:\Program Files (x86)\Steam\steamapps\common\Half-Life"
if exist "%HL%\valve\gfx.wad" goto check
set "HL="
echo.
echo Could not find your Half-Life folder automatically.
echo Paste its full path, the folder that contains "valve" and "cstrike", then press Enter.
set /p "HL=Path: "
set "HL=%HL:"=%"

:check
if not exist "%HL%\valve\gfx.wad" goto bad
if not exist "%HL%\cstrike\liblist.gam" goto bad
>"%~dp0steam-path.txt" echo %HL%

set "GAMEDLL="
for %%f in ("%~dp0cstrike\dlls\cs*.dll") do set "GAMEDLL=%%~ff"
if not defined GAMEDLL goto nodll

start "" "%~dp0xash3d.exe" -game cstrike -rodir "%HL%" -dll "%GAMEDLL%" %*
exit /b 0

:bad
echo.
echo That folder does not look like Counter-Strike 1.6 from Steam.
echo It must contain valve\gfx.wad and cstrike\liblist.gam.
echo Fix the path or delete steam-path.txt and try again.
pause
exit /b 1

:nodll
echo.
echo The game library is missing from cstrike\dlls, so this build is incomplete.
pause
exit /b 1
