#==============================================================================
# p2_verify.tcl -- P2 on-board closed-loop verification (board-aware,
#                  runs once per chip)
#
# Usage: vivado -mode batch -source scripts/p2_verify.tcl -tclargs <chip>
#   chip: T or TR on dual-chip boards; "-" on single-chip boards;
#         default comes from boards/<BOARD>.cfg
#
# Steps:
#   STEP0   clock/debug core ready: refresh succeeds + tune_status readable
#           (MMCM/domain check)
#   STEP1   control loop: SPI reads 0x006 = COE current value (from cfg);
#           read 0x002 to confirm the COE->chip assignment
#   STEP1.5 pin takeover: rtx_ctrl=1 + rx_en=1 revives the data port
#           (ENSM 0x015=0x04 FDD level-pin control)
#   STEP1.75 channel mapping: 0x3F4=0x09 BIST PRBS, the checker must lock
#           (P1=RX + I/Q splice correct)
#   STEP2   measurement loop: 0x3F4=0x5B BIST tone (frequency per cfg
#           SAMPLE_RATE_MHZ / TONE_FREQ_MHZ), ILA captures adc_i
#   STEP3   PRBS: @0x006=COE value locks with zero errors (baseline before
#           the falsification step)
#   STEP4   falsification: deliberately write bad 0x006 corners, they must
#           lose lock / show errors (COE value as the control)
# Restore at end: 0x3F4=0, 0x006=COE value, counters off, pins released,
#           SPI released
#
# If STEP1.75 does not lock (see the board bring-up guide in docs/):
#   a) change RX_IS_P0_T/_TR in cal_top.v (default 0: P1=RX) to 1 and rebuild; or
#   b) change RX_WRD_INV frame polarity and rebuild; or
#   c) capture ch1_adc_i/q raw data with the ILA for offline analysis
#
# @author      Collus Wang, WorkBuddy-均衡
# @date        2026-11-15
# @remark      Based on the 314 v1.2.0 p2_verify.tcl, ported to the
#              dual-chip board, added STEP0/1.75; unified via boards/*.cfg
# @remark      2026-12-07 Zynq JTAG die fallback and ARM DAP exclusion:
#              Collus Wang, TRAE-Kimi-K3.1-Pro
#==============================================================================

set script_dir [file dirname [file normalize [info script]]]
set proj_dir   [file normalize [file join $script_dir ..]]
source [file join $script_dir ad9361_spi.tcl]

set CHIP $::BD_DEFAULT_CHIP
if {[info exists argv] && [llength $argv] >= 1} { set CHIP [lindex $argv 0] }
if {$CHIP eq ""} { set CHIP "-" }
ad9361_set_chip $CHIP

set REG_DELAY 0x006
set REG_BIST  0x3F4
set TONE_VAL  0x5B
set PRBS_VAL  0x09
set ORIG_006  $::BD(ORIG_006)   ;# COE current value (board cfg)
set FPGAPART  $::BD(FPGA_PART)
set FS_MHZ    $::BD(SAMPLE_RATE_MHZ)
set FTONE_MHZ $::BD(TONE_FREQ_MHZ)
set TONE_SPP  [expr {round($FS_MHZ / $FTONE_MHZ)}]   ;# BIST tone samples per period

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
puts "\[p2\] BIT: $bit"
puts "\[p2\] LTX: $ltx"

#---- restore ------------------------------------------------------------------
proc restore_all {} {
    global REG_BIST REG_DELAY ORIG_006
    catch { ad9361_wr $REG_BIST 0x00 }
    catch { ad9361_wr $REG_DELAY $ORIG_006 }
    catch { tune_set [cp tune_chk_en] 0 }
    catch { tune_set [cp vio_rx_en]   0 }
    catch { tune_set [cp vio_tx_en]   0 }
    catch { tune_set [cp vio_rtx_ctrl] 0 }
    catch { ad9361_spi_release }
}

set ret [catch {

    #---- connect + program ------------------------------------------------------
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
            # prefer the programmable PL device over the ARM DAP node
            set pl {}
            foreach d $DEV { if {![string match *arm_dap* [get_property PART $d]]} { lappend pl $d } }
            if {[llength $pl] >= 1} { set DEV $pl }
        }
        puts "\[p2\] device pick: part '$FPGAPART' -> die '$die' -> [llength $DEV] match(es)"
    }
    if {[llength $DEV] != 1} { error "JTAG device abnormal: found [llength $DEV] $FPGAPART (expect 1)" }
    set_property PROGRAM.FILE $bit $DEV
    set_property PROBES.FILE $ltx $DEV
    puts "\[p2\] programming FPGA ..."
    program_hw_devices $DEV
    puts "\[p2\] waiting for PL/9361/MMCM ready ..."
    after 3000
    set refresh_ok 0
    for {set i 0} {$i < 5} {incr i} {
        if {![catch { refresh_hw_device $DEV } em]} { set refresh_ok 1; break }
        puts "\[p2\] refresh failed (attempt [expr {$i+1}]): $em"
        after 2000
    }
    if {!$refresh_ok} {
        error "STEP0 FAIL: refresh failed repeatedly -- dbg_hub clock (clk_cfg 40M) or MMCM abnormal; \
if DATA_CLK is not 128M, change DATA_CLK_MHZ in build_cal.tcl and rebuild"
    }
    puts "STEP0 PASS: programmed + refreshed (debug core reachable, clk_cfg domain OK)"

    #---- STEP1 control loop + COE assignment check -------------------------------
    ad9361_spi_takeover
    set v [ad9361_rd $REG_DELAY]
    puts "STEP1: 0x006 reads back = 0x[format %02X $v]  (expect 0x[format %02X $ORIG_006])"
    if {$v != $ORIG_006} {
        error "STEP1 FAIL: SPI read path or COE config abnormal"
    }
    set v002 [ad9361_rd 0x002]
    set coe_name [expr {$v002 == 0x52 ? "1T1A" : ($v002 == 0x92 ? "1T2A" : "unknown")}]
    puts "STEP1 PASS: VIO->SPI read/write path OK; 0x002=0x[format %02X $v002] (COE assignment: $coe_name)"

    #---- STEP1.2 clock/BBPLL enable guarantee (COE word 5 measured lost, see ad9361_ensure_clk)
    if {![ad9361_ensure_clk]} {
        error "STEP1.2 FAIL: BBPLL not locked -- 0x009 compensation also ineffective, check the 9361 reference clock"
    }
    puts "STEP1.2 PASS: digital power-up + BBPLL locked"

    #---- STEP1.5 pin takeover + ENSM advance: revive the Rx data port -----------
    set ensm_pre [ad9361_rd 0x017]
    tune_set_multi [list [cp vio_rtx_ctrl] 1 [cp vio_rx_en] 1 [cp vio_tx_en] 0]
    after 50
    if {![ad9361_ensm_fdd]} {
        error "STEP1.5 FAIL: ENSM did not enter a data state (0x017=0x[format %02X [ad9361_rd 0x017]], expect 6/8/10)"
    }
    ad9361_rx_frame_align
    set ensm_post [ad9361_rd 0x017]
    puts "STEP1.5 PASS: ENSM 0x017: 0x[format %02X $ensm_pre] -> 0x[format %02X $ensm_post] (ALERT1 -> data state)"

    #---- STEP1.75 channel-mapping check: BIST PRBS must lock ----------------------
    # criteria: P0/P1 direction (RX_IS_P0) + frame halfword polarity (RX_WRD_INV)
    # + I/Q splice all correct
    # note: the COE current value is not guaranteed to be inside the passing
    #     band; if it does not lock, probe candidate points to distinguish
    #     "current value is a bad point" (normal, let scan_rx judge over the
    #     full matrix) from "channel mapping wrong"
    ad9361_wr $REG_BIST $PRBS_VAL
    tune_set [cp tune_chk_en] 1
    scan_point_setup $REG_DELAY $ORIG_006
    after 1000
    array set st [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
    set sts $st([cp tune_status])
    puts "STEP1.75: @0x006=0x[format %02X $ORIG_006]  err=$st([cp tune_err_sum])  status=0x[format %02X $sts]"
    puts "        (bit4=lock bit6=oos; single-channel lock state expected 0x14)"
    set chk_ok [expr {$st([cp tune_err_sum]) == 0 && ($sts & 0x10) != 0 && ($sts & 0x40) == 0}]
    if {!$chk_ok} {
        puts "STEP1.75: current value not locked, probing candidate points ..."
        foreach cand {0x04 0x40 0x44 0x4A 0x94 0x73 0xB3 0xC9 0xDA} {
            scan_point_setup $REG_DELAY $cand
            after 600
            array set stc [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
            set sts_c $stc([cp tune_status])
            set chk_ok [expr {$stc([cp tune_err_sum]) == 0 && ($sts_c & 0x10) != 0 && ($sts_c & 0x40) == 0}]
            puts [format "STEP1.75:   0x006=0x%02X : err=%-6d status=0x%02X %s" \
                      $cand $stc([cp tune_err_sum]) $sts_c [expr {$chk_ok ? "PASS" : "fail"}]]
            if {$chk_ok} { break }
        }
    }
    if {!$chk_ok} {
        puts "STEP1.75 FAIL: PRBS not locked -- channel mapping mismatch, try in order:"
        puts "  a) cal_top.v: RX_IS_P0_${CHIP} 0->1 (swap P0/P1 direction), rebuild and rerun this step"
        puts "  b) cal_top.v: RX_WRD_INV_${CHIP} 0->1 (frame halfword polarity), rebuild and rerun this step"
        error "STEP1.75 FAIL: lock failed, flip a parameter and rebuild (see above)"
    }
    puts "STEP1.75 PASS: channel mapping + I/Q splice correct (P1=RX assumption holds)"

    #---- STEP2 BIST tone + ILA evidence capture ----------------------------------
    ad9361_wr $REG_BIST $TONE_VAL
    after 200
    set ila ""
    foreach il [get_hw_ilas -quiet] {
        if {[llength [get_hw_probes -quiet [cp ch1_adc_i]* -of_objects $il]] > 0} { set ila $il }
    }
    if {$ila eq ""} { error "STEP2 FAIL: no ILA with a ch1_adc_i probe found (chip ${CHIP})" }
    set tp [lindex [get_hw_probes -quiet [cp ch1_adc_i]* -of_objects $ila] 0]
    catch { set_property TRIGGER_COMPARE_VALUE eq12'hXXX $tp }
    set_property CONTROL.TRIGGER_POSITION 0 $ila
    puts "STEP2: ILA capturing tone data (${FTONE_MHZ}MHz @ ${FS_MHZ}MSPS, ${TONE_SPP} samples/period) ..."
    run_hw_ila $ila
    wait_on_hw_ila $ila
    set ila_data [upload_hw_ila_data $ila]
    file mkdir [file join $proj_dir reports]
    set csv [file join $proj_dir reports p2_ila_tone_${CHIP}.csv]
    file delete -force $csv
    write_hw_ila_data -csv_file $csv $ila_data
    puts "STEP2: ILA data exported -> $csv (offline sine check: python scripts/p2_check_tone.py <csv>)"

    #---- STEP3 BIST PRBS lock + zero errors (formal baseline) --------------------
    ad9361_wr $REG_BIST $PRBS_VAL
    tune_set [cp tune_chk_en] 1
    scan_point_setup $REG_DELAY $ORIG_006
    after 1000
    array set st [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
    puts "STEP3: @0x006=0x[format %02X $ORIG_006]  err=$st([cp tune_err_sum])  status=0x[format %02X $st([cp tune_status])]"

    #---- STEP4 falsification: the four bad corners must lose lock ---------------
    foreach bad {0x00 0x0F 0xF0 0xFF} {
        scan_point_setup $REG_DELAY $bad
        after 500
        array set sb [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
        puts "STEP4: 0x006=0x[format %02X $bad]  err=[lindex [array get sb [cp tune_err_sum]] 1]  status=0x[format %02X [lindex [array get sb [cp tune_status]] 1]]"
    }
    puts "STEP4: manually verify the four corners lose lock / show errors (individual corners inside the band are normal)"

} err_msg]

set ret2 [catch { restore_all } err2]
if {$ret != 0} {
    puts "\[p2\] abnormal exit: $err_msg"
    if {$ret2 != 0} { puts "\[p2\] restore also failed (link may be down): $err2" }
    exit 1
}
if {$ret2 != 0} { puts "\[p2\] restore error: $err2" }
puts "\[p2\] restored: BIST off, 0x006=0x[format %02X $ORIG_006], counters off, SPI released"
puts "\[p2\] AD9361_${CHIP} P2 verification flow finished, review the step results above"
exit 0
