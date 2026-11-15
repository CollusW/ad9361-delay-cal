#==============================================================================
# ht_hw_setup.tcl -- HT session: hardware connect / program / preflight
#
#   ht_find_firmware        locate bit+ltx (package firmware\ first, project
#                           runs dir fallback); names come from the board cfg
#                           (TOP_NAME / FIRMWARE_GLOB / FIRMWARE_LTX_FALLBACK)
#   ht_open_target          connect hw_server -> set JTAG freq -> open target
#                           -> device-unique check (part from the cfg)
#   ht_program_device        program + 3s wait + refresh retry (long-cable
#                           field experience)
#   ht_program_retry_low    automatic low-freq retry after the high freq fails
#                           (chamber long-cable margin; freqs from the cfg:
#                           JTAG_FREQ_MHZ / JTAG_FREQ_LOW_MHZ)
#   ht_wait_ad9361_boot     wait for the 9361 power-up config (0x006 reads
#                           back the cfg ORIG_006 COE value)
#   ht_preflight            preflight C2~C4 (probe isolation / per-chip
#                           BBPLL / per-chip ENSM, chips from the cfg)
#
# Requires: ad9361_spi.tcl sourced
# Globals produced: ht_dev (device handle), ht_jtag_mhz (freq actually used)
#
# @author      Collus Wang, WorkBuddy-均衡
# @date        2026-11-15
# @remark      v1.1 HT framework, unified via boards/*.cfg.
#==============================================================================

#------------------------------------------------------------------------------
# locate bit / ltx
#   first: package layout <root>\firmware\<top>.bit (root = parent of scripts/)
#   fallback: project layout <root>\<FIRMWARE_GLOB> (newest mtime wins)
# returns {bit ltx}; error when not found
#------------------------------------------------------------------------------
proc ht_find_firmware {} {
    set script_dir [file dirname [file normalize [info script]]]
    set root [file normalize [file join $script_dir ..]]
    set top [BD TOP_NAME]

    set bit ""
    set cand [file join $root firmware ${top}.bit]
    if {[file exists $cand]} {
        set bit $cand
    } else {
        set tmax 0
        foreach f [glob -nocomplain [file join $root [BD FIRMWARE_GLOB]]] {
            set t [file mtime $f]
            if {$t > $tmax} { set tmax $t; set bit $f }
        }
    }
    if {$bit eq ""} { error "${top}.bit not found (run build on dev machine first, or check firmware dir in package)" }

    set ltx [file rootname $bit].ltx
    if {![file exists $ltx]} {
        foreach f [glob -nocomplain [file join $root firmware ${top}.ltx] \
                              [file join $root [BD FIRMWARE_LTX_FALLBACK]]] {
            if {[file exists $f]} { set ltx $f; break }
        }
    }
    if {![file exists $ltx]} { error "${top}.ltx not found (must pair with bit)" }
    return [list $bit $ltx]
}

#------------------------------------------------------------------------------
# connect hw_server + open target (freq_mhz: e.g. 5 or 2.5, cfg default)
# returns: device object; globals ht_dev / ht_jtag_mhz / ht_target set
#------------------------------------------------------------------------------
proc ht_open_target {{freq_mhz ""}} {
    global ht_dev ht_target ht_jtag_mhz

    if {$freq_mhz eq ""} { set freq_mhz [BD JTAG_FREQ_MHZ 5] }

    load_features labtools
    catch { open_hw }
    connect_hw_server

    # wait for the target to appear (board may power up after the software,
    # up to 60s)
    set found 0
    for {set i 0} {$i < 30} {incr i} {
        if {[llength [get_hw_targets -quiet]] > 0} { set found 1; break }
        if {$i == 0} { puts "\[hw\] waiting for JTAG target (up to 60s, is board powered?) ..." }
        after 2000
    }
    if {!$found} { error "no JTAG target within 60s: check board power / JTAG cable (chamber port) / JTAG adapter" }

    catch { set_property PARAM.FREQ [expr {int($freq_mhz * 1000000)}] [get_hw_targets] }
    open_hw_target
    set ht_target [get_hw_targets]
    set ht_dev    [get_hw_devices -quiet [BD FPGA_PART]*]
    set ht_jtag_mhz $freq_mhz
    if {[llength $ht_dev] != 1} {
        error "JTAG anomaly: [llength $ht_dev] [BD FPGA_PART] found (expect 1)"
    }
    puts "\[hw\] connected [get_property PART $ht_dev] @ JTAG ${freq_mhz} MHz"
    return $ht_dev
}

#------------------------------------------------------------------------------
# program + wait for PL/9361/MMCM ready + refresh (5 retries)
# returns: 1 success / 0 failure
#------------------------------------------------------------------------------
proc ht_program_device {dev bit ltx} {
    set_property PROGRAM.FILE $bit $dev
    set_property PROBES.FILE $ltx $dev
    puts "\[hw\] programming FPGA: [file tail $bit]"
    program_hw_devices $dev
    # critical: wait for PL startup + COE configuring the 9361 + MMCM lock
    # before refresh (long-cable field experience)
    puts "\[hw\] wait PL/9361/MMCM ready (3s) ..."
    after 3000
    set ok 0
    for {set i 0} {$i < 5} {incr i} {
        if {![catch { refresh_hw_device $dev } em]} { set ok 1; break }
        puts "\[hw\] refresh failed (attempt [expr {$i+1}]): $em"
        after 2000
    }
    return $ok
}

#------------------------------------------------------------------------------
# program main entry: try the cfg high freq; if refresh keeps failing, retry
# once at the cfg low freq (chamber long-cable margin)
# returns: 1 success / 0 failure
#------------------------------------------------------------------------------
proc ht_program_with_fallback {bit ltx} {
    global ht_dev ht_jtag_mhz

    set freqs [list [BD JTAG_FREQ_MHZ 5] [BD JTAG_FREQ_LOW_MHZ 2.5]]
    set f0 [lindex $freqs 0]
    foreach freq $freqs {
        if {$freq != $f0} {
            puts "\[hw\] ${f0} MHz unstable, retry at ${freq} MHz (close and reopen target) ..."
            catch { close_hw_target }
            catch { disconnect_hw_server }
        }
        ht_open_target $freq
        if {[ht_program_device $ht_dev $bit $ltx]} {
            set ht_jtag_mhz $freq
            return 1
        }
    }
    return 0
}

#------------------------------------------------------------------------------
# wait for AD9361 power-up config completion (0x006 reads back the cfg COE
# current value ORIG_006, up to 12s)
# returns: 1 / 0
#------------------------------------------------------------------------------
proc ht_wait_ad9361_boot {chip} {
    set orig [BD ORIG_006]
    ad9361_set_chip $chip
    ad9361_spi_takeover
    set ok 0
    set v -1
    for {set i 0} {$i < 24} {incr i} {
        set v [ad9361_rd 0x006]
        if {$v == $orig} { set ok 1; break }
        after 500
    }
    if {$ok} {
        puts "\[hw\] $chip 0x006 reads 0x[format %02X $orig] (COE consistent, SPI control loop OK)"
    } else {
        puts "\[hw\] $chip 0x006 abnormal read 0x[format %02X $v] (SPI channel or config error)"
    }
    return $ok
}

#------------------------------------------------------------------------------
# preflight C2~C4 (C1 device-unique was already checked at connect time)
#   C2 probe isolation: write magic to one chip, read from the other, the
#      read-back must fail (needs two chips; skipped on single-chip boards)
#   C3 per-chip BBPLL lock
#   C4 per-chip ENSM entering a data state
# returns: {c2 c3(chip1) c3(chip2) ... c4(chip1) c4(chip2) ...}
#         (all 1 = preflight pass; chip order = cfg AD9361_CHIPS)
#------------------------------------------------------------------------------
proc ht_preflight {} {
    set chips $::BD_CHIP_LIST

    # C2
    if {[llength $chips] < 2} {
        puts "\[pf\] C2 probe isolation: skipped (single-chip board, no cross-talk path)"
        set c2 1
    } else {
        set wchip [lindex $chips end]
        set rchip [lindex $chips 0]
        ad9361_set_chip $wchip
        ad9361_wr 0x021 0x5A
        ad9361_wr 0x3DF 0xC3
        ad9361_set_chip $rchip
        set r21 [ad9361_rd 0x021]
        set r3d [ad9361_rd 0x3DF]
        set c2 [expr {$r21 != 0x5A && $r3d != 0xC3}]
        puts [format "\[pf\] C2 probe isolation: %s reads 0x%02X/0x%02X -> %s" $rchip $r21 $r3d \
                  [expr {$c2 ? "PASS" : "FAIL (probe crosstalk!)"}]]
        ad9361_set_chip $wchip
        catch { ad9361_wr 0x021 0x0A }
        catch { ad9361_wr 0x3DF 0x01 }
    }

    # C3 / C4
    set c3_list {}
    set c4_list {}
    foreach chip $chips {
        ad9361_set_chip $chip
        ad9361_ensure_clk
        set v5e [ad9361_rd 0x05E]
        set c3 [expr {($v5e & 0x80) != 0}]
        puts [format "\[pf\] C3 %s BBPLL: 0x05E=0x%02X -> %s" $chip $v5e \
                  [expr {$c3 ? "PASS" : "FAIL"}]]
        lappend c3_list $c3

        tune_set_multi [list [cp vio_rtx_ctrl] 1 [cp vio_rx_en] 1 [cp vio_tx_en] 0]
        after 50
        set ok4 [ad9361_ensm_fdd]
        set st [expr {[ad9361_rd 0x017] & 0x0F}]
        puts [format "\[pf\] C4 %s ENSM: state=%d -> %s" $chip $st \
                  [expr {$ok4 ? "PASS" : "FAIL"}]]
        lappend c4_list $ok4
        tune_set_multi [list [cp vio_rtx_ctrl] 1 [cp vio_rx_en] 0 [cp vio_tx_en] 0]
        after 20
    }
    return [concat [list $c2] $c3_list $c4_list]
}
