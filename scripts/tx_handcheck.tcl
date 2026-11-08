#==============================================================================
# tx_handcheck.tcl —— TX 回环链路单点手工验证 (自动化扫描前置, 必须先跑)
#
# 用法: vivado -mode batch -source scripts/tx_handcheck.tcl
#
# 目的 (先证明测试有效, 再自动化):
#   STEP 1: 链路活性 —— 数字回环打开 (0x3F5 D0=1) + FPGA 发 PRBS (tx_type=4)
#           + RX 固化 0x94, 在若干候选 0x007 点上确认校验器可锁定
#   STEP 2: 好坏可辨 —— 在坏点 (0x007=0x00) 确认校验器不锁定/报误码
#   STEP 3: 交叉验证 —— TX delay 变化不影响 RX (BIST RX PRBS, 回环关,
#           改 0x007 若干值 RX 仍锁定)
#
# 前提: 板卡已上电, JTAG 已连接, bit 已由 build_tx.tcl 生成
#
# @author Collus Wang, WorkBuddy-均衡   @date 2026-11-06
#==============================================================================

set script_dir [file dirname [file normalize [info script]]]
set proj_dir   [file normalize [file join $script_dir ..]]
source [file join $script_dir ad9361_spi.tcl]

set RX_FIXED  0x94        ;# RX 固化值 (前提: rx_recheck_314A.tcl 已 PASS)
set ORIG_006  0x40        ;# COE 原值
set ORIG_007  0x04        ;# COE 原值 (coe 第 806 行 800704)
set REG_RXD   0x006
set REG_TXD   0x007
set REG_BIST  0x3F4
set REG_LB    0x3F5
set BIST_PRBS 0x09
set BIST_OFF  0x00
set DWELL_MS  500

# 候选好点 (供 STEP1 探测; 0x007 编码 [7:4]=FB_CLK Delay [3:0]=TX DATA Delay)
set CANDS {0x04 0x40 0x44 0x94 0x73 0xB3 0xC9 0xDA}

puts "=============================================================="
puts " TX 回环链路单点手工验证 (STEP1 活性 / STEP2 好坏可辨 / STEP3 交叉)"
puts "=============================================================="

#------------------------------------------------------------------------------
# 定位 bit / ltx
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
puts "\[hand\] BIT: $bit"

#------------------------------------------------------------------------------
# 复原
#------------------------------------------------------------------------------
proc restore_all {} {
    global REG_BIST BIST_OFF REG_LB REG_LB_ORIG REG_RXD REG_TXD ORIG_006 ORIG_007
    catch { ad9361_wr $REG_BIST $BIST_OFF }
    catch { ad9361_wr $REG_LB  $REG_LB_ORIG }
    catch { ad9361_wr $REG_TXD $ORIG_007 }
    catch { ad9361_wr $REG_RXD $ORIG_006 }
    catch { tune_set */vio_tx_type 00 }
    catch { tune_set */tune_chk_en 0 }
    catch { tune_set */vio_rx_en   0 }
    catch { tune_set */vio_tx_en   0 }
    catch { tune_set */vio_rtx_ctrl 0 }
    catch { ad9361_spi_release }
}
set REG_LB_ORIG 0x00

set ret [catch {

    #---- 连接硬件 (板卡后上电时轮询等待目标出现) -----------------------------
    load_features labtools
    catch { open_hw }
    connect_hw_server
    set found 0
    for {set i 0} {$i < 30} {incr i} {
        if {[llength [get_hw_targets -quiet]] > 0} { set found 1; break }
        puts "\[hand\] 等待 JTAG 目标出现 ... ([expr {$i+1}]/30)"
        after 2000
    }
    if {!$found} { error "60s 内未见 JTAG 目标: 板卡是否已上电?" }
    catch { set_property PARAM.FREQ 5000000 [get_hw_targets] }
    open_hw_target
    set DEV [get_hw_devices -quiet xc7a100t*]
    if {[llength $DEV] != 1} { error "JTAG 设备异常: 找到 [llength $DEV] 个 xc7a100t (期望 1)" }
    set_property PROGRAM.FILE $bit $DEV
    set_property PROBES.FILE $ltx $DEV
    puts "\[hand\] 编程 FPGA ..."
    program_hw_devices $DEV
    after 3000
    set refresh_ok 0
    for {set i 0} {$i < 5} {incr i} {
        if {![catch { refresh_hw_device $DEV } em]} { set refresh_ok 1; break }
        puts "\[hand\] refresh 失败(第 [expr {$i+1}] 次): $em"
        after 2000
    }
    if {!$refresh_ok} { error "refresh_hw_device 反复失败" }

    #---- 等待 9361 上电配置完成 ----------------------------------------------
    after 3000
    ad9361_spi_takeover
    set boot_ok 0
    for {set i 0} {$i < 24} {incr i} {
        set v [ad9361_rd $REG_RXD]
        if {$v == $ORIG_006} { set boot_ok 1; break }
        after 500
    }
    if {!$boot_ok} { error "0x006 读回非 0x40: SPI 或配置异常, 停止" }
    set v007 [ad9361_rd $REG_TXD]
    if {$v007 != $ORIG_007} {
        puts [format "\[hand\] 警告: 0x007 读回 0x%02X 与 COE 原值 0x%02X 不一致 (部分寄存器不可读回属正常, 复原仍按 COE 值)" $v007 $ORIG_007]
    }
    set vlb [ad9361_rd $REG_LB]
    set REG_LB_ORIG $vlb
    puts [format "\[hand\] 0x3F5 读回 = 0x%02X (作为回环复原基准)" $vlb]
    # ENSM 状态信息性打印 (0x017 读回不是可靠门控标志, 仅参考)
    set vensm [ad9361_rd 0x017]
    puts [format "\[hand\] 0x017 (ENSM 状态) 读回 = 0x%02X (仅参考)" $vensm]

    #---- 通用配置: RX 固化 0x94 + BIST 关 ------------------------------------
    ad9361_wr $REG_RXD $RX_FIXED
    ad9361_wr $REG_BIST $BIST_OFF

    #---- 引脚接管: 双口使能 (数字回环要求 Tx/Rx 数据口都开) -------------------
    tune_set_multi [list */vio_rtx_ctrl 1 */vio_rx_en 1 */vio_tx_en 1]
    after 200
    puts "\[hand\] 引脚接管完成 (rtx_ctrl=1 rx_en=1 tx_en=1 -> FDD)"

    #---- TX 数据源切 PRBS (tx_type=4) -----------------------------------------
    # 注: s_tx_type 在 vio_spi_ctrl=1 (接管态) 时持续跟随 vio_tx_type
    tune_set */vio_tx_type 04
    after 100
    tune_set */tune_chk_en 1

    #---- 打开数字回环 (0x3F5 D0=1) --------------------------------------------
    set lb_en [expr {$REG_LB_ORIG | 0x01}]
    ad9361_wr $REG_LB $lb_en
    puts [format "\[hand\] 数字回环已开: 0x3F5=0x%02X" $lb_en]

    proc chk_pass {err sts} {
        expr {$err == 0 && ($sts & 0x10) != 0 && ($sts & 0x40) == 0}
    }

    #==== STEP 1: 链路活性 (候选点探测) =======================================
    puts ""
    puts "---- STEP 1: 候选 0x007 点锁定探测 (链路活性) ----"
    set lock_pts {}
    foreach cand $CANDS {
        scan_point_setup $REG_TXD $cand
        after $DWELL_MS
        array set st [tune_get_multi {*/tune_err_sum */tune_status}]
        set ok [chk_pass $st(*/tune_err_sum) $st(*/tune_status)]
        puts [format "\[hand\] 0x007=0x%02X : err=%-6d status=0x%02X  %s" \
                  $cand $st(*/tune_err_sum) $st(*/tune_status) [expr {$ok ? "PASS(锁定)" : "fail"}]]
        if {$ok} { lappend lock_pts $cand }
    }
    if {[llength $lock_pts] == 0} {
        error "STEP1 FAIL: 所有候选点均未锁定 —— 回环未生效或 TX 数据源未激活。\
排查顺序: 0x3F5 写入是否生效 / vio_tx_type 是否=4 / tx_en/rx_en 是否=1 / ENSM 是否 FDD"
    }
    puts "\[hand\] STEP1 PASS: 锁定点 = $lock_pts (链路活性确认)"

    #==== STEP 2: 好坏可辨 (坏点应不锁定) =====================================
    puts ""
    puts "---- STEP 2: 坏点 0x007=0x00 判别力检查 ----"
    scan_point_setup $REG_TXD 0x00
    after $DWELL_MS
    array set st [tune_get_multi {*/tune_err_sum */tune_status}]
    set bad_ok [expr {($st(*/tune_status) & 0x10) == 0 || $st(*/tune_err_sum) != 0}]
    puts [format "\[hand\] 0x007=0x00 : err=%-6d status=0x%02X  %s" \
              $st(*/tune_err_sum) $st(*/tune_status) [expr {$bad_ok ? "区分有效(未锁定或有误码)" : "也锁定"}]]
    if {!$bad_ok} {
        puts "\[hand\] 警告: 0x00 也锁定 —— 判别力存疑, 人工复核矩阵后再自动化"
    } else {
        puts "\[hand\] STEP2 PASS: 好坏可辨"
    }

    #==== STEP 3: 交叉验证 (TX delay 不影响 RX) ================================
    # 回环关 + BIST RX PRBS + tx_type 保持 4 (TX 口仍在发 PRBS)
    puts ""
    puts "---- STEP 3: 交叉验证 TX delay 变化不影响 RX (BIST RX PRBS) ----"
    ad9361_wr $REG_LB $REG_LB_ORIG
    after 100
    ad9361_wr $REG_BIST $BIST_PRBS
    after 100
    set x_ok 1
    foreach xv [list 0x00 $ORIG_007 0x94 0xFF] {
        scan_point_setup $REG_TXD $xv
        after $DWELL_MS
        array set st [tune_get_multi {*/tune_err_sum */tune_status}]
        set ok [chk_pass $st(*/tune_err_sum) $st(*/tune_status)]
        puts [format "\[hand\] (TX=0x%02X) RX BIST: err=%-6d status=0x%02X  %s" \
                  $xv $st(*/tune_err_sum) $st(*/tune_status) [expr {$ok ? "RX 正常" : "RX 受扰!!"}]]
        if {!$ok} { set x_ok 0 }
    }
    if {$x_ok} {
        puts "\[hand\] STEP3 PASS: TX delay 变化不影响 RX (交接文档 6.5 条已验证)"
    } else {
        puts "\[hand\] STEP3 FAIL: RX 校验受 TX delay 影响 —— 结果存疑, 人工分析"
    }

    #---- 结论 -----------------------------------------------------------------
    puts ""
    puts "================ 手工验证结论 ================"
    puts " STEP1 链路活性   : PASS (锁定点 $lock_pts)"
    puts " STEP2 好坏可辨   : [expr {$bad_ok ? "PASS" : "FAIL"}]"
    puts " STEP3 交叉验证   : [expr {$x_ok ? "PASS" : "FAIL"}]"
    puts " 下一步 (STEP1/2 均 PASS 时): scan_tx.tcl 全矩阵扫描"
    puts "==============================================="

} err_msg]

set ret2 [catch { restore_all } err2]
if {$ret != 0} {
    puts "\[hand\] 异常终止: $err_msg"
    if {$ret2 != 0} { puts "\[hand\] 复原亦异常(可能已断链): $err2" }
    exit 1
}
puts "\[hand\] 已复原 (回环关/BIST 关, 0x006=0x40, 0x007=0x04, tx_type=0, 引脚/SPI 释放)"
exit 0
