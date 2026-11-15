#==============================================================================
# ht_temp_read.tcl -- HT session: multi-channel temperature reading
#
#   1) AD9361 AuxADC temperature sensor (SPI registers 0x00B~0x00F)
#      Per UG-570 Table 46 config sequence + UG-671 semantics:
#        - before reading temperature 0x01D[D0]=0 (disable the general-purpose
#          AuxADC, otherwise the reading is invalid)
#        - 0x00C[D0] starts a conversion, does not self-clear; remeasuring
#          requires clear-then-set
#        - result lives in 0x00E (temperature word) plus the 0x00B offset;
#          slope approx 1.14~1.16 LSB/degC
#        - this reads the chip die temperature, not the chamber ambient
#      save/restore throughout, no register residue left behind
#   2) K7 XADC die temp (JTAG-only channel, no RTL needed, bit independent)
#      2019.1 command names are probed via a dual API chain (get_hw_sysmons /
#      get_hw_xadcs); when both fail it returns "" without blocking (JSON
#      marks the field missing)
#
# Requires: ad9361_spi.tcl sourced; device program+refresh done;
#           ad9361_set_chip called first
#
# Slope note: UG-570 says 1.14, UG-671 says 1.16, the two docs disagree --
#           this module records both conversions; the final scale is decided
#           at the data-analysis stage (single-point calibration fields in
#           the session JSON)
#
# Board cfg: TEMP_SENSORS lists the per-chip sensor field names (133:
#           T_c114 T_c116 TR_c114 TR_c116, i.e. <chip>_c114 / <chip>_c116);
#           chips come from AD9361_CHIPS. A board without the TEMP_SENSORS
#           key gets a clean error -- the HT framework is not deployed there.
#
# @author      Collus Wang, WorkBuddy-均衡
# @date        2026-11-15
# @remark      v1.1 HT framework, unified via boards/*.cfg.
#==============================================================================

#------------------------------------------------------------------------------
# AD9361 temperature read (current ::AD9361_CHIP chip)
# returns: {raw c114 c116}  raw = 0x00E raw code; c114/c116 = the two
#          slope conversions (degC, 1 decimal)
# errors: throws (caller catches and records an anomaly)
#------------------------------------------------------------------------------
proc ad9361_read_temp {} {
    #---- register set save -----------------------------------------------------
    foreach r {0x00B 0x00C 0x00D 0x00F 0x01D 0x035 0x036} {
        set sv($r) [ad9361_rd $r]
    }

    if {[catch {
        #---- Table 46 config sequence (offset 0 / min decimation / single-shot
        #     mode / auxdac full scale) --------------------------------------------
        ad9361_wr 0x00B 0x00          ;# temperature offset = 0
        ad9361_wr 0x00F 0x00          ;# decimation = 256 (min, fastest conversion)
        ad9361_wr 0x00D 0x00          ;# single-shot manual mode (no periodic meas)
        ad9361_wr 0x036 0xFF          ;# AuxADC full scale
        ad9361_wr 0x035 0x1E          ;# AuxADC clock divider (Table 46 value)

        #---- pre-read: disable the general-purpose AuxADC (0x01D D0=0) so the
        #     temperature reading is valid ----------------------------------------
        set v1d [ad9361_rd 0x01D]
        ad9361_wr 0x01D [expr {$v1d & ~0x01 & 0xFF}]
        after 5

        #---- start conversion: 0x00C[D0] clear then set (no self-clear; a
        #     remeasure must clear it manually) ------------------------------------
        set v0c [ad9361_rd 0x00C]
        ad9361_wr 0x00C [expr {$v0c & ~0x01 & 0xFF}]
        after 5
        ad9361_wr 0x00C [expr {$v0c | 0x01}]
        # conversion time: 256 x decimation @ BBPLL/64 (~2.08 MHz) approx
        # 0.12 ms, allow 100 ms margin
        after 100

        set raw [ad9361_rd 0x00E]
    } em]} {
        #---- restore even on error ------------------------------------------------
        foreach r {0x01D 0x035 0x036 0x00D 0x00F 0x00C 0x00B} {
            catch { ad9361_wr $r $sv($r) }
        }
        error "ad9361_read_temp failed: $em"
    }

    #---- restore (write original values back in reverse order) ------------------
    foreach r {0x01D 0x035 0x036 0x00D 0x00F 0x00C 0x00B} {
        catch { ad9361_wr $r $sv($r) }
    }
    after 5

    #---- conversion: 0x00B was written 0, the raw code is the offset-free
    #     temperature word; record both slopes -----------------------------------
    set c114 [expr {round($raw / 1.14 * 10.0) / 10.0}]
    set c116 [expr {round($raw / 1.16 * 10.0) / 10.0}]
    return [list $raw $c114 $c116]
}

#------------------------------------------------------------------------------
# K7 XADC die temp read (JTAG-only channel)
# returns: temp degC (float string) or "" (no API available, non-blocking)
#------------------------------------------------------------------------------
proc ht_xadc_temp {} {
    global ht_dev

    # probe chain 1: get_hw_sysmons (2017+ command name)
    set objs {}
    catch { set objs [get_hw_sysmons -quiet -of_objects $ht_dev] }
    if {[llength $objs] >= 1} {
        if {![catch { refresh_hw_sysmon [lindex $objs 0] }]} {
            if {![catch { set t [get_property TEMPERATURE [lindex $objs 0]] }]} {
                return $t
            }
        }
    }

    # probe chain 2: get_hw_xadcs (legacy command name)
    set objs {}
    catch { set objs [get_hw_xadcs -quiet -of_objects $ht_dev] }
    if {[llength $objs] >= 1} {
        if {![catch { refresh_hw_xadc [lindex $objs 0] }]} {
            if {![catch { set t [get_property TEMPERATURE [lindex $objs 0]] }]} {
                return $t
            }
        }
    }

    # last resort: report_hw_sysmon to a file, parse the first number
    global ht_tmp_dir
    if {![info exists ht_tmp_dir]} { set ht_tmp_dir [pwd] }
    set rep [file join $ht_tmp_dir xadc_report.log]
    if {![catch { report_hw_sysmon -log $rep } ]} {
        if {[file exists $rep]} {
            set fh [open $rep r]
            while {[gets $fh line] >= 0} {
                if {[regexp {([-0-9]+\.[0-9]+)} $line -> t]} {
                    # only accept lines mentioning temperature
                    if {[string match -nocase *temp* $line]} { close $fh; return $t }
                }
            }
            close $fh
        }
    }
    return ""
}

#------------------------------------------------------------------------------
# per-chip HT sensor field names from the board cfg (TEMP_SENSORS),
# e.g. chip T -> {T_c114 T_c116}
# errors with a clean message when the board has no HT sensors configured
#------------------------------------------------------------------------------
proc ht_chip_sensors {chip} {
    set s [string trim [BD TEMP_SENSORS]]
    if {$s eq ""} {
        error "board $::BD(BOARD_ID) has no HT sensors configured (TEMP_SENSORS key missing)"
    }
    set out {}
    foreach tok $s {
        if {[string match "${chip}_c*" $tok]} { lappend out $tok }
    }
    return $out
}

#------------------------------------------------------------------------------
# temps CSV header: tag,xadc_c,<chip>_raw,<sensors...> per cfg chip
# (133: tag,xadc_c,T_raw,T_c114,T_c116,TR_raw,TR_c114,TR_c116)
#------------------------------------------------------------------------------
proc ht_temps_csv_header {} {
    set hdr "tag,xadc_c"
    foreach chip $::BD_CHIP_LIST {
        append hdr ",${chip}_raw"
        foreach s [ht_chip_sensors $chip] { append hdr ",$s" }
    }
    return $hdr
}

#------------------------------------------------------------------------------
# multi-channel temperature snapshot: XADC + one AD9361 per cfg chip
# args:   tag  in-session label (t0 / t_mid / t1 ...)
# returns: list {tag xadc_c} + per chip {raw c114 c116} (cfg chip order);
#         a failed channel yields "" fields (a 9361 failure also prints a WARN)
# also appends one row to the CSV file given by ::HT_TEMPS_CSV (the header
# was already written by the session)
#------------------------------------------------------------------------------
proc ht_temps_snapshot {tag} {
    global ht_sn ht_setpoint

    #---- XADC --------------------------------------------------------------------
    set xadc ""
    catch { set xadc [ht_xadc_temp] }
    if {$xadc eq ""} { puts "\[tmp\] WARN: K7 XADC read unavailable (non-blocking, JSON marks missing)" }

    #---- one AD9361 per board cfg chip ---------------------------------------------
    set vals {}
    foreach chip $::BD_CHIP_LIST {
        set raw "" ; set c114 "" ; set c116 ""
        ad9361_set_chip $chip
        if {[catch { lassign [ad9361_read_temp] raw c114 c116 } em]} {
            puts "\[tmp\] WARN: chip $chip temp read failed: $em"
        }
        lappend vals [list $raw $c114 $c116]
    }
    ad9361_set_chip $::BD_DEFAULT_CHIP

    #---- CSV append (redundant record, handy for Excel review) ----------------------
    if {[info exists ::HT_TEMPS_CSV] && $::HT_TEMPS_CSV ne ""} {
        if {[catch {
            set fh [open $::HT_TEMPS_CSV a]
            set row [list $tag $xadc]
            foreach v $vals { set row [concat $row $v] }
            puts $fh [join $row ","]
            close $fh
        } em2]} {
            puts "\[tmp\] WARN: temp CSV append failed: $em2"
        }
    }

    set snap [list $tag $xadc]
    foreach v $vals { set snap [concat $snap $v] }
    return $snap
}
