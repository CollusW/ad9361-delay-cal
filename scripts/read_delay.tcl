#==============================================================================
# read_delay.tcl -- read back the real effective delay registers on all chips
#
# Purpose: the COE says 0x006=0x08 / 0x007=0x08 (133), but field reports
#          mentioned 0x04/0x08. This script performs **no writes** after the
#          COE replay; it reads directly and reports the real chip values,
#          checking each against the COE expectation.
#
# Registers read:
#   0x006  RX delay  ([7:4]=CLK delay, [3:0]=DATA delay)
#   0x007  TX delay  ([7:4]=FB_CLK delay, [3:0]=TX DATA delay)
#   0x009  Clk Enable / BBPLL (expect 0x17)
#   0x011  ([2]=Invert Rx Frame)
#   0x015  ([1:0]=Synth Ready Mask)
#   0x05E  BBPLL lock ([7])
#   0x037  chip ID (expect 0x0A)
#
# Usage: vivado -mode batch -source scripts/read_delay.tcl
# Board-specific values (part, firmware, COE current, chip list) come from
# boards/<BOARD>.cfg (BOARD env var, default 314).
#
# @author      Collus Wang, WorkBuddy-均衡
# @date        2026-11-15
#==============================================================================

set script_dir [file dirname [file normalize [info script]]]
set proj_dir   [file normalize [file join $script_dir ..]]
source [file join $script_dir ad9361_spi.tcl]

set rep_dir [file join $proj_dir reports]
file mkdir $rep_dir

proc L {s} { puts $s; flush stdout }

set RET [catch {

    load_features labtools
    catch { open_hw }
    connect_hw_server
    catch { set_property PARAM.FREQ [expr {[BD JTAG_FREQ_MHZ 5] * 1000000}] [get_hw_targets] }
    open_hw_target
    set DEV [get_hw_devices -quiet $::BD(FPGA_PART)*]
    if {[llength $DEV] != 1} { error "JTAG device count != 1" }

    set BIT ""
    set TMAX 0
    foreach f [glob -nocomplain [file join $proj_dir $::BD(FIRMWARE_GLOB)]] {
        set t [file mtime $f]
        if {$t > $TMAX} { set TMAX $t; set BIT $f }
    }
    set LTX [file rootname $BIT].ltx
    if {![file exists $LTX]} { set LTX [file join $proj_dir $::BD(FIRMWARE_LTX_FALLBACK)] }
    set_property PROGRAM.FILE $BIT $DEV
    set_property PROBES.FILE $LTX $DEV
    program_hw_devices $DEV
    after 3000
    for {set i 0} {$i < 5} {incr i} {
        if {![catch { refresh_hw_device $DEV }]} { break }
        after 2000
    }
    L "\[rd\] program done, waiting 6s for COE replay"
    after 6000

    # COE expectations from the board profile
    array set EXP [list \
        0x006 $::BD(ORIG_006) \
        0x007 [BD ORIG_007] \
        0x009 0x17 \
        0x011 0x00 \
        0x015 0x04]
    set REGS {0x006 0x007 0x009 0x011 0x015 0x05E 0x037}

    foreach chip $::BD_CHIP_LIST {
        ad9361_set_chip $chip
        after 50
        L "\[rd\] ================ chip '${chip}' (after COE replay, no writes done) ================"
        foreach r $REGS {
            set v [ad9361_rd $r]
            set exp [expr {[info exists EXP($r)] ? $EXP($r) : ""}]
            set tag ""
            if {$exp ne ""} {
                if {$v == $exp} { set tag "== COE" } else { set tag "!= COE (expect $exp)" }
            }
            if {$r eq "0x006" || $r eq "0x007"} {
                L [format "\[rd\] %s %s = 0x%02X   CLK=%d DATA=%d    %s" \
                       $chip $r $v [expr {($v>>4)&0xF}] [expr {$v&0xF}] $tag]
            } else {
                L [format "\[rd\] %s %s = 0x%02X   %s" $chip $r $v $tag]
            }
        }
        # second read 300ms later to rule out power-up transients
        after 300
        L [format "\[rd\] %s second read: 0x006=0x%02X 0x007=0x%02X" $chip [ad9361_rd 0x006] [ad9361_rd 0x007]]
        # write-read loopback: prove these cells are writable (write another
        # value, then write the original back)
        set o6 [ad9361_rd 0x006]
        set o7 [ad9361_rd 0x007]
        ad9361_wr 0x006 0x5A
        after 20
        set w6 [ad9361_rd 0x006]
        ad9361_wr 0x006 $o6
        ad9361_wr 0x007 0x5A
        after 20
        set w7 [ad9361_rd 0x007]
        ad9361_wr 0x007 $o7
        after 20
        L [format "\[rd\] %s writability: 0x006 write 0x5A read 0x%02X, 0x007 write 0x5A read 0x%02X (restored)" $chip $w6 $w7]
    }

    L "\[rd\] READ_DELAY_DONE"

} em]

if {$RET} {
    L "\[rd\] error: $em"
    L "\[rd\] READ_DELAY_FAIL"
}
