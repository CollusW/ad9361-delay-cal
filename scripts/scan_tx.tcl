#==============================================================================
# scan_tx.tcl -- one-key AD9361 Tx LVDS delay scan (0x007 full matrix
#                + fine verification + report), board-aware (digital loopback)
#
# Usage:
#   vivado -mode batch -source scripts/scan_tx.tcl -tclargs <chip> <rx_fixed> [dwell_ms] [soak_s] [mode] [ch_002] [ch_003]
#     chip     : T or TR on dual-chip boards; "-" on single-chip boards
#     rx_fixed : RX optimum 0x006 already scanned on this chip
#                (prerequisite: scan_rx done and re-verified)
#     dwell_ms : per-point dwell of the coarse scan, default 100
#     soak_s   : fine soak time (seconds), default 30
#     mode     : report (default) / apply
#     ch_002   : optional Tx channel enable value written into 0x002
#                (dual-chip boards only, e.g. TR loopback uses 0x52 = Tx1)
#     ch_003   : optional Rx channel enable value written into 0x003
#                Digital loopback requires Tx/Rx on the same channel; the TR
#                chip COE (1T2A) is Tx2+Rx1 cross-channel -- without the
#                override the loopback data never returns to the Rx data
#                port and the full matrix shows an "all PASS" false positive.
#
# Principle (314 v1.2.0, verified on three boards):
#   FPGA sends degree-17 PRBS (tx_type=4) -> AD9361 TX data port
#   -> 0x3F5[D0]=1 chip-internal digital loopback -> RX data port
#      -> checked by ad9361_prbs_chk
#   RX 0x006 is fixed at the per-chip optimum; errors are attributed to TX.
#   0x007: [7:4]=FB_CLK delay, [3:0]=Tx data delay (UG-671 Table 1).
#
# Prerequisites: scan_rx done on this chip (optimum known); tx_handcheck
#                PASS is a plus.
# Output: reports/scan_tx_<chip>_<timestamp>.csv + console matrix/report
#
# Board-specific values come from boards/<BOARD>.cfg (BOARD env var,
# default 314). Single-chip boards have no LOOPBACK keys, so the channel
# alignment block is skipped automatically.
#
# @author      Collus Wang, WorkBuddy-均衡
# @date        2026-11-15
# @remark      Based on 314 v1.2.0 scan_tx.tcl (WorkBuddy-均衡), ported to
#              the 133 dual-chip board, then unified via boards/*.cfg.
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
set RX_FIXED $::BD(RX_DEFAULT)  ;# measured board optimum; passing the per-chip scan_rx result is still preferred
set DWELL_MS 100
set SOAK_S   30
set MODE     report
set SETTLE_MS 2
set REG_RXD   0x006
set REG_TXD   0x007
set REG_BIST  0x3F4
set REG_LB    0x3F5
set BIST_PRBS 0x09
set BIST_OFF  0x00
set ORIG_006  $::BD(ORIG_006)   ;# COE current value
set ORIG_007  $::BD(ORIG_007)   ;# COE current value
set FPGAPART  $::BD(FPGA_PART)
# channel enable overrides (dual-chip boards): digital loopback requires Tx
# and Rx on the same channel (measured 2026-11-12). Empty = leave the chip's
# original configuration untouched; on single-chip boards this stays empty.
set CH_002    ""
set CH_003    ""
set CH_002_ORIG ""
set CH_003_ORIG ""

if {[info exists argv] && [llength $argv] >= 1} { set CHIP     [lindex $argv 0] }
if {[info exists argv] && [llength $argv] >= 2} { set RX_FIXED [lindex $argv 1] }
if {[info exists argv] && [llength $argv] >= 3} { set DWELL_MS [lindex $argv 2] }
if {[info exists argv] && [llength $argv] >= 4} { set SOAK_S   [lindex $argv 3] }
if {[info exists argv] && [llength $argv] >= 5} { set MODE     [lindex $argv 4] }
if {[info exists argv] && [llength $argv] >= 6 && [lindex $argv 5] ne ""} { set CH_002 [lindex $argv 5] }
if {[info exists argv] && [llength $argv] >= 7 && [lindex $argv 6] ne ""} { set CH_003 [lindex $argv 6] }
if {$CHIP eq ""} { set CHIP "-" }

ad9361_set_chip $CHIP

puts "=============================================================="
puts " AD9361_${CHIP} Tx Delay Scan (board $::BD(BOARD_ID)): dwell=${DWELL_MS}ms soak=${SOAK_S}s mode=$MODE"
puts " RX fixed 0x006=0x[format %02X $RX_FIXED] ; digital loopback 0x3F5 D0=1"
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
set REG_LB_ORIG 0x00
proc restore_all {} {
    global REG_BIST BIST_OFF REG_LB REG_LB_ORIG REG_RXD REG_TXD ORIG_006 ORIG_007 MODE
    global CH_002 CH_003 CH_002_ORIG CH_003_ORIG
    catch { ad9361_wr $REG_BIST $BIST_OFF }
    catch { ad9361_wr $REG_LB  $REG_LB_ORIG }
    if {$MODE eq "apply"} {
        catch { ad9361_wr $REG_TXD $::BEST_007 }
    } else {
        catch { ad9361_wr $REG_TXD $ORIG_007 }
    }
    catch { ad9361_wr $REG_RXD $ORIG_006 }
    if {$CH_002 ne ""} { catch { ad9361_wr 0x002 $CH_002_ORIG } }
    if {$CH_003 ne ""} { catch { ad9361_wr 0x003 $CH_003_ORIG } }
    catch { tune_set [cp vio_tx_type] 00 }
    catch { tune_set [cp tune_chk_en] 0 }
    catch { tune_set [cp vio_rx_en]   0 }
    catch { tune_set [cp vio_tx_en]   0 }
    catch { tune_set [cp vio_rtx_ctrl] 0 }
    catch { ad9361_spi_release }
}

#------------------------------------------------------------------------------
# main flow
#------------------------------------------------------------------------------
set ret [catch {

    #---- connect hardware ------------------------------------------------------
    load_features labtools
    catch { open_hw }
    connect_hw_server
    set found 0
    for {set i 0} {$i < 30} {incr i} {
        if {[llength [get_hw_targets -quiet]] > 0} { set found 1; break }
        puts "\[scan\] waiting for JTAG target ... ([expr {$i+1}]/30)"
        after 2000
    }
    if {!$found} { error "no JTAG target within 60s: is the board powered?" }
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
        puts "\[tx\] device pick: part '$FPGAPART' -> die '$die' -> [llength $DEV] match(es)"
    }
    if {[llength $DEV] != 1} { error "JTAG device abnormal: found [llength $DEV] $FPGAPART (expect 1)" }
    set_property PROGRAM.FILE $bit $DEV
    set_property PROBES.FILE $ltx $DEV
    puts "\[scan\] programming FPGA ..."
    program_hw_devices $DEV
    puts "\[scan\] waiting for PL/9361/MMCM ready ..."
    after 3000
    set refresh_ok 0
    for {set i 0} {$i < 5} {incr i} {
        if {![catch { refresh_hw_device $DEV } em]} { set refresh_ok 1; break }
        puts "\[scan\] refresh failed (attempt [expr {$i+1}]): $em"
        after 2000
    }
    if {!$refresh_ok} { error "refresh_hw_device failed repeatedly: debug-core clock may not be ready" }

    #---- wait for 9361 power-up config ------------------------------------------
    puts "\[scan\] waiting for AD9361 power-up config ..."
    after 3000
    ad9361_spi_takeover
    set boot_ok 0
    for {set i 0} {$i < 24} {incr i} {
        set v [ad9361_rd $REG_RXD]
        if {$v == $ORIG_006} { set boot_ok 1; break }
        after 500
    }
    if {!$boot_ok} { error "0x006 reads back [format 0x%02X $v], expect [format 0x%02X $ORIG_006]: SPI read path or config abnormal, stop" }
    puts "\[scan\] 0x006 reads back = [format 0x%02X $ORIG_006] (matches COE, control loop OK)"
    set v007 [ad9361_rd $REG_TXD]
    if {$v007 != $ORIG_007} {
        puts [format "\[scan\] note: 0x007 reads back 0x%02X, COE original 0x%02X (restore still uses the COE value)" $v007 $ORIG_007]
    }
    set REG_LB_ORIG [ad9361_rd $REG_LB]
    puts [format "\[scan\] 0x3F5 reads back = 0x%02X (used as loopback restore baseline)" $REG_LB_ORIG]

    #---- TX-scan specific setup ---------------------------------------------------
    # 0) channel alignment (dual-chip boards only): digital loopback requires Tx
    #    and Rx on the same channel (located 2026-11-12 on board). Explicit
    #    argv overrides win; otherwise take the per-chip pair from the board cfg
    #    (133: T = Tx1+Rx1, TR = Tx2+Rx2). Single-chip boards: cfg has no
    #    LOOPBACK keys, nothing to align.
    if {[info exists ::BD(LOOPBACK_002)]} {
        if {$CH_002 eq "" && $CH_003 eq ""} {
            lassign [ad9361_loopback_channels] CH_002_ORIG CH_003_ORIG
            array set lb002 {}
            array set lb003 {}
            BD_MAP_PER_CHIP LOOPBACK_002 lb002
            BD_MAP_PER_CHIP LOOPBACK_003 lb003
            if {[info exists lb002($CHIP)]} {
                set CH_002 $lb002($CHIP)
                set CH_003 $lb003($CHIP)
            }
        } else {
            if {$CH_002 ne ""} { set CH_002_ORIG [ad9361_rd 0x002] }
            if {$CH_003 ne ""} { set CH_003_ORIG [ad9361_rd 0x003] }
            if {$CH_002 ne ""} {
                ad9361_wr 0x002 [expr {$CH_002}]
                puts [format "\[lb\] 0x002 Tx channel enable: 0x%02X -> 0x%02X" $CH_002_ORIG [ad9361_rd 0x002]]
            }
            if {$CH_003 ne ""} {
                ad9361_wr 0x003 [expr {$CH_003}]
                puts [format "\[lb\] 0x003 Rx channel enable: 0x%02X -> 0x%02X" $CH_003_ORIG [ad9361_rd 0x003]]
            }
        }
    }
    # 1) fix RX at the per-chip scan_rx optimum, BIST off
    ad9361_wr $REG_RXD $RX_FIXED
    ad9361_wr $REG_BIST $BIST_OFF
    # 2) pin takeover: both ports enabled (digital loopback needs Tx and Rx
    #    data ports on, ENSM in FDD)
    if {![ad9361_ensure_clk]} { error "BBPLL not locked, scan is meaningless (see ad9361_ensure_clk comments)" }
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
    puts "\[scan\] pin takeover done (rtx_ctrl=1 rx_en=1 tx_en=1), ENSM 0x017=0x[format %02X [ad9361_rd 0x017]]"
    # 3) switch the TX data source to PRBS (tx_type=4; under takeover s_tx_type
    #    continuously follows vio_tx_type)
    tune_set [cp vio_tx_type] 04
    after 100
    # 4) enable digital loopback (0x3F5 D0=1)
    set lb_en [expr {$REG_LB_ORIG | 0x01}]
    ad9361_wr $REG_LB $lb_en
    puts [format "\[scan\] digital loopback on: 0x3F5=0x%02X" $lb_en]
    # 5) enable the error counter
    tune_set [cp tune_chk_en] 1

    #---- pass criterion: locked (bit4=1) + no loss-of-lock (bit6=0) + zero
    #     errors + non-static input (bit0=0) ---
    # bit0 = o_static (anti-pseudo-lock, added 2026-11-12): set when the last
    # 32 received words were identical. Constant all-1/all-0 are fixed points
    # of the degree-17 recursion; the old checker pseudo-locks there with
    # err=0, so they must be excluded explicitly, otherwise "no data at all
    # on the Rx port" would also be judged PASS.
    proc chk_pass {err sts} {
        expr {$err == 0 && ($sts & 0x10) != 0 && ($sts & 0x40) == 0 && ($sts & 0x01) == 0}
    }

    #---- pre-scan sanity: at least one candidate point should lock (link liveness)
    # Note: the COE original value is not guaranteed to be a good point; probe
    #     the candidate list from the board cfg.
    set CANDS [BD SANITY_CANDIDATES]
    puts "\[scan\] sanity: probing candidate points ..."
    set sanity_ok 0
    foreach cand $CANDS {
        scan_point_setup $REG_TXD $cand
        after [expr {500 + $SETTLE_MS}]
        array set st [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
        set ok [chk_pass $st([cp tune_err_sum]) $st([cp tune_status])]
        puts [format "\[scan\]   0x007=0x%02X : err=%-6d status=0x%02X %s" \
                  $cand $st([cp tune_err_sum]) $st([cp tune_status]) [expr {$ok ? "PASS" : "fail"}]]
        if {$ok} { set sanity_ok 1; break }
    }
    if {!$sanity_ok} {
        error "sanity FAIL: no candidate point locked -- loopback not active / TX source not enabled / link abnormal. Run tx_handcheck.tcl first to troubleshoot (0x3F5 / vio_tx_type / tx_en / ENSM)"
    }
    puts "\[scan\] sanity PASS: a locking point exists, link liveness confirmed"

    #---- 16x16 full-matrix coarse scan ------------------------------------------
    puts "\[scan\] scanning 16x16 matrix (${DWELL_MS}ms per point) ..."
    for {set c 0} {$c < 16} {incr c} {
        for {set d 0} {$d < 16} {incr d} {
            set reg [expr {($c << 4) | $d}]
            scan_point_setup $REG_TXD $reg
            after [expr {$DWELL_MS + $SETTLE_MS}]
            array set st [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
            set M(err,$c,$d)  $st([cp tune_err_sum])
            set M(sts,$c,$d)  $st([cp tune_status])
            set M(pass,$c,$d) [chk_pass $st([cp tune_err_sum]) $st([cp tune_status])]
        }
        puts -nonewline [format "\r\[scan\] CLK=%X/15" $c]; flush stdout
    }
    puts ""

    #---- matrix print -------------------------------------------------------------
    puts ""
    puts "=========== AD9361_${CHIP} Tx Delay calibration matrix (o=PASS .=FAIL) ==========="
    puts "          DATA delay (0x007[3:0])"
    puts "        0  1  2  3  4  5  6  7  8  9  a  b  c  d  e  f"
    for {set c 0} {$c < 16} {incr c} {
        set line [format "CLK %X : " $c]
        for {set d 0} {$d < 16} {incr d} {
            append line [expr {$M(pass,$c,$d) ? " o " : " . "}]
        }
        puts $line
    }
    puts "===================================================================="

    #---- CSV export -----------------------------------------------------------------
    set rep_dir [file join $proj_dir reports]
    file mkdir $rep_dir
    set ts [clock format [clock seconds] -format %Y%m%d_%H%M%S]
    set csv [file join $rep_dir scan_tx_${CHIP}_${ts}.csv]
    set fh [open $csv w]
    puts $fh "clk_dly,dat_dly,reg_0x007,err_cnt,status,pass"
    for {set c 0} {$c < 16} {incr c} {
        for {set d 0} {$d < 16} {incr d} {
            puts $fh [format "%d,%d,0x%02X,%d,0x%02X,%d" $c $d \
                [expr {($c<<4)|$d}] $M(err,$c,$d) $M(sts,$c,$d) \
                [expr {$M(pass,$c,$d) ? 1 : 0}]]
        }
    }
    close $fh
    puts "\[scan\] CSV: $csv"

    #---- margin evaluation: BFS distance + boundary, pick max-margin point ----------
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
        set cc [lindex $cur 0]
        set dd [lindex $cur 1]
        foreach dir { {1 0} {-1 0} {0 1} {0 -1} } {
            set nc [expr {$cc + [lindex $dir 0]}]
            set nd [expr {$dd + [lindex $dir 1]}]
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
        error "no passing point in the matrix -- check loopback enable/link/checker (tx_handcheck.tcl)"
    }
    set ::BEST_007 -1
    set best_margin 0
    set rank 0
    foreach item [lsort -integer -decreasing -index 0 $cand] {
        set m  [lindex $item 0]
        set c  [lindex $item 1]
        set d  [lindex $item 2]
        set reg [expr {($c << 4) | $d}]
        if {$rank < 10} {
            puts [format "\[scan\] candidate: 0x007=0x%02X (CLK=%X DATA=%X) margin=%d LSB" $reg $c $d $m]
        }
        incr rank
    }
    puts "\[scan\] [llength $cand] passing points total"
    set n_ge2 0
    foreach item $cand {
        if {[lindex $item 0] >= 2} { incr n_ge2 }
    }
    puts "\[scan\] points with margin>=2: $n_ge2"

    #---- fine verification: soak by descending margin, first zero-error wins ------
    set n_soak 0
    foreach item [lsort -integer -decreasing -index 0 $cand] {
        set m [lindex $item 0]
        if {$m < 2} { continue }
        set c  [lindex $item 1]
        set d  [lindex $item 2]
        set reg [expr {($c << 4) | $d}]
        puts "\[scan\] soak: 0x007=0x[format %02X $reg] (margin=$m) ... ${SOAK_S}s"
        scan_point_setup $REG_TXD $reg
        after [expr {$SOAK_S * 1000 + $SETTLE_MS}]
        array set st [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
        puts "\[scan\] soak result: err=$st([cp tune_err_sum]) status=[format 0x%02X $st([cp tune_status])]"
        incr n_soak
        if {[chk_pass $st([cp tune_err_sum]) $st([cp tune_status])]} {
            set ::BEST_007 $reg
            set best_margin $m
            break
        }
        if {$n_soak >= 3} { break }
    }
    if {$::BEST_007 < 0} {
        set item [lindex [lsort -integer -decreasing -index 0 $cand] 0]
        set ::BEST_007 [expr {([lindex $item 1] << 4) | [lindex $item 2]}]
        set best_margin [lindex $item 0]
        puts "\[scan\] warn: no high-margin point passed soak, reporting the raw best point (manual matrix review advised)"
    }

    #---- conclusion ------------------------------------------------------------------
    set bc [expr {$::BEST_007 >> 4}]
    set bd [expr {$::BEST_007 & 0xF}]
    puts ""
    puts "=========================== scan conclusion ==========================="
    puts [format " AD9361_${CHIP} recommended 0x007 = 0x%02X  (FB_CLK delay=%X, TX DATA delay=%X)" $::BEST_007 $bc $bd]
    puts [format " margin     = %d LSB (approx %.1f ns)" $best_margin [expr {$best_margin * 0.3}]]
    puts [format " original   = 0x%02X ; RX fixed = 0x%02X ; mode = %s" $ORIG_007 $RX_FIXED $MODE]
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
if {$MODE eq "apply" && [info exists ::BEST_007] && $::BEST_007 >= 0} {
    puts "\[scan\] optimum 0x[format %02X $::BEST_007] written into 0x007 (volatile)"
} else {
    puts "\[scan\] restored: 0x3F5 back to original (loopback off), 0x3F4=0 (BIST off), 0x007=0x[format %02X $ORIG_007], 0x006=0x[format %02X $ORIG_006], tx_type=0, counters off, SPI released"
}
puts "\[scan\] done"
exit 0
