#==============================================================================
# final_verify.tcl —— 最终验收: 两片在推荐点 soak + 邻点窗口验证
#
# 验收内容 (每片):
#   1) 0x006 = RX 最优, 0x007 = 0x4A, 数字回环, 长 soak 60s -> 期望 err=0 且 lock=1
#   2) 邻点窗口: 0x48/0x49/0x4B/0x4C 应 PASS (窗口真实存在)
#   3) 窗口下边界: 0x45 (CLK=4 DATA=5, 位于 dat>=clk+2 之下) 应 FAIL (判别力自检)
#
# 用法: vivado -mode batch -source scripts/final_verify.tcl \
#        -tclargs [rx_best 0x77] [tx_best 0x4B] [soak_s 60]
#       不传参数用默认 (四产品联合寻优后的 0x77/0x4B)
#
# @author      Collus Wang, WorkBuddy-均衡
# @date        2026-11-12
# @remark      2026-11-14 参数化 RX_BEST/TX_BEST/SOAK_S, 默认 0x4A 升级 0x4B
#==============================================================================

set script_dir [file dirname [file normalize [info script]]]
set proj_dir   [file normalize [file join $script_dir ..]]
source [file join $script_dir ad9361_spi.tcl]

set RX_BEST  0x77
set TX_BEST  0x4B
set SOAK_S   60
if {[info exists argv]} {
    if {[llength $argv] >= 1 && [lindex $argv 0] ne ""} { set RX_BEST [lindex $argv 0] }
    if {[llength $argv] >= 2 && [lindex $argv 1] ne ""} { set TX_BEST [lindex $argv 1] }
    if {[llength $argv] >= 3 && [lindex $argv 2] ne ""} { set SOAK_S  [lindex $argv 2] }
}
set rep_dir [file join $proj_dir reports]
file mkdir $rep_dir
set STAMP [clock format [clock seconds] -format %Y%m%d_%H%M%S]

set ret [catch {

    load_features labtools
    catch { open_hw }
    connect_hw_server
    catch { set_property PARAM.FREQ 5000000 [get_hw_targets] }
    open_hw_target
    set DEV [get_hw_devices -quiet xc7k325t*]
    if {[llength $DEV] != 1} { error "JTAG 设备异常" }
    set bit ""
    set tmax 0
    foreach f [glob -nocomplain [file join $proj_dir cal_top.runs impl_* cal_top.bit]] {
        set t [file mtime $f]
        if {$t > $tmax} { set tmax $t; set bit $f }
    }
    set ltx [file rootname $bit].ltx
    set_property PROGRAM.FILE $bit $DEV
    set_property PROBES.FILE $ltx $DEV
    program_hw_devices $DEV
    after 3000
    for {set i 0} {$i < 5} {incr i} {
        if {![catch { refresh_hw_device $DEV } em]} { break }
        after 2000
    }
    after 3000
    puts "\[fv\] bit = [file tail $bit]"

    proc chk_pass {err sts} {
        expr {$err == 0 && ($sts & 0x10) != 0 && ($sts & 0x40) == 0 && ($sts & 0x01) == 0}
    }

    set RESULT {}
    foreach CHIP {T TR} {
        ad9361_set_chip $CHIP
        ad9361_spi_takeover
        ad9361_ensure_clk
        ad9361_loopback_channels
        tune_set_multi [list [cp vio_rtx_ctrl] 1 [cp vio_rx_en] 1 [cp vio_tx_en] 1]
        after 50
        if {![ad9361_ensm_fdd]} { error "$CHIP ENSM 未进数据态" }
        ad9361_rx_frame_align
        set v12 [ad9361_rd 0x012]
        ad9361_wr 0x012 [expr {$v12 | 0x02}]
        ad9361_wr 0x006 $RX_BEST
        ad9361_wr 0x3F4 0x00
        tune_set [cp vio_tx_type] 04
        ad9361_wr 0x3F5 0x01
        tune_set [cp tune_chk_en] 1
        after 300

        puts "\n\[fv\] ================= AD9361_${CHIP} ================="
        puts [format "\[fv\] 0x006=0x%02X 0x007=0x%02X 0x002=0x%02X 0x003=0x%02X 0x012=0x%02X 0x017=0x%02X" \
              [ad9361_rd 0x006] [ad9361_rd 0x007] [ad9361_rd 0x002] [ad9361_rd 0x003] \
              [ad9361_rd 0x012] [ad9361_rd 0x017]]

        #---- 1) 推荐点长 soak ------------------------------------------------
        scan_point_setup 0x007 $TX_BEST
        after 1000
        array set s [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
        puts [format "\[fv\] soak 开始: 0x007=0x%02X, %d s ..." $TX_BEST $SOAK_S]
        set t0 [clock seconds]
        while {[clock seconds] - $t0 < $SOAK_S} { after 2000 }
        array set s [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
        set ok [chk_pass $s([cp tune_err_sum]) $s([cp tune_status])]
        puts [format "\[fv\] soak 结果: err=%-6d status=0x%02X -> %s" \
              $s([cp tune_err_sum]) $s([cp tune_status]) [expr {$ok ? "PASS" : "FAIL"}]]
        lappend RESULT [list $CHIP "soak ${SOAK_S}s @0x[format %02X $TX_BEST]" \
                        $s([cp tune_status]) $s([cp tune_err_sum]) $ok]

        #---- 2) 邻点窗口 ----------------------------------------------------
        foreach pt {0x48 0x49 0x4B 0x4C} {
            scan_point_setup 0x007 [expr {$pt}]
            after 600
            array set s [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
            set ok [chk_pass $s([cp tune_err_sum]) $s([cp tune_status])]
            puts [format "\[fv\] 邻点 0x%02X: err=%-6d status=0x%02X -> %s (期望 PASS)" \
                  [expr {$pt}] $s([cp tune_err_sum]) $s([cp tune_status]) [expr {$ok ? "PASS" : "FAIL"}]]
            lappend RESULT [list $CHIP "邻点 0x[format %02X [expr {$pt}]]" \
                            $s([cp tune_status]) $s([cp tune_err_sum]) $ok]
        }

        #---- 3) 窗口下边界负对照 --------------------------------------------
        foreach pt {0x45 0x44} {
            scan_point_setup 0x007 [expr {$pt}]
            after 600
            array set s [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
            set ok [chk_pass $s([cp tune_err_sum]) $s([cp tune_status])]
            puts [format "\[fv\] 界外 0x%02X: err=%-6d status=0x%02X -> %s (期望 FAIL)" \
                  [expr {$pt}] $s([cp tune_err_sum]) $s([cp tune_status]) [expr {$ok ? "PASS" : "FAIL"}]]
            lappend RESULT [list $CHIP "界外 0x[format %02X [expr {$pt}]]" \
                            $s([cp tune_status]) $s([cp tune_err_sum]) $ok]
        }

        #---- 复原 -----------------------------------------------------------
        catch { ad9361_wr 0x3F5 0x00 }
        catch { ad9361_wr 0x007 0x08 }
        catch { ad9361_wr 0x006 0x08 }
        catch { tune_set [cp vio_tx_type] 00 }
        catch { tune_set [cp tune_chk_en] 0 }
        catch { tune_set_multi [list [cp vio_rx_en] 0 [cp vio_tx_en] 0 [cp vio_rtx_ctrl] 0] }
        catch { ad9361_spi_release }
    }

    #---- 汇总表 ------------------------------------------------------------
    puts "\n\[fv\] ==================== 验收汇总 ===================="
    set csv [file join $rep_dir final_verify_${STAMP}.csv]
    set fh [open $csv w]
    puts $fh "chip,item,status,err,pass"
    foreach r $RESULT {
        lassign $r chip item sts err ok
        puts [format "\[fv\] %-3s %-22s status=0x%02X err=%-6d %s" $chip $item $sts $err [expr {$ok ? "PASS" : "FAIL"}]]
        puts $fh [format "%s,\"%s\",0x%02X,%d,%d" $chip $item $sts $err $ok]
    }
    close $fh
    puts "\[fv\] CSV: [file tail $csv]"

} emsg]

if {$ret != 0} { puts "\[fv\] 异常: $emsg"; exit 1 }
puts "\[fv\] 完成"
exit 0
