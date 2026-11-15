@echo off
rem run_p2.bat <chip> - P2 on-board verification (chip = T or TR)
rem note: -log/-journal must come BEFORE -tclargs, otherwise Vivado passes them to the script
cd /d F:\CodeWorkAI\Xilinx\ad9361-delay-cal-k7325
if not exist reports mkdir reports
set CHIP=%1
if "%CHIP%"=="" set CHIP=T
D:\Xilinx\Vivado\2019.1\bin\vivado.bat -mode batch -log reports\p2_%CHIP%.log -journal reports\p2_%CHIP%.jou -source scripts\p2_verify.tcl -tclargs %CHIP%
echo VIVADO_EXIT=%ERRORLEVEL%
