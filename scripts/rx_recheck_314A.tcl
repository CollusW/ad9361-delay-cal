#==============================================================================
# rx_recheck_314A.tcl —— 314A 板 RX 0x94 快速复验 (TX 扫描前置, ~1 分钟)
#
# 用法: vivado -mode batch -source scripts/rx_recheck_314A.tcl
#
# 背景: 314A 板未参与此前 0x94 验证 (314B 板)。TX 扫描依赖 RX 固化 0x94 可信,
#       出错才能归因 TX。本脚本在 314A 板上复验: BIST RX PRBS + 0x006=0x94,
#       期望 lock + 0 误码。
# 判定: PASS  -> 可直接进入 TX 扫描 (scan_tx.tcl)
#       FAIL  -> 本板 RX 最优点可能不同, 建议先跑完整 scan_rx.tcl 找本板最优值
#
# 前提: 板卡已上电, JTAG 已连接, bit 已由 build_tx.tcl 生成
#
# @author Collus Wang, WorkBuddy-均衡   @date 2026-11-06
#==============================================================================

set script_dir [file dirname [file normalize [info script]]]
set proj_dir   [file normalize [file join $script_dir ..]]
source [file join $script_dir ad9361_spi.tcl]

set RX_TEST    0x94        ;# 待复验的 RX 推荐值 (CLK=9 DATA=4)
set ORIG_006   0x40        ;# COE 原值
set REG_DELAY  0x006
set REG_BIST   0x3F4
set BIST_PRBS  0x09
set BIST_OFF   0x00
set SOAK_MS    10000       ;# 复验驻留 10s

puts "=============================================================="
puts " 314A 板 RX 0x94 复验 (BIST PRBS, 期望 lock + 0 误码)"
puts "=============================================================="

#------------------------------------------------------------------------------
# 定位 bit / ltx (取最新 mtime)
#------------------------------------------------------------------------------
set bit ""
set tmax 0
foreach f [glob -nocomplain [file join $proj_dir AD9361_CFG.runs impl_* AD9361_CFG.bit]] {
    set t [file mtime $f]
    if {$t > $tmax} { set tmax $t; set bit $f }
}
if {$bit eq ""} { error "找不到 bit, 请先运行 build_tx.tcl" }
set ltx [file rootname $bit].ltx
if {![file exists $ltx]} { set ltx [file join $proj_dir AD9361_CFG.ltx] }
puts "\[recheck\] BIT: $bit"

#------------------------------------------------------------------------------
# 复原
#------------------------------------------------------------------------------
proc restore_all {} {
    global REG_BIST BIST_OFF REG_DELAY ORIG_006
    catch { ad9361_wr $REG_BIST $BIST_OFF }
    catch { ad9361_wr $REG_DELAY $ORIG_006 }
    catch { tune_set */tune_chk_en 0 }
    catch { tune_set */vio_rx_en   0 }
    catch { tune_set */vio_tx_en   0 }
    catch { tune_set */vio_rtx_ctrl 0 }
    catch { ad9361_spi_release }
}

set ret [catch {

    #---- 连接硬件 (板卡后上电时轮询等待目标出现) -----------------------------
    load_features labtools
    catch { open_hw }
    connect_hw_server
    set found 0
    for {set i 0} {$i < 30} {incr i} {
        if {[llength [get_hw_targets -quiet]] > 0} { set found 1; break }
        puts "\[recheck\] 等待 JTAG 目标出现 ... ([expr {$i+1}]/30)"
        after 2000
    }
    if {!$found} { error "60s 内未见 JTAG 目标: 板卡是否已上电?" }
    catch { set_property PARAM.FREQ 5000000 [get_hw_targets] }
    open_hw_target
    set DEV [get_hw_devices -quiet xc7a100t*]
    if {[llength $DEV] != 1} { error "JTAG 设备异常: 找到 [llength $DEV] 个 xc7a100t (期望 1)" }
    set_property PROGRAM.FILE $bit $DEV
    set_property PROBES.FILE $ltx $DEV
    puts "\[recheck\] 编程 FPGA ..."
    program_hw_devices $DEV
    puts "\[recheck\] 等待 PL/9361/MMCM 就绪 ..."
    after 3000
    set refresh_ok 0
    for {set i 0} {$i < 5} {incr i} {
        if {![catch { refresh_hw_device $DEV } em]} { set refresh_ok 1; break }
        puts "\[recheck\] refresh 失败(第 [expr {$i+1}] 次): $em"
        after 2000
    }
    if {!$refresh_ok} { error "refresh_hw_device 反复失败: 调试核时钟可能未就绪" }

    #---- 等待 9361 上电配置完成 ----------------------------------------------
    after 3000
    ad9361_spi_takeover
    set boot_ok 0
    for {set i 0} {$i < 24} {incr i} {
        set v [ad9361_rd $REG_DELAY]
        if {$v == $ORIG_006} { set boot_ok 1; break }
        after 500
    }
    if {!$boot_ok} { error "0x006 读回非 0x40 (得 [format 0x%02X $v]): SPI 读通道或配置异常, 停止" }
    puts "\[recheck\] 0x006 读回 = 0x40 (与 COE 一致, 控制环 OK)"

    #---- 引脚接管: 复活 Rx 数据口 (rx_en=1, tx_en=0, 与 scan_rx 相同) ---------
    tune_set_multi [list */vio_rtx_ctrl 1 */vio_rx_en 1 */vio_tx_en 0]
    after 200
    puts "\[recheck\] 引脚接管完成 (rtx_ctrl=1 rx_en=1 tx_en=0)"

    #---- 使能 BIST PRBS + 计数 -------------------------------------------------
    ad9361_wr $REG_BIST $BIST_PRBS
    tune_set */tune_chk_en 1

    #---- 设 0x006=0x94, 驻留 10s 读结果 ---------------------------------------
    scan_point_setup $REG_DELAY $RX_TEST
    after $SOAK_MS
    array set st [tune_get_multi {*/tune_err_sum */tune_status}]
    set err $st(*/tune_err_sum)
    set sts $st(*/tune_status)
    puts [format "\[recheck\] 0x006=0x%02X 驻留 %dms: err=%d status=0x%02X (bit4=lock_ch1 bit6=oos_ch1)" $RX_TEST $SOAK_MS $err $sts]

    set pass [expr {$err == 0 && ($sts & 0x10) != 0 && ($sts & 0x40) == 0}]
    puts ""
    if {$pass} {
        puts "================= 复验结论: PASS ================="
        puts " 314A 板 RX 0x94 有效 (lock + 0 误码)"
        puts " 可直接进入 TX 扫描: vivado -mode batch -source scripts/scan_tx.tcl"
        puts "=================================================="
    } else {
        puts "================= 复验结论: FAIL ================="
        puts " 314A 板 RX 0x94 未通过 (err=$err status=0x[format %02X $sts])"
        puts " 建议先跑完整 RX 扫描找本板最优值:"
        puts "   vivado -mode batch -source scripts/scan_rx.tcl"
        puts " 再把本脚本的 RX_TEST 改为本板推荐值后复验"
        puts "=================================================="
    }

} err_msg]

set ret2 [catch { restore_all } err2]
if {$ret != 0} {
    puts "\[recheck\] 异常终止: $err_msg"
    if {$ret2 != 0} { puts "\[recheck\] 复原亦异常(可能已断链): $err2" }
    exit 1
}
puts "\[recheck\] 已复原 (BIST 关, 0x006=0x40, 计数关闭, 引脚/SPI 释放)"
exit 0
