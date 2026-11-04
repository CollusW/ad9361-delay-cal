#==============================================================================
# p2_diag.tcl —— P2 诊断: 数据口卡死排查 (使能引脚门控假设验证)
#
# 背景: ILA 证实 ch1 恒 000 / ch2 恒 fff (数据口静态), checker 对全零假锁定。
# 假设: COE 末尾 0x015=0x84 开了 FDD 外部引脚控制, 而业务低功耗态把
#       ENABLE/TXNRX 引脚拉 0, 9361 Rx 数据口被门控关闭。
# 验证: 用 VIO_AD9361 probe_out0/1/2 (vio_rtx_ctrl/vio_tx_en/vio_rx_en)
#       直接接管使能引脚 (RTL: o_rx_ch_en = vio_rtx_ctrl ? vio_rx_en : i_rx_en)
#
# 步骤:
#   D1 写通道验证: 0x006 写 0x55 读回 (SPI 写是否生效)
#   D2 ENSM 现状: 读 0x013/0x014/0x015/0x017 (状态机配置与状态)
#   D3 Phase-A: 只开 Rx 引脚 -> PRBS 是否锁定
#   D4 Phase-B: Rx+Tx 都开 -> PRBS 是否锁定
#   D5 复活后: 单音 ILA 取证 + 坏 delay 反证 (0x0F 应见误码)
#   结束: 全部复原 (引脚还给业务逻辑)
#
# @author Collus Wang, WorkBuddy-GLM   @date 2026-11-03
#==============================================================================

set script_dir [file dirname [file normalize [info script]]]
set proj_dir   [file normalize [file join $script_dir ..]]
source [file join $script_dir ad9361_spi.tcl]

set REG_DELAY 0x006
set REG_BIST  0x3F4
set TONE_VAL  0x5B
set PRBS_VAL  0x09
set ORIG_006  0x40

#---- 定位 bit / ltx ------------------------------------------------------------
set bit ""
set tmax 0
foreach f [glob -nocomplain [file join $proj_dir AD9361_CFG.runs impl_* AD9361_CFG.bit]] {
    set t [file mtime $f]
    if {$t > $tmax} { set tmax $t; set bit $f }
}
if {$bit eq ""} { error "no bit" }
set ltx [file rootname $bit].ltx
puts "\[diag\] BIT: $bit"

#---- 状态打印辅助 --------------------------------------------------------------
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

proc ensm_state_name {v} {
    switch -- $v {
        0 { return "sleep" }  1 { return "wait" }   2 { return "alert" }
        3 { return "fdd" }    4 { return "fdd_flush" } 5 { return "rx" }
        6 { return "rx_flush" } 7 { return "tx" }  8 { return "tx_flush" }
        default { return "unknown" }
    }
}

proc show_ensm {} {
    set v [ad9361_rd 0x017]
    puts [format "\[ENSM\] 0x017=0x%02X -> lo_nibble=%d(%s) hi_nibble=%d" \
        $v [expr {$v&0xF}] [ensm_state_name [expr {$v&0xF}]] [expr {($v>>4)&0xF}]]
    return [expr {$v & 0xF}]
}

#---- 复原 ----------------------------------------------------------------------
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

    #---- 连接 + 编程 (同 p2_verify 修正版) --------------------------------------
    load_features labtools
    catch { open_hw }
    connect_hw_server
    catch { set_property PARAM.FREQ 5000000 [get_hw_targets] }
    open_hw_target
    set DEV [get_hw_devices -quiet xc7a100t*]
    if {[llength $DEV] != 1} { error "JTAG device count [llength $DEV] != 1" }
    set_property PROGRAM.FILE $bit $DEV
    set_property PROBES.FILE $ltx $DEV
    puts "\[diag\] programming ..."
    program_hw_devices $DEV
    after 3000
    set refresh_ok 0
    for {set i 0} {$i < 5} {incr i} {
        if {![catch { refresh_hw_device $DEV } em]} { set refresh_ok 1; break }
        after 2000
    }
    if {!$refresh_ok} { error "refresh failed" }
    puts "\[diag\] programmed + refreshed"

    ad9361_spi_takeover

    #---- D1 写通道验证 -----------------------------------------------------------
    set v0 [ad9361_rd $REG_DELAY]
    ad9361_wr $REG_DELAY 0x55
    set v1 [ad9361_rd $REG_DELAY]
    ad9361_wr $REG_DELAY $ORIG_006
    set v2 [ad9361_rd $REG_DELAY]
    puts "D1: 0x006 原值=0x[format %02X $v0] 写0x55后=0x[format %02X $v1] 还原后=0x[format %02X $v2]"
    if {$v1 != 0x55} {
        puts "D1 FAIL: SPI 写未生效 —— 写通道有问题"
    } else {
        puts "D1 PASS: SPI 写通道 OK"
    }

    #---- D2 ENSM 现状 ------------------------------------------------------------
    puts "D2: 0x013=0x[format %02X [ad9361_rd 0x013]] 0x014=0x[format %02X [ad9361_rd 0x014]] 0x015=0x[format %02X [ad9361_rd 0x015]]"
    show_ensm

    #---- PRBS 开启 + 基线状态 ----------------------------------------------------
    ad9361_wr $REG_BIST $PRBS_VAL
    tune_set */tune_chk_en 1
    scan_point_setup $REG_DELAY $ORIG_006
    after 500
    set s_base [show_status "D3-base(引脚未接管)"]

    #---- D3 Phase-A: 只开 Rx 引脚 --------------------------------------------------
    puts "D3 Phase-A: rtx_ctrl=1, rx_en=1, tx_en=0"
    tune_set_multi [list */vio_rtx_ctrl 1 */vio_rx_en 1 */vio_tx_en 0]
    after 200
    show_ensm
    scan_point_setup $REG_DELAY $ORIG_006
    after 500
    set s_a [show_status "D3-A(Rx only)"]

    #---- D4 Phase-B: Rx+Tx 都开 ----------------------------------------------------
    if {(($s_a & 0x30) == 0) || (($s_a & 0xC0) != 0)} {
        puts "D4 Phase-B: rtx_ctrl=1, rx_en=1, tx_en=1"
        tune_set */vio_tx_en 1
        after 200
        show_ensm
        scan_point_setup $REG_DELAY $ORIG_006
        after 500
        set s_b [show_status "D4-B(Rx+Tx)"]
    } else {
        set s_b $s_a
    }

    set alive [expr {(($s_b & 0x30) != 0)}]
    if {$alive} {
        puts ">>> 数据口复活! PRBS 校验锁定 <<<"

        #---- D5a 单音 ILA 取证 ----------------------------------------------------
        ad9361_wr $REG_BIST $TONE_VAL
        after 200
        set ila ""
        foreach il [get_hw_ilas -quiet] {
            if {[llength [get_hw_probes -quiet *ch1_adc_i* -of_objects $il]] > 0} { set ila $il }
        }
        if {$ila ne ""} {
            set tp [lindex [get_hw_probes -quiet *ch1_adc_i* -of_objects $ila] 0]
            catch { set_property TRIGGER_COMPARE_VALUE eq12'hXXX $tp }
            set_property CONTROL.TRIGGER_POSITION 0 $ila
            run_hw_ila $ila
            wait_on_hw_ila $ila
            set ila_data [upload_hw_ila_data $ila]
            file mkdir [file join $proj_dir reports]
            set csv [file join $proj_dir reports p2_diag_tone.csv]
            file delete -force $csv
            write_hw_ila_data -csv_file $csv $ila_data
            puts "D5a: tone ILA -> $csv"
        }

        #---- D5b 坏 delay 反证 ----------------------------------------------------
        ad9361_wr $REG_BIST $PRBS_VAL
        scan_point_setup $REG_DELAY 0x0F
        after 300
        show_status "D5b(0x006=0x0F 坏点)"
        scan_point_setup $REG_DELAY $ORIG_006
        after 300
        show_status "D5b(恢复 0x40)"
    } else {
        puts ">>> 引脚接管后数据口仍未复活 —— 需进一步排查 (ENSM SPI 强制 / BIST 注入点) <<<"
    }

} err_msg]

set ret2 [catch { restore_all } err2]
if {$ret != 0} {
    puts "\[diag\] ABORT: $err_msg"
    if {$ret2 != 0} { puts "\[diag\] restore also failed: $err2" }
    exit 1
}
puts "\[diag\] restored (BIST off, 0x006=0x40, pins released, SPI released)"
exit 0
