@echo off
rem run_scan_tx.bat <chip> <rx_fixed> [dwell_ms] [soak_s] [mode] [ch_002] [ch_003]
rem   TX delay (0x007) full matrix scan, digital loopback
rem   rx_fixed = this chip's scanned optimal 0x006 value (from scan_rx result)
rem   ch_002/ch_003 = optional channel-enable override; loopback needs Tx and Rx
rem                   on the SAME channel. TR chip COE (1T2A) is Tx2+Rx1 = cross
rem                   channel -> loopback dead -> bogus "all PASS" matrix.
rem                   use: run_scan_tx.bat TR 0x77 100 30 report 0x92 0x96
rem   e.g. run_scan_tx.bat T  0x77 100 30 apply
rem note: -log/-journal must come BEFORE -tclargs, otherwise Vivado passes them to the script
cd /d F:\CodeWorkAI\Xilinx\ad9361-delay-cal-k7325
if not exist reports mkdir reports
set CHIP=%1
if "%CHIP%"=="" set CHIP=T
set RXFIX=%2
if "%RXFIX%"=="" set RXFIX=0x77
D:\Xilinx\Vivado\2019.1\bin\vivado.bat -mode batch -log reports\scan_tx_%CHIP%.log -journal reports\scan_tx_%CHIP%.jou -source scripts\scan_tx.tcl -tclargs %CHIP% %RXFIX% %3 %4 %5 %6 %7
echo VIVADO_EXIT=%ERRORLEVEL%
