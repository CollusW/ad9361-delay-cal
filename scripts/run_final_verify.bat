@echo off
rem run_final_verify.bat [rx_best] [tx_best] [soak_s] [only_chip]
rem final acceptance: recommended point soak + fixed PASS/FAIL control points
rem board: env var BOARD (default 314), profile boards/<BOARD>.cfg
rem @author Collus Wang, WorkBuddy-JunHeng   2026-11-12
rem @remark 2026-12-07 Pass through per-chip arguments: Collus Wang, TRAE-Kimi-K3.1-Pro
cd /d %~dp0..
if not exist reports mkdir reports

rem ---- board selection --------------------------------------------------------
if "%BOARD%"=="" set BOARD=314
if not exist "%~dp0..\boards\%BOARD%.cfg" (
    echo [ERR] board config not found: boards\%BOARD%.cfg
    exit /b 1
)
set "BOARD_ID="
for /f "eol=# tokens=1,* delims== " %%a in (%~dp0..\boards\%BOARD%.cfg) do if /i "%%a"=="BOARD_ID" set "BOARD_ID=%%b"
echo [cfg] BOARD=%BOARD% BOARD_ID=%BOARD_ID%

rem ---- resolve vivado.bat: XILINX_VIVADO first, then hardcoded fallback -------
set "VIV="
if defined XILINX_VIVADO if exist "%XILINX_VIVADO%\bin\vivado.bat" set "VIV=%XILINX_VIVADO%\bin\vivado.bat"
if not defined VIV if exist "D:\Xilinx\Vivado\2019.1\bin\vivado.bat" set "VIV=D:\Xilinx\Vivado\2019.1\bin\vivado.bat"
if not defined VIV (
    echo [ERR] vivado.bat not found. Set XILINX_VIVADO to the Vivado version dir
    echo        ^(e.g. D:\Xilinx\Vivado\2019.1^) or fix the fallback path in this bat.
    exit /b 1
)

call "%VIV%" -mode batch -log reports\final_verify.log -journal reports\final_verify.jou -source scripts\final_verify.tcl -tclargs %1 %2 %3 %4
echo VIVADO_EXIT=%ERRORLEVEL%
