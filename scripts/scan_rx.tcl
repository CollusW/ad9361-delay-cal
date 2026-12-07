#==============================================================================
# scan_rx.tcl -- one-key AD9361 Rx LVDS delay scan (0x006 full matrix
#                + fine verification + report), board-aware
#
# Usage:
#   vivado -mode batch -source scripts/scan_rx.tcl -tclargs <chip> [dwell_ms] [soak_s] [mode]
#     chip     : T or TR on dual-chip boards; "-" on single-chip boards
#     dwell_ms : per-point dwell of the coarse scan, default 100
#     soak_s   : fine soak time (seconds) at recommended points, default 30
#     mode     : report = only report the optimum, restore original on exit
#                      (default); apply = write the optimum into 0x006 at the
#                      end (volatile, COE not rewritten)
#
# Prerequisites: board powered, JTAG connected, bit built (133: build_cal.tcl,
#                314: build.tcl).
# Output: reports/scan_rx_<chip>_<timestamp>.csv + console matrix/report
#
# Board-specific values (FPGA part, firmware path, COE current value, sanity
# candidates, per-chip 0x002 expectation) come from boards/<BOARD>.cfg;
# select the board with the BOARD environment variable (default 314).
#
# @author      Collus Wang, WorkBuddy-均衡
# @date        2026-11-15
# @remark      Based on 314 v1.2.0 scan_rx.tcl (WorkBuddy-GLM), ported to the
#              133 dual-chip board, then unified via boards/*.cfg.
# @remark      2026-12-07 Zynq JTAG die fallback and ARM DAP exclusion:
#              Collus Wang, TRAE-Kimi-K3.1-Pro
#==============================================================================

set script_dir [file dirname [file normalize [info script]]]
set proj_dir   [file normalize [file join $script_dir ..]]
source [file join $script_dir ad9361_spi.tcl]

#------------------------------------------------------------------------------
# parameters (board defaults from cfg, argv overrides)
#------------------------------------------------------------------------------
set CHIP     $::BD_DEFAULT_CHIP
set DWELL_MS 100
set SOAK_S   30
set MODE     report
set SETTLE_MS 2        ;# BIST/PRBS frame re-lock margin (ms)
set REG_DELAY 0x006
set REG_BIST  0x3F4
set BIST_PRBS 0x09      ;# Control Point=10(Rx), PRBS, Enable
set BIST_OFF  0x00
set ORIG_006  $::BD(ORIG_006)     ;# COE current value (power-up criterion)
set FPGAPART  $::BD(FPGA_PART)
set CANDS     [BD SANITY_CANDIDATES]

if {[info exists argv] && [llength $argv] >= 1} { set CHIP     [lindex $argv 0] }
if {[info exists argv] && [llength $argv] >= 2} { set DWELL_MS [lindex $argv 1] }
if {[info exists argv] && [llength $argv] >= 3} { set SOAK_S   [lindex $argv 2] }
if {[info exists argv] && [llength $argv] >= 4} { set MODE     [lindex $argv 3] }
if {$CHIP eq ""} { set CHIP "-" }

ad9361_set_chip $CHIP

puts "=============================================================="
puts " AD9361_${CHIP} Rx Delay Scan (board $::BD(BOARD_ID)): dwell=${DWELL_MS}ms soak=${SOAK_S}s mode=$MODE"
puts "=============================================================="

#------------------------------------------------------------------------------
# locate bit / ltx (newest mtime wins)
#------------------------------------------------------------------------------
set bit ""
set tmax 0
foreach f [glob -nocomplain [file join $proj_dir $::BD(FIRMWARE_GLOB)]] {
    set t [file mtime $f]
    if {$t > $tmax} { set tmax $t; set bit $f }
}
if {$bit eq ""} { error "bit not found for board $::BD(BOARD_ID) via $::BD(FIRMWARE_GLOB); build firmware first" }
set ltx [file rootname $bit].ltx
if {![file exists $ltx]} { set ltx [file join $proj_dir $::BD(FIRMWARE_LTX_FALLBACK)] }
puts "\[scan\] BIT: $bit"
puts "\[scan\] LTX: $ltx"

#------------------------------------------------------------------------------
# restore procedure (best effort even on abnormal exit)
#------------------------------------------------------------------------------
proc restore_all {} {
    global REG_BIST BIST_OFF REG_DELAY ORIG_006 MODE
    catch { ad9361_wr $REG_BIST $BIST_OFF }
    if {$MODE eq "apply"} {
        catch { ad9361_wr $REG_DELAY $::BEST_006 }
    } else {
        catch { ad9361_wr $REG_DELAY $ORIG_006 }
    }
    catch { tune_set [cp tune_chk_en] 0 }
    # pin release: back to the low-power state
    catch { tune_set [cp vio_rx_en]   0 }
    catch { tune_set [cp vio_tx_en]   0 }
    catch { tune_set [cp vio_rtx_ctrl] 0 }
    catch { ad9361_spi_release }
}

#------------------------------------------------------------------------------
# main flow
#------------------------------------------------------------------------------
set ret [catch {

    #---- connect hardware -----------------------------------------------------
    load_features labtools
    catch { open_hw }
    connect_hw_server
    catch { set_property PARAM.FREQ [expr {[BD JTAG_FREQ_MHZ 5] * 1000000}] [get_hw_targets] }
    open_hw_target
    set DEV [get_hw_devices -quiet ${FPGAPART}]
    if {[llength $DEV] != 1} {
        # JTAG IDCODE may expose only the die name (xc7z045), not package/speed
        set die ""
        foreach re {^(xc7z[0-9]+) ^(xc7a[0-9]+t?) ^(xc7k[0-9]+t?)} {
            if {[regexp $re $FPGAPART -> die]} { break }
        }
        if {$die ne ""} { set DEV [get_hw_devices -quiet ${die}*] }
        if {[llength $DEV] > 1} {
            set pl {}
            foreach d $DEV { if {![string match *arm_dap* [get_property PART $d]]} { lappend pl $d } }
            if {[llength $pl] >= 1} { set DEV $pl }
        }
        puts "\[rx\] device pick: part '$FPGAPART' -> die '$die' -> [llength $DEV] match(es)"
    }
    if {[llength $DEV] != 1} { error "JTAG device abnormal: found [llength $DEV] $FPGAPART (expect 1)" }
    set_property PROGRAM.FILE $bit $DEV
    set_property PROBES.FILE $ltx $DEV
    puts "\[scan\] programming FPGA ..."
    program_hw_devices $DEV
    # critical: wait for PL startup + COE configuring the 9361 + MMCM lock
    # (debug-core clock ready) before refresh
    puts "\[scan\] waiting for PL/9361/MMCM ready ..."
    after 3000
    set refresh_ok 0
    for {set i 0} {$i < 5} {incr i} {
        if {![catch { refresh_hw_device $DEV } em]} { set refresh_ok 1; break }
        puts "\[scan\] refresh failed (attempt [expr {$i+1}]): $em"
        after 2000
    }
    if {!$refresh_ok} { error "refresh_hw_device failed repeatedly: debug-core clock may not be ready" }

    #---- wait for 9361 power-up config (0x006 must read back the COE value) ---
    puts "\[scan\] waiting for AD9361 power-up config ..."
    after 3000
    ad9361_spi_takeover
    set boot_ok 0
    for {set i 0} {$i < 24} {incr i} {
        set v [ad9361_rd $REG_DELAY]
        if {$v == $ORIG_006} { set boot_ok 1; break }
        after 500
    }
    if {!$boot_ok} { error "0x006 reads back [format 0x%02X $v], expect [format 0x%02X $ORIG_006]: SPI read path or config abnormal, stop" }
    puts "\[scan\] 0x006 reads back = [format 0x%02X $ORIG_006] (matches COE, control loop OK)"

    #---- COE->chip assignment check (0x002: 0x52=1T1A / 0x92=1T2A) -------------
    set v002 [ad9361_rd 0x002]
    set coe_name [expr {$v002 == 0x52 ? "1T1A" : ($v002 == 0x92 ? "1T2A" : "unknown")}]
    puts "\[scan\] 0x002 reads back = 0x[format %02X $v002] (COE assignment: $coe_name)"
    array set exp002 {}
    BD_MAP_PER_CHIP EXPECT_002 exp002
    if {[info exists exp002($CHIP)] && $v002 != $exp002($CHIP)} {
        puts "\[scan\] note: COE->chip assignment differs from the initial guess (does not affect this calibration, recorded for reference)"
    }

    #---- pin takeover: revive the Rx data port ---------------------------------
    # COE ENSM=0x015(0x04) FDD level-pin control, default ENABLE/TXNRX=0 gates
    # the Rx data port off; without takeover the whole matrix reads zero errors
    # (false positive) and the scan is invalid.
    if {![ad9361_ensure_clk]} { error "BBPLL not locked, scan is meaningless (see ad9361_ensure_clk comments)" }
    tune_set_multi [list [cp vio_rtx_ctrl] 1 [cp vio_rx_en] 1 [cp vio_tx_en] 0]
    after 50
    if {![ad9361_ensm_fdd]} {
        error "ENSM did not enter a data state (0x017 stuck at ALERT1=5), Rx data port will not output -- see ad9361_ensm_fdd comments"
    }
    ad9361_rx_frame_align
    puts "\[scan\] pin takeover done (rtx_ctrl=1 rx_en=1 tx_en=0), ENSM 0x017=0x[format %02X [ad9361_rd 0x017]]"

    #---- enable BIST PRBS + counters -------------------------------------------
    ad9361_wr $REG_BIST $BIST_PRBS
    if {[ad9361_rd $REG_BIST] != $BIST_PRBS} { puts "\[scan\] note: 0x3F4 read-back mismatch (some registers are not read-backable, normal)" }
    tune_set [cp tune_chk_en] 1

    #---- pass criterion: locked (bit4=1) + no loss-of-lock (bit6=0) + 0 errors --
    proc chk_pass {err sts} {
        expr {$err == 0 && ($sts & 0x10) != 0 && ($sts & 0x40) == 0}
    }

    #---- pre-scan sanity: the current value should lock with zero errors -------
    # Note: the COE current value is not guaranteed to be inside the passing
    #     band (e.g. 133 COE 0x08 is a known bad point, unlike 314's 0x40),
    #     so test the current value first; if it does not lock, probe the
    #     candidate list -- any single locking point proves the link is alive
    #     and the full-matrix scan may proceed; only all-fail indicates a
    #     channel-mapping problem (RX_IS_P0/RX_WRD_INV, see board guide).
    scan_point_setup $REG_DELAY $ORIG_006
    after 1000
    array set st0 [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
    set s0 $st0([cp tune_status])
    puts "\[scan\] sanity@0x[format %02X $ORIG_006]: err=$st0([cp tune_err_sum]) status=[format 0x%02X $s0] (bit4=lock bit6=oos)"
    if {![chk_pass $st0([cp tune_err_sum]) $s0]} {
        puts "\[scan\] current value not locked, probing candidate points ..."
        set sanity_ok 0
        foreach cand $CANDS {
            scan_point_setup $REG_DELAY $cand
            after [expr {500 + $SETTLE_MS}]
            array set stc [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
            set ok [chk_pass $stc([cp tune_err_sum]) $stc([cp tune_status])]
            puts [format "\[scan\]   0x006=0x%02X : err=%-6d status=0x%02X %s" \
                      $cand $stc([cp tune_err_sum]) $stc([cp tune_status]) [expr {$ok ? "PASS" : "fail"}]]
            if {$ok} { set sanity_ok 1; break }
        }
        if {!$sanity_ok} {
            error "sanity FAIL: no candidate point locked -- data port not revived (pin takeover) or channel mapping mismatch (RX_IS_P0/RX_WRD_INV), see board guide P2 STEP1.75"
        }
        puts "\[scan\] sanity PASS: a locking point exists (COE current value may be a bad point, normal; full-matrix scan continues)"
    } else {
        puts "\[scan\] sanity PASS: locked + zero errors"
    }

    #---- 16x16 full-matrix coarse scan ------------------------------------------
    puts "\[scan\] scanning 16x16 matrix (${DWELL_MS}ms per point) ..."
    for {set c 0} {$c < 16} {incr c} {
        for {set d 0} {$d < 16} {incr d} {
            set reg [expr {($c << 4) | $d}]
            scan_point_setup $REG_DELAY $reg
            after [expr {$DWELL_MS + $SETTLE_MS}]
            array set st [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
            set M(err,$c,$d)  $st([cp tune_err_sum])
            set M(sts,$c,$d)  $st([cp tune_status])
            set M(pass,$c,$d) [chk_pass $st([cp tune_err_sum]) $st([cp tune_status])]
        }
        puts -nonewline [format "\r\[scan\] CLK=%X/15" $c]; flush stdout
    }
    puts ""

    #---- matrix print ------------------------------------------------------------
    puts ""
    puts "=========== AD9361_${CHIP} Rx Delay calibration matrix (o=PASS .=FAIL) ==========="
    puts "          DATA delay (0x006[3:0])"
    puts "        0  1  2  3  4  5  6  7  8  9  a  b  c  d  e  f"
    for {set c 0} {$c < 16} {incr c} {
        set line [format "CLK %X : " $c]
        for {set d 0} {$d < 16} {incr d} {
            append line [expr {$M(pass,$c,$d) ? " o " : " . "}]
        }
        puts $line
    }
    puts "===================================================================="

    #---- CSV export ----------------------------------------------------------------
    set rep_dir [file join $proj_dir reports]
    file mkdir $rep_dir
    set ts [clock format [clock seconds] -format %Y%m%d_%H%M%S]
    set csv [file join $rep_dir scan_rx_${CHIP}_${ts}.csv]
    set fh [open $csv w]
    puts $fh "clk_dly,dat_dly,reg_0x006,err_cnt,status,pass"
    for {set c 0} {$c < 16} {incr c} {
        for {set d 0} {$d < 16} {incr d} {
            puts $fh [format "%d,%d,0x%02X,%d,0x%02X,%d" $c $d \
                [expr {($c<<4)|$d}] $M(err,$c,$d) $M(sts,$c,$d) \
                [expr {$M(pass,$c,$d) ? 1 : 0}]]
        }
    }
    close $fh
    puts "\[scan\] CSV: $csv"

    #---- margin evaluation: BFS distance + boundary, pick max-margin point ------
    for {set c 0} {$c < 16} {incr c} {
        for {set d 0} {$d < 16} {incr d} {
            set dist($c,$d) [expr {$M(pass,$c,$d) ? 999 : 0}]
        }
    }
    set queue {}
    for {set c 0} {$c < 16} {incr c} {
        for {set d 0} {$d < 16} {incr d} {
            if {$dist($c,$d) == 0} { lappend queue [list $c $d] }
        }
    }
    while {[llength $queue] > 0} {
        set cur [lindex $queue 0]
        set queue [lrange $queue 1 end]
        lassign $cur cc dd
        foreach dir { {1 0} {-1 0} {0 1} {0 -1} } {
            lassign $dir dc ddx
            set nc [expr {$cc + $dc}]; set nd [expr {$dd + $ddx}]
            if {$nc < 0 || $nc > 15 || $nd < 0 || $nd > 15} { continue }
            if {$dist($nc,$nd) > $dist($cc,$dd) + 1} {
                set dist($nc,$nd) [expr {$dist($cc,$dd) + 1}]
                lappend queue [list $nc $nd]
            }
        }
    }
    set cand {}
    for {set c 0} {$c < 16} {incr c} {
        for {set d 0} {$d < 16} {incr d} {
            if {!$M(pass,$c,$d)} { continue }
            set m [expr {min($dist($c,$d), $c, 15-$c, $d, 15-$d)}]
            lappend cand [list $m $c $d]
        }
    }
    if {[llength $cand] == 0} {
        error "no passing point in the matrix -- check BIST enable/link/checker (P2 manual verification steps)"
    }
    set ::BEST_006 -1
    set best_margin 0
    set rank 0
    foreach item [lsort -integer -decreasing -index 0 $cand] {
        lassign $item m c d
        set reg [expr {($c << 4) | $d}]
        if {$rank < 10} {
            puts [format "\[scan\] candidate: 0x006=0x%02X (CLK=%X DATA=%X) margin=%d LSB" $reg $c $d $m]
        }
        incr rank
    }
    puts "\[scan\] [llength $cand] passing points total"
    set n_ge2 0
    foreach item $cand {
        if {[lindex $item 0] >= 2} { incr n_ge2 }
    }
    puts "\[scan\] points with margin>=2: $n_ge2"

    #---- fine verification: soak points by descending margin, first zero-error wins
    set n_soak 0
    foreach item [lsort -integer -decreasing -index 0 $cand] {
        lassign $item m c d
        if {$m < 2} { continue }
        set reg [expr {($c << 4) | $d}]
        puts "\[scan\] soak: 0x006=0x[format %02X $reg] (margin=$m) ... ${SOAK_S}s"
        scan_point_setup $REG_DELAY $reg
        after [expr {$SOAK_S * 1000 + $SETTLE_MS}]
        array set st [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
        puts "\[scan\] soak result: err=$st([cp tune_err_sum]) status=[format 0x%02X $st([cp tune_status])]"
        incr n_soak
        if {[chk_pass $st([cp tune_err_sum]) $st([cp tune_status])]} {
            set ::BEST_006 $reg
            set best_margin $m
            break
        }
        if {$n_soak >= 3} { break }
    }
    if {$::BEST_006 < 0} {
        # no margin>=2 point passed soak, fall back to the best raw passing point
        set item [lindex [lsort -integer -decreasing -index 0 $cand] 0]
        lassign $item m c d
        set ::BEST_006 [expr {($c << 4) | $d}]
        set best_margin $m
        puts "\[scan\] warn: no high-margin point passed soak, reporting the raw best point (manual matrix review advised)"
    }

    #---- conclusion ---------------------------------------------------------------
    set bc [expr {$::BEST_006 >> 4}]
    set bd [expr {$::BEST_006 & 0xF}]
    puts ""
    puts "=========================== scan conclusion ==========================="
    puts [format " AD9361_${CHIP} recommended 0x006 = 0x%02X  (CLK delay=%X, DATA delay=%X)" $::BEST_006 $bc $bd]
    puts [format " margin     = %d LSB (approx %.1f ns)" $best_margin [expr {$best_margin * 0.3}]]
    puts [format " original   = 0x%02X ; mode = %s" $ORIG_006 $MODE]
    puts "========================================================================"

} err_msg]

#------------------------------------------------------------------------------
# restore + exit
#------------------------------------------------------------------------------
set ret2 [catch { restore_all } err2]
if {$ret != 0} {
    puts "\[scan\] abnormal exit: $err_msg"
    if {$ret2 != 0} { puts "\[scan\] restore also failed (link may be down): $err2" }
    exit 1
}
if {$ret2 != 0} { puts "\[scan\] restore error: $err2" }
if {$MODE eq "apply" && [info exists ::BEST_006] && $::BEST_006 >= 0} {
    puts "\[scan\] optimum 0x[format %02X $::BEST_006] written into 0x006 (volatile)"
} else {
    puts "\[scan\] restored: 0x3F4=0 (BIST off), 0x006=0x[format %02X $ORIG_006], counters off, SPI released"
}
puts "\[scan\] done"
exit 0
