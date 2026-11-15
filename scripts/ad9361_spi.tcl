#==============================================================================
# ad9361_spi.tcl -- VIO-driven AD9361 SPI register read/write primitives
#                   (JTAG / hw_server), board-aware (single/dual chip)
#
# Board profiles (boards/<board>.cfg) select the addressing mode:
#   - dual-chip board (133, K7-325T): every probe is prefixed by the chip
#     instance (::AD9361_CHIP = T / TR). Caller runs ad9361_set_chip T|TR.
#     Probe path pattern = *u_chip_<chip>/<net>; T and TR are naturally
#     mutually exclusive under the wildcard.
#   - single-chip board (314, Artix-7): no prefix, probes are addressed
#     as */<net> (identical to the original 314 v1.2.0 scripts).
#
# Prerequisites: device programmed + refresh_hw_device, ltx loaded.
# Debug core VIO (133: cal_core/VIO_AD9361 probe_out4..6 + probe_in0;
#                 314: probe_out5..7 + probe_in0 -- same net names):
#   vio_spi_ctrl         SPI arbitration takeover (highest priority)
#   vio_spi_wdata_valid  frame request (level-sampled, idempotent resend)
#   vio_spi_wdata[23:0]  instruction word [23]=1 write / 0 read,
#                        [17:8]=address, [7:0]=data
#   spi_rdata[7:0]       SPI read-back data
#
# Note: VIO outputs update through JTAG and hold for ms-scale durations in
#       the FPGA; CfgReg re-sends the same instruction word meanwhile --
#       same-value rewrite is idempotent, no side effects.
#
# On source, this file auto-loads the board profile (env var BOARD,
# default 314 for backward compatibility of the tone-chain scripts) and
# selects the default chip from the cfg. Scripts may override afterwards
# via ad9361_set_chip.
#
# @author      Collus Wang, WorkBuddy-均衡 (chip prefixing, board cfg)
# @date        2026-11-15
# @remark      Based on 314 v1.2.0 ad9361_spi.tcl (WorkBuddy-GLM), adapted
#              for the 133 dual-chip board, then unified via boards/*.cfg.
#==============================================================================

#------------------------------------------------------------------------------
# chip selection: T / TR (dual-chip board) or "-" (single-chip board)
#------------------------------------------------------------------------------
proc ad9361_set_chip {chip} {
    # normalize: "-" means single-chip mode (empty prefix)
    if {$chip eq "-"} { set chip "" }
    # validate against board profile chip list when available
    if {[info exists ::BD_CHIP_LIST]} {
        if {[lsearch -exact $::BD_CHIP_LIST $chip] < 0} {
            error "chip arg '$chip' not in board profile chips: $::BD_CHIP_LIST"
        }
    } elseif {$chip ne "T" && $chip ne "TR" && $chip ne ""} {
        error "chip arg must be T, TR or '-', got: $chip"
    }
    set ::AD9361_CHIP $chip
    if {$chip eq ""} {
        puts "\[spi\] single-chip mode (top-level probes, no instance prefix)"
    } else {
        puts "\[spi\] target chip = AD9361_${chip} (prefix *u_chip_${chip}/)"
    }
    # Lesson from 2026-11-12 board run: each chip has its own vio_spi_ctrl;
    # after switching chips the bus must be re-taken-over, otherwise that
    # chip's SPI bus is not driven by the FPGA and register reads return
    # 0x00 constantly (misread as chip-not-powered). Take over here;
    # called before program_hw_devices it silently skips (no VIO yet).
    catch { ad9361_spi_takeover }
    return
}

# chip-prefixed probe pattern: cp vio_spi_ctrl
#   dual-chip  -> *u_chip_T/vio_spi_ctrl
#   single     -> */vio_spi_ctrl            (314 v1.2.0 addressing, verbatim)
proc cp {name} {
    if {![info exists ::AD9361_CHIP]} {
        error "ad9361_set_chip not called; select a chip first (T/TR, or '-' for single-chip boards)"
    }
    if {$::AD9361_CHIP eq ""} { return "*/$name" }
    set fmt "u_chip_%s/"
    if {[info exists ::BD(CHIP_PREFIX_FMT)] && $::BD(CHIP_PREFIX_FMT) ne ""} {
        set fmt $::BD(CHIP_PREFIX_FMT)
    }
    # the cfg template may already carry the leading '*' and the trailing '/'
    # (documented form, e.g. *u_chip_%s/); strip both, then reassemble the
    # canonical single-star single-slash pattern. Tolerates either form.
    set fmt [string trimright [string trimleft $fmt "*"] "/"]
    return "*[format $fmt $::AD9361_CHIP]/$name"
}

#------------------------------------------------------------------------------
# probe location: unique wildcard match, error out on failure
#------------------------------------------------------------------------------
proc tune_probe {pat} {
    set p [get_hw_probes -quiet $pat]
    if {[llength $p] == 1} { return $p }

    # fallback: occasionally the probe path contains a core-instance segment
    # (u_chip_T/VIO_AD9361/vio_xxx) -- match by trailing name substring
    set key ""
    if {[llength $p] == 0} { set key [lindex [split [string trim $pat *] /] end] }
    if {$key ne ""} {
        set hits {}
        foreach hp [get_hw_probes -quiet] {
            if {[string first $key [get_property NAME $hp]] >= 0} { lappend hits $hp }
        }
        if {[llength $hits] == 1} { return $hits }
    }

    error "probe locate failed: $pat matched [llength $p] (expect 1). Is device program+refresh done? chip selected?"
}

#------------------------------------------------------------------------------
# VIO output set (single probe): set value -> commit
# Note: 2019.1 get_hw_vios -of_objects does not accept hw_probe, so all
#       VIOs are committed at once; on refresh each VIO model was uploaded
#       from hardware, so a full commit is an idempotent no-op for others.
#------------------------------------------------------------------------------
proc tune_set {pat value} {
    set p [tune_probe $pat]
    set_property OUTPUT_VALUE $value $p
    commit_hw_vio [get_hw_vios]
    return
}

#------------------------------------------------------------------------------
# VIO input read (single probe): refresh -> get (hex string to integer)
#------------------------------------------------------------------------------
proc tune_get {pat} {
    set p [tune_probe $pat]
    refresh_hw_vio [get_hw_vios]
    return [tune_hex2int [get_property INPUT_VALUE $p]]
}

#------------------------------------------------------------------------------
# multi-probe set: {pat1 val1 pat2 val2 ...} -- set all, then one commit
#------------------------------------------------------------------------------
proc tune_set_multi {kvlist} {
    array set kv $kvlist
    foreach pat [array names kv] {
        set p [tune_probe $pat]
        set_property OUTPUT_VALUE $kv($pat) $p
    }
    commit_hw_vio [get_hw_vios]
    return
}

#------------------------------------------------------------------------------
# refresh and read multiple probes: {pat1 pat2 ...} -> dict pat value (int)
#------------------------------------------------------------------------------
proc tune_hex2int {s} {
    set s [string trim $s]
    if {$s eq ""} { return 0 }
    if {[regexp {^0[xX]} $s]} {
        return [expr $s]
    }
    if {[scan $s %x v] == 1} { return $v }
    return -code error "cannot parse probe value: $s"
}

proc tune_get_multi {patlist} {
    refresh_hw_vio [get_hw_vios]
    set result {}
    foreach pat $patlist {
        lappend result $pat [tune_hex2int [get_property INPUT_VALUE [tune_probe $pat]]]
    }
    return $result
}

#==============================================================================
#                          AD9361 SPI read / write
#==============================================================================

#------------------------------------------------------------------------------
# SPI bus arbitration takeover
#------------------------------------------------------------------------------
proc ad9361_spi_takeover {} {
    tune_set [cp vio_spi_ctrl] 1
    after 5
}

#------------------------------------------------------------------------------
# SPI bus release
#------------------------------------------------------------------------------
proc ad9361_spi_release {} {
    tune_set [cp vio_spi_ctrl] 0
    after 5
}

#------------------------------------------------------------------------------
# write AD9361 register (24-bit instruction word: bit23=1 means write)
# Note: OUTPUT_VALUE of a 24-bit probe must be a 6-digit hex string
#------------------------------------------------------------------------------
proc ad9361_wr {addr data} {
    set w [expr {0x800000 | (($addr & 0x3FF) << 8) | ($data & 0xFF)}]
    tune_set [cp vio_spi_wdata] [format %06X $w]
    after 2
    tune_set [cp vio_spi_wdata_valid] 1
    after 2
    tune_set [cp vio_spi_wdata_valid] 0
    after 2
    return
}

#------------------------------------------------------------------------------
# read AD9361 register (bit23=0 means read, 8-bit result)
#------------------------------------------------------------------------------
proc ad9361_rd {addr} {
    set w [expr {($addr & 0x3FF) << 8}]
    tune_set [cp vio_spi_wdata] [format %06X $w]
    after 2
    tune_set [cp vio_spi_wdata_valid] 1
    after 2
    tune_set [cp vio_spi_wdata_valid] 0
    after 5
    return [tune_get [cp spi_rdata]]
}

#------------------------------------------------------------------------------
# clock / BBPLL enable guarantee (added 2026-11-12 after board run)
#
# Symptom: COE word 5 (0x009=0x17, digital power-up D2 + BBPLL enable D0)
#       failed to settle in the chip, read back 0x10 (factory default) ->
#       BBPLL unlocked (0x05E bit7=0) -> ENSM stuck in SLEEP -> LVDS
#       DATA_CLK absent -> MMCM unlocked -> calibration/PRBS chain dead.
#       Other words of the same batch (0x2A6/0x2A8/0x2AB/0x2AC) were fine;
#       only this word was affected, suspected POR-window related. Rewrite
#       it here once and verify the locked state.
# Return: 1 = BBPLL locked
#------------------------------------------------------------------------------
proc ad9361_ensure_clk {{tries 5}} {
    set v [ad9361_rd 0x009]
    if {($v & 0x03) != 0x03} {
        puts "\[spi\] 0x009 clock/BBPLL not enabled (read 0x[format %02X $v]), rewrite 0x17"
        ad9361_wr 0x009 0x17
        after 20
        set v [ad9361_rd 0x009]
        puts "\[spi\] 0x009 after rewrite = 0x[format %02X $v]"
    }
    for {set i 0} {$i < $tries} {incr i} {
        set e [ad9361_rd 0x05E]
        if {($e & 0x80)} {
            puts "\[spi\] BBPLL locked (0x05E=0x[format %02X $e])"
            return 1
        }
        after 100
    }
    puts "\[spi\] WARN: BBPLL not locked (0x05E=0x[format %02X $e])"
    return 0
}

#------------------------------------------------------------------------------
# ENSM advance to a data state (added 2026-11-12 after board run, critical)
#
# Symptom: 0x017 stuck at 0x05, Rx data port shows zero transitions, PRBS
#       permanently OOS, err stuck at 0.
# Per UG-570 Table 13: 0=SLEEP 1-4=CAL 5=ALERT1 6=Tx1 7=TxFLUSH
#                      8=Rx1 9=RxFLUSH 10=FDD1 11=FDDFLUSH
#       -> 0x05 = ALERT1 = "synthesizers on, signal chain disabled": the
#       data port cannot output anything.
# Per UG-671 0x015:
#       D1 = Rx Synth Ready Mask, D0 = Tx Synth Ready Mask. When 0, ENSM
#       must wait for the corresponding RF VCO calibration to complete
#       before advancing; on this board VCO calibration was incomplete so
#       the state machine stayed in ALERT1 forever.
#       Measured: setting only the Rx mask (0x86) still stuck at 0x05;
#       both masks set (0x87 or 0x07) reaches 0x0A.
# Advance method: COE 0x014 = 0x2B already contains D5 (Force Tx On); in
#       FDD mode D5 means "push to FDD1", no extra write needed; D5 is
#       only explicitly reasserted here.
# Return: 1 = entered one of the data states 6/8/10
#------------------------------------------------------------------------------
proc ad9361_ensm_fdd {{tries 8}} {
    set v15 [ad9361_rd 0x015]
    set n15 [expr {$v15 | 0x03}]
    if {$n15 != $v15} {
        ad9361_wr 0x015 $n15
        puts "\[spi\] 0x015 add Synth Ready Mask: 0x[format %02X $v15] -> 0x[format %02X $n15]"
    }
    after 10
    set st -1
    # Measured: just keeping D5=1 is ineffective -- a real "clear D5 then
    # set D5" write sequence is required so the state machine walks from
    # ALERT1 through flush into FDD1 (same-value rewrite does not trigger).
    # Occasionally one kick is not enough; retry up to 3 times.
    for {set kick 0} {$kick < 3} {incr kick} {
        set v14 [ad9361_rd 0x014]
        ad9361_wr 0x014 [expr {$v14 & ~0x20 & 0xFF}]
        after 30
        set v14 [ad9361_rd 0x014]
        ad9361_wr 0x014 [expr {$v14 | 0x20}]
        after 40
        for {set i 0} {$i < $tries} {incr i} {
            after 120
            set s  [ad9361_rd 0x017]
            set st [expr {$s & 0x0F}]
            if {$st == 6 || $st == 8 || $st == 10} {
                puts "\[spi\] ENSM enters state=$st (0x017=0x[format %02X $s]) data port should be active (kick [expr {$kick+1}])"
                return 1
            }
        }
    }
    puts "\[spi\] WARN: ENSM stuck at state=$st (expect 6/8/10), no data port output"
    return 0
}

#------------------------------------------------------------------------------
# Rx frame polarity alignment (added 2026-11-12 after board run, critical)
#
# Per UG-570 Figure 79 (1R1T, DDR, FDD, LVDS):
#   each DATA_CLK carries R_I[11:6] + R_Q[11:6]; the next DATA_CLK carries
#   R_I[5:0] + R_Q[5:0] -> inside a frame "upper 6 bits first, lower 6
#   bits second".
# The PHY assembles "first halfword = low 6 bits", the opposite order ->
# the two halves of the 12-bit word are swapped. Measured: each halfword
# alone is a perfect 1-bit-per-sample sliding window, but the splice point
# (I[n+1][6] vs I[n][5]) matches only ~50%, degree-17 recursion ~12%,
# PRBS never locks.
#
# Fix: 0x011 D2 = Invert Rx Frame flips the halfword order.
# Measured effect: splice 100.0%, recursion 100.00%, checker status 0x14
# (lock=1, oos=0).
#
# Note: this bit is volatile and lost on power-down -- production COE
#     should directly generate 0x011 = 0x04; this project writes it at
#     script level to avoid rebuilding the bitstream.
#------------------------------------------------------------------------------
proc ad9361_rx_frame_align {{invert 1}} {
    set v [ad9361_rd 0x011]
    if {$invert} {
        if {($v & 0x04) == 0} {
            ad9361_wr 0x011 [expr {$v | 0x04}]
            after 20
            puts "\[spi\] Rx frame invert (0x011): 0x[format %02X $v] -> 0x[format %02X [ad9361_rd 0x011]] halfword order fixed"
        }
    } else {
        if {($v & 0x04) != 0} {
            ad9361_wr 0x011 [expr {$v & ~0x04 & 0xFF}]
            after 20
            puts "\[spi\] Rx frame invert clear (0x011): 0x[format %02X $v] -> 0x[format %02X [ad9361_rd 0x011]] (for TX loopback)"
        }
    }
    return 1
}

#------------------------------------------------------------------------------
# digital loopback channel alignment (located 2026-11-12 on board)
#
# Symptom: on the TR chip the COE (1T2A) only sets 0x002 to 0x92 (Tx2
#       enable) while 0x003 remains 0x56 (Rx1). With 0x3F5[D0]=1 digital
#       loopback enabled, the Rx data port outputs constant 0xFFF (ILA
#       zero transitions), and the checker pseudo-locks on the all-ones
#       input -> the whole 0x007 matrix shows "256 points all PASS".
# Root cause: digital loopback requires Tx and Rx on the **same channel**;
#       cross-channel loopback data never reaches the Rx data port.
#       Measured (ILA distinct-value counts on ch1_adc_i):
#         0x92+0x56 (Tx2+Rx1, cross channel)  -> constant 0xFFF, dead
#         0x52+0x56 (Tx1+Rx1, same channel)   -> 2447 distinct values, ok
#         0x92+0x96 (Tx2+Rx2, same channel)   -> 2337 distinct values, ok
# Channel pairs come from the board cfg (LOOPBACK_002 / LOOPBACK_003).
#       133: T chip 0x52+0x56 (matches COE, naturally same channel);
#            TR chip 0x92+0x96 (keeps the real product Tx channel, borrows
#            the unused Rx2 to close the loop).
#       314 (single chip): no LOOPBACK keys in cfg -> this proc is a no-op
#       returning empty (no cross-channel issue exists).
# Note: 0x006/0x007 are data-port-level delays, channel-independent, so
#     borrowing Rx2 does not affect calibration results; the production
#     COE stays untouched (Tx2+Rx1), this alignment only lives inside the
#     calibration scripts.
#------------------------------------------------------------------------------
proc ad9361_loopback_channels {{chip ""}} {
    if {$chip eq ""} { set chip $::AD9361_CHIP }
    # single-chip board: cfg has no LOOPBACK keys -> nothing to align
    if {![info exists ::BD(LOOPBACK_002)] || ![info exists ::BD(LOOPBACK_003)]} {
        return [list]
    }
    array set m002 {}
    array set m003 {}
    BD_MAP_PER_CHIP LOOPBACK_002 m002
    BD_MAP_PER_CHIP LOOPBACK_003 m003
    if {![info exists m002($chip)] || ![info exists m003($chip)]} {
        error "board cfg LOOPBACK_002/003 have no entry for chip '$chip'"
    }
    set v002 $m002($chip)
    set v003 $m003($chip)
    set o002 [ad9361_rd 0x002]
    set o003 [ad9361_rd 0x003]
    if {$o002 != $v002} { ad9361_wr 0x002 $v002 ; after 20 }
    if {$o003 != $v003} { ad9361_wr 0x003 $v003 ; after 20 }
    puts [format "\[lb\] %s loopback channel align: 0x002 0x%02X->0x%02X  0x003 0x%02X->0x%02X  (Tx/Rx must be same channel)" \
          $chip $o002 [ad9361_rd 0x002] $o003 [ad9361_rd 0x003]]
    return [list $o002 $o003]
}

#------------------------------------------------------------------------------
# scan point fast setup: write delay register + hold counter clear
# (two VIO transactions per point)
#------------------------------------------------------------------------------
proc scan_point_setup {reg_addr reg_val} {
    set w [expr {0x800000 | (($reg_addr & 0x3FF) << 8) | ($reg_val & 0xFF)}]
    tune_set_multi [list [cp vio_spi_wdata] [format %06X $w] \
                         [cp vio_spi_wdata_valid] 1 \
                         [cp tune_chk_clr] 1]
    after 2
    tune_set_multi [list [cp vio_spi_wdata_valid] 0 \
                         [cp tune_chk_clr] 0]
    after 2
    return
}

#------------------------------------------------------------------------------
# auto-init on source: load board profile and select the default chip
# (BOARD env var; default 314 keeps the 314 tone-chain scripts untouched)
#------------------------------------------------------------------------------
set _bl [file join [file dirname [info script]] boards_load.tcl]
if {[file exists $_bl]} {
    source $_bl
    if {[catch { boards_cfg_auto } err]} {
        puts "\[cfg\] WARN: board profile load failed ($err); falling back to dual-chip defaults"
    }
}
if {[info exists ::BD_DEFAULT_CHIP]} {
    catch { ad9361_set_chip $::BD_DEFAULT_CHIP }
}
unset -nocomplain _bl
