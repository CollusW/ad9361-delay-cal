#==============================================================================
# selfcheck.tcl -- power-on self-check after a product swap (mandatory
#                   precondition before any formal scan), board-aware
#
# C1 exactly one JTAG device
# C2 probe isolation: write magic values to TR, then read from T -- the
#    magic must not read back
# C3 every chip has BBPLL locked (0x05E[7]=1)
# C4 every chip's ENSM can enter FDD1 (state=10)
# C5 every chip's RX port has real data (BIST on + loopback off, ILA adc_i
#    distinct-value count)
#
# Usage: vivado -mode batch -source scripts/selfcheck.tcl -tclargs <SN>
#
# Board-specific values (FPGA part, firmware path, JTAG frequency) come
# from boards/<BOARD>.cfg (BOARD env var, default 314).
#
# @author      Collus Wang, WorkBuddy-均衡
# @date        2026-11-15
# @remark      unified via boards/*.cfg
#==============================================================================

set script_dir [file dirname [file normalize [info script]]]
set proj_dir   [file normalize [file join $script_dir ..]]
source [file join $script_dir ad9361_spi.tcl]

set FPGAPART $::BD(FPGA_PART)

set rep_dir [file join $proj_dir reports]
file mkdir $rep_dir
set STAMP [clock format [clock seconds] -format %Y%m%d_%H%M%S]
set SN "UNKNOWN"
if {[info exists argv]} {
    if {[llength $argv] >= 1} { set SN [lindex $argv 0] }
}
set LOGF [file join $rep_dir "selfcheck_${SN}_${STAMP}.log"]
set LOG [open $LOGF w]
set FAILS 0

proc L {s} {
    global LOG
    puts $s
    puts $LOG $s
    flush $LOG
}

proc chk {name cond detail} {
    global FAILS
    if {$cond} {
        L "\[ck\] PASS  $name  ($detail)"
    } else {
        L "\[ck\] FAIL  $name  ($detail)"
        incr FAILS
    }
}

# distinct-value count of the adc_i column: returns the unique count, -1 on failure
proc csv_uniq {path colpat} {
    if {![file exists $path]} { return -1 }
    set fp [open $path r]
    set hdr [gets $fp]
    set cols [split $hdr ,]
    set ci -1
    set k 0
    foreach h $cols {
        if {[string match $colpat $h]} { set ci $k }
        incr k
    }
    if {$ci < 0} { close $fp; return -1 }
    set seen [dict create]
    while {[gets $fp line] >= 0} {
        set f [split $line ,]
        if {$ci < [llength $f]} {
            dict set seen [lindex $f $ci] 1
        }
    }
    close $fp
    return [dict size $seen]
}

# grab one ILA capture into a CSV, return the csv path or an empty string
proc grab_ila {chip} {
    global rep_dir STAMP
    set out ""
    foreach il [get_hw_ilas -quiet] {
        set probes [get_hw_probes -quiet -of_objects $il]
        set has_adc 0
        foreach p $probes {
            set nm [get_property NAME $p]
            if {[string match *adc_i* $nm]} { set has_adc 1 }
        }
        if {$has_adc == 0} { continue }
        set csv [file join $rep_dir "sc_${chip}_${STAMP}.csv"]
        if {[catch {
            run_hw_ila $il
            after 400
            write_hw_ila_data -force -csv_file $csv [upload_hw_ila_data $il]
        } em]} {
            L "\[sc\] $chip ILA [get_property NAME $il] read error: $em"
            continue
        }
        set out $csv
        L "\[sc\] $chip ILA [get_property NAME $il] -> [file tail $csv]"
    }
    return $out
}

#---- locate bit / ltx (newest mtime wins) ------------------------------------
set BIT ""
set TMAX 0
foreach f [glob -nocomplain [file join $proj_dir $::BD(FIRMWARE_GLOB)]] {
    set t [file mtime $f]
    if {$t > $TMAX} {
        set TMAX $t
        set BIT $f
    }
}
if {$BIT eq ""} { error "bit not found for board $::BD(BOARD_ID) via $::BD(FIRMWARE_GLOB); build firmware first" }
set LTX [file rootname $BIT].ltx
if {![file exists $LTX]} { set LTX [file join $proj_dir $::BD(FIRMWARE_LTX_FALLBACK)] }
L "\[sc\] BIT: $BIT (mtime [clock format $TMAX -format {%Y-%m-%d %H:%M}])"
L "\[sc\] LTX: $LTX"

set RET [catch {

    load_features labtools
    catch { open_hw }
    connect_hw_server
    catch { set_property PARAM.FREQ [expr {[BD JTAG_FREQ_MHZ 5] * 1000000}] [get_hw_targets] }
    open_hw_target

    set DEV [get_hw_devices -quiet ${FPGAPART}*]
    if {[llength $DEV] != 1} {
        error "JTAG device count is not 1"
    }
    L "\[sc\] JTAG: [get_property PART $DEV]  SN=$SN"

    set_property PROGRAM.FILE $BIT $DEV
    set_property PROBES.FILE $LTX $DEV
    program_hw_devices $DEV
    after 3000
    for {set i 0} {$i < 5} {incr i} {
        if {![catch { refresh_hw_device $DEV }]} { break }
        after 2000
    }
    after 3000

    # C2 probe isolation (dual-chip boards only; single-chip boards have no
    # cross-talk path and skip this check)
    if {[llength $::BD_CHIP_LIST] >= 2} {
        set c2w [lindex $::BD_CHIP_LIST end]
        set c2r [lindex $::BD_CHIP_LIST 0]
        ad9361_set_chip $c2w
        ad9361_spi_takeover
        ad9361_wr 0x021 0x5A
        ad9361_wr 0x3DF 0xC3
        ad9361_set_chip $c2r
        set r21 [ad9361_rd 0x021]
        set r3d [ad9361_rd 0x3DF]
        set det [format "wrote %s 0x021=0x5A/0x3DF=0xC3, %s reads back 0x%02X/0x%02X" $c2w $c2r $r21 $r3d]
        if {$r21 == 0x5A} { set det "$det  (magic hit, probe crosstalk)" }
        chk "C2 probe isolation" [expr {$r21 != 0x5A && $r3d != 0xC3}] $det
        ad9361_set_chip $c2w
        ad9361_wr 0x021 0x0A
        ad9361_wr 0x3DF 0x01
    } else {
        chk "C2 probe isolation" 1 "skipped (single-chip board, no cross-talk path)"
    }

    # C3 / C4
    foreach chip $::BD_CHIP_LIST {
        ad9361_set_chip $chip
        ad9361_ensure_clk
        set v5e [ad9361_rd 0x05E]
        set d3 [format "0x05E=0x%02X" $v5e]
        chk "C3 $chip BBPLL" [expr {($v5e & 0x80) != 0}] $d3

        tune_set_multi [list [cp vio_rtx_ctrl] 1 [cp vio_rx_en] 1 [cp vio_tx_en] 0]
        after 50
        set ok4 [ad9361_ensm_fdd]
        set st [expr {[ad9361_rd 0x017] & 0x0F}]
        chk "C4 $chip ENSM" $ok4 "state=$st (expect 10)"
        tune_set_multi [list [cp vio_rtx_ctrl] 1 [cp vio_rx_en] 0 [cp vio_tx_en] 0]
        after 20
    }

    # C5 real data on the RX port (BIST tone, loopback off)
    foreach chip $::BD_CHIP_LIST {
        ad9361_set_chip $chip
        ad9361_ensure_clk
        tune_set_multi [list [cp vio_rtx_ctrl] 1 [cp vio_rx_en] 1 [cp vio_tx_en] 0]
        after 50
        ad9361_ensm_fdd
        ad9361_rx_frame_align
        ad9361_wr 0x3F5 0x00
        ad9361_wr 0x3F4 0x09
        after 300
        set csv [grab_ila $chip]
        set uq -1
        if {$csv ne ""} { set uq [csv_uniq $csv *adc_i*] }
        chk "C5 $chip RX port" [expr {$uq > 4}] "adc_i distinct values=$uq (BIST tone should give 16 levels)"
        ad9361_wr 0x3F4 0x00
        tune_set_multi [list [cp vio_rtx_ctrl] 1 [cp vio_rx_en] 0 [cp vio_tx_en] 0]
        after 20
    }

    L "\[sc\] ===== self-check done: FAIL=$FAILS ====="

} em]

close $LOG

if {$RET != 0} {
    puts "SELFCHECK_ERROR: $em"
    exit 1
}
if {$FAILS != 0} {
    puts "SELFCHECK_RESULT=FAIL($FAILS)"
    exit 2
}
puts "SELFCHECK_RESULT=PASS"
exit 0
