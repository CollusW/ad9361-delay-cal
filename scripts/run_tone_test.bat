@echo off
rem =====================================================================
rem run_tone_test.bat - single-tone IQ capture + MATLAB time/freq plots
rem Usage:   run_tone_test.bat [delay1 delay2 ...]   (hex, default 94 33)
rem          e.g.  run_tone_test.bat 94 33
rem Requires: board powered + JTAG connected
rem Output:  reports\tone_cap_*\cap_0xXX.csv + time_0xXX.png + freq_0xXX.png
rem @author Collus Wang, WorkBuddy-GLM-5.3   2026-11-04
rem =====================================================================
setlocal
rem Repo-relative: this bat lives in scripts/, repo root is one level up.
rem (was: hardcoded PROJ=F:\...\F_STD_TX_1053A02_01_V1.07_delay_tune, which made
rem  the repo run the legacy scripts/firmware from the drifted external copy)
set "VIVADO=D:\Xilinx\Vivado\2019.1\bin\vivado.bat"
set "MATLAB=D:\Program Files\MATLAB\R2025b\bin\matlab.exe"

cd /d %~dp0..
if not exist "%VIVADO%" (
    echo [ERR] vivado.bat not found: %VIVADO%
    exit /b 1
)
if not exist "%MATLAB%" (
    echo [ERR] matlab.exe not found: %MATLAB%
    exit /b 1
)

set TCLDELAY=94 33
if not "%~1"=="" set TCLDELAY=%*

echo [1/2] hardware IQ capture (Vivado batch) ...
call "%VIVADO%" -mode batch -source scripts\tone_capture.tcl -log reports\tone_cap.log -journal reports\tone_cap.jou -tclargs %TCLDELAY%
if errorlevel 1 (
    echo [ERR] tone_capture.tcl FAILED, see reports\tone_cap.log
    exit /b 1
)

echo [2/2] MATLAB time/freq plots ...
"%MATLAB%" -batch "cd('%~dp0.'); tone_plot"
if errorlevel 1 (
    echo [ERR] tone_plot.m FAILED
    exit /b 1
)
echo [OK] done. See reports\tone_cap_*\time_*.png and freq_*.png
exit /b 0
