@echo off
rem run_selfcheck.bat <product_sn> - pre-scan power-on self check
rem board: env var BOARD (default 314), profile boards/<BOARD>.cfg
rem note: -log/-journal must come BEFORE -tclargs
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

set SN=%1
if "%SN%"=="" set SN=UNKNOWN
call "%VIV%" -mode batch -log reports\selfcheck.log -journal reports\selfcheck.jou -source scripts\selfcheck.tcl -tclargs %SN%
echo VIVADO_EXIT=%ERRORLEVEL%
