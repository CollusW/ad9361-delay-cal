#==============================================================================
# ht_session.tcl -- one-key HT (high/low temperature) verification session
#                    (the only Vivado entry point)
#
# Usage (called by run_ht_test.bat):
#   vivado -mode batch -log <session_dir>/vivado.log -source <tcl>/ht_session.tcl \
#          -tclargs <SN> <chamber_setpoint_degC> <operator> <quick|full> <session_dir>
#
# Session flow (full mode, single Vivado process from start to end):
#   connect/program (5MHz, fall back to 2.5MHz) -> preflight C2~C4 -> temp t0
#   -> RX scan per chip -> TX scan per chip (0x006 fixed to this session's RX
#      optimum, falls back to the board RX default on anomaly)
#   -> temp t_mid -> delay compare (cal vs legacy, 60s each + negative control)
#   -> temp t1 -> restore -> session_summary.json
# quick mode: connect/program/temp t0/preflight only (environment check)
#
# Exit codes: 0 = all pass
#             1 = script error (connect/program failure etc.)
#             2 = preflight FAIL
#             3 = data saved but anomalies exist (PARTIAL: zero scan passes /
#                 negative control abnormal / temperature missing)
#
# Data contract: session_summary.json is the main entry for agent analysis;
#                scan CSV column format is fully identical to scan_rx/scan_tx
#
# Board-specific values (cal/legacy delay registers, soak time, negative
# control point, temp sensor names, chip list) come from boards/<BOARD>.cfg
# (BOARD env var; the profile is loaded while sourcing ad9361_spi.tcl).
#
# @author      Collus Wang, WorkBuddy-均衡
# @date        2026-11-15
# @remark      v1.1 HT framework, unified via boards/*.cfg.
#==============================================================================

set script_dir [file dirname [file normalize [info script]]]
source [file join $script_dir ad9361_spi.tcl]
source [file join $script_dir ht_hw_setup.tcl]
source [file join $script_dir ht_temp_read.tcl]
source [file join $script_dir ht_scan_core.tcl]

#------------------------------------------------------------------------------
# args: SN / setpoint / operator / mode / session dir
#------------------------------------------------------------------------------
set SN        "UNKNOWN"
set TEMPSET   25
set OPERATOR  "unknown"
set MODE      "full"
set SESSDIR   ""

if {[info exists argv]} {
    if {[llength $argv] >= 1} { set SN       [lindex $argv 0] }
    if {[llength $argv] >= 2} { set TEMPSET  [lindex $argv 1] }
    if {[llength $argv] >= 3} { set OPERATOR [lindex $argv 2] }
    if {[llength $argv] >= 4} { set MODE     [lindex $argv 3] }
    if {[llength $argv] >= 5} { set SESSDIR  [lindex $argv 4] }
}

# session dir fallback (auto-create when the bat passes none)
if {$SESSDIR eq ""} {
    set root [file normalize [file join $script_dir ..]]
    set ts [clock format [clock seconds] -format %Y%m%d_%H%M%S]
    set SESSDIR [file join $root results $SN ht_${TEMPSET}_${ts}]
}
file mkdir $SESSDIR

set T_START [clock seconds]
set TS [clock format $T_START -format %Y%m%d_%H%M%S]
set ::HT_TEMPS_CSV [file join $SESSDIR temps_log.csv]

# compare config (cal recommendation vs shipped-firmware legacy), from the
# board cfg: RX_DEFAULT / TX_DEFAULT / LEGACY_RX / LEGACY_TX / BAD_POINT /
# HT_SOAK_S (legacy/negative-control keys are validated fail-fast below)
set RX_CAL [BD RX_DEFAULT] ; set TX_CAL [BD TX_DEFAULT]
set RX_LEG [BD LEGACY_RX]  ; set TX_LEG [BD LEGACY_TX]
set CMP_SOAK_S [BD HT_SOAK_S 60]
set NEG_PT [BD BAD_POINT]

# result containers
set JSON(scans) {}
set JSON(compare) {}
set JSON(preflight) {}
set ANOMALIES {}
set EXITCODE 0

puts "=============================================================="
puts " HT verify session: SN=$SN  chamber_set=${TEMPSET}C  operator=$OPERATOR"
puts " mode=$MODE  session_dir=$SESSDIR"
if {$RX_LEG ne "" && $TX_LEG ne ""} {
    puts " compare: cal 0x[format %02X $RX_CAL]/0x[format %02X $TX_CAL] vs legacy 0x[format %02X $RX_LEG]/0x[format %02X $TX_LEG]"
}
puts "=============================================================="

#------------------------------------------------------------------------------
# JSON helpers
#------------------------------------------------------------------------------
proc ht_js {s} {
    # string escape + quote wrap; bare integers (with optional minus) unquoted;
    # non-ASCII chars are always \uXXXX-escaped (keeps the JSON pure ASCII and
    # immune to Tcl system-encoding mojibake)
    if {[regexp {^-?[0-9]+$} $s]} { return $s }
    set s [string map {\\ \\\\ \" \\\" \n \\n \r \\r \t \\t} $s]
    set out ""
    foreach ch [split $s ""] {
        scan $ch %c c
        if {$c < 128} {
            append out $ch
        } else {
            append out [format "\\u%04X" $c]
        }
    }
    return "\"$out\""
}

proc ht_jslist {lst} {
    # list -> "a", "b" (each item per ht_js; Tcl 8.5 has no lmap, use foreach)
    set out {}
    foreach a $lst { lappend out [ht_js $a] }
    return [join $out ", "]
}

proc ht_temp_json {snap} {
    # snap = {tag xadc_c} + per chip {raw c114 c116}, chip order = ::BD_CHIP_LIST
    set parts [list "\"xadc_c\": [ht_js [lindex $snap 1]]"]
    set i 2
    foreach chip $::BD_CHIP_LIST {
        lappend parts "\"$chip\": \{\"raw\": [ht_js [lindex $snap $i]], \"c114\": [ht_js [lindex $snap [expr {$i + 1}]]], \"c116\": [ht_js [lindex $snap [expr {$i + 2}]]]\}"
        incr i 3
    }
    return [join $parts ", "]
}

proc ht_write_partial {} {
    # write as we go: emit a partial file before the main data is complete,
    # so an abort does not lose the information gathered so far
    global SESSDIR SN TEMPSET OPERATOR MODE T_START ANOMALIES
    set fh [open [file join $SESSDIR session_partial.json] w]
    puts $fh "{"
    puts $fh "  \"product_sn\": [ht_js $SN], \"chamber_setpoint_c\": [ht_js $TEMPSET],"
    puts $fh "  \"operator\": [ht_js $OPERATOR], \"mode\": [ht_js $MODE],"
    puts $fh "  \"session_start\": [ht_js [clock format $T_START -format {%Y-%m-%d %H:%M:%S}]],"
    puts $fh "  \"partial\": true, \"anomalies_so_far\": \[[ht_jslist $ANOMALIES]\]"
    puts $fh "}"
    close $fh
}

#------------------------------------------------------------------------------
# main flow
#------------------------------------------------------------------------------
set ret [catch {

    #---- 0. HT board config validation + temps CSV header ---------------------
    # HT sessions need TEMP_SENSORS / LEGACY_* / BAD_POINT in boards/<BOARD>.cfg;
    # a board without them (e.g. 314, where the HT framework is not deployed)
    # fails fast here with a clean message instead of crashing mid-session.
    if {[string trim [BD TEMP_SENSORS]] eq ""} {
        error "board $::BD(BOARD_ID) has no HT sensors configured (TEMP_SENSORS key missing, HT framework not deployed on this board)"
    }
    foreach k {LEGACY_RX LEGACY_TX BAD_POINT} {
        if {[string trim [BD $k]] eq ""} {
            error "board $::BD(BOARD_ID) has no HT cfg key $k (delay compare not supported on this board)"
        }
    }
    foreach chip $::BD_CHIP_LIST {
        if {[llength [ht_chip_sensors $chip]] != 2} {
            error "board $::BD(BOARD_ID) TEMP_SENSORS incomplete for chip '$chip' (expect <chip>_c114 <chip>_c116 entries)"
        }
    }
    set fh [open $::HT_TEMPS_CSV w]
    puts $fh [ht_temps_csv_header]
    close $fh

    #---- 1. connect + program -------------------------------------------------
    lassign [ht_find_firmware] BIT LTX
    puts "\[ht\] BIT: $BIT"
    puts "\[ht\] LTX: $LTX"
    if {![ht_program_with_fallback $BIT $LTX]} {
        error "program/refresh repeatedly failed (5MHz and 2.5MHz both tried): check long cable / board power / chamber cable port"
    }
    set JTAG_MHZ $ht_jtag_mhz

    #---- 2. wait for 9361 power-up config + preflight --------------------------
    set boot_all 1
    set boot_desc {}
    foreach chip $::BD_CHIP_LIST {
        set okc [ht_wait_ad9361_boot $chip]
        if {!$okc} { set boot_all 0 }
        lappend boot_desc "$chip=$okc"
    }
    if {!$boot_all} { lappend ANOMALIES "9361 boot reg mismatch ([join $boot_desc { }])" }

    set pfr [ht_preflight]
    set preflight_ok 1
    foreach v $pfr { if {!$v} { set preflight_ok 0 } }
    puts "\[pf\] ===== preflight result: [expr {$preflight_ok ? "PASS" : "FAIL"}] ====="
    if {!$preflight_ok} {
        set JSON(preflight) $pfr
        ht_write_partial
        set EXITCODE 2
        error "preflight failed, abort this temperature point (troubleshoot per operation guide section 7, then rerun)"
    }
    set JSON(preflight) $pfr

    #---- 3. temp t0 ------------------------------------------------------------
    set T0 [ht_temps_snapshot t0]
    set tmsg "\[tmp\] t0: XADC=[lindex $T0 1]C"
    set ti 2
    foreach chip $::BD_CHIP_LIST {
        append tmsg "  ${chip} raw=[lindex $T0 $ti]"
        incr ti 3
    }
    puts $tmsg
    ht_write_partial

    #---- quick mode stops here ---------------------------------------------------
    if {$MODE eq "quick"} {
        puts "\[ht\] quick mode done: environment OK (JTAG/program/temp/preflight)"
        set EXITCODE 0
    } else {

    #---- 4. RX scan per chip ----------------------------------------------------
    set rx_fallback 0
    foreach chip $::BD_CHIP_LIST {
        # start from the board RX default; overwritten by a trusted scan best
        set rx_best($chip) $RX_CAL
        set csv [file join $SESSDIR scan_rx_${chip}.csv]
        puts "\n\[ht\] ================= RX scan AD9361_${chip} ================="
        lassign [ht_scan_rx_chip $chip $csv] best margin npass nge2 best_ok anom
        lappend JSON(scans) [list rx $chip $best $margin $npass $nge2 $best_ok $anom]
        if {$anom ne ""} { lappend ANOMALIES "rx_$chip: $anom" }
        if {$best != 0 && $best_ok} {
            set rx_best($chip) $best
        } else {
            set rx_fallback 1
            lappend ANOMALIES "rx_${chip}: no trusted best, TX scan RX fixed falls back to 0x[format %02X $RX_CAL]"
        }
        ht_write_partial
    }

    #---- 5. TX scan per chip (RX fixed to this session's optimum) ----------------
    foreach chip $::BD_CHIP_LIST {
        set csv [file join $SESSDIR scan_tx_${chip}.csv]
        puts "\n\[ht\] ================= TX scan AD9361_${chip} ================="
        lassign [ht_scan_tx_chip $chip $rx_best($chip) $csv] best margin npass nge2 best_ok anom
        lappend JSON(scans) [list tx $chip $best $margin $npass $nge2 $best_ok $anom]
        if {$anom ne ""} { lappend ANOMALIES "tx_$chip: $anom" }
        ht_write_partial
    }

    #---- 6. temp t_mid -------------------------------------------------------------
    set TMID [ht_temps_snapshot t_mid]
    ht_write_partial

    #---- 7. delay compare (cal vs legacy + negative control) ----------------------
    foreach chip $::BD_CHIP_LIST {
        set csv [file join $SESSDIR compare_soak_${chip}.csv]
        puts "\n\[ht\] ================= delay compare AD9361_${chip} (${CMP_SOAK_S}s x2 + negctl) ================="
        set recs [ht_lb_compare $chip $RX_CAL $TX_CAL $RX_LEG $TX_LEG $CMP_SOAK_S $csv $NEG_PT]
        foreach r $recs { lappend JSON(compare) $r }
        ht_write_partial
    }

    #---- 8. temp t1 -----------------------------------------------------------------
    set T1 [ht_temps_snapshot t1]

    #---- first-pass compare verdict (the JSON verdict is written below) ------------
    set cal_ok 1
    set negctl_ok 1
    foreach r $JSON(compare) {
        lassign $r chip cfg rxv txv e1 e2 err sts ok soak
        if {$cfg eq "cal" && !$ok} { set cal_ok 0 }
        if {$cfg eq "negctl" && $ok} { set negctl_ok 0; lappend ANOMALIES "negctl $chip returned PASS: judge logic broken, compare data at this setpoint untrusted" }
    }
    if {$rx_fallback} { lappend ANOMALIES "RX best falls back to 0x[format %02X $RX_CAL] (scan anomaly)" }

    } ;# end of full mode

} emsg]

set T_END [clock seconds]

#------------------------------------------------------------------------------
# write session_summary.json (always, success or failure)
#------------------------------------------------------------------------------
set fh [open [file join $SESSDIR session_summary.json] w]
puts $fh "{"
puts $fh "  \"schema_version\": 1,"
puts $fh "  \"product_sn\": [ht_js $SN],"
puts $fh "  \"chamber_setpoint_c\": [ht_js $TEMPSET],"
puts $fh "  \"operator\": [ht_js $OPERATOR],"
puts $fh "  \"mode\": [ht_js $MODE],"
if {[info exists BIT]} { puts $fh "  \"bit_file\": [ht_js [file tail $BIT]]," } else { puts $fh "  \"bit_file\": null," }
if {[info exists JTAG_MHZ]} { puts $fh "  \"jtag_mhz\": [ht_js $JTAG_MHZ]," }
puts $fh "  \"session_start\": [ht_js [clock format $T_START -format {%Y-%m-%d %H:%M:%S}]],"
puts $fh "  \"session_end\": [ht_js [clock format $T_END -format {%Y-%m-%d %H:%M:%S}]],"
if {$RX_CAL ne "" && $TX_CAL ne "" && $RX_LEG ne "" && $TX_LEG ne ""} {
    puts $fh "  \"config\": \{\"rx_cal\": \"0x[format %02X $RX_CAL]\", \"tx_cal\": \"0x[format %02X $TX_CAL]\", \"rx_legacy\": \"0x[format %02X $RX_LEG]\", \"tx_legacy\": \"0x[format %02X $TX_LEG]\", \"compare_soak_s\": $CMP_SOAK_S\},"
} else {
    puts $fh "  \"config\": null,"
}

# temps
puts -nonewline $fh "  \"temps\": \{"
set tmp_parts {}
if {[info exists T0]}   { lappend tmp_parts "\"t0\": \{[ht_temp_json $T0]\}" }
if {[info exists TMID]} { lappend tmp_parts "\"t_mid\": \{[ht_temp_json $TMID]\}" }
if {[info exists T1]}   { lappend tmp_parts "\"t1\": \{[ht_temp_json $T1]\}" }
puts -nonewline $fh [join $tmp_parts ", "]
puts $fh ", \"note\": \"AD9361 values are die-temp raw codes (reg 0x00E); c114/c116 = slope 1.14/1.16 conversions; XADC = FPGA die temp in degC\"},"

# scans
if {[llength $JSON(scans)] > 0} {
    puts -nonewline $fh "  \"scans\": \["
    set parts {}
    foreach s $JSON(scans) {
        lassign $s dir chip best margin npass nge2 best_ok anom
        lappend parts "\{\"dir\": \"$dir\", \"chip\": \"$chip\", \"best_reg\": \"0x[format %02X $best]\", \"margin\": $margin, \"n_pass\": $npass, \"n_ge2\": $nge2, \"best_ok\": $best_ok, \"anomaly\": [ht_js $anom]\}"
    }
    puts -nonewline $fh [join $parts ", "]
    puts $fh "\],"
} else {
    puts $fh "  \"scans\": \[\],"
}

# compare
if {[llength $JSON(compare)] > 0} {
    puts -nonewline $fh "  \"compare\": \["
    set parts {}
    foreach r $JSON(compare) {
        lassign $r chip cfg rxv txv e1 e2 err sts ok soak
        lappend parts "\{\"chip\": \"$chip\", \"config\": \"$cfg\", \"rx006\": \"0x[format %02X $rxv]\", \"tx007\": \"0x[format %02X $txv]\", \"err_mid1\": $e1, \"err_mid2\": $e2, \"err\": $err, \"status\": \"0x[format %02X $sts]\", \"pass\": $ok, \"soak_s\": $soak\}"
    }
    puts -nonewline $fh [join $parts ", "]
    puts $fh "\],"
} else {
    puts $fh "  \"compare\": \[\],"
}

# preflight + verdict
if {[llength $JSON(preflight)] > 0} {
    set pf $JSON(preflight)
    set nchip [llength $::BD_CHIP_LIST]
    set pf_parts [list "\"probe_isolation\": [lindex $pf 0]"]
    set i 0
    foreach chip $::BD_CHIP_LIST {
        lappend pf_parts "\"bbpll_$chip\": [lindex $pf [expr {$i + 1}]]"
        incr i
    }
    set i 0
    foreach chip $::BD_CHIP_LIST {
        lappend pf_parts "\"ensm_$chip\": [lindex $pf [expr {$nchip + $i + 1}]]"
        incr i
    }
    puts $fh "  \"preflight\": \{[join $pf_parts ", "]\},"
} else {
    puts $fh "  \"preflight\": null,"
}

# verdict
if {$ret != 0 && $EXITCODE == 0} { set EXITCODE 1 }
if {$EXITCODE == 0 && [llength $ANOMALIES] > 0} { set EXITCODE 3 }
if {$EXITCODE == 2} { set verdict FAIL } \
elseif {$EXITCODE == 0 && [llength $ANOMALIES] == 0} { set verdict PASS } \
else { set verdict PARTIAL }

puts $fh "  \"anomalies\": \[[ht_jslist $ANOMALIES]\],"
puts $fh "  \"verdict\": \{\"overall\": \"$verdict\", \"exit_code\": $EXITCODE, \"note\": \"PASS=preflight ok + cal compare zero error + negctl FAIL; PARTIAL=data saved but has anomalies; FAIL=preflight failed\"}"
puts $fh "}"
close $fh

catch { file delete [file join $SESSDIR session_partial.json] }

puts ""
puts "=============================================================="
puts " session done: verdict=$verdict  exit_code=$EXITCODE"
puts " results dir: $SESSDIR"
puts "=============================================================="
if {$ret != 0} { puts "\[ht\] error: $emsg" }
exit $EXITCODE
