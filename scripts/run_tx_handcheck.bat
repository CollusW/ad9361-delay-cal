@echo off
rem run_tx_handcheck.bat <chip> <rx_fixed> - TX loopback manual check (before scan_tx)
rem e.g. run_tx_handcheck.bat T 0x94
rem note: -log/-journal must come BEFORE -tclargs, otherwise Vivado passes them to the script
cd /d F:\CodeWorkAI\Xilinx\ad9361-delay-cal-k7325
if not exist reports mkdir reports
set CHIP=%1
if "%CHIP%"=="" set CHIP=T
set RXFIX=%2
if "%RXFIX%"=="" set RXFIX=0x94
D:\Xilinx\Vivado\2019.1\bin\vivado.bat -mode batch -log reports\tx_hand_%CHIP%.log -journal reports\tx_hand_%CHIP%.jou -source scripts\tx_handcheck.tcl -tclargs %CHIP% %RXFIX%
echo VIVADO_EXIT=%ERRORLEVEL%
