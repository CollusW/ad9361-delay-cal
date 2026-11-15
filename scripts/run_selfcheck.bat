@echo off
rem run_selfcheck.bat <product_sn> - pre-scan power-on self check
rem note: -log/-journal must come BEFORE -tclargs
cd /d F:\CodeWorkAI\Xilinx\ad9361-delay-cal-k7325
if not exist reports mkdir reports
set SN=%1
if "%SN%"=="" set SN=UNKNOWN
D:\Xilinx\Vivado\2019.1\bin\vivado.bat -mode batch -log reports\selfcheck.log -journal reports\selfcheck.jou -source scripts\selfcheck.tcl -tclargs %SN%
echo VIVADO_EXIT=%ERRORLEVEL%
