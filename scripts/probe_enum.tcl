#==============================================================================
# probe_enum.tcl -- read-only probe enumeration for a freshly programmed board
#
# Purpose: first on-board step before any scan. Program the bit, refresh debug
#          cores, then for each chip instance check that the cfg-derived probe
#          prefix uniquely locates every VIO probe the scan chain touches.
#          Catches cfg/prefix mismatches in ~1 minute instead of a confusing
#          hang deep inside scan_rx.tcl.
#
# Usage:
#   set BOARD=331B
#   vivado -mode batch -source scripts\probe_enum.tcl
#   (or run scripts\run_probe_enum.bat which sets BOARD for you)
#
# Board via env BOARD (default 314). Read-only: no register writes, no pin
# takeover, no SPI transactions. Safe to run repeatedly.
#
# @author Collus Wang, TRAE-Solo
# @date   2026-12-07
#==============================================================================

set script_dir [file dirname [file normalize [info script]]]
set proj_dir   [file normalize [file join $script_dir ..]]
source [file join $script_dir ad9361_spi.tcl]   ;# also loads boards cfg via boards_cfg_auto

puts "=============================================================="
puts " PROBE ENUM -- board=$::BD(BOARD_ID)  part=$::BD(FPGA_PART)"
puts " chips=$::BD_CHIP_LIST   (read-only, no register writes)"
puts "=============================================================="

#---- locate bit / ltx (same logic as scan_rx.tcl) ---------------------------
set bit ""
set tmax 0
foreach f [glob -nocomplain [file join $proj_dir $::BD(FIRMWARE_GLOB)]] {
    set t [file mtime $f]
    if {$t > $tmax} { set tmax $t; set bit $f }
}
if {$bit eq ""} { error "bit not found via $::BD(FIRMWARE_GLOB) under $proj_dir; build firmware first" }
set ltx [file rootname $bit].ltx
if {![file exists $ltx]} { set ltx [file join $proj_dir $::BD(FIRMWARE_LTX_FALLBACK)] }
puts "\[enum\] BIT: $bit"
puts "\[enum\] LTX: $ltx (exists=[file exists $ltx])"

#---- key VIO probes the scan chain addresses via cp <name> ------------------
set key_probes {
    vio_spi_ctrl  vio_spi_wdata  vio_spi_wdata_valid
    vio_rtx_ctrl  vio_rx_en      vio_tx_en         vio_tx_type
    tune_chk_en   tune_chk_clr   tune_err_sum      tune_status
}

set ret [catch {
    load_features labtools
    catch { open_hw }
    connect_hw_server
    open_hw_target

    #--- device selection: JTAG IDCODE often exposes only the die name --------
    set ALLDEV [get_hw_devices -quiet]
    puts "\[enum\] hw_devices on target: [llength $ALLDEV]"
    foreach d $ALLDEV {
        set pn [get_property NAME $d]
        set pp ""
        catch { set pp [get_property PART $d] }
        puts "\[enum\]   - NAME='$pn' PART='$pp'"
    }
    if {[llength $ALLDEV] == 0} {
        error "JTAG target opened but reported 0 devices. Check board power, cable seating, and that the JTAG-bank VCCO is powered."
    }
    set DEV [get_hw_devices -quiet $::BD(FPGA_PART)]
    if {[llength $DEV] == 0} {
        set die ""
        foreach re {^(xc7z[0-9]+) ^(xc7a[0-9]+t?) ^(xc7k[0-9]+t?)} {
            if {[regexp $re $::BD(FPGA_PART) -> die]} { break }
        }
        if {$die ne ""} { set DEV [get_hw_devices -quiet ${die}*] }
        if {[llength $DEV] > 0} {
            puts "\[enum\] NOTE: exact part '$::BD(FPGA_PART)' absent; matched die '$die*' (JTAG IDCODE identifies die only)"
        }
    }
    if {[llength $DEV] == 0 && [llength $ALLDEV] == 1} {
        set DEV $ALLDEV
        puts "\[enum\] NOTE: single device on chain, using it"
    }
    if {[llength $DEV] == 0} {
        error "cannot pick FPGA device for part '$::BD(FPGA_PART)' among chain: [join [lmap d $ALLDEV {get_property NAME $d}] {, }]"
    }
    if {[llength $DEV] > 1} {
        puts "\[enum\] WARN: [llength $DEV] devices matched; using first. Candidates:"
        foreach d $DEV { puts "\[enum\]   - [get_property NAME $d]" }
    }
    set DEV [lindex $DEV 0]
    puts "\[enum\] using device: [get_property NAME $DEV]"

    set_property PROGRAM.FILE $bit $DEV
    set_property PROBES.FILE $ltx $DEV
    puts "\[enum\] programming FPGA ..."
    program_hw_devices $DEV
    puts "\[enum\] waiting 3s for PL/MMCM ready ..."
    after 3000

    set refresh_ok 0
    for {set i 0} {$i < 5} {incr i} {
        if {![catch { refresh_hw_device $DEV } em]} { set refresh_ok 1; break }
        puts "\[enum\] refresh failed (attempt [expr {$i+1}]): $em"
        after 2000
    }
    if {!$refresh_ok} { error "refresh_hw_device failed 5x: debug-core clock not running (MMCM not locked? sys_clk not toggling?)" }

    set all_probes [get_hw_probes -quiet]
    puts "\[enum\] total hw_probes after refresh: [llength $all_probes]"

    foreach chip $::BD_CHIP_LIST {
        puts "--------------------------------------------------------------"
        puts "\[enum\] === chip instance: $chip ==="
        # set chip context directly (bypass ad9361_set_chip, which calls
        # spi_takeover -> would write VIO; we want strictly read-only here)
        set ::AD9361_CHIP $chip
        set ok_count 0
        set fail_list {}
        foreach name $key_probes {
            set pat [cp $name]
            set p [get_hw_probes -quiet $pat]
            set n [llength $p]
            if {$n == 1} {
                incr ok_count
                puts "\[enum\]   OK   $name"
            } else {
                lappend fail_list "$name(n=$n)"
                puts "\[enum\]   FAIL $name  matched=$n  pattern='$pat'"
                if {$n > 0} {
                    foreach hp $p { puts "\[enum\]        -> [get_property NAME $hp]" }
                }
            }
        }
        puts "\[enum\] chip $chip: $ok_count/[llength $key_probes] probes unique"
        if {[llength $fail_list] > 0} {
            puts "\[enum\]   PROBLEM: $fail_list"
            puts "\[enum\]   -> CHIP_PREFIX_FMT in boards/$::BD_BOARD.cfg likely wrong; inspect real probe names above and adjust prefix."
        }
    }
} err]

if {$ret} {
    puts "\[enum\] ERROR: $err"
} else {
    puts "\[enum\] all checks done."
}
catch { close_hw_target }
catch { disconnect_hw_server }
