#==============================================================================
# tx_handcheck.tcl -- TX loopback link single-point manual verification
#                     (precondition before the automated scan, must run first),
#                     board-aware
#
# Usage: vivado -mode batch -source scripts/tx_handcheck.tcl -tclargs <chip> <rx_fixed>
#   chip     : T or TR on dual-chip boards; "-" on single-chip boards;
#              default comes from boards/<BOARD>.cfg
#   rx_fixed : RX optimum; default RX_DEFAULT from the board cfg
#              (passing this chip's scan_rx result is still preferred)
#
# Purpose (prove the test is valid first, then automate):
#   STEP 1: link liveness -- digital loopback (0x3F5 D0=1) + FPGA-sent PRBS
#           (tx_type=4) + RX fixed at this chip's optimum; over a set of
#           candidate 0x007 points the checker must lock on at least one
#   STEP 2: discrimination -- at a bad point (0x007=0x00) the checker must
#           not lock / must report errors
#   STEP 3: cross-verify -- TX delay changes must not affect RX
#           (BIST RX PRBS, loopback off)
#
# COE current values (ORIG_006 / ORIG_007) and the candidate list come from
# boards/<BOARD>.cfg (BOARD env var, default 314).
#
# @author      Collus Wang, WorkBuddy-均衡
# @date        2026-11-15
# @remark      Based on the 314 v1.2.0 tx_handcheck.tcl, ported to the
#              dual-chip board; unified via boards/*.cfg
#==============================================================================

set script_dir [file dirname [file normalize [info script]]]
set proj_dir   [file normalize [file join $script_dir ..]]
source [file join $script_dir ad9361_spi.tcl]

set CHIP     $::BD_DEFAULT_CHIP
set RX_FIXED $::BD(RX_DEFAULT)
if {[info exists argv] && [llength $argv] >= 1} { set CHIP     [lindex $argv 0] }
if {[info exists argv] && [llength $argv] >= 2} { set RX_FIXED [lindex $argv 1] }
if {$CHIP eq ""} { set CHIP "-" }
ad9361_set_chip $CHIP

set ORIG_006  $::BD(ORIG_006)   ;# COE current value (board cfg)
set ORIG_007  $::BD(ORIG_007)   ;# COE current value (board cfg)
set REG_RXD   0x006
set REG_TXD   0x007
set REG_BIST  0x3F4
set REG_LB    0x3F5
set BIST_PRBS 0x09
set BIST_OFF  0x00
set DWELL_MS  500
set FPGAPART  $::BD(FPGA_PART)

# candidate good points for STEP1 probing (board cfg SANITY_CANDIDATES;
# 0x007 encoding: [7:4]=FB_CLK delay, [3:0]=TX DATA delay)
set CANDS [BD SANITY_CANDIDATES]

puts "=============================================================="
puts " AD9361_${CHIP} TX loopback link manual check (STEP1 liveness / STEP2 discrimination / STEP3 cross-verify)"
puts " RX fixed value = 0x[format %02X $RX_FIXED] (from this chip's scan_rx result)"
puts "=============================================================="

#---- locate bit / ltx (newest mtime wins) ------------------------------------
set bit ""
set tmax 0
foreach f [glob -nocomplain [file join $proj_dir $::BD(FIRMWARE_GLOB)]] {
    set t [file mtime $f]
    if {$t > $tmax} { set tmax $t; set bit $f }
}
if {$bit eq ""} { error "bit not found for board $::BD(BOARD_ID) via $::BD(FIRMWARE_GLOB); build firmware first" }
set ltx [file rootname $bit].ltx
if {![file exists $ltx]} { set ltx [file join $proj_dir $::BD(FIRMWARE_LTX_FALLBACK)] }
puts "\[hand\] BIT: $bit"
puts "\[hand\] LTX: $ltx"

#---- restore ------------------------------------------------------------------
proc restore_all {} {
    global REG_BIST BIST_OFF REG_LB REG_LB_ORIG REG_RXD REG_TXD ORIG_006 ORIG_007
    catch { ad9361_wr $REG_BIST $BIST_OFF }
    catch { ad9361_wr $REG_LB  $REG_LB_ORIG }
    catch { ad9361_wr $REG_TXD $ORIG_007 }
    catch { ad9361_wr $REG_RXD $ORIG_006 }
    catch { tune_set [cp vio_tx_type] 00 }
    catch { tune_set [cp tune_chk_en] 0 }
    catch { tune_set [cp vio_rx_en]   0 }
    catch { tune_set [cp vio_tx_en]   0 }
    catch { tune_set [cp vio_rtx_ctrl] 0 }
    catch { ad9361_spi_release }
}
set REG_LB_ORIG 0x00

set ret [catch {

    #---- connect hardware ----------------------------------------------------
    load_features labtools
    catch { open_hw }
    connect_hw_server
    set found 0
    for {set i 0} {$i < 30} {incr i} {
        if {[llength [get_hw_targets -quiet]] > 0} { set found 1; break }
        puts "\[hand\] waiting for JTAG target ... ([expr {$i+1}]/30)"
        after 2000
    }
    if {!$found} { error "no JTAG target within 60s: is the board powered?" }
    catch { set_property PARAM.FREQ [expr {[BD JTAG_FREQ_MHZ 5] * 1000000}] [get_hw_targets] }
    open_hw_target
    set DEV [get_hw_devices -quiet ${FPGAPART}*]
    if {[llength $DEV] != 1} { error "JTAG device abnormal: found [llength $DEV] $FPGAPART (expect 1)" }
    set_property PROGRAM.FILE $bit $DEV
    set_property PROBES.FILE $ltx $DEV
    puts "\[hand\] programming FPGA ..."
    program_hw_devices $DEV
    after 3000
    set refresh_ok 0
    for {set i 0} {$i < 5} {incr i} {
        if {![catch { refresh_hw_device $DEV } em]} { set refresh_ok 1; break }
        puts "\[hand\] refresh failed (attempt [expr {$i+1}]): $em"
        after 2000
    }
    if {!$refresh_ok} { error "refresh_hw_device failed repeatedly" }

    #---- wait for the 9361 power-up config to finish --------------------------
    after 3000
    ad9361_spi_takeover
    set boot_ok 0
    for {set i 0} {$i < 24} {incr i} {
        set v [ad9361_rd $REG_RXD]
        if {$v == $ORIG_006} { set boot_ok 1; break }
        after 500
    }
    if {!$boot_ok} { error "0x006 reads back 0x[format %02X $v], expect 0x[format %02X $ORIG_006]: SPI or config abnormal, stop" }
    set v007 [ad9361_rd $REG_TXD]
    if {$v007 != $ORIG_007} {
        puts [format "\[hand\] note: 0x007 reads back 0x%02X, differs from COE original 0x%02X (some registers are not read-backable, normal; restore still uses the COE value)" $v007 $ORIG_007]
    }
    set vlb [ad9361_rd $REG_LB]
    set REG_LB_ORIG $vlb
    puts [format "\[hand\] 0x3F5 reads back = 0x%02X (used as the loopback restore baseline)" $vlb]
    # ENSM state informational print (0x017 read-back is not a reliable gate flag, reference only)
    set vensm [ad9361_rd 0x017]
    puts [format "\[hand\] 0x017 (ENSM state) reads back = 0x%02X (reference only)" $vensm]

    #---- common setup: RX fixed + BIST off ------------------------------------
    ad9361_wr $REG_RXD $RX_FIXED
    ad9361_wr $REG_BIST $BIST_OFF

    #---- pin takeover: both ports enabled (digital loopback needs Tx and Rx data ports on)
    if {![ad9361_ensure_clk]} { error "BBPLL not locked (see ad9361_ensure_clk comments)" }
    tune_set_multi [list [cp vio_rtx_ctrl] 1 [cp vio_rx_en] 1 [cp vio_tx_en] 1]
    after 50
    if {![ad9361_ensm_fdd]} {
        error "ENSM did not enter a data state (0x017 stuck at ALERT1=5) -- see ad9361_ensm_fdd comments"
    }
    # Rx frame invert: same halfword alignment as the RX scan (TX halfword
    # polarity is already corrected by TX_WRD_INV=1 in RTL; loopback data at
    # the RX end needs no extra 6-bit rotation compensation)
    ad9361_rx_frame_align
    # loopback prerequisite (BIST FAQ STEP2): "Rx on one port / Tx on the
    # other" -> 0x012 D1 = Full Port
    set v12p [ad9361_rd 0x012]
    ad9361_wr 0x012 [expr {$v12p | 0x02}]
    after 20
    puts "\[lb\] 0x012 Full Port: 0x[format %02X $v12p] -> 0x[format %02X [ad9361_rd 0x012]]"
    puts "\[hand\] pin takeover done (rtx_ctrl=1 rx_en=1 tx_en=1 -> FDD)"

    #---- switch the TX data source to PRBS (tx_type=4) -------------------------
    tune_set [cp vio_tx_type] 04
    after 100
    tune_set [cp tune_chk_en] 1

    #---- enable digital loopback (0x3F5 D0=1) ---------------------------------
    set lb_en [expr {$REG_LB_ORIG | 0x01}]
    ad9361_wr $REG_LB $lb_en
    puts [format "\[hand\] digital loopback on: 0x3F5=0x%02X" $lb_en]

    proc chk_pass {err sts} {
        expr {$err == 0 && ($sts & 0x10) != 0 && ($sts & 0x40) == 0}
    }

    #==== STEP 1: link liveness (candidate probing) ==========================
    puts ""
    puts "---- STEP 1: candidate 0x007 lock probing (link liveness) ----"
    set lock_pts {}
    foreach cand $CANDS {
        scan_point_setup $REG_TXD $cand
        after $DWELL_MS
        array set st [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
        set ok [chk_pass $st([cp tune_err_sum]) $st([cp tune_status])]
        puts [format "\[hand\] 0x007=0x%02X : err=%-6d status=0x%02X  %s" \
                  $cand $st([cp tune_err_sum]) $st([cp tune_status]) [expr {$ok ? "PASS(locked)" : "fail"}]]
        if {$ok} { lappend lock_pts $cand }
    }
    if {[llength $lock_pts] == 0} {
        error "STEP1 FAIL: no candidate point locked -- loopback not active or TX data source not enabled. \
check in order: 0x3F5 write took effect / vio_tx_type=4 / tx_en/rx_en=1 / ENSM in FDD"
    }
    puts "\[hand\] STEP1 PASS: locking points = $lock_pts (link liveness confirmed)"

    #==== STEP 2: discrimination (a bad point must not lock) ================
    puts ""
    puts "---- STEP 2: bad point 0x007=0x00 discrimination check ----"
    scan_point_setup $REG_TXD 0x00
    after $DWELL_MS
    array set st [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
    set bad_ok [expr {($st([cp tune_status]) & 0x10) == 0 || $st([cp tune_err_sum]) != 0}]
    puts [format "\[hand\] 0x007=0x00 : err=%-6d status=0x%02X  %s" \
              $st([cp tune_err_sum]) $st([cp tune_status]) [expr {$bad_ok ? "distinguishable (not locked or errors)" : "also locks"}]]
    if {!$bad_ok} {
        puts "\[hand\] warn: 0x00 also locks -- discrimination questionable, review the matrix manually before automating"
    } else {
        puts "\[hand\] STEP2 PASS: good/bad distinguishable"
    }

    #==== STEP 3: cross-verify (TX delay must not affect RX) ================
    puts ""
    puts "---- STEP 3: cross-verify TX delay changes do not affect RX (BIST RX PRBS) ----"
    ad9361_wr $REG_LB $REG_LB_ORIG
    after 100
    ad9361_wr $REG_BIST $BIST_PRBS
    after 100
    set x_ok 1
    foreach xv [list 0x00 $ORIG_007 0x94 0xFF] {
        scan_point_setup $REG_TXD $xv
        after $DWELL_MS
        array set st [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
        set ok [chk_pass $st([cp tune_err_sum]) $st([cp tune_status])]
        puts [format "\[hand\] (TX=0x%02X) RX BIST: err=%-6d status=0x%02X  %s" \
                  $xv $st([cp tune_err_sum]) $st([cp tune_status]) [expr {$ok ? "RX normal" : "RX disturbed!!"}]]
        if {!$ok} { set x_ok 0 }
    }
    if {$x_ok} {
        puts "\[hand\] STEP3 PASS: TX delay changes do not affect RX"
    } else {
        puts "\[hand\] STEP3 FAIL: RX checking affected by TX delay -- results questionable, analyze manually"
    }

    #---- conclusion -------------------------------------------------------------
    puts ""
    puts "================ manual check conclusion (AD9361_${CHIP}) ================"
    puts " STEP1 link liveness : PASS (locking points $lock_pts)"
    puts " STEP2 discrimination: [expr {$bad_ok ? "PASS" : "FAIL"}]"
    puts " STEP3 cross-verify : [expr {$x_ok ? "PASS" : "FAIL"}]"
    puts " next step (when STEP1/2 both PASS): scan_tx.tcl full-matrix scan"
    puts "==============================================="

} err_msg]

set ret2 [catch { restore_all } err2]
if {$ret != 0} {
    puts "\[hand\] abnormal exit: $err_msg"
    if {$ret2 != 0} { puts "\[hand\] restore also failed (link may be down): $err2" }
    exit 1
}
puts "\[hand\] restored (loopback off/BIST off, 0x006=0x[format %02X $ORIG_006], 0x007=0x[format %02X $ORIG_007], tx_type=0, pins/SPI released)"
exit 0
