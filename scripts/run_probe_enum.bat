@echo off
rem run_probe_enum.bat [board] - read-only VIO probe enumeration (first on-board step)
rem e.g. run_probe_enum.bat 331B
rem board: first arg, else env BOARD, else default 314; profile boards/<BOARD>.cfg
cd /d %~dp0..
if not exist reports mkdir reports

set BOARD_ARG=%1
if not "%BOARD_ARG%"=="" set BOARD=%BOARD_ARG%
if "%BOARD%"=="" set BOARD=314
if not exist "%~dp0..\boards\%BOARD%.cfg" (
    echo [ERR] board config not found: boards\%BOARD%.cfg
    exit /b 1
)

rem ---- resolve vivado.bat ----------------------------------------------------
set "VIV="
if defined XILINX_VIVADO if exist "%XILINX_VIVADO%\bin\vivado.bat" set "VIV=%XILINX_VIVADO%\bin\vivado.bat"
if not defined VIV if exist "D:\Xilinx\Vivado\2019.1\bin\vivado.bat" set "VIV=D:\Xilinx\Vivado\2019.1\bin\vivado.bat"
if not defined VIV (
    echo [ERR] vivado.bat not found. Set XILINX_VIVADO to the Vivado version dir
    echo        ^(e.g. D:\Xilinx\Vivado\2019.1^) or fix the fallback path in this bat.
    exit /b 1
)

echo [cfg] BOARD=%BOARD%
call "%VIV%" -mode batch -log reports\probe_enum_%BOARD%.log -journal reports\probe_enum_%BOARD%.jou -source scripts\probe_enum.tcl
echo VIVADO_EXIT=%ERRORLEVEL%
