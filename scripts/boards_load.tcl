#==============================================================================
# boards_load.tcl -- board profile loader for boards/<board>.cfg (key = value)
#
# Usage (Tcl side):
#   source boards_load.tcl   ;# at script init, after source ad9361_spi.tcl
#   boards_cfg_load <board>  ;# explicit board, e.g. 314 / 133
#   boards_pick_board        ;# returns $env(BOARD) or default "314"
#   boards_cfg_auto          ;# pick + load + print banner (typical entry)
#
# Loaded values live in the global array ::BD(<KEY>) without spaces.
# Required keys are validated fail-fast:
#   BOARD_ID BOARD_DESC FPGA_PART TOP_NAME FIRMWARE_GLOB AD9361_CHIPS
#   ORIG_006 SAMPLE_RATE_MHZ
#
# Board selection order: env var BOARD -> default 314 (backward compatible:
# the 314 tone-chain scripts run unchanged without setting BOARD).
#
# Companion accessors:
#   BD_DEFAULT_CHIP     -> first entry of AD9361_CHIPS ("-" normalized to "")
#   BD_CHIP_LIST        -> chip list ("-" -> single empty element)
#   BD_MAP_PER_CHIP key -> per-chip mapping "T:0x52 TR:0x92" -> array chip->value
#
# @author Collus Wang, WorkBuddy-均衡
# @date   2026-11-15
#==============================================================================

proc boards_pick_board {} {
    set b ""
    if {[info exists ::env(BOARD)] && [string trim $::env(BOARD)] ne ""} {
        set b [string trim $::env(BOARD)]
    }
    if {$b eq ""} {
        puts "\[cfg\] BOARD not set, defaulting to 314"
        set b 314
    }
    return $b
}

# capture source-time directory (info script is only valid during source)
set _BOARDS_LOAD_DIR [file dirname [info script]]

proc boards_cfg_load {{board ""}} {
    if {$board eq ""} { set board [boards_pick_board] }
    set cfg [file normalize [file join $::_BOARDS_LOAD_DIR .. boards ${board}.cfg]]
    if {![file exists $cfg]} {
        error "board config not found: $cfg (expected boards/${board}.cfg)"
    }
    set ::BD_BOARD $board
    # reset keys from any previously loaded board profile (no stale carry-over)
    array unset ::BD
    set fh [open $cfg r]
    set n 0
    while {[gets $fh line] >= 0} {
        set line [string trim $line]
        if {$line eq "" || [string index $line 0] eq "#"} { continue }
        set idx [string first "=" $line]
        if {$idx < 0} { continue }
        set key [string trim [string range $line 0 [expr {$idx - 1}]]]
        set val [string trim [string range $line [expr {$idx + 1}] end]]
        set ::BD($key) $val
        incr n
    }
    close $fh

    # fail-fast required keys
    foreach k {BOARD_ID BOARD_DESC FPGA_PART TOP_NAME FIRMWARE_GLOB \
               AD9361_CHIPS ORIG_006 SAMPLE_RATE_MHZ} {
        if {![info exists ::BD($k)]} {
            error "boards/${board}.cfg missing required key: $k"
        }
    }

    # derived accessors
    set chips {}
    foreach c $::BD(AD9361_CHIPS) { lappend chips [string trim $c] }
    if {[llength $chips] == 1 && [lindex $chips 0] eq "-"} {
        set ::BD_CHIP_LIST [list ""]
        set ::BD_DEFAULT_CHIP ""
    } else {
        set ::BD_CHIP_LIST $chips
        set ::BD_DEFAULT_CHIP [lindex $chips 0]
    }
    puts "\[cfg\] board=$::BD(BOARD_ID) ($::BD(BOARD_DESC)) part=$::BD(FPGA_PART) keys=$n"
    return $board
}

proc boards_cfg_auto {{board ""}} {
    set b [boards_cfg_load $board]
    return $b
}

# Per-chip mapping helper: value like "T:0x52 TR:0x92" -> array via upvar
proc BD_MAP_PER_CHIP {key mapvar} {
    upvar 1 $mapvar m
    array unset m
    if {![info exists ::BD($key)]} { return 0 }
    foreach tok $::BD($key) {
        set idx [string first ":" $tok]
        if {$idx < 0} { continue }
        set c [string range $tok 0 [expr {$idx - 1}]]
        set v [string range $tok [expr {$idx + 1}] end]
        set m($c) $v
    }
    return [array size m]
}

# Convenience: get a key with fallback default when key absent on this board
proc BD {key {default ""}} {
    if {[info exists ::BD($key)]} { return $::BD($key) }
    return $default
}
