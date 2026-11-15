#==============================================================================
# p2_verify.tcl —— P2 上板闭环验证 (K7-325T 双片板版, 每片独立跑一遍)
#
# 用法: vivado -mode batch -source scripts/p2_verify.tcl -tclargs <chip>
#
# 步骤:
#   STEP0 时钟/调试核就绪: refresh 成功 + tune_status 可读 (MMCM/域检查)
#   STEP1 控制环: SPI 读 0x006 = 0x08 (COE 现值); 读 0x002 确认 COE->芯片分配
#   STEP1.5 引脚接管: rtx_ctrl=1 + rx_en=1 复活数据口 (ENSM 0x015=0x04 FDD 电平)
#   STEP1.75 通道映射: 0x3F4=0x09 BIST PRBS, 校验器应锁定 (P1=RX + I/Q 拼接正确)
#   STEP2 测量环: 0x3F4=0x5B BIST 单音 (4MHz@64MSPS, 周期16采样), ILA 抓 adc_i
#   STEP3 PRBS  : @0x006=0x08 锁定零误码 (反证前的基线)
#   STEP4 反证  : 故意写坏 0x006 四角, 应失锁/误码 (0x08 作对照)
# 结束复原: 0x3F4=0, 0x006=0x08, 计数关, 引脚释放, SPI 释放
#
# STEP1.75 不锁定的处置 (参考 docs/上板操作指南):
#   a) 改 cal_top.v 的 RX_IS_P0_T/_TR (默认0: P1=RX) 为 1 重建; 或
#   b) 改 RX_WRD_INV 帧极性重建; 或
#   c) ILA 抓 ch1_adc_i/q 原始数据离线分析 (lfsr 式)
#
# @author      Collus Wang, WorkBuddy-均衡
# @date        2026-11-11
# @remark      基于 314 v1.2.0 p2_verify.tcl 双片化移植, 新增 STEP0/1.75
#==============================================================================

set script_dir [file dirname [file normalize [info script]]]
set proj_dir   [file normalize [file join $script_dir ..]]
source [file join $script_dir ad9361_spi.tcl]

set CHIP T
if {[info exists argv] && [llength $argv] >= 1} { set CHIP [lindex $argv 0] }
ad9361_set_chip $CHIP

set REG_DELAY 0x006
set REG_BIST  0x3F4
set TONE_VAL  0x5B
set PRBS_VAL  0x09
set ORIG_006  0x08      ;# 新板 COE 现值

#---- 定位 bit / ltx ------------------------------------------------------------
set bit ""
set tmax 0
foreach f [glob -nocomplain [file join $proj_dir cal_top.runs impl_* cal_top.bit]] {
    set t [file mtime $f]
    if {$t > $tmax} { set tmax $t; set bit $f }
}
if {$bit eq ""} { error "找不到 bit, 请先运行 build_cal.tcl" }
set ltx [file rootname $bit].ltx
if {![file exists $ltx]} { set ltx [file join $proj_dir cal_top.ltx] }
puts "\[p2\] BIT: $bit"
puts "\[p2\] LTX: $ltx"

#---- 复原 ----------------------------------------------------------------------
proc restore_all {} {
    global REG_BIST REG_DELAY ORIG_006
    catch { ad9361_wr $REG_BIST 0x00 }
    catch { ad9361_wr $REG_DELAY $ORIG_006 }
    catch { tune_set [cp tune_chk_en] 0 }
    catch { tune_set [cp vio_rx_en]   0 }
    catch { tune_set [cp vio_tx_en]   0 }
    catch { tune_set [cp vio_rtx_ctrl] 0 }
    catch { ad9361_spi_release }
}

set ret [catch {

    #---- 连接 + 编程 ----------------------------------------------------------
    load_features labtools
    catch { open_hw }
    connect_hw_server
    catch { set_property PARAM.FREQ 5000000 [get_hw_targets] }
    open_hw_target
    set DEV [get_hw_devices -quiet xc7k325t*]
    if {[llength $DEV] != 1} { error "JTAG 设备异常: 找到 [llength $DEV] 个 xc7k325t (期望 1)" }
    set_property PROGRAM.FILE $bit $DEV
    set_property PROBES.FILE $ltx $DEV
    puts "\[p2\] 编程 FPGA ..."
    program_hw_devices $DEV
    puts "\[p2\] 等待 PL/9361/MMCM 就绪 ..."
    after 3000
    set refresh_ok 0
    for {set i 0} {$i < 5} {incr i} {
        if {![catch { refresh_hw_device $DEV } em]} { set refresh_ok 1; break }
        puts "\[p2\] refresh 失败(第 [expr {$i+1}] 次): $em"
        after 2000
    }
    if {!$refresh_ok} {
        error "STEP0 FAIL: refresh 反复失败 —— dbg_hub 时钟(clk_cfg 40M)或 MMCM 异常; \
若 DATA_CLK 频率非 128M, 改 build_cal.tcl 的 DATA_CLK_MHZ 重建"
    }
    puts "STEP0 PASS: 编程+刷新完成 (调试核可达, clk_cfg 域 OK)"

    #---- STEP1 控制环 + COE 分配确认 ------------------------------------------
    ad9361_spi_takeover
    set v [ad9361_rd $REG_DELAY]
    puts "STEP1: 0x006 读回 = 0x[format %02X $v]  (期望 0x08)"
    if {$v != 0x08} {
        error "STEP1 FAIL: SPI 读通道或 COE 配置异常"
    }
    set v002 [ad9361_rd 0x002]
    set coe_name [expr {$v002 == 0x52 ? "1T1A" : ($v002 == 0x92 ? "1T2A" : "未知")}]
    puts "STEP1 PASS: VIO->SPI 读写通道 OK; 0x002=0x[format %02X $v002] (COE 分配: $coe_name)"

    #---- STEP1.2 时钟/BBPLL 使能保障 (COE 第 5 字实测丢失, 见 ad9361_ensure_clk) --
    if {![ad9361_ensure_clk]} {
        error "STEP1.2 FAIL: BBPLL 未锁定 —— 0x009 补偿亦无效, 需查 9361 参考时钟"
    }
    puts "STEP1.2 PASS: 数字上电 + BBPLL 锁定"

    #---- STEP1.5 引脚接管 + ENSM 推进: 复活 Rx 数据口 --------------------------
    set ensm_pre [ad9361_rd 0x017]
    tune_set_multi [list [cp vio_rtx_ctrl] 1 [cp vio_rx_en] 1 [cp vio_tx_en] 0]
    after 50
    if {![ad9361_ensm_fdd]} {
        error "STEP1.5 FAIL: ENSM 未进入数据态 (0x017=0x[format %02X [ad9361_rd 0x017]], 期望 6/8/10)"
    }
    ad9361_rx_frame_align
    set ensm_post [ad9361_rd 0x017]
    puts "STEP1.5 PASS: ENSM 0x017: 0x[format %02X $ensm_pre] -> 0x[format %02X $ensm_post] (ALERT1 -> 数据态)"

    #---- STEP1.75 通道映射验证: BIST PRBS 应锁定 -------------------------------
    # 判定: P0/P1 方向 (RX_IS_P0) + 帧半字极性 (RX_WRD_INV) + I/Q 拼接是否正确
    # 注: COE 现值 0x08 不保证在通过带内, 不锁定时先探测候选点区分
    #     "当前值是坏点" (正常, 让 scan_rx 全矩阵裁决) 与 "通道映射错误"
    ad9361_wr $REG_BIST $PRBS_VAL
    tune_set [cp tune_chk_en] 1
    scan_point_setup $REG_DELAY $ORIG_006
    after 1000
    array set st [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
    set sts $st([cp tune_status])
    puts "STEP1.75: @0x006=0x08  err=$st([cp tune_err_sum])  status=0x[format %02X $sts]"
    puts "        (bit4=lock bit6=oos; 单通道锁定态期望 0x14)"
    set chk_ok [expr {$st([cp tune_err_sum]) == 0 && ($sts & 0x10) != 0 && ($sts & 0x40) == 0}]
    if {!$chk_ok} {
        puts "STEP1.75: 当前值未锁定, 探测候选点 ..."
        foreach cand {0x04 0x40 0x44 0x4A 0x94 0x73 0xB3 0xC9 0xDA} {
            scan_point_setup $REG_DELAY $cand
            after 600
            array set stc [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
            set sts_c $stc([cp tune_status])
            set chk_ok [expr {$stc([cp tune_err_sum]) == 0 && ($sts_c & 0x10) != 0 && ($sts_c & 0x40) == 0}]
            puts [format "STEP1.75:   0x006=0x%02X : err=%-6d status=0x%02X %s" \
                      $cand $stc([cp tune_err_sum]) $sts_c [expr {$chk_ok ? "PASS" : "fail"}]]
            if {$chk_ok} { break }
        }
    }
    if {!$chk_ok} {
        puts "STEP1.75 FAIL: PRBS 未锁定 —— 通道映射不符, 按顺序尝试:"
        puts "  a) cal_top.v: RX_IS_P0_${CHIP} 0->1 (P0/P1 方向对调), 重建后重跑本步"
        puts "  b) cal_top.v: RX_WRD_INV_${CHIP} 0->1 (帧半字极性), 重建后重跑本步"
        error "STEP1.75 FAIL: 锁定失败, 需翻参数重建 (见上)"
    }
    puts "STEP1.75 PASS: 通道映射 + I/Q 拼接正确 (P1=RX 假设成立)"

    #---- STEP2 BIST 单音 + ILA 取证 --------------------------------------------
    ad9361_wr $REG_BIST $TONE_VAL
    after 200
    set ila ""
    foreach il [get_hw_ilas -quiet] {
        if {[llength [get_hw_probes -quiet *u_chip_${CHIP}/ch1_adc_i* -of_objects $il]] > 0} { set ila $il }
    }
    if {$ila eq ""} { error "STEP2 FAIL: 找不到含 ch1_adc_i 探针的 ILA (芯片 ${CHIP})" }
    set tp [lindex [get_hw_probes -quiet *u_chip_${CHIP}/ch1_adc_i* -of_objects $ila] 0]
    catch { set_property TRIGGER_COMPARE_VALUE eq12'hXXX $tp }
    set_property CONTROL.TRIGGER_POSITION 0 $ila
    puts "STEP2: ILA 抓取单音数据 (4MHz @ 64MSPS, 16 样点/周期) ..."
    run_hw_ila $ila
    wait_on_hw_ila $ila
    set ila_data [upload_hw_ila_data $ila]
    file mkdir [file join $proj_dir reports]
    set csv [file join $proj_dir reports p2_ila_tone_${CHIP}.csv]
    file delete -force $csv
    write_hw_ila_data -csv_file $csv $ila_data
    puts "STEP2: ILA 数据已导出 -> $csv (离线判正弦: python scripts/p2_check_tone.py <csv>)"

    #---- STEP3 BIST PRBS 锁定 + 零误码 (正式基线) -------------------------------
    ad9361_wr $REG_BIST $PRBS_VAL
    tune_set [cp tune_chk_en] 1
    scan_point_setup $REG_DELAY $ORIG_006
    after 1000
    array set st [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
    puts "STEP3: @0x006=0x08  err=$st([cp tune_err_sum])  status=0x[format %02X $st([cp tune_status])]"

    #---- STEP4 反证: 四角坏点应失锁 --------------------------------------------
    foreach bad {0x00 0x0F 0xF0 0xFF} {
        scan_point_setup $REG_DELAY $bad
        after 500
        array set sb [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
        puts "STEP4: 0x006=0x[format %02X $bad]  err=[lindex [array get sb [cp tune_err_sum]] 1]  status=0x[format %02X [lindex [array get sb [cp tune_status]] 1]]"
    }
    puts "STEP4: 请人工核对四角应失锁/误码 (个别角落在带内属正常)"

} err_msg]

set ret2 [catch { restore_all } err2]
if {$ret != 0} {
    puts "\[p2\] 异常终止: $err_msg"
    if {$ret2 != 0} { puts "\[p2\] 复原亦异常(可能已断链): $err2" }
    exit 1
}
if {$ret2 != 0} { puts "\[p2\] 复原异常: $err2" }
puts "\[p2\] 已复原: BIST 关, 0x006=0x08, 计数关, SPI 释放"
puts "\[p2\] AD9361_${CHIP} P2 验证流程执行完毕, 请核对上述各步结果"
exit 0
