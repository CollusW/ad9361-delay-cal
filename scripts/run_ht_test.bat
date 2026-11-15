@echo off
rem ==========================================================================
rem run_ht_test.bat -- One-key high/low temperature LVDS delay verification
rem Usage: double click or run in cmd. Interactive input: SN / chamber setpoint
rem        / operator / mode(quick|full). Requires Vivado 2019.x + JTAG on this PC.
rem Board: env var BOARD, default 133 (HT framework currently on 133 only).
rem        BOARD is passed to the Vivado child process via normal env inheritance.
rem IMPORTANT: keep this file ASCII-only (cmd decodes non-ASCII as GBK and fails)
rem Author: Collus Wang, WorkBuddy-JunHeng
rem ==========================================================================
setlocal enabledelayedexpansion
set "PKG=%~dp0"

rem ---- board selection: HT framework currently deployed on board 133 only ----
if "%BOARD%"=="" set BOARD=133
echo [cfg] BOARD=%BOARD%

echo ==============================================================
echo  K7-325T + 2xAD9361  High/Low Temp Delay Verification
echo ==============================================================
echo.

rem ---- locate tcl entry (dev layout: beside this bat; package: tcl\) -------
set "TCLDIR=%PKG%"
set "ROOTDIR=%PKG%.."
if not exist "%PKG%ht_session.tcl" (
    set "TCLDIR=%PKG%tcl\"
    set "ROOTDIR=%PKG%"
)
if not exist "%TCLDIR%ht_session.tcl" (
    echo [ERR] ht_session.tcl not found near this bat. Package broken?
    goto :fail1
)

rem ---- input SN -------------------------------------------------------------
:set_sn
set "SN="
set /p SN="Product SN (e.g. 225S01077): "
if not defined SN goto :set_sn
echo !SN!| findstr /r "^[A-Za-z0-9_-]*$" >nul || (
    echo [ERR] SN contains invalid characters, letters/digits/_/- only.
    goto :set_sn
)

rem ---- input chamber setpoint ----------------------------------------------
:set_temp
set "TEMPSET="
set /p TEMPSET="Chamber setpoint in degC (e.g. -40 / 25 / 65): "
if not defined TEMPSET goto :set_temp
rem findstr regex has no optional quantifier: use two OR patterns (plain or negative)
echo !TEMPSET!| findstr /r "^[0-9][0-9]*$ ^-[0-9][0-9]*$" >nul || (
    echo [ERR] Setpoint must be an integer like -40 / 25 / 65.
    goto :set_temp
)

rem ---- input operator -------------------------------------------------------
set "OP="
set /p OP="Operator name: "
if not defined OP set "OP=unknown"

rem ---- input mode -----------------------------------------------------------
:sel_mode
echo.
echo  Test mode:
echo    1 = quick  (about 2 min : JTAG + program + temps + preflight)
echo    2 = full   (about 15-18 min : temps + 4 matrix scans + delay compare)
set "MODESEL="
set /p MODESEL="Select 1 or 2: "
if "%MODESEL%"=="1" ( set "MODE=quick" ) else if "%MODESEL%"=="2" ( set "MODE=full" ) else goto :sel_mode

rem ---- session dir ----------------------------------------------------------
for /f %%i in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd_HHmmss"') do set "STAMP=%%i"
set "SESS=%ROOTDIR%\results\%SN%\ht_%TEMPSET%_%STAMP%"
mkdir "%SESS%" 2>nul
echo.
echo  Session dir: %SESS%
echo.

rem ---- locate vivado.bat ----------------------------------------------------
set "VIV="
if defined XILINX_VIVADO (
    if exist "%XILINX_VIVADO%\bin\vivado.bat" set "VIV=%XILINX_VIVADO%\bin\vivado.bat"
)
if not defined VIV (
    where vivado.bat >nul 2>nul && for /f "delims=" %%v in ('where vivado.bat') do set "VIV=%%v"
)
if not defined VIV (
    for %%d in (C D E F G) do (
        if not defined VIV if exist "%%d:\Xilinx\Vivado\2019.1\bin\vivado.bat" set "VIV=%%d:\Xilinx\Vivado\2019.1\bin\vivado.bat"
        if not defined VIV if exist "%%d:\Xilinx\Vivado\2019.2\bin\vivado.bat" set "VIV=%%d:\Xilinx\Vivado\2019.2\bin\vivado.bat"
    )
)
if not defined VIV (
    if exist "%PKG%ht_vivado_path.cfg" (
        set /p VIV=<"%PKG%ht_vivado_path.cfg"
        if not exist "!VIV!" set "VIV="
    )
)
if not defined VIV (
    echo [WARN] Vivado not auto-detected.
    echo        Example: D:\Xilinx\Vivado\2019.1\bin\vivado.bat
    set /p VIV="Enter full path of vivado.bat: "
    if not exist "%VIV%" (
        echo [ERR] File not exist: %VIV%
        goto :fail1
    )
    echo %VIV%>"%PKG%ht_vivado_path.cfg"
    echo [INFO] Saved to ht_vivado_path.cfg for next runs.
)
echo [INFO] Vivado: %VIV%
echo.

rem ---- confirm before start -------------------------------------------------
echo ----------------------------------------------------------
echo  SN=%SN%   Setpoint=%TEMPSET%degC   Operator=%OP%   Mode=%MODE%
echo ----------------------------------------------------------
set "GO="
set /p GO="Type GO to start, others to abort: "
if /i not "%GO%"=="GO" ( echo Aborted by operator. & goto :end0 )

rem ---- run single vivado batch session --------------------------------------
echo [INFO] Starting, please keep board powered and JTAG cable untouched ...
"%VIV%" -mode batch -log "%SESS%\vivado.log" -journal "%SESS%\vivado.jou" -source "%TCLDIR%ht_session.tcl" -tclargs %SN% %TEMPSET% %OP% %MODE% "%SESS%"
set "RC=%ERRORLEVEL%"

echo.
echo ==============================================================
if "%RC%"=="0" (
    echo  RESULT: PASS   ^(all checks passed^)
) else if "%RC%"=="2" (
    echo  RESULT: FAIL   ^(preflight failed - check guide section 7^)
) else if "%RC%"=="3" (
    echo  RESULT: PARTIAL ^(data saved with anomalies - see session_summary.json^)
) else (
    echo  RESULT: ERROR  ^(script abort - see vivado.log^)
)
echo  Exit code: %RC%
echo  Results dir: %SESS%
echo ==============================================================
echo  Copy the whole results\%SN%\ folder back for analysis.
echo.
pause
exit /b %RC%

:fail1
echo.
pause
exit /b 1

:end0
exit /b 0
