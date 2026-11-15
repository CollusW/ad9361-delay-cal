@echo off
rem ==========================================================================
rem make_ht_package.bat [board] -- Build the deliverable test package for testers
rem   board = board profile name (boards\<board>.cfg), default 133
rem Output: <proj>\00_Output\ht_test_package_<BOARD_ID>\
rem   run_ht_test.bat + tcl\ + boards\ + firmware\ + docs\ + results\ + manifest.txt
rem Run this on the DEV machine after S2 validation passes.
rem NOTE: keep ASCII-only. Chinese doc filenames are copied via wildcard.
rem Author: Collus Wang, WorkBuddy-JunHeng
rem ==========================================================================
setlocal enabledelayedexpansion
set "PROJ=%~dp0.."

rem ---- board profile: optional arg, default 133 (HT framework on 133) ---------
set "BOARD=%~1"
if "%BOARD%"=="" set "BOARD=133"
set "CFG=%~dp0..\boards\%BOARD%.cfg"
if not exist "%CFG%" (
    echo [ERR] board config not found: %CFG%
    goto :err
)
set "TOP_NAME="
set "FIRMWARE_GLOB="
set "FIRMWARE_LTX_FALLBACK="
set "BOARD_ID="
set "BOARD_DESC="
for /f "usebackq eol=# tokens=1,* delims== " %%a in ("%CFG%") do (
    if /i "%%a"=="TOP_NAME" set "TOP_NAME=%%b"
    if /i "%%a"=="FIRMWARE_GLOB" set "FIRMWARE_GLOB=%%b"
    if /i "%%a"=="FIRMWARE_LTX_FALLBACK" set "FIRMWARE_LTX_FALLBACK=%%b"
    if /i "%%a"=="BOARD_ID" set "BOARD_ID=%%b"
    if /i "%%a"=="BOARD_DESC" set "BOARD_DESC=%%b"
)
if not defined BOARD_ID set "BOARD_ID=%BOARD%"
echo [cfg] BOARD=%BOARD% BOARD_ID=%BOARD_ID% TOP_NAME=%TOP_NAME% GLOB=%FIRMWARE_GLOB%

rem ---- fresh package dir -------------------------------------------------------
set "PKG=%PROJ%\00_Output\ht_test_package_%BOARD_ID%"
if exist "%PKG%" rmdir /s /q "%PKG%"
mkdir "%PKG%\tcl" "%PKG%\boards" "%PKG%\firmware" "%PKG%\docs" "%PKG%\results"

rem ---- tcl scripts (5 modules + board cfg loader, siblings as ht_session expects)
for %%f in (ht_session.tcl ht_hw_setup.tcl ht_temp_read.tcl ht_scan_core.tcl ad9361_spi.tcl boards_load.tcl) do (
    copy /y "%~dp0%%f" "%PKG%\tcl\%%f" >nul || goto :err
)
copy /y "%CFG%" "%PKG%\boards\%BOARD%.cfg" >nul || goto :err

rem ---- strip comments from packaged tcl: Vivado batch echoes source lines to
rem      the console (journal style), so any non-ASCII comment garbles in cmd.
rem      Package scripts must be pure ASCII; dev scripts keep full comments. ---
python "%~dp0strip_tcl_ascii.py" "%PKG%\tcl" || goto :err

rem ---- one-key entry bat ---------------------------------------------------------
copy /y "%~dp0run_ht_test.bat" "%PKG%\run_ht_test.bat" >nul || goto :err

rem ---- firmware: newest bit matching FIRMWARE_GLOB (topdir/implglob/bitname) ----
rem      FIRMWARE_GLOB = cal_top.runs/impl_*/cal_top.bit (3 slash-separated parts)
for /f "tokens=1,2,3 delims=/" %%a in ("%FIRMWARE_GLOB%") do (
    set "RUNDIR=%%a"
    set "IMPLPAT=%%b"
    set "BITNAME=%%c"
)
set "BITFULL="
set "TNEW=0"
for /d %%d in ("%PROJ%\%RUNDIR%\%IMPLPAT%") do (
    if exist "%%d\%BITNAME%" (
        for %%f in ("%%d\%BITNAME%") do (
            if %%~tf GTR !TNEW! (
                set "TNEW=%%~tf"
                set "BITFULL=%%~ff"
            )
        )
    )
)
if not defined BITFULL (
    echo [ERR] %BITNAME% not found under %RUNDIR%\%IMPLPAT%
    goto :err
)
echo [INFO] bit: !BITFULL!
copy /y "!BITFULL!" "%PKG%\firmware\%TOP_NAME%.bit" >nul || goto :err
if exist "!BITFULL:~0,-4!.ltx" (
    copy /y "!BITFULL:~0,-4!.ltx" "%PKG%\firmware\%TOP_NAME%.ltx" >nul
) else if defined FIRMWARE_LTX_FALLBACK (
    copy /y "%PROJ%\%FIRMWARE_LTX_FALLBACK%" "%PKG%\firmware\%TOP_NAME%.ltx" >nul
)

rem ---- docs (wildcard copy, avoids non-ASCII filename inside this bat) -----------
copy /y "%PROJ%\docs\*.md" "%PKG%\docs\" >nul || goto :err

rem ---- manifest: board + bit timestamp + md5 --------------------------------------
set "MAN=%PKG%\manifest.txt"
> "%MAN%" echo ht_test_package manifest
>>"%MAN%" echo board: %BOARD_ID% - %BOARD_DESC%
>>"%MAN%" echo board_cfg: boards\%BOARD%.cfg
>>"%MAN%" echo created: %date% %time%
for %%f in ("%PKG%\firmware\%TOP_NAME%.bit") do >>"%MAN%" echo bit_mtime: %%~tf
certutil -hashfile "%PKG%\firmware\%TOP_NAME%.bit" MD5 | findstr /r "^[0-9a-f][0-9a-f]*$" >> "%MAN%"
for %%f in ("%PKG%\tcl\*.tcl") do >>"%MAN%" echo tcl: %%~nxf
>>"%MAN%" echo note: results dir is empty on delivery, filled by tester runs

echo.
echo [OK] package built: %PKG%
dir /b "%PKG%"
exit /b 0

:err
echo [ERR] package build failed.
exit /b 1
