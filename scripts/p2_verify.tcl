#==============================================================================
# p2_verify.tcl —— P2 上板四步手动闭环验证 (JTAG / hw_server)
#
# 四步:
#   STEP1 控制环: SPI 读 0x006, 期望 COE 现值 0x40
#   STEP1.5 引脚接管: vio_rtx_ctrl=1 + vio_rx_en=1 复活数据口
#          (COE 末尾 ENSM 序列 0x015=0x84 为 FDD 外部引脚控制, 业务低功耗态
#           ENABLE/TXNRX 拉 0 把数据口门控关死 —— 不接管则 STEP2/3/4 全假阳性)
#   STEP2 测量环: 0x3F4=0x5B BIST 单音, ILA 抓 ch1/ch2_adc_i 导出 CSV (离线判正弦)
#   STEP3 PRBS  : 0x3F4=0x09 BIST PRBS, 校验器应锁定且零误码
#   STEP4 反证  : 故意写坏 0x006 四角, 误码应显著爆炸 (0x40 零误码作对照)
# 结束复原: 0x3F4=0, 0x006=0x40, 计数关, 引脚释放, SPI 释放
#
# 前提: 板卡上电 + JTAG 连接, bit/ltx 已由 build_tune.tcl 生成
# 产物: reports/p2_ila_tone.csv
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

#---- 定位 bit / ltx (取最新 mtime) --------------------------------------------
set bit ""
set tmax 0
foreach f [glob -nocomplain [file join $proj_dir AD9361_CFG.runs impl_* AD9361_CFG.bit]] {
    set t [file mtime $f]
    if {$t > $tmax} { set tmax $t; set bit $f }
}
if {$bit eq ""} { error "找不到 bit, 请先运行 build_tune.tcl" }
set ltx [file rootname $bit].ltx
if {![file exists $ltx]} { set ltx [file join $proj_dir AD9361_CFG.ltx] }
puts "\[p2\] BIT: $bit"
puts "\[p2\] LTX: $ltx"

#---- 复原 ---------------------------------------------------------------------
proc restore_all {} {
    global REG_BIST REG_DELAY ORIG_006
    catch { ad9361_wr $REG_BIST 0x00 }
    catch { ad9361_wr $REG_DELAY $ORIG_006 }
    catch { tune_set */tune_chk_en 0 }
    # 引脚释放: 还给业务逻辑 (低功耗态)
    catch { tune_set */vio_rx_en   0 }
    catch { tune_set */vio_tx_en   0 }
    catch { tune_set */vio_rtx_ctrl 0 }
    catch { ad9361_spi_release }
}

set ret [catch {

    #---- 连接 + 编程 ----------------------------------------------------------
    # 注意: 2019.1 batch 模式不自动加载 hw 特性, 需显式加载 labtools
    load_features labtools
    catch { open_hw }
    connect_hw_server
    # 降低 JTAG 频率到 5MHz, 提高调试核访问可靠性
    catch { set_property PARAM.FREQ 5000000 [get_hw_targets] }
    open_hw_target
    set DEV [get_hw_devices -quiet xc7a100t*]
    if {[llength $DEV] != 1} { error "JTAG 设备异常: 找到 [llength $DEV] 个 xc7a100t (期望 1)" }
    set_property PROGRAM.FILE $bit $DEV
    set_property PROBES.FILE $ltx $DEV
    puts "\[p2\] 编程 FPGA ..."
    program_hw_devices $DEV
    # 关键: 先等 PL 启动 + COE 配置 9361 + MMCM 锁定 (调试核时钟 i_clk_smp 就绪),
    # 再刷新调试核 —— 否则 hw_server 读调试核会得到乱数据
    puts "\[p2\] 等待 PL/9361/MMCM 就绪 ..."
    after 3000
    set refresh_ok 0
    for {set i 0} {$i < 5} {incr i} {
        if {![catch { refresh_hw_device $DEV } em]} { set refresh_ok 1; break }
        puts "\[p2\] refresh 失败(第 [expr {$i+1}] 次): $em"
        after 2000
    }
    if {!$refresh_ok} { error "refresh_hw_device 反复失败: 调试核时钟可能未就绪" }
    puts "\[p2\] 编程+刷新完成"

    #---- STEP1 控制环 ----------------------------------------------------------
    ad9361_spi_takeover
    set v [ad9361_rd $REG_DELAY]
    puts "STEP1: 0x006 读回 = 0x[format %02X $v]  (期望 0x40)"
    if {$v != 0x40} {
        error "STEP1 FAIL: SPI 读通道或 COE 配置异常"
    }
    puts "STEP1 PASS: VIO->SPI 读写通道 OK"

    #---- STEP1.5 引脚接管: 复活 Rx 数据口 --------------------------------------
    # COE 末尾 ENSM=0x015(0x84) FDD 外部引脚控制, 业务低功耗态 ENABLE/TXNRX=0
    # 把数据口门控关死; rx_en 单独使能即足以复活 (p2_diag D3 实测已证)
    set ensm_pre [ad9361_rd 0x017]
    tune_set_multi [list */vio_rtx_ctrl 1 */vio_rx_en 1 */vio_tx_en 0]
    after 200
    set ensm_post [ad9361_rd 0x017]
    puts "STEP1.5: 引脚接管 (rtx_ctrl=1 rx_en=1 tx_en=0), ENSM 0x017: 0x[format %02X $ensm_pre] -> 0x[format %02X $ensm_post]"
    if {$ensm_pre == $ensm_post} {
        puts "STEP1.5 警告: ENSM 状态未变化 (p2_diag 实测标志为 0x9C->0xCC), 数据口可能仍被门控"
    }

    #---- STEP2 BIST 单音 + ILA 取证 --------------------------------------------
    ad9361_wr $REG_BIST $TONE_VAL
    after 200
    set ila ""
    foreach il [get_hw_ilas -quiet] {
        if {[llength [get_hw_probes -quiet *ch1_adc_i* -of_objects $il]] > 0} { set ila $il }
    }
    if {$ila eq ""} { error "STEP2 FAIL: 找不到含 ch1_adc_i 探针的 ILA" }
    set tp [lindex [get_hw_probes -quiet *ch1_adc_i* -of_objects $ila] 0]
    # 触发条件置为全 don't-care -> 立即触发
    catch { set_property TRIGGER_COMPARE_VALUE eq12'hXXX $tp }
    set_property CONTROL.TRIGGER_POSITION 0 $ila
    puts "STEP2: ILA 抓取单音数据 ..."
    run_hw_ila $ila
    wait_on_hw_ila $ila
    # 2019.1: 先 upload 得到 hw_ila_data 对象, 再写 CSV
    set ila_data [upload_hw_ila_data $ila]
    file mkdir [file join $proj_dir reports]
    set csv [file join $proj_dir reports p2_ila_tone.csv]
    file delete -force $csv
    write_hw_ila_data -csv_file $csv $ila_data
    puts "STEP2: ILA 数据已导出 -> $csv (离线判正弦)"

    #---- STEP3 BIST PRBS 锁定 + 零误码 ------------------------------------------
    ad9361_wr $REG_BIST $PRBS_VAL
    tune_set */tune_chk_en 1
    scan_point_setup $REG_DELAY $ORIG_006
    after 1000
    array set st [tune_get_multi {*/tune_err_sum */tune_status}]
    puts "STEP3: @0x006=0x40  err=[lindex [array get st */tune_err_sum] 1]  status=0x[format %02X [lindex [array get st */tune_status] 1]]"
    puts "       (status bit4=lock_ch1 bit5=lock_ch2 bit6=oos_ch1 bit7=oos_ch2)"

    #---- STEP4 反证: 四角坏点应有误码 -------------------------------------------
    foreach bad {0x00 0x0F 0xF0 0xFF} {
        scan_point_setup $REG_DELAY $bad
        after 500
        array set sb [tune_get_multi {*/tune_err_sum */tune_status}]
        puts "STEP4: 0x006=0x[format %02X $bad]  err=[lindex [array get sb */tune_err_sum] 1]  status=0x[format %02X [lindex [array get sb */tune_status] 1]]"
    }

} err_msg]

set ret2 [catch { restore_all } err2]
if {$ret != 0} {
    puts "\[p2\] 异常终止: $err_msg"
    if {$ret2 != 0} { puts "\[p2\] 复原亦异常(可能已断链): $err2" }
    exit 1
}
if {$ret2 != 0} { puts "\[p2\] 复原异常: $err2" }
puts "\[p2\] 已复原: BIST 关, 0x006=0x40, 计数关, SPI 释放"
puts "\[p2\] P2 验证流程执行完毕, 请核对上述四步结果"
exit 0
