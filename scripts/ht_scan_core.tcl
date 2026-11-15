#==============================================================================
# ht_scan_core.tcl -- HT session: scan and delay-compare core
#
# Reusable procs extracted from scan_rx.tcl / scan_tx.tcl / final_verify.tcl
# (the original scripts stay untouched, dev-machine standalone use is not
# affected):
#   ht_chk_rx / ht_chk_tx     pass criteria (TX adds o_static anti-pseudo-lock)
#   ht_scan_rx_chip           per-chip RX 0x006 full-matrix scan + CSV + BFS margin
#   ht_scan_tx_chip           per-chip TX 0x007 full-matrix scan (digital
#                             loopback, RX fixed)
#   ht_lb_setup / teardown    digital loopback setup and restore
#   ht_lb_compare             cal vs legacy delay compare + negative control
#
# Board-specific values (sanity candidate points, COE original values,
# negative control point) come from boards/<BOARD>.cfg.
#
# Requires: ad9361_spi.tcl sourced; device program+refresh done;
#           ad9361_set_chip <chip> called first
#
# @author      Collus Wang, WorkBuddy-均衡
# @date        2026-11-15
# @remark      v1.1 HT framework, unified via boards/*.cfg.
#==============================================================================

set HT_SETTLE_MS 2      ;# BIST/PRBS frame re-lock margin (ms)

#------------------------------------------------------------------------------
# pass criteria (fully identical to scan_rx / scan_tx)
#   RX: err=0 && lock(bit4) && !oos(bit6)
#   TX: additionally !static(bit0) -- constant-input pseudo-lock guard,
#       must not be dropped
#------------------------------------------------------------------------------
proc ht_chk_rx {err sts} {
    expr {$err == 0 && ($sts & 0x10) != 0 && ($sts & 0x40) == 0}
}

proc ht_chk_tx {err sts} {
    expr {$err == 0 && ($sts & 0x10) != 0 && ($sts & 0x40) == 0 && ($sts & 0x01) == 0}
}

#------------------------------------------------------------------------------
# 16x16 full-matrix coarse scan (generic, reg = 0x006 or 0x007)
# args: reg       delay register address
#       chk       criteria proc name (ht_chk_rx / ht_chk_tx)
#       dwell_ms  per-point dwell
#       Mname     caller array name (upvar, gets err,sts,pass triplets)
# returns: nothing (matrix data lives in the caller array)
#------------------------------------------------------------------------------
proc ht_scan_matrix {reg chk dwell_ms Mname} {
    upvar 1 $Mname M
    puts "\[scan\] start 16x16 matrix scan (reg 0x006/0x007=$reg, ${dwell_ms}ms per point) ..."
    for {set c 0} {$c < 16} {incr c} {
        for {set d 0} {$d < 16} {incr d} {
            set rv [expr {($c << 4) | $d}]
            scan_point_setup $reg $rv
            after [expr {$dwell_ms + $::HT_SETTLE_MS}]
            array set st [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
            set M(err,$c,$d) $st([cp tune_err_sum])
            set M(sts,$c,$d) $st([cp tune_status])
            set M(pass,$c,$d) [$chk $st([cp tune_err_sum]) $st([cp tune_status])]
        }
        puts -nonewline [format "\r\[scan\] CLK=%X/15" $c]
        flush stdout
    }
    puts ""
}

#------------------------------------------------------------------------------
# matrix console print
#------------------------------------------------------------------------------
proc ht_matrix_print {chip dir Mname} {
    upvar 1 $Mname M
    puts ""
    puts "=========== AD9361_${chip} ${dir} delay matrix (o=PASS .=FAIL) ==========="
    puts "        0  1  2  3  4  5  6  7  8  9  a  b  c  d  e  f"
    for {set c 0} {$c < 16} {incr c} {
        set line [format "CLK %X : " $c]
        for {set d 0} {$d < 16} {incr d} {
            append line [expr {$M(pass,$c,$d) ? " o " : " . "}]
        }
        puts $line
    }
    puts "===================================================================="
}

#------------------------------------------------------------------------------
# matrix CSV export (columns fully identical to the existing scan_rx/scan_tx
# CSV, compatible with csv2scanjson.py)
#------------------------------------------------------------------------------
proc ht_matrix_csv {path reg_name Mname} {
    upvar 1 $Mname M
    set fh [open $path w]
    puts $fh "clk_dly,dat_dly,${reg_name},err_cnt,status,pass"
    for {set c 0} {$c < 16} {incr c} {
        for {set d 0} {$d < 16} {incr d} {
            puts $fh [format "%d,%d,0x%02X,%d,0x%02X,%d" $c $d \
                          [expr {($c<<4)|$d}] $M(err,$c,$d) $M(sts,$c,$d) \
                          [expr {$M(pass,$c,$d) ? 1 : 0}]]
        }
    }
    close $fh
    puts "\[scan\] CSV: $path"
}

#------------------------------------------------------------------------------
# BFS margin evaluation (same algorithm as scan_rx/scan_tx):
# returns a {margin c d} list sorted by descending margin
#------------------------------------------------------------------------------
proc ht_bfs_margin {Mname} {
    upvar 1 $Mname M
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
    return [lsort -integer -decreasing -index 0 $cand]
}

#------------------------------------------------------------------------------
# per-chip RX scan (0x006, BIST injects PRBS)
# prerequisites: ad9361_set_chip done; device connected + programmed
# returns: {best margin n_pass n_ge2 best_ok anomaly}
#   best=0x..; best_ok = whether the best point survives a 10s recheck soak
#   with zero errors; anomaly = anomaly description or ""
# CSV path is passed by the caller
#------------------------------------------------------------------------------
proc ht_scan_rx_chip {chip csv_path {dwell_ms 100}} {
    ad9361_set_chip $chip
    ad9361_spi_takeover
    if {![ad9361_ensure_clk]} { return [list 0 0 0 0 0 "BBPLL unlocked"] }

    # pin takeover: revive the Rx data port (rx_en=1, tx_en=0)
    tune_set_multi [list [cp vio_rtx_ctrl] 1 [cp vio_rx_en] 1 [cp vio_tx_en] 0]
    after 50
    if {![ad9361_ensm_fdd]} { return [list 0 0 0 0 0 "ENSM not in data state"] }
    ad9361_rx_frame_align

    # BIST PRBS + counters
    ad9361_wr 0x3F4 0x09
    tune_set [cp tune_chk_en] 1

    # sanity: at least one candidate point must lock (link liveness);
    # candidates come from the board cfg (SANITY_CANDIDATES)
    set anomaly ""
    set sanity_ok 0
    foreach cand [BD SANITY_CANDIDATES] {
        scan_point_setup 0x006 $cand
        after 500
        array set st [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
        if {[ht_chk_rx $st([cp tune_err_sum]) $st([cp tune_status])]} { set sanity_ok 1; break }
    }
    if {!$sanity_ok} {
        # all candidates fail to lock: still valid data, archive the full
        # zero-pass matrix and let the caller flag it
        set anomaly "sanity: no candidate locked (link activity uncertain, scan archived anyway)"
        puts "\[scan\] WARN: $anomaly"
    }

    # 16x16 matrix
    ht_scan_matrix 0x006 ht_chk_rx $dwell_ms M
    ht_matrix_print $chip RX M
    ht_matrix_csv $csv_path reg_0x006 M

    set cand [ht_bfs_margin M]
    set n_pass 0
    foreach item $cand { incr n_pass }
    set n_ge2 0
    foreach item $cand { if {[lindex $item 0] >= 2} { incr n_ge2 } }

    set best -1 ; set best_margin 0 ; set best_ok 0
    if {[llength $cand] == 0} {
        set anomaly "$anomaly zero pass points in matrix (valid data: window may have drifted out at this temp)"
        set best 0
    } else {
        # recheck the max-margin point for 10s (the HT session prioritizes
        # archiving, no long soak)
        lassign [lindex $cand 0] m c d
        set best [expr {($c << 4) | $d}]
        set best_margin $m
        puts "\[scan\] best-point recheck: 0x006=0x[format %02X $best] (margin=$m) 10s ..."
        scan_point_setup 0x006 $best
        after 10000
        array set st [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
        set best_ok [ht_chk_rx $st([cp tune_err_sum]) $st([cp tune_status])]
        puts "\[scan\] recheck result: err=$st([cp tune_err_sum]) status=0x[format %02X $st([cp tune_status])] -> [expr {$best_ok ? "PASS" : "FAIL"}]"
    }

    # restore (BIST off, counters off, pins released; 0x006 is managed by
    # the session layer as a whole)
    catch { ad9361_wr 0x3F4 0x00 }
    catch { tune_set [cp tune_chk_en] 0 }
    catch { tune_set_multi [list [cp vio_rx_en] 0 [cp vio_tx_en] 0 [cp vio_rtx_ctrl] 0] }

    return [list $best $best_margin $n_pass $n_ge2 $best_ok [string trim $anomaly]]
}

#------------------------------------------------------------------------------
# per-chip TX scan (0x007, digital loopback, 0x006 fixed to rx_fixed)
# returns: {best margin n_pass n_ge2 best_ok anomaly}
#------------------------------------------------------------------------------
proc ht_scan_tx_chip {chip rx_fixed csv_path {dwell_ms 100}} {
    ad9361_set_chip $chip
    ad9361_spi_takeover

    # loopback setup
    set svs [ht_lb_setup $chip]
    if {[llength $svs] == 0} { return [list 0 0 0 0 0 "loopback setup failed"] }
    # RX fixed + BIST off
    ad9361_wr 0x006 $rx_fixed
    ad9361_wr 0x3F4 0x00

    # sanity (candidates from the board cfg)
    set anomaly ""
    set sanity_ok 0
    foreach cand [BD SANITY_CANDIDATES] {
        scan_point_setup 0x007 $cand
        after 500
        array set st [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
        if {[ht_chk_tx $st([cp tune_err_sum]) $st([cp tune_status])]} { set sanity_ok 1; break }
    }
    if {!$sanity_ok} {
        set anomaly "sanity: no candidate locked (loopback activity uncertain, scan archived anyway)"
        puts "\[scan\] WARN: $anomaly"
    }

    # 16x16 matrix
    ht_scan_matrix 0x007 ht_chk_tx $dwell_ms M
    ht_matrix_print $chip TX M
    ht_matrix_csv $csv_path reg_0x007 M

    set cand [ht_bfs_margin M]
    set n_pass 0
    foreach item $cand { incr n_pass }
    set n_ge2 0
    foreach item $cand { if {[lindex $item 0] >= 2} { incr n_ge2 } }

    set best -1 ; set best_margin 0 ; set best_ok 0
    if {[llength $cand] == 0} {
        set anomaly "$anomaly zero pass points in matrix (valid data: window may have drifted out at this temp)"
        set best 0
    } else {
        lassign [lindex $cand 0] m c d
        set best [expr {($c << 4) | $d}]
        set best_margin $m
        puts "\[scan\] best-point recheck: 0x007=0x[format %02X $best] (margin=$m) 10s ..."
        scan_point_setup 0x007 $best
        after 10000
        array set st [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
        set best_ok [ht_chk_tx $st([cp tune_err_sum]) $st([cp tune_status])]
        puts "\[scan\] recheck result: err=$st([cp tune_err_sum]) status=0x[format %02X $st([cp tune_status])] -> [expr {$best_ok ? "PASS" : "FAIL"}]"
    }

    # restore
    ht_lb_teardown $chip $svs
    catch { ad9361_wr 0x006 [BD ORIG_006] }

    return [list $best $best_margin $n_pass $n_ge2 $best_ok [string trim $anomaly]]
}

#------------------------------------------------------------------------------
# digital loopback setup (taken from scan_tx.tcl L171~217 + the final_verify.tcl
# flow)
# prerequisites: ad9361_set_chip done
# returns: restore info list {orig_002 orig_003 orig_lb orig_012}; empty list
#         on failure
#   setup steps: channel align -> ensure_clk -> dual-port pins -> ENSM FDD ->
#               frame align -> 0x012 Full Port -> tx_type=04 (PRBS) ->
#               0x3F5 D0=1 -> counters on
#------------------------------------------------------------------------------
proc ht_lb_setup {chip} {
    # channel alignment (digital loopback requires Tx and Rx on the same
    # channel; ad9361_loopback_channels picks the cfg pair, no-op on boards
    # without LOOPBACK keys)
    lassign [ad9361_loopback_channels] orig_002 orig_003
    set orig_012 [ad9361_rd 0x012]
    set orig_lb  [ad9361_rd 0x3F5]

    if {![ad9361_ensure_clk]} { return {} }
    tune_set_multi [list [cp vio_rtx_ctrl] 1 [cp vio_rx_en] 1 [cp vio_tx_en] 1]
    after 50
    if {![ad9361_ensm_fdd]} { return {} }
    ad9361_rx_frame_align
    # 0x012 D1 = Full Port (BIST FAQ: prerequisite of "Rx on one port / Tx
    # on the other")
    ad9361_wr 0x012 [expr {$orig_012 | 0x02}]
    after 20
    # switch the TX data source to PRBS
    tune_set [cp vio_tx_type] 04
    after 100
    # digital loopback on (other bits of the original value preserved)
    ad9361_wr 0x3F5 [expr {$orig_lb | 0x01}]
    # counters on
    tune_set [cp tune_chk_en] 1
    puts [format "\[lb\] %s loopback ready: 0x3F5=0x%02X 0x012=0x%02X ENSM=0x%02X" \
              $chip [ad9361_rd 0x3F5] [ad9361_rd 0x012] [ad9361_rd 0x017]]
    return [list $orig_002 $orig_003 $orig_lb $orig_012]
}

#------------------------------------------------------------------------------
# digital loopback teardown (restore everything, same as the final_verify
# restore; 0x006/0x007 go back to the cfg COE original values)
#------------------------------------------------------------------------------
proc ht_lb_teardown {chip svs} {
    if {[llength $svs] < 4} { return }
    lassign $svs orig_002 orig_003 orig_lb orig_012
    catch { ad9361_wr 0x3F5  $orig_lb }
    catch { ad9361_wr 0x002  $orig_002 }
    catch { ad9361_wr 0x003  $orig_003 }
    catch { ad9361_wr 0x012  $orig_012 }
    catch { ad9361_wr 0x006  [BD ORIG_006] }
    catch { ad9361_wr 0x007  [BD ORIG_007] }
    catch { tune_set [cp vio_tx_type] 00 }
    catch { tune_set [cp tune_chk_en] 0 }
    catch { tune_set_multi [list [cp vio_rx_en] 0 [cp vio_tx_en] 0 [cp vio_rtx_ctrl] 0] }
    catch { ad9361_spi_release }
    puts "\[lb\] ${chip} loopback restored"
}

#------------------------------------------------------------------------------
# delay config compare: cal (rx/tx) vs legacy (rx/tx) + out-of-band negative
# control. Per config: write 0x006+0x007 -> settle 1s -> soak_s (interim
# values read at 1/3 and 2/3) -> final value judged by ht_chk_tx. The interim
# values show whether errors are cumulative.
# returns: records list, each {chip config rx tx err_mid1 err_mid2 err status
#          sts pass}; the last record is the negative control
#          {chip negctl ...}, expected pass=0 (an out-of-band point must FAIL,
#          otherwise the judging power is doubtful)
#------------------------------------------------------------------------------
proc ht_lb_compare {chip rx_cal tx_cal rx_leg tx_leg soak_s csv_path {neg_pt ""}} {
    if {$neg_pt eq ""} { set neg_pt [BD BAD_POINT] }
    ad9361_set_chip $chip
    ad9361_spi_takeover
    set svs [ht_lb_setup $chip]
    if {[llength $svs] == 0} {
        return [list [list $chip setup_fail 0 0 -1 -1 -1 -1 0 0]]
    }
    ad9361_wr 0x3F4 0x00

    set records {}
    set fh [open $csv_path w]
    puts $fh "chip,config,rx006,tx007,err_mid1,err_mid2,err,status,pass,soak_s"

    foreach cfg [list [list cal   $rx_cal $tx_cal   "cal"] \
                      [list legacy $rx_leg $tx_leg "legacy"]] {
        lassign $cfg name rxv txv label
        # explicitly write both registers + clear counters (scan_point_setup
        # only clears counters, registers are written separately)
        ad9361_wr 0x006 $rxv
        scan_point_setup 0x007 $txv
        after 1000
        set t0 [clock seconds]
        set emid1 -1 ; set emid2 -1
        while {1} {
            set el [expr {[clock seconds] - $t0}]
            if {$el >= $soak_s} { break }
            if {$emid1 < 0 && $el >= $soak_s/3} {
                array set s [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
                set emid1 $s([cp tune_err_sum])
            }
            if {$emid2 < 0 && $el >= 2*$soak_s/3} {
                array set s [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
                set emid2 $s([cp tune_err_sum])
            }
            after 1000
        }
        array set s [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
        set ok [ht_chk_tx $s([cp tune_err_sum]) $s([cp tune_status])]
        set rec [list $chip $label $rxv $txv $emid1 $emid2 \
                     $s([cp tune_err_sum]) $s([cp tune_status]) $ok $soak_s]
        lappend records $rec
        puts [format "\[cmp\] %s %-6s 0x006=0x%02X 0x007=0x%02X: mid err %d/%d final err=%-6d status=0x%02X -> %s" \
                  $chip $label $rxv $txv $emid1 $emid2 \
                  $s([cp tune_err_sum]) $s([cp tune_status]) \
                  [expr {$ok ? "PASS" : "FAIL"}]]
        puts $fh [format "%s,%s,0x%02X,0x%02X,%d,%d,%d,0x%02X,%d,%d" \
                     $chip $label $rxv $txv $emid1 $emid2 \
                     $s([cp tune_err_sum]) $s([cp tune_status]) $ok $soak_s]
    }

    #---- out-of-band negative control (10s): must FAIL, otherwise the compare
    #     data at this setpoint is untrusted ----------------------------------
    ad9361_wr 0x006 $rx_cal
    scan_point_setup 0x007 $neg_pt
    after 10000
    array set s [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
    set ok [ht_chk_tx $s([cp tune_err_sum]) $s([cp tune_status])]
    lappend records [list $chip negctl $rx_cal $neg_pt -1 -1 \
                         $s([cp tune_err_sum]) $s([cp tune_status]) $ok 10]
    puts [format "\[cmp\] %s negctl 0x007=0x%02X: err=%-6d status=0x%02X -> %s (expect FAIL)" \
              $chip $neg_pt $s([cp tune_err_sum]) $s([cp tune_status]) \
              [expr {$ok ? "PASS(checker broken!)" : "FAIL"}]]
    puts $fh [format "%s,negctl,0x%02X,0x%02X,%d,%d,%d,0x%02X,%d,%d" \
                 $chip $rx_cal $neg_pt -1 -1 \
                 $s([cp tune_err_sum]) $s([cp tune_status]) $ok 10]
    close $fh

    ht_lb_teardown $chip $svs
    return $records
}
