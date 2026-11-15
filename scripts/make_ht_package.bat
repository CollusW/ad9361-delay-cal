@echo off
rem ==========================================================================
rem make_ht_package.bat -- Build the deliverable test package for testers
rem Output: <proj>\00_Output\ht_test_package_v1\
rem   run_ht_test.bat + tcl\ + firmware\ + docs\ + results\ + manifest.txt
rem Run this on the DEV machine after S2 validation passes.
rem NOTE: keep ASCII-only. Chinese doc filenames are copied via wildcard.
rem Author: Collus Wang, WorkBuddy-JunHeng
rem ==========================================================================
setlocal enabledelayedexpansion
set "PROJ=%~dp0.."
set "PKG=%PROJ%\00_Output\ht_test_package_v1"

rem ---- fresh package dir -------------------------------------------------------
if exist "%PKG%" rmdir /s /q "%PKG%"
mkdir "%PKG%\tcl" "%PKG%\firmware" "%PKG%\docs" "%PKG%\results"

rem ---- tcl scripts (5 modules, siblings as ht_session expects) -----------------
for %%f in (ht_session.tcl ht_hw_setup.tcl ht_temp_read.tcl ht_scan_core.tcl ad9361_spi.tcl) do (
    copy /y "%~dp0%%f" "%PKG%\tcl\%%f" >nul || goto :err
)

rem ---- strip comments from packaged tcl: Vivado batch echoes source lines to
rem      the console (journal style), so any non-ASCII comment garbles in cmd.
rem      Package scripts must be pure ASCII; dev scripts keep full comments. ---
python "%~dp0strip_tcl_ascii.py" "%PKG%\tcl" || goto :err

rem ---- one-key entry bat ---------------------------------------------------------
copy /y "%~dp0run_ht_test.bat" "%PKG%\run_ht_test.bat" >nul || goto :err

rem ---- firmware: newest cal_top.bit under cal_top.runs\impl_* --------------------
set "BITFULL="
set "TNEW=0"
for /d %%d in ("%PROJ%\cal_top.runs\impl_*") do (
    if exist "%%d\cal_top.bit" (
        for %%f in ("%%d\cal_top.bit") do (
            if %%~tf GTR !TNEW! (
                set "TNEW=%%~tf"
                set "BITFULL=%%~ff"
            )
        )
    )
)
if not defined BITFULL (
    echo [ERR] cal_top.bit not found under cal_top.runs\impl_*
    goto :err
)
echo [INFO] bit: !BITFULL!
copy /y "!BITFULL!" "%PKG%\firmware\cal_top.bit" >nul || goto :err
if exist "!BITFULL:~0,-4!.ltx" (
    copy /y "!BITFULL:~0,-4!.ltx" "%PKG%\firmware\cal_top.ltx" >nul
) else (
    copy /y "%PROJ%\cal_top.ltx" "%PKG%\firmware\cal_top.ltx" >nul
)

rem ---- docs (wildcard copy, avoids non-ASCII filename inside this bat) -----------
copy /y "%PROJ%\docs\*.md" "%PKG%\docs\" >nul || goto :err

rem ---- manifest: bit timestamp + md5 ----------------------------------------------
set "MAN=%PKG%\manifest.txt"
> "%MAN%" echo ht_test_package manifest
>>"%MAN%" echo created: %date% %time%
for %%f in ("%PKG%\firmware\cal_top.bit") do >>"%MAN%" echo bit_mtime: %%~tf
certutil -hashfile "%PKG%\firmware\cal_top.bit" MD5 | findstr /r "^[0-9a-f][0-9a-f]*$" >> "%MAN%"
for %%f in ("%PKG%\tcl\*.tcl") do >>"%MAN%" echo tcl: %%~nxf
>>"%MAN%" echo note: results dir is empty on delivery, filled by tester runs

echo.
echo [OK] package built: %PKG%
dir /b "%PKG%"
exit /b 0

:err
echo [ERR] package build failed.
exit /b 1
