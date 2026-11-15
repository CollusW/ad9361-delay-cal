#==============================================================================
# scan_rx.tcl —— AD9361 Rx LVDS Delay 一键扫描 (0x006 全矩阵 + 精验 + 报告)
#                K7-325T 双片板版
#
# 用法:
#   vivado -mode batch -source scripts/scan_rx.tcl -tclargs <chip> <dwell_ms> [soak_s] [mode]
#     chip     : T 或 TR (选目标芯片)
#     dwell_ms : 粗扫每点驻留时间, 默认 100
#     soak_s   : 推荐点精验时长(秒), 默认 30
#     mode     : report = 只报告最优值, 结束还原原值(默认)
#                apply  = 结束时把最优值写入 0x006 (掉电丢失, COE 不回写)
#
# 前提: 板卡已上电, JTAG 已连接, bit 已由 build_cal.tcl 生成
# 产物: reports/scan_rx_<chip>_<时间戳>.csv + 控制台矩阵/报告
#
# 新板 COE 现值: 0x006=0x08 (两片相同)
#
# @author      Collus Wang, WorkBuddy-均衡
# @date        2026-11-11
# @remark      基于 314 v1.2.0 scan_rx.tcl (WorkBuddy-GLM) 双片化移植
#==============================================================================

set script_dir [file dirname [file normalize [info script]]]
set proj_dir   [file normalize [file join $script_dir ..]]
source [file join $script_dir ad9361_spi.tcl]

#------------------------------------------------------------------------------
# 参数
#------------------------------------------------------------------------------
set CHIP     T
set DWELL_MS 100
set SOAK_S   30
set MODE     report
set SETTLE_MS 2        ;# BIST/PRBS 帧重锁定裕量(ms)
set REG_DELAY 0x006
set REG_BIST  0x3F4
set BIST_PRBS 0x09      ;# Control Point=10(Rx), PRBS, Enable
set BIST_OFF  0x00
set ORIG_006  0x08      ;# 新板 COE 现值 (coe_decode.py 验证, 第 826 行 800608)

if {[info exists argv] && [llength $argv] >= 1} { set CHIP     [lindex $argv 0] }
if {[info exists argv] && [llength $argv] >= 2} { set DWELL_MS [lindex $argv 1] }
if {[info exists argv] && [llength $argv] >= 3} { set SOAK_S   [lindex $argv 2] }
if {[info exists argv] && [llength $argv] >= 4} { set MODE     [lindex $argv 3] }

ad9361_set_chip $CHIP

puts "=============================================================="
puts " AD9361_${CHIP} Rx Delay Scan: dwell=${DWELL_MS}ms soak=${SOAK_S}s mode=$MODE"
puts "=============================================================="

#------------------------------------------------------------------------------
# 定位 bit / ltx (取最新 mtime)
#------------------------------------------------------------------------------
set bit ""
set tmax 0
foreach f [glob -nocomplain [file join $proj_dir cal_top.runs impl_* cal_top.bit]] {
    set t [file mtime $f]
    if {$t > $tmax} { set tmax $t; set bit $f }
}
if {$bit eq ""} { error "找不到 bit, 请先运行 build_cal.tcl" }
set ltx [file rootname $bit].ltx
if {![file exists $ltx]} { set ltx [file join $proj_dir cal_top.ltx] }
puts "\[scan\] BIT: $bit"
puts "\[scan\] LTX: $ltx"

#------------------------------------------------------------------------------
# 复原过程 (异常退出也尽力执行)
#------------------------------------------------------------------------------
proc restore_all {} {
    global REG_BIST BIST_OFF REG_DELAY ORIG_006 MODE
    catch { ad9361_wr $REG_BIST $BIST_OFF }
    if {$MODE eq "apply"} {
        catch { ad9361_wr $REG_DELAY $::BEST_006 }
    } else {
        catch { ad9361_wr $REG_DELAY $ORIG_006 }
    }
    catch { tune_set [cp tune_chk_en] 0 }
    # 引脚释放: 回到低功耗态
    catch { tune_set [cp vio_rx_en]   0 }
    catch { tune_set [cp vio_tx_en]   0 }
    catch { tune_set [cp vio_rtx_ctrl] 0 }
    catch { ad9361_spi_release }
}

#------------------------------------------------------------------------------
# 主流程
#------------------------------------------------------------------------------
set ret [catch {

    #---- 连接硬件 ----------------------------------------------------------
    load_features labtools
    catch { open_hw }
    connect_hw_server
    catch { set_property PARAM.FREQ 5000000 [get_hw_targets] }
    open_hw_target
    set DEV [get_hw_devices -quiet xc7k325t*]
    if {[llength $DEV] != 1} { error "JTAG 设备异常: 找到 [llength $DEV] 个 xc7k325t (期望 1)" }
    set_property PROGRAM.FILE $bit $DEV
    set_property PROBES.FILE $ltx $DEV
    puts "\[scan\] 编程 FPGA ..."
    program_hw_devices $DEV
    # 关键: 等 PL 启动 + COE 配置 9361 + MMCM 锁定 (调试核时钟就绪) 再 refresh
    puts "\[scan\] 等待 PL/9361/MMCM 就绪 ..."
    after 3000
    set refresh_ok 0
    for {set i 0} {$i < 5} {incr i} {
        if {![catch { refresh_hw_device $DEV } em]} { set refresh_ok 1; break }
        puts "\[scan\] refresh 失败(第 [expr {$i+1}] 次): $em"
        after 2000
    }
    if {!$refresh_ok} { error "refresh_hw_device 反复失败: 调试核时钟可能未就绪" }

    #---- 等待 9361 上电配置完成 (读 0x006 应为 COE 现值 0x08) --------------
    puts "\[scan\] 等待 AD9361 上电配置完成 ..."
    after 3000
    ad9361_spi_takeover
    set boot_ok 0
    for {set i 0} {$i < 24} {incr i} {
        set v [ad9361_rd $REG_DELAY]
        if {$v == 0x08} { set boot_ok 1; break }
        after 500
    }
    if {!$boot_ok} { error "0x006 读回非 0x08 (得 [format 0x%02X $v]): SPI 读通道或配置异常, 停止" }
    puts "\[scan\] 0x006 读回 = 0x08 (与 COE 一致, 控制环 OK)"

    #---- COE->芯片分配确认 (0x002: 0x52=1T1A / 0x92=1T2A) -------------------
    set v002 [ad9361_rd 0x002]
    set coe_name [expr {$v002 == 0x52 ? "1T1A" : ($v002 == 0x92 ? "1T2A" : "未知")}]
    puts "\[scan\] 0x002 读回 = 0x[format %02X $v002] (COE 分配: $coe_name)"
    if {($CHIP eq "T" && $v002 != 0x52) || ($CHIP eq "TR" && $v002 != 0x92)} {
        puts "\[scan\] 警告: COE->芯片分配与初始猜测不符 (不影响本次校准, 仅提示记录)"
    }

    #---- 引脚接管: 复活 Rx 数据口 ----------------------------------------------
    # COE ENSM=0x015(0x04) FDD 电平引脚控制, 默认态 ENABLE/TXNRX=0
    # 把 Rx 数据口门控关死; 不接管则全矩阵误码恒 0 (假阳性), 扫描结果无效
    if {![ad9361_ensure_clk]} { error "BBPLL 未锁定, 扫描无意义 (见 ad9361_ensure_clk 注释)" }
    tune_set_multi [list [cp vio_rtx_ctrl] 1 [cp vio_rx_en] 1 [cp vio_tx_en] 0]
    after 50
    if {![ad9361_ensm_fdd]} {
        error "ENSM 未进入数据态 (0x017 卡在 ALERT1=5), Rx 数据口不会有输出 —— 见 ad9361_ensm_fdd 注释"
    }
    ad9361_rx_frame_align
    puts "\[scan\] 引脚接管完成 (rtx_ctrl=1 rx_en=1 tx_en=0), ENSM 0x017=0x[format %02X [ad9361_rd 0x017]]"

    #---- 使能 BIST PRBS + 计数 ------------------------------------------------
    ad9361_wr $REG_BIST $BIST_PRBS
    if {[ad9361_rd $REG_BIST] != $BIST_PRBS} { puts "\[scan\] 警告: 0x3F4 读回不一致(部分寄存器不可读回属正常)" }
    tune_set [cp tune_chk_en] 1

    #---- 通过判据: 锁定(bit4=1) + 无失锁(bit6=0) + 零误码 ----------------------
    proc chk_pass {err sts} {
        expr {$err == 0 && ($sts & 0x10) != 0 && ($sts & 0x40) == 0}
    }

    #---- 扫描前 sanity: 当前值应锁定且零误码 -----------------------------------
    # 注: 新板 COE 现值 0x08 不保证在通过带内 (与 314 的 0x40 情形不同),
    #     故先测当前值, 不锁定则探测候选点 —— 有任一锁定即链路正常, 可全矩阵扫描;
    #     全部不锁定才是通道映射问题 (RX_IS_P0/RX_WRD_INV, 见上板操作指南)
    scan_point_setup $REG_DELAY $ORIG_006
    after 1000
    array set st0 [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
    set s0 $st0([cp tune_status])
    puts "\[scan\] sanity@0x[format %02X $ORIG_006]: err=$st0([cp tune_err_sum]) status=[format 0x%02X $s0] (bit4=lock bit6=oos)"
    if {![chk_pass $st0([cp tune_err_sum]) $s0]} {
        puts "\[scan\] 当前值未锁定, 探测候选点 ..."
        set sanity_ok 0
        foreach cand {0x04 0x40 0x44 0x4A 0x94 0x73 0xB3 0xC9 0xDA} {
            scan_point_setup $REG_DELAY $cand
            after [expr {500 + $SETTLE_MS}]
            array set stc [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
            set ok [chk_pass $stc([cp tune_err_sum]) $stc([cp tune_status])]
            puts [format "\[scan\]   0x006=0x%02X : err=%-6d status=0x%02X %s" \
                      $cand $stc([cp tune_err_sum]) $stc([cp tune_status]) [expr {$ok ? "PASS" : "fail"}]]
            if {$ok} { set sanity_ok 1; break }
        }
        if {!$sanity_ok} {
            error "sanity FAIL: 候选点均未锁定 —— 数据口未复活(引脚接管)或通道映射不符(RX_IS_P0/RX_WRD_INV), 参考上板操作指南 P2 STEP1.75"
        }
        puts "\[scan\] sanity PASS: 存在锁定点 (COE 现值 0x08 是坏点, 属正常, 全矩阵扫描将继续)"
    } else {
        puts "\[scan\] sanity PASS: 锁定 + 零误码"
    }

    #---- 16x16 全矩阵粗扫 -----------------------------------------------------
    puts "\[scan\] 开始扫描 16x16 矩阵 (每点 ${DWELL_MS}ms) ..."
    for {set c 0} {$c < 16} {incr c} {
        for {set d 0} {$d < 16} {incr d} {
            set reg [expr {($c << 4) | $d}]
            scan_point_setup $REG_DELAY $reg
            after [expr {$DWELL_MS + $SETTLE_MS}]
            array set st [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
            set M(err,$c,$d)  $st([cp tune_err_sum])
            set M(sts,$c,$d)  $st([cp tune_status])
            set M(pass,$c,$d) [chk_pass $st([cp tune_err_sum]) $st([cp tune_status])]
        }
        puts -nonewline [format "\r\[scan\] CLK=%X/15" $c]; flush stdout
    }
    puts ""

    #---- 矩阵打印 -------------------------------------------------------------
    puts ""
    puts "=========== AD9361_${CHIP} Rx Delay 校准矩阵 (o=PASS .=FAIL) ==========="
    puts "          DATA delay (0x006[3:0])"
    puts "        0  1  2  3  4  5  6  7  8  9  a  b  c  d  e  f"
    for {set c 0} {$c < 16} {incr c} {
        set line [format "CLK %X : " $c]
        for {set d 0} {$d < 16} {incr d} {
            append line [expr {$M(pass,$c,$d) ? " o " : " . "}]
        }
        puts $line
    }
    puts "===================================================================="

    #---- CSV 导出 -------------------------------------------------------------
    set rep_dir [file join $proj_dir reports]
    file mkdir $rep_dir
    set ts [clock format [clock seconds] -format %Y%m%d_%H%M%S]
    set csv [file join $rep_dir scan_rx_${CHIP}_${ts}.csv]
    set fh [open $csv w]
    puts $fh "clk_dly,dat_dly,reg_0x006,err_cnt,status,pass"
    for {set c 0} {$c < 16} {incr c} {
        for {set d 0} {$d < 16} {incr d} {
            puts $fh [format "%d,%d,0x%02X,%d,0x%02X,%d" $c $d \
                [expr {($c<<4)|$d}] $M(err,$c,$d) $M(sts,$c,$d) \
                [expr {$M(pass,$c,$d) ? 1 : 0}]]
        }
    }
    close $fh
    puts "\[scan\] CSV: $csv"

    #---- 余量评估: BFS 距离 + 边界约束, 选最大余量点 ---------------------------
    for {set c 0} {$c < 16} {incr c} {
        for {set d 0} {$d < 16} {incr d} {
            set dist($c,$d) [expr {$M(pass,$c,$d) ? 999 : 0}]
        }
    }
    set queue {}
    for {set c 0} {$c < 16} {incr c} {
        for {set d 0} {$d < 16} {incr d} {
            if {$dist($c,$d) == 0} { lappend queue [list $c $d] }
        }
    }
    while {[llength $queue] > 0} {
        set cur [lindex $queue 0]
        set queue [lrange $queue 1 end]
        lassign $cur cc dd
        foreach dir { {1 0} {-1 0} {0 1} {0 -1} } {
            lassign $dir dc ddx
            set nc [expr {$cc + $dc}]; set nd [expr {$dd + $ddx}]
            if {$nc < 0 || $nc > 15 || $nd < 0 || $nd > 15} { continue }
            if {$dist($nc,$nd) > $dist($cc,$dd) + 1} {
                set dist($nc,$nd) [expr {$dist($cc,$dd) + 1}]
                lappend queue [list $nc $nd]
            }
        }
    }
    set cand {}
    for {set c 0} {$c < 16} {incr c} {
        for {set d 0} {$d < 16} {incr d} {
            if {!$M(pass,$c,$d)} { continue }
            set m [expr {min($dist($c,$d), $c, 15-$c, $d, 15-$d)}]
            lappend cand [list $m $c $d]
        }
    }
    if {[llength $cand] == 0} {
        error "矩阵中无任何通过点 —— 请检查 BIST 使能/链路/校验器 (P2 手动验证步骤)"
    }
    set ::BEST_006 -1
    set best_margin 0
    set rank 0
    foreach item [lsort -integer -decreasing -index 0 $cand] {
        lassign $item m c d
        set reg [expr {($c << 4) | $d}]
        if {$rank < 10} {
            puts [format "\[scan\] 候选: 0x006=0x%02X (CLK=%X DATA=%X) margin=%d LSB" $reg $c $d $m]
        }
        incr rank
    }
    puts "\[scan\] 共 [llength $cand] 个通过点"
    set n_ge2 0
    foreach item $cand {
        if {[lindex $item 0] >= 2} { incr n_ge2 }
    }
    puts "\[scan\] 其中 margin>=2 的点: $n_ge2"

    #---- 精验: 依余量从高到低逐点 soak, 零误码即采纳 ---------------------------
    set n_soak 0
    foreach item [lsort -integer -decreasing -index 0 $cand] {
        lassign $item m c d
        if {$m < 2} { continue }
        set reg [expr {($c << 4) | $d}]
        puts "\[scan\] soak: 0x006=0x[format %02X $reg] (margin=$m) ... ${SOAK_S}s"
        scan_point_setup $REG_DELAY $reg
        after [expr {$SOAK_S * 1000 + $SETTLE_MS}]
        array set st [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
        puts "\[scan\] soak 结果: err=$st([cp tune_err_sum]) status=[format 0x%02X $st([cp tune_status])]"
        incr n_soak
        if {[chk_pass $st([cp tune_err_sum]) $st([cp tune_status])]} {
            set ::BEST_006 $reg
            set best_margin $m
            break
        }
        if {$n_soak >= 3} { break }
    }
    if {$::BEST_006 < 0} {
        # 无 margin>=2 的点通过 soak, 退回最佳原始通过点
        set item [lindex [lsort -integer -decreasing -index 0 $cand] 0]
        lassign $item m c d
        set ::BEST_006 [expr {($c << 4) | $d}]
        set best_margin $m
        puts "\[scan\] 警告: 无高余量点通过精验, 报告原始最佳点 (建议人工复核矩阵)"
    }

    #---- 结论 -----------------------------------------------------------------
    set bc [expr {$::BEST_006 >> 4}]
    set bd [expr {$::BEST_006 & 0xF}]
    puts ""
    puts "=========================== 扫描结论 ==========================="
    puts [format " AD9361_${CHIP} 推荐 0x006 = 0x%02X  (CLK delay=%X, DATA delay=%X)" $::BEST_006 $bc $bd]
    puts [format " 余量评估  = %d LSB (约 %.1f ns)" $best_margin [expr {$best_margin * 0.3}]]
    puts [format " 原始值    = 0x%02X ; 模式 = %s" $ORIG_006 $MODE]
    puts "================================================================"

} err_msg]

#------------------------------------------------------------------------------
# 复原 + 退出
#------------------------------------------------------------------------------
set ret2 [catch { restore_all } err2]
if {$ret != 0} {
    puts "\[scan\] 异常终止: $err_msg"
    if {$ret2 != 0} { puts "\[scan\] 复原亦异常(可能已断链): $err2" }
    exit 1
}
if {$ret2 != 0} { puts "\[scan\] 复原异常: $err2" }
if {$MODE eq "apply" && [info exists ::BEST_006] && $::BEST_006 >= 0} {
    puts "\[scan\] 已把最优值 0x[format %02X $::BEST_006] 写入 0x006 (掉电丢失)"
} else {
    puts "\[scan\] 已还原: 0x3F4=0(BIST 关), 0x006=0x[format %02X $ORIG_006], 计数关闭, SPI 释放"
}
puts "\[scan\] 完成"
exit 0
