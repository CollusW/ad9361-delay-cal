@echo off
rem run_spi_alive.bat - minimal SPI link check after board swap
cd /d F:\CodeWorkAI\Xilinx\ad9361-delay-cal-k7325
if not exist reports mkdir reports
D:\Xilinx\Vivado\2019.1\bin\vivado.bat -mode batch -log reports\spi_alive.log -journal reports\spi_alive.jou -source scripts\spi_alive.tcl
echo VIVADO_EXIT=%ERRORLEVEL%
