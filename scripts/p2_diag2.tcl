#==============================================================================
# p2_diag2.tcl —— 决定性实验: 使能引脚接管后, 三组 ILA 原始数据抓取
#
# 已知: 引脚接管后数据口复活 (status 0x9C->0xCC), 但 PRBS 校验器不锁定。
# 本脚本抓三组数据供离线判别:
#   CAP1: BIST PRBS (0x3F4=0x09) —— 若满足 LFSR 关系则注入正常且可反推位映射
#   CAP2: BIST 单音 (0x3F4=0x5B) —— 正弦 = 注入通路正常
#   CAP3: BIST 关  (0x3F4=0x00) —— 模拟噪声基线
#
# @author Collus Wang, WorkBuddy-GLM   @date 2026-11-03
#==============================================================================

set script_dir [file dirname [file normalize [info script]]]
set proj_dir   [file normalize [file join $script_dir ..]]
source [file join $script_dir ad9361_spi.tcl]

set REG_DELAY 0x006
set REG_BIST  0x3F4
set ORIG_006  0x40

set bit ""
set tmax 0
foreach f [glob -nocomplain [file join $proj_dir AD9361_CFG.runs impl_* AD9361_CFG.bit]] {
    set t [file mtime $f]
    if {$t > $tmax} { set tmax $t; set bit $f }
}
if {$bit eq ""} { error "no bit" }
set ltx [file rootname $bit].ltx

proc show_status {tag} {
    array set st [tune_get_multi {*/tune_err_sum */tune_status}]
    set s [lindex [array get st */tune_status] 1]
    set e [lindex [array get st */tune_err_sum] 1]
    puts [format "%s: err=%-10d status=0x%02X  ch1\[lock=%d oos=%d iqm=%d\] ch2\[lock=%d oos=%d iqm=%d\]" \
        $tag $e $s \
        [expr {($s>>4)&1}] [expr {($s>>6)&1}] [expr {($s>>2)&1}] \
        [expr {($s>>5)&1}] [expr {($s>>7)&1}] [expr {($s>>3)&1}]]
    return $s
}

proc ila_capture {csv} {
    global proj_dir
    set ila ""
    foreach il [get_hw_ilas -quiet] {
        if {[llength [get_hw_probes -quiet *ch1_adc_i* -of_objects $il]] > 0} { set ila $il }
    }
    if {$ila eq ""} { error "ILA with ch1_adc_i not found" }
    set tp [lindex [get_hw_probes -quiet *ch1_adc_i* -of_objects $ila] 0]
    catch { set_property TRIGGER_COMPARE_VALUE eq12'hXXX $tp }
    set_property CONTROL.TRIGGER_POSITION 0 $ila
    run_hw_ila $ila
    wait_on_hw_ila $ila
    set ila_data [upload_hw_ila_data $ila]
    file mkdir [file join $proj_dir reports]
    set f [file join $proj_dir reports $csv]
    file delete -force $f
    write_hw_ila_data -csv_file $f $ila_data
    puts "  ILA -> $f"
    return $f
}

proc restore_all {} {
    global REG_BIST REG_DELAY ORIG_006
    catch { ad9361_wr $REG_BIST 0x00 }
    catch { ad9361_wr $REG_DELAY $ORIG_006 }
    catch { tune_set */tune_chk_en 0 }
    catch { tune_set */vio_rx_en   0 }
    catch { tune_set */vio_tx_en   0 }
    catch { tune_set */vio_rtx_ctrl 0 }
    catch { ad9361_spi_release }
}

set ret [catch {

    load_features labtools
    catch { open_hw }
    connect_hw_server
    catch { set_property PARAM.FREQ 5000000 [get_hw_targets] }
    open_hw_target
    set DEV [get_hw_devices -quiet xc7a100t*]
    if {[llength $DEV] != 1} { error "JTAG device count [llength $DEV] != 1" }
    set_property PROGRAM.FILE $bit $DEV
    set_property PROBES.FILE $ltx $DEV
    puts "\[d2\] programming ..."
    program_hw_devices $DEV
    after 3000
    set refresh_ok 0
    for {set i 0} {$i < 5} {incr i} {
        if {![catch { refresh_hw_device $DEV } em]} { set refresh_ok 1; break }
        after 2000
    }
    if {!$refresh_ok} { error "refresh failed" }

    ad9361_spi_takeover

    #---- 引脚接管: 只开 Rx ----------------------------------------------------
    tune_set_multi [list */vio_rtx_ctrl 1 */vio_rx_en 1 */vio_tx_en 0]
    after 300

    #---- CAP1: PRBS -----------------------------------------------------------
    puts "CAP1: PRBS mode (0x3F4=0x09)"
    ad9361_wr $REG_BIST 0x09
    tune_set */tune_chk_en 1
    scan_point_setup $REG_DELAY $ORIG_006
    after 500
    show_status "CAP1-status"
    ila_capture p2_diag2_prbs.csv

    #---- CAP2: 单音 ------------------------------------------------------------
    puts "CAP2: tone mode (0x3F4=0x5B)"
    ad9361_wr $REG_BIST 0x5B
    after 300
    ila_capture p2_diag2_tone.csv

    #---- CAP3: BIST 关闭基线 ----------------------------------------------------
    puts "CAP3: BIST off (0x3F4=0x00)"
    ad9361_wr $REG_BIST 0x00
    after 300
    ila_capture p2_diag2_noise.csv

} err_msg]

set ret2 [catch { restore_all } err2]
if {$ret != 0} {
    puts "\[d2\] ABORT: $err_msg"
    if {$ret2 != 0} { puts "\[d2\] restore also failed: $err2" }
    exit 1
}
puts "\[d2\] restored"
exit 0
