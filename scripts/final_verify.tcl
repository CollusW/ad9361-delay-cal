#==============================================================================
# final_verify.tcl -- final acceptance: soak each chip at the recommended
#                     point + neighbor-window verification, board-aware
#
# Acceptance content (per chip):
#   1) 0x006 = RX optimum, 0x007 = TX optimum, digital loopback, long soak
#      -> expect err=0 and lock=1
#   2) fixed legacy points: 0x48/0x49/0x4B/0x4C should PASS. For a TX optimum
#      other than 0x49 these are fixed-point checks, not necessarily neighbors;
#      use the full TX matrix to assess the local window around another point.
#   3) fixed negative controls: 0x45/0x44 should FAIL (discrimination self-test)
#
# Usage: vivado -mode batch -source scripts/final_verify.tcl \
#          -tclargs [rx_best] [tx_best] [soak_s] [only_chip]
#        without arguments the defaults come from boards/<BOARD>.cfg
#        (RX_DEFAULT / TX_DEFAULT), overridable per run via -tclargs
#
# @author      Collus Wang, WorkBuddy-均衡
# @date        2026-11-15
# @remark      2026-11-14 parameterized RX_BEST/TX_BEST/SOAK_S, default
#              0x4A upgraded to 0x4B; unified via boards/*.cfg
# @remark      2026-12-07 Zynq JTAG die fallback, ARM DAP exclusion and
#              ONLY_CHIP: Collus Wang, TRAE-Kimi-K3.1-Pro
#==============================================================================

set script_dir [file dirname [file normalize [info script]]]
set proj_dir   [file normalize [file join $script_dir ..]]
source [file join $script_dir ad9361_spi.tcl]

set RX_BEST  $::BD(RX_DEFAULT)
set TX_BEST  [BD TX_DEFAULT 0x4B]  ;# boards without a characterized TX optimum keep the legacy default
set SOAK_S   60
set ONLY_CHIP ""   ;# optional 4th argv: verify a single chip only (per-chip optima differ on dual boards)
if {[info exists argv]} {
    if {[llength $argv] >= 1 && [lindex $argv 0] ne ""} { set RX_BEST [lindex $argv 0] }
    if {[llength $argv] >= 2 && [lindex $argv 1] ne ""} { set TX_BEST [lindex $argv 1] }
    if {[llength $argv] >= 3 && [lindex $argv 2] ne ""} { set SOAK_S  [lindex $argv 2] }
    if {[llength $argv] >= 4 && [lindex $argv 3] ne ""} { set ONLY_CHIP [lindex $argv 3] }
}
set ORIG_006 $::BD(ORIG_006)
set ORIG_007 $::BD(ORIG_007)
set FPGAPART $::BD(FPGA_PART)
set rep_dir [file join $proj_dir reports]
file mkdir $rep_dir
set STAMP [clock format [clock seconds] -format %Y%m%d_%H%M%S]

#---- locate bit / ltx (newest mtime wins) ------------------------------------
set bit ""
set tmax 0
foreach f [glob -nocomplain [file join $proj_dir $::BD(FIRMWARE_GLOB)]] {
    set t [file mtime $f]
    if {$t > $tmax} { set tmax $t; set bit $f }
}
set ltx [file rootname $bit].ltx
if {![file exists $ltx]} { set ltx [file join $proj_dir $::BD(FIRMWARE_LTX_FALLBACK)] }
puts "\[fv\] BIT: $bit"
puts "\[fv\] LTX: $ltx"

set ret [catch {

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
        puts "\[fv\] device pick: part '$FPGAPART' -> die '$die' -> [llength $DEV] match(es)"
    }
    if {[llength $DEV] != 1} { error "JTAG device abnormal: found [llength $DEV] $FPGAPART (expect 1)" }
    set_property PROGRAM.FILE $bit $DEV
    set_property PROBES.FILE $ltx $DEV
    program_hw_devices $DEV
    after 3000
    for {set i 0} {$i < 5} {incr i} {
        if {![catch { refresh_hw_device $DEV } em]} { break }
        after 2000
    }
    after 3000

    proc chk_pass {err sts} {
        expr {$err == 0 && ($sts & 0x10) != 0 && ($sts & 0x40) == 0 && ($sts & 0x01) == 0}
    }

    set RESULT {}
    foreach CHIP $::BD_CHIP_LIST {
        if {$ONLY_CHIP ne "" && $CHIP ne $ONLY_CHIP} { continue }
        ad9361_set_chip $CHIP
        ad9361_spi_takeover
        ad9361_ensure_clk
        ad9361_loopback_channels
        tune_set_multi [list [cp vio_rtx_ctrl] 1 [cp vio_rx_en] 1 [cp vio_tx_en] 1]
        after 50
        if {![ad9361_ensm_fdd]} { error "$CHIP ENSM did not enter a data state" }
        ad9361_rx_frame_align
        set v12 [ad9361_rd 0x012]
        ad9361_wr 0x012 [expr {$v12 | 0x02}]
        ad9361_wr 0x006 $RX_BEST
        ad9361_wr 0x3F4 0x00
        tune_set [cp vio_tx_type] 04
        ad9361_wr 0x3F5 0x01
        tune_set [cp tune_chk_en] 1
        after 300

        puts "\n\[fv\] ================= AD9361_${CHIP} ================="
        puts [format "\[fv\] 0x006=0x%02X 0x007=0x%02X 0x002=0x%02X 0x003=0x%02X 0x012=0x%02X 0x017=0x%02X" \
              [ad9361_rd 0x006] [ad9361_rd 0x007] [ad9361_rd 0x002] [ad9361_rd 0x003] \
              [ad9361_rd 0x012] [ad9361_rd 0x017]]

        #---- 1) long soak at the recommended point ---------------------------
        scan_point_setup 0x007 $TX_BEST
        after 1000
        array set s [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
        puts [format "\[fv\] soak start: 0x007=0x%02X, %d s ..." $TX_BEST $SOAK_S]
        set t0 [clock seconds]
        while {[clock seconds] - $t0 < $SOAK_S} { after 2000 }
        array set s [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
        set ok [chk_pass $s([cp tune_err_sum]) $s([cp tune_status])]
        puts [format "\[fv\] soak result: err=%-6d status=0x%02X -> %s" \
              $s([cp tune_err_sum]) $s([cp tune_status]) [expr {$ok ? "PASS" : "FAIL"}]]
        lappend RESULT [list $CHIP "soak ${SOAK_S}s @0x[format %02X $TX_BEST]" \
                        $s([cp tune_status]) $s([cp tune_err_sum]) $ok]

        #---- 2) neighbor window ------------------------------------------------
        foreach pt {0x48 0x49 0x4B 0x4C} {
            scan_point_setup 0x007 [expr {$pt}]
            after 600
            array set s [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
            set ok [chk_pass $s([cp tune_err_sum]) $s([cp tune_status])]
            puts [format "\[fv\] neighbor 0x%02X: err=%-6d status=0x%02X -> %s (expect PASS)" \
                  [expr {$pt}] $s([cp tune_err_sum]) $s([cp tune_status]) [expr {$ok ? "PASS" : "FAIL"}]]
            lappend RESULT [list $CHIP "neighbor 0x[format %02X [expr {$pt}]]" \
                            $s([cp tune_status]) $s([cp tune_err_sum]) $ok]
        }

        #---- 3) negative control below the window lower boundary --------------
        foreach pt {0x45 0x44} {
            scan_point_setup 0x007 [expr {$pt}]
            after 600
            array set s [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
            set ok [chk_pass $s([cp tune_err_sum]) $s([cp tune_status])]
            puts [format "\[fv\] out-of-window 0x%02X: err=%-6d status=0x%02X -> %s (expect FAIL)" \
                  [expr {$pt}] $s([cp tune_err_sum]) $s([cp tune_status]) [expr {$ok ? "PASS" : "FAIL"}]]
            lappend RESULT [list $CHIP "out-of-window 0x[format %02X [expr {$pt}]]" \
                            $s([cp tune_status]) $s([cp tune_err_sum]) $ok]
        }

        #---- restore -----------------------------------------------------------
        catch { ad9361_wr 0x3F5 0x00 }
        catch { ad9361_wr 0x007 $ORIG_007 }
        catch { ad9361_wr 0x006 $ORIG_006 }
        catch { tune_set [cp vio_tx_type] 00 }
        catch { tune_set [cp tune_chk_en] 0 }
        catch { tune_set_multi [list [cp vio_rx_en] 0 [cp vio_tx_en] 0 [cp vio_rtx_ctrl] 0] }
        catch { ad9361_spi_release }
    }

    #---- summary table ----------------------------------------------------------
    puts "\n\[fv\] ==================== acceptance summary ===================="
    set csv [file join $rep_dir final_verify_${STAMP}.csv]
    set fh [open $csv w]
    puts $fh "chip,item,status,err,pass"
    foreach r $RESULT {
        lassign $r chip item sts err ok
        puts [format "\[fv\] %-3s %-22s status=0x%02X err=%-6d %s" $chip $item $sts $err [expr {$ok ? "PASS" : "FAIL"}]]
        puts $fh [format "%s,\"%s\",0x%02X,%d,%d" $chip $item $sts $err $ok]
    }
    close $fh
    puts "\[fv\] CSV: [file tail $csv]"

} emsg]

if {$ret != 0} { puts "\[fv\] abnormal exit: $emsg"; exit 1 }
puts "\[fv\] done"
exit 0
