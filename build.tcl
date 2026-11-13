#==============================================================================
# build.tcl -- Mode A one-command rebuild for ad9361-delay-cal
#
# Rebuilds the project from repository sources ONLY, then runs synthesis,
# implementation and bitstream generation IN-PROCESS (no launch_runs, so no
# OOC child processes / WshShell dependency).
#
# Usage (Vivado 2019.1, part xc7a100tcsg324-2):
#   vivado -mode batch -source build.tcl
#
# Fixes carried in v1.2.1 (see README §7):
#   * no .xpr needed  -> create_project from scratch
#   * explicit source / exclude table (derived from the original AD9361_CFG.xpr)
#   * one directory per IP -> avoids "IP is locked / common output dir"
#   * every COE/MIF reference rewritten to an absolute path inside data/
#     by editing the .xci TEXT during staging (the properties are read-only
#     at run time and cannot be fixed with set_property)
#   * global (in-process) synthesis -> no per-IP OOC checkpoint runs
#
# Output layout: products land exactly where the board scripts look for them,
#   <repo>/AD9361_CFG.runs/impl_repro/AD9361_CFG.bit
#   <repo>/AD9361_CFG.runs/impl_repro/AD9361_CFG.ltx
# (scripts/*.tcl glob "$proj_dir/AD9361_CFG.runs/impl_*/AD9361_CFG.bit").
# Both AD9361_CFG.runs/ and AD9361_CFG.ip_user_files/ are git-ignored, so a
# clean `git status` is preserved after a build.
#
# @author Collus Wang, WorkBuddy-Hunyuan-Hy   @date 2026-11-09
# @remark WorkBuddy-Hy4, Collus Wang          @date 2026-11-13  v1.2.1:
#         output paths moved into the repo tree so board scripts find bit/ltx;
#         encrypted vendor netlists are no longer part of this repository.
#==============================================================================

set repo [file normalize [file dirname [file normalize [info script]]]]
set out  [file normalize [file join $repo AD9361_CFG.runs impl_repro]]
set part "xc7a100tcsg324-2"
set top  "AD9361_CFG"

# Authoritative exclude table (derived from the original AD9361_CFG.xpr):
# testbenches + the two duplicate module definitions not registered in .xpr
set excl_src {
    "top_tb.v" "top_tb_m.v" "ad9361_tb_tx_prbs.v"
    "time_slot_biaozhunshixi_eror.v" "ad_frm_bypass_1.v"
}
# Customised for xc7k325tffg676-2, not instantiated in RTL -> skip
set excl_ip { "vio_verify" }

proc find_ext {root ext} {
    set res {}
    foreach f [glob -nocomplain -directory $root -- *.$ext] { lappend res $f }
    foreach d [glob -nocomplain -directory $root -- *] {
        if {[file isdirectory $d]} { set res [concat $res [find_ext $d $ext]] }
    }
    return $res
}

proc tailname {p} {
    set p [string map {\\ /} $p]
    return [lindex [split $p "/"] end]
}

puts "\[build\] repo = $repo"
puts "\[build\] out  = $out"
if {![file isdirectory [file join $repo src]]} { error "src/ missing -- not a Mode A tree" }
file mkdir $out

#------------------------------------------------------------------------------
# 1. Stage IP recipes: one directory per IP, rewrite data-file references
#------------------------------------------------------------------------------
# Keep staged IP recipes OUTSIDE the Vivado project directory: create_project
# -force may wipe its own project dir, which would delete the staged .xci.
set ipl [file normalize [file join $repo AD9361_CFG.ip_user_files ip_local]]
file mkdir $ipl
set dataidx {}
foreach f [concat [find_ext [file join $repo data] coe] \
                 [find_ext [file join $repo data] mif] \
                 [find_ext [file join $repo data] dat]] {
    dict set dataidx [string tolower [file tail $f]] $f
}
puts "\[build\] data files indexed: [dict size $dataidx]"

set nip 0
set nrewrite 0
foreach xci [lsort [glob -nocomplain -directory [file join $repo ip] -- *.xci]] {
    set name [file rootname [file tail $xci]]
    if {[lsearch -exact $excl_ip $name] >= 0} {
        puts "\[build\] SKIP IP (part mismatch): $name"
        continue
    }
    set d [file join $ipl $name]
    file mkdir $d
    set fi [open $xci r]; set txt [read $fi]; close $fi

    # Collect every .coe/.mif/.dat reference and map it to an absolute path.
    set maps {}
    foreach ref [lsort -unique [regexp -all -inline {[^\s"'<>]*\.(?:coe|mif|dat)} $txt]] {
        set key [string tolower [tailname $ref]]
        if {[dict exists $dataidx $key]} {
            set abs [file normalize [dict get $dataidx $key]]
            lappend maps $ref $abs
            # Also place a copy next to the .xci (some IP models resolve a bare
            # filename relative to the IP directory).
            catch { file copy -force $abs [file join $d [file tail $abs]] }
            incr nrewrite
            puts "\[build\]   pathfix $name : $ref -> [file tail $abs]"
        } else {
            puts "\[build\]   WARN unresolved data ref in $name : $ref"
        }
    }
    if {[llength $maps] > 0} { set txt [string map $maps $txt] }
    set fo [open [file join $d $name.xci] w]; puts -nonewline $fo $txt; close $fo
    incr nip
}
puts "\[build\] IP recipes staged: $nip ; data refs rewritten: $nrewrite"

#------------------------------------------------------------------------------
# 2. Create project and add sources
#------------------------------------------------------------------------------
create_project -force ad9361_repro $out -part $part
set_property target_language Verilog [current_project]

set nsrc 0
foreach f [lsort [find_ext [file join $repo src] v]] {
    set t [file tail $f]
    if {[lsearch -exact $excl_src $t] >= 0} {
        puts "\[build\] SKIP RTL (exclude table): $t"
        continue
    }
    add_files -norecurse $f
    incr nsrc
}
# Generic hook: any vendor EDIF netlist dropped into src/ is picked up here.
# v1.2.1 ships none -- the encrypted DataLinkPhy_Top / lmx2594_top netlists
# have been removed from the repository on purpose.
set nedf 0
foreach f [find_ext [file join $repo src] edf] {
    add_files -norecurse $f
    puts "\[build\] EDIF netlist: [file tail $f]"
    incr nedf
}
foreach f [find_ext [file join $repo constrs] xdc] {
    add_files -fileset constrs_1 -norecurse $f
}
foreach d [lsort [glob -nocomplain -directory $ipl -- *]] {
    if {[file isdirectory $d]} {
        set n [file tail $d]
        add_files -norecurse [file join $d $n.xci]
    }
}
puts "\[build\] RTL=$nsrc  EDIF=$nedf  XDC=[llength [get_files -quiet *.xdc]]  IP=[llength [get_ips -quiet]]"

#------------------------------------------------------------------------------
# 3. Generate IP output products (in-process), then global synthesis
#------------------------------------------------------------------------------
set_property top $top [get_filesets sources_1]

# IP defaults to OOC (GENERATE_SYNTH_CHECKPOINT=true): the top-level flow then
# treats the IP as a black box and expects a pre-synthesised .dcp. An in-process
# synth_design never links those .dcp files, so elaboration fails with
# "module 'ClockGenOSC' not found". Switch every IP to global synthesis so its
# generated HDL participates directly in the top-level synthesis.
# NOTE (Vivado 12-3669): this property is only writable on the FILE object
# returned by get_files, NOT on the IP object returned by get_ips.
set nglobal 0
foreach xcifile [get_files -quiet *.xci] {
    if {![catch { set_property GENERATE_SYNTH_CHECKPOINT false $xcifile }]} {
        incr nglobal
    }
}
puts "\[build\] IPs switched to global synthesis: $nglobal"

if {[catch { generate_target all [get_ips -quiet] } em]} {
    puts "\[build\] WARN generate_target: $em"
}
update_compile_order -fileset sources_1
puts "\[build\] ClockGenOSC.v in compile order: [llength [get_files -quiet ClockGenOSC.v]]"
puts "\[build\] project assembled; starting in-process synthesis"
puts "\[build\] vivado [version -short]"

if {[catch { synth_design -top $top -part $part } em]} {
    puts "\[build\] SYNTH_FAILED: $em"
    error $em
}
puts "\[build\] SYNTH_DONE"
write_checkpoint -force [file join $out post_synth.dcp]
catch { report_utilization -file [file join $out utilization_synth.rpt] }

opt_design
place_design
puts "\[build\] PLACE_DONE"
route_design
puts "\[build\] ROUTE_DONE"
write_checkpoint -force [file join $out post_route.dcp]
catch { report_timing_summary -file [file join $out timing_summary.rpt] }
catch { report_utilization   -file [file join $out utilization_route.rpt] }

set bit [file join $out AD9361_CFG.bit]
set ltx [file join $out AD9361_CFG.ltx]
write_bitstream -force $bit
if {[catch { write_debug_probes -force $ltx } em]} {
    puts "\[build\] WARN write_debug_probes: $em"
}
puts "\[build\] BIT: $bit ([file exists $bit])"
puts "\[build\] LTX: $ltx ([file exists $ltx])"
if {![file exists $bit]} { error "bit not generated" }
puts "\[build\] BUILD_OK"
close_project
