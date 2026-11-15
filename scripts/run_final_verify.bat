@echo off
rem run_final_verify.bat - final acceptance: both chips recommended point soak 60s + neighbor window + out-of-range negative control
rem @author Collus Wang, WorkBuddy-均衡   2026-11-12
cd /d F:\CodeWorkAI\Xilinx\ad9361-delay-cal-k7325
if not exist reports mkdir reports
D:\Xilinx\Vivado\2019.1\bin\vivado.bat -mode batch -log reports\final_verify.log -journal reports\final_verify.jou -source scripts\final_verify.tcl
echo VIVADO_EXIT=%ERRORLEVEL%
