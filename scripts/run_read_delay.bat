@echo off
rem read_delay.bat - read back real delay register values from both chips (no write)
rem note: -log/-journal must come BEFORE -tclargs
cd /d F:\CodeWorkAI\Xilinx\ad9361-delay-cal-k7325
if not exist reports mkdir reports
D:\Xilinx\Vivado\2019.1\bin\vivado.bat -mode batch -log reports\read_delay.log -journal reports\read_delay.jou -source scripts\read_delay.tcl
echo VIVADO_EXIT=%ERRORLEVEL%
