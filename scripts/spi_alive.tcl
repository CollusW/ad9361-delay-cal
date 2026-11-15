#==============================================================================
# spi_alive.tcl -- minimal SPI link liveness check (first thing after a
#                  board swap), board-aware
#
# Criteria:
#   A1 same-chip loopback: write 0x021=0x5A on the default chip, read back
#      0x5A -> SPI tx/rx path OK
#   A2 chip ID: 0x037 must read 0x0A (AD9361)
#   A3 read-only registers: 0x000 (SPI config) / 0x05E (BBPLL lock)
#   A4 dual-chip isolation (dual-chip boards only): write 0x021=0xA5 on the
#      second chip; reading the first chip must not return 0xA5
#
# Usage: vivado -mode batch -source scripts/spi_alive.tcl
# Board-specific values (part, firmware, chip list) come from
# boards/<BOARD>.cfg (BOARD env var, default 314). On single-chip boards
# the A4 cross-chip check is skipped.
#
# @author      Collus Wang, WorkBuddy-均衡
# @date        2026-11-15
#==============================================================================

set script_dir [file dirname [file normalize [info script]]]
set proj_dir   [file normalize [file join $script_dir ..]]
source [file join $script_dir ad9361_spi.tcl]

set rep_dir [file join $proj_dir reports]
file mkdir $rep_dir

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
    # allow enough time for the COE replay (2048 SPI writes, plus 1s margin)
    puts "\[sa\] program done, waiting 5s for COE replay"
    after 5000

    set chip1 [lindex $::BD_CHIP_LIST 0]
    set chip2 [lindex $::BD_CHIP_LIST 1]

    ad9361_set_chip $chip1
    ad9361_spi_takeover
    after 50

    puts "\[sa\] ---- chip '${chip1}' ----"
    set orig21 [ad9361_rd 0x021]
    puts [format "\[sa\] %s 0x021 original = 0x%02X" $chip1 $orig21]
    ad9361_wr 0x021 0x5A
    after 20
    set rd21 [ad9361_rd 0x021]
    puts [format "\[sa\] A1 same-chip loopback: write 0x5A read 0x%02X  -> %s" $rd21 \
        [expr {$rd21 == 0x5A ? "PASS" : "FAIL"}]]
    ad9361_wr 0x021 $orig21

    set id [ad9361_rd 0x037]
    puts [format "\[sa\] A2 chip ID (0x037) = 0x%02X  -> %s" $id \
        [expr {$id == 0x0A ? "PASS (AD9361)" : "FAIL"}]]

    set v000 [ad9361_rd 0x000]
    set v05e [ad9361_rd 0x05E]
    set v009 [ad9361_rd 0x009]
    set v017 [ad9361_rd 0x017]
    puts [format "\[sa\] A3 0x000=0x%02X 0x009=0x%02X 0x017=0x%02X 0x05E=0x%02X" \
        $v000 $v009 $v017 $v05e]

    if {$chip2 ne ""} {
        puts "\[sa\] ---- chip '${chip2}' ----"
        ad9361_set_chip $chip2
        set orig21b [ad9361_rd 0x021]
        puts [format "\[sa\] %s 0x021 original = 0x%02X" $chip2 $orig21b]
        ad9361_wr 0x021 0xA5
        after 20
        set rdb [ad9361_rd 0x021]
        puts [format "\[sa\] %s same-chip loopback: write 0xA5 read 0x%02X  -> %s" $chip2 $rdb \
            [expr {$rdb == 0xA5 ? "PASS" : "FAIL"}]]
        ad9361_wr 0x021 $orig21b

        ad9361_set_chip $chip1
        set rdb2 [ad9361_rd 0x021]
        puts [format "\[sa\] A4 dual-chip isolation: after writing 0xA5 on %s, reading %s = 0x%02X  -> %s" $chip2 $chip1 $rdb2 \
            [expr {$rdb2 != 0xA5 ? "PASS" : "FAIL (crosstalk)"}]]

        ad9361_set_chip $chip2
        set id2 [ad9361_rd 0x037]
        puts [format "\[sa\] %s chip ID (0x037) = 0x%02X  -> %s" $chip2 $id2 \
            [expr {$id2 == 0x0A ? "PASS (AD9361)" : "FAIL"}]]
    } else {
        puts "\[sa\] A4 dual-chip isolation: skipped (single-chip board)"
    }

} em]

if {$RET != 0} {
    puts "SPI_ALIVE_ERROR: $em"
    exit 1
}
puts "SPI_ALIVE_DONE"
exit 0
