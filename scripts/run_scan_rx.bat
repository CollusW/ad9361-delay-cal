@echo off
rem run_scan_rx.bat <chip> [dwell_ms] [soak_s] [mode] - RX delay (0x006) full matrix scan
rem e.g. run_scan_rx.bat T 100 30 apply
rem note: -log/-journal must come BEFORE -tclargs, otherwise Vivado passes them to the script
cd /d F:\CodeWorkAI\Xilinx\ad9361-delay-cal-k7325
if not exist reports mkdir reports
set CHIP=%1
if "%CHIP%"=="" set CHIP=T
D:\Xilinx\Vivado\2019.1\bin\vivado.bat -mode batch -log reports\scan_rx_%CHIP%.log -journal reports\scan_rx_%CHIP%.jou -source scripts\scan_rx.tcl -tclargs %CHIP% %2 %3 %4
echo VIVADO_EXIT=%ERRORLEVEL%
