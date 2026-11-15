@echo off
rem =====================================================================
rem run_tone_scan.bat - AD9361 single-tone 16x16 delay matrix auto test
rem Usage:   run_tone_scan.bat [-tclargs settle_ms board_tag]
rem          e.g.  run_tone_scan.bat -tclargs 50 314B2601007
rem Requires: board powered + JTAG connected
rem Output:  reports\tone_scan_*\  (256 ILA CSV + tone_matrix.csv + report.html)
rem @author Collus Wang, WorkBuddy-GLM-5.3   2026-11-04
rem =====================================================================
setlocal
rem Repo-relative: this bat lives in scripts/, repo root is one level up.
rem (was: hardcoded PROJ=F:\...\F_STD_TX_1053A02_01_V1.07_delay_tune, which made
rem  the repo run the legacy scripts/firmware from the drifted external copy)
set "VIVADO=D:\Xilinx\Vivado\2019.1\bin\vivado.bat"
set "PYTHONIOENCODING=utf-8"

cd /d %~dp0..
if not exist "%VIVADO%" (
    echo [ERR] vivado.bat not found: %VIVADO%
    exit /b 1
)
where python >nul 2>nul
if errorlevel 1 (
    echo [ERR] python not on PATH
    exit /b 1
)

echo [1/2] hardware sweep + ILA capture, this takes ~15-25 min ...
call "%VIVADO%" -mode batch -source scripts\tone_scan.tcl -log reports\tone_scan.log -journal reports\tone_scan.jou %*
if errorlevel 1 (
    echo [ERR] tone_scan.tcl FAILED, see reports\tone_scan.log
    exit /b 1
)

echo [2/2] offline analysis ...
python scripts\tone_scan_analyze.py
if errorlevel 1 (
    echo [ERR] tone_scan_analyze.py FAILED
    exit /b 1
)
echo [OK] done. Open reports\tone_scan_*\report.html for the report.
exit /b 0
