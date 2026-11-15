@echo off
rem run_all_scan.bat <SN> [rxfix] - run full suite: RX(T) RX(TR) TX(T) TX(TR)
rem   rxfix = 0x006 value frozen during TX scan, default 0x77
rem   confirm this run's RX result before TX; pass it here if it changed
rem note: -log/-journal must come BEFORE -tclargs
cd /d F:\CodeWorkAI\Xilinx\ad9361-delay-cal-k7325
set SN=%1
if "%SN%"=="" set SN=UNKNOWN
set RXFIX=%2
if "%RXFIX%"=="" set RXFIX=0x77
set VIV=D:\Xilinx\Vivado\2019.1\bin\vivado.bat

echo ===== STEP 1/4  RX scan T =====
call "%VIV%" -mode batch -log reports\scan_rx_T.log -journal reports\scan_rx_T.jou -source scripts\scan_rx.tcl -tclargs T 100 30 report
echo ===== STEP 2/4  RX scan TR =====
call "%VIV%" -mode batch -log reports\scan_rx_TR.log -journal reports\scan_rx_TR.jou -source scripts\scan_rx.tcl -tclargs TR 100 30 report
echo ===== STEP 3/4  TX scan T  (rxfix=%RXFIX%) =====
call "%VIV%" -mode batch -log reports\scan_tx_T.log -journal reports\scan_tx_T.jou -source scripts\scan_tx.tcl -tclargs T %RXFIX% 100 30 report
echo ===== STEP 4/4  TX scan TR (rxfix=%RXFIX%) =====
call "%VIV%" -mode batch -log reports\scan_tx_TR.log -journal reports\scan_tx_TR.jou -source scripts\scan_tx.tcl -tclargs TR %RXFIX% 100 30 report
echo ===== ALL DONE %SN% =====
