@echo off
rem run_all_scan.bat <SN> [rxfix] - full suite: RX then TX scan for every chip
rem   chips come from AD9361_CHIPS in boards/<BOARD>.cfg
rem   (133: T and TR; 314: single chip "-")
rem   rxfix = 0x006 value frozen during TX scan, default = RX_DEFAULT from the cfg
rem   confirm this run's RX result before TX; pass it here if it changed
rem board: env var BOARD (default 314), profile boards/<BOARD>.cfg
rem note: -log/-journal must come BEFORE -tclargs
cd /d %~dp0..

rem ---- board selection --------------------------------------------------------
if "%BOARD%"=="" set BOARD=314
if not exist "%~dp0..\boards\%BOARD%.cfg" (
    echo [ERR] board config not found: boards\%BOARD%.cfg
    exit /b 1
)
set "BOARD_ID="
set "RX_DEFAULT="
set "CHIPS="
for /f "eol=# tokens=1,* delims== " %%a in (%~dp0..\boards\%BOARD%.cfg) do (
    if /i "%%a"=="BOARD_ID" set "BOARD_ID=%%b"
    if /i "%%a"=="RX_DEFAULT" set "RX_DEFAULT=%%b"
    if /i "%%a"=="AD9361_CHIPS" set "CHIPS=%%b"
)
echo [cfg] BOARD=%BOARD% BOARD_ID=%BOARD_ID%
if not defined RX_DEFAULT (
    echo [ERR] RX_DEFAULT not defined in boards\%BOARD%.cfg
    exit /b 1
)
if not defined CHIPS (
    echo [ERR] AD9361_CHIPS not defined in boards\%BOARD%.cfg
    exit /b 1
)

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
set RXFIX=%2
if "%RXFIX%"=="" set RXFIX=%RX_DEFAULT%
if not exist reports mkdir reports

for %%c in (%CHIPS%) do call :rx_scan %%c
for %%c in (%CHIPS%) do call :tx_scan %%c
echo ===== ALL DONE %SN% =====
exit /b 0

:rx_scan
echo ===== RX scan %1 =====
call "%VIV%" -mode batch -log reports\scan_rx_%1.log -journal reports\scan_rx_%1.jou -source scripts\scan_rx.tcl -tclargs %1 100 30 report
exit /b 0

:tx_scan
echo ===== TX scan %1 (rxfix=%RXFIX%) =====
call "%VIV%" -mode batch -log reports\scan_tx_%1.log -journal reports\scan_tx_%1.jou -source scripts\scan_tx.tcl -tclargs %1 %RXFIX% 100 30 report
exit /b 0
