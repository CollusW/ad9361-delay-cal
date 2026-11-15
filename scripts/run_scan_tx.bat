@echo off
rem run_scan_tx.bat <chip> <rx_fixed> [dwell_ms] [soak_s] [mode] [ch_002] [ch_003]
rem   TX delay (0x007) full matrix scan, digital loopback
rem   rx_fixed = this chip's scanned optimal 0x006 value (from scan_rx result)
rem   ch_002/ch_003 = optional channel-enable override; loopback needs Tx and Rx
rem                   on the SAME channel. TR chip COE (1T2A) is Tx2+Rx1 = cross
rem                   channel -> loopback dead -> bogus "all PASS" matrix.
rem                   use: run_scan_tx.bat TR 0x77 100 30 report 0x92 0x96
rem   e.g. run_scan_tx.bat T  0x77 100 30 apply
rem board: env var BOARD (default 314), profile boards/<BOARD>.cfg
rem note: -log/-journal must come BEFORE -tclargs, otherwise Vivado passes them to the script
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

set CHIP=%1
if not "%CHIP%"=="" goto chip_ok
for /f "eol=# tokens=1,* delims== " %%a in (%~dp0..\boards\%BOARD%.cfg) do if /i "%%a"=="AD9361_CHIPS" set "CHIP=%%b"
for /f "tokens=1" %%c in ("%CHIP%") do set "CHIP=%%c"
:chip_ok
set RXFIX=%2
if not "%RXFIX%"=="" goto rxfix_ok
set "RXDEF="
for /f "eol=# tokens=1,* delims== " %%a in (%~dp0..\boards\%BOARD%.cfg) do if /i "%%a"=="RX_DEFAULT" set "RXDEF=%%b"
if defined RXDEF for /f "tokens=1" %%c in ("%RXDEF%") do set "RXFIX=%%c"
:rxfix_ok
call "%VIV%" -mode batch -log reports\scan_tx_%CHIP%.log -journal reports\scan_tx_%CHIP%.jou -source scripts\scan_tx.tcl -tclargs %CHIP% %RXFIX% %3 %4 %5 %6 %7
echo VIVADO_EXIT=%ERRORLEVEL%
