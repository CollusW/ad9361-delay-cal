#==============================================================================
# scan_tx.tcl —— AD9361 Tx LVDS Delay 一键扫描 (0x007 全矩阵 + 精验 + 报告)
#                K7-325T 双片板版 (数字回环)
#
# 用法:
#   vivado -mode batch -source scripts/scan_tx.tcl -tclargs <chip> <rx_fixed> <dwell_ms> [soak_s] [mode] [ch_002] [ch_003]
#     chip     : T 或 TR
#     rx_fixed : 本片 RX 已扫描出的最优 0x006 值 (前置: scan_rx 已完成并复验)
#     dwell_ms : 粗扫每点驻留时间, 默认 100
#     soak_s   : 推荐点精验时长(秒), 默认 30
#     mode     : report(默认) / apply
#     ch_002   : 可选, 写入 0x002 的 Tx 通道使能值 (如 TR 片回环用 0x52 = Tx1)
#     ch_003   : 可选, 写入 0x003 的 Rx 通道使能值 (如 TR 片回环用 0x96 = Rx2)
#                数字回环要求 Tx/Rx 同通道; TR 片 COE(1T2A) 为 Tx2+Rx1 跨通道,
#                不覆盖则回环数据回不到 Rx 数据口, 全矩阵会出现"全 PASS"假象
#
# 原理 (314 v1.2.0 三板验证):
#   FPGA 发度-17 PRBS (tx_type=4) -> AD9361 TX 数据口
#   -> 0x3F5[D0]=1 芯片内部数字回环 -> RX 数据口 -> ad9361_prbs_chk 校验
#   RX 0x006 固化到本片最优值, 出错归因 TX 侧
#   0x007: [7:4]=FB_CLK Delay, [3:0]=Tx Data Delay (UG-671 Table 1)
#
# 前提: 本片 scan_rx 已完成 (推荐值已知); tx_handcheck 已 PASS 更佳
# 产物: reports/scan_tx_<chip>_<时间戳>.csv + 控制台矩阵/报告
#
# 新板 COE 现值: 0x006=0x08, 0x007=0x08 (两片相同)
#
# @author      Collus Wang, WorkBuddy-均衡
# @date        2026-11-11
# @remark      基于 314 v1.2.0 scan_tx.tcl (WorkBuddy-均衡) 双片化移植
#==============================================================================

set script_dir [file dirname [file normalize [info script]]]
set proj_dir   [file normalize [file join $script_dir ..]]
source [file join $script_dir ad9361_spi.tcl]

#------------------------------------------------------------------------------
# 参数
#------------------------------------------------------------------------------
set CHIP     T
set RX_FIXED 0x77        ;# 本板实测 K7-325T 双片均为 0x77; 仍建议传本片 scan_rx 结果
set DWELL_MS 100
set SOAK_S   30
set MODE     report
set SETTLE_MS 2
set REG_RXD   0x006
set REG_TXD   0x007
set REG_BIST  0x3F4
set REG_LB    0x3F5
set BIST_PRBS 0x09
set BIST_OFF  0x00
set ORIG_006  0x08       ;# 新板 COE 现值
set ORIG_007  0x08       ;# 新板 COE 现值
# 通道使能覆盖 (可选): 数字回环要求 Tx 与 Rx 在同一通道 (2026-11-12 实测结论)
#   TR 片 COE 1T2A = Tx2(0x92) + 0x003 仍为 Rx1(0x56) -> 跨通道, 回环数据回不到
#   Rx 数据口, adc 恒 0xFFF。同通道 (Tx1+Rx1 / Tx2+Rx2) 才通。
#   留空 = 不改动芯片原配置
set CH_002    ""
set CH_003    ""
set CH_002_ORIG ""
set CH_003_ORIG ""

if {[info exists argv] && [llength $argv] >= 1} { set CHIP     [lindex $argv 0] }
if {[info exists argv] && [llength $argv] >= 2} { set RX_FIXED [lindex $argv 1] }
if {[info exists argv] && [llength $argv] >= 3} { set DWELL_MS [lindex $argv 2] }
if {[info exists argv] && [llength $argv] >= 4} { set SOAK_S   [lindex $argv 3] }
if {[info exists argv] && [llength $argv] >= 5} { set MODE     [lindex $argv 4] }
if {[info exists argv] && [llength $argv] >= 6 && [lindex $argv 5] ne ""} { set CH_002 [lindex $argv 5] }
if {[info exists argv] && [llength $argv] >= 7 && [lindex $argv 6] ne ""} { set CH_003 [lindex $argv 6] }

ad9361_set_chip $CHIP

puts "=============================================================="
puts " AD9361_${CHIP} Tx Delay Scan: dwell=${DWELL_MS}ms soak=${SOAK_S}s mode=$MODE"
puts " RX 固化 0x006=0x[format %02X $RX_FIXED] ; 数字回环 0x3F5 D0=1"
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
set REG_LB_ORIG 0x00
proc restore_all {} {
    global REG_BIST BIST_OFF REG_LB REG_LB_ORIG REG_RXD REG_TXD ORIG_006 ORIG_007 MODE
    global CH_002 CH_003 CH_002_ORIG CH_003_ORIG
    catch { ad9361_wr $REG_BIST $BIST_OFF }
    catch { ad9361_wr $REG_LB  $REG_LB_ORIG }
    if {$MODE eq "apply"} {
        catch { ad9361_wr $REG_TXD $::BEST_007 }
    } else {
        catch { ad9361_wr $REG_TXD $ORIG_007 }
    }
    catch { ad9361_wr $REG_RXD $ORIG_006 }
    if {$CH_002 ne ""} { catch { ad9361_wr 0x002 $CH_002_ORIG } }
    if {$CH_003 ne ""} { catch { ad9361_wr 0x003 $CH_003_ORIG } }
    catch { tune_set [cp vio_tx_type] 00 }
    catch { tune_set [cp tune_chk_en] 0 }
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
    set found 0
    for {set i 0} {$i < 30} {incr i} {
        if {[llength [get_hw_targets -quiet]] > 0} { set found 1; break }
        puts "\[scan\] 等待 JTAG 目标出现 ... ([expr {$i+1}]/30)"
        after 2000
    }
    if {!$found} { error "60s 内未见 JTAG 目标: 板卡是否已上电?" }
    catch { set_property PARAM.FREQ 5000000 [get_hw_targets] }
    open_hw_target
    set DEV [get_hw_devices -quiet xc7k325t*]
    if {[llength $DEV] != 1} { error "JTAG 设备异常: 找到 [llength $DEV] 个 xc7k325t (期望 1)" }
    set_property PROGRAM.FILE $bit $DEV
    set_property PROBES.FILE $ltx $DEV
    puts "\[scan\] 编程 FPGA ..."
    program_hw_devices $DEV
    puts "\[scan\] 等待 PL/9361/MMCM 就绪 ..."
    after 3000
    set refresh_ok 0
    for {set i 0} {$i < 5} {incr i} {
        if {![catch { refresh_hw_device $DEV } em]} { set refresh_ok 1; break }
        puts "\[scan\] refresh 失败(第 [expr {$i+1}] 次): $em"
        after 2000
    }
    if {!$refresh_ok} { error "refresh_hw_device 反复失败: 调试核时钟可能未就绪" }

    #---- 等待 9361 上电配置完成 ----------------------------------------------
    puts "\[scan\] 等待 AD9361 上电配置完成 ..."
    after 3000
    ad9361_spi_takeover
    set boot_ok 0
    for {set i 0} {$i < 24} {incr i} {
        set v [ad9361_rd $REG_RXD]
        if {$v == $ORIG_006} { set boot_ok 1; break }
        after 500
    }
    if {!$boot_ok} { error "0x006 读回非 0x08 (得 [format 0x%02X $v]): SPI 读通道或配置异常, 停止" }
    puts "\[scan\] 0x006 读回 = 0x08 (与 COE 一致, 控制环 OK)"
    set v007 [ad9361_rd $REG_TXD]
    if {$v007 != $ORIG_007} {
        puts [format "\[scan\] 警告: 0x007 读回 0x%02X 与 COE 原值 0x%02X 不一致 (复原仍按 COE 值)" $v007 $ORIG_007]
    }
    set REG_LB_ORIG [ad9361_rd $REG_LB]
    puts [format "\[scan\] 0x3F5 读回 = 0x%02X (作为回环复原基准)" $REG_LB_ORIG]

    #---- TX 扫描专用配置 ------------------------------------------------------
    # 0) 通道对齐: 数字回环要求 Tx 与 Rx 在同一通道 (2026-11-12 实测定位)
    #    显式参数优先; 未给则按芯片自动取 (T: Tx1+Rx1 / TR: Tx2+Rx2)
    if {$CH_002 eq "" && $CH_003 eq ""} {
        lassign [ad9361_loopback_channels] CH_002_ORIG CH_003_ORIG
        if {$CHIP eq "T"} { set CH_002 0x52 ; set CH_003 0x56 } \
        else              { set CH_002 0x92 ; set CH_003 0x96 }
    } else {
        if {$CH_002 ne ""} { set CH_002_ORIG [ad9361_rd 0x002] }
        if {$CH_003 ne ""} { set CH_003_ORIG [ad9361_rd 0x003] }
        if {$CH_002 ne ""} {
            ad9361_wr 0x002 [expr {$CH_002}]
            puts [format "\[lb\] 0x002 Tx 通道使能: 0x%02X -> 0x%02X" $CH_002_ORIG [ad9361_rd 0x002]]
        }
        if {$CH_003 ne ""} {
            ad9361_wr 0x003 [expr {$CH_003}]
            puts [format "\[lb\] 0x003 Rx 通道使能: 0x%02X -> 0x%02X" $CH_003_ORIG [ad9361_rd 0x003]]
        }
    }
    # 1) RX 固化到本片 scan_rx 推荐值, BIST 关
    ad9361_wr $REG_RXD $RX_FIXED
    ad9361_wr $REG_BIST $BIST_OFF
    # 2) 引脚接管: 双口使能 (数字回环要求 Tx/Rx 数据口都开, ENSM FDD)
    if {![ad9361_ensure_clk]} { error "BBPLL 未锁定, 扫描无意义 (见 ad9361_ensure_clk 注释)" }
    tune_set_multi [list [cp vio_rtx_ctrl] 1 [cp vio_rx_en] 1 [cp vio_tx_en] 1]
    after 50
    if {![ad9361_ensm_fdd]} {
        error "ENSM 未进入数据态 (0x017 卡在 ALERT1=5) —— 见 ad9361_ensm_fdd 注释"
    }
    # Rx 帧反相: 与 RX 扫描同一套半字对齐 (RTL 的 TX 半字极性已由 TX_WRD_INV=1 修正,
    # 回环数据在 RX 端不再需要额外的 6bit 旋转补偿)
    ad9361_rx_frame_align
    # 回环前置条件 (BIST FAQ STEP2): "Rx 走一口 / Tx 走另一口" -> 0x012 D1 = Full Port
    set v12p [ad9361_rd 0x012]
    ad9361_wr 0x012 [expr {$v12p | 0x02}]
    after 20
    puts "\[lb\] 0x012 Full Port: 0x[format %02X $v12p] -> 0x[format %02X [ad9361_rd 0x012]]"
    puts "\[scan\] 引脚接管完成 (rtx_ctrl=1 rx_en=1 tx_en=1), ENSM 0x017=0x[format %02X [ad9361_rd 0x017]]"
    # 3) TX 数据源切 PRBS (tx_type=4; 接管态下 s_tx_type 持续跟随 vio_tx_type)
    tune_set [cp vio_tx_type] 04
    after 100
    # 4) 打开数字回环 (0x3F5 D0=1)
    set lb_en [expr {$REG_LB_ORIG | 0x01}]
    ad9361_wr $REG_LB $lb_en
    puts [format "\[scan\] 数字回环已开: 0x3F5=0x%02X" $lb_en]
    # 5) 误码计数使能
    tune_set [cp tune_chk_en] 1

    #---- 通过判据: 锁定(bit4=1) + 无失锁(bit6=0) + 零误码 + 非静止输入(bit0=0) ---
    # bit0 = o_static (2026-11-12 新增抗伪锁): 连续 32 拍接收字无变化时置位。
    # 常量全 1/全 0 是度-17 递推的固定点, 旧校验器会在此伪锁并报 err=0,
    # 必须显式排除, 否则 "Rx 数据口根本没数据" 也会被判 PASS。
    proc chk_pass {err sts} {
        expr {$err == 0 && ($sts & 0x10) != 0 && ($sts & 0x40) == 0 && ($sts & 0x01) == 0}
    }

    #---- 扫描前 sanity: 候选点应至少有一个锁定 (链路活性检查) -------------------
    # 注: 新板 COE 原值 0x08 不保证是好点, 用候选表探测
    set CANDS [list 0x08 0x04 0x40 0x44 0x4A 0x94 0x73 0xB3 0xC9 0xDA]
    puts "\[scan\] sanity: 候选点锁定探测 ..."
    set sanity_ok 0
    foreach cand $CANDS {
        scan_point_setup $REG_TXD $cand
        after [expr {500 + $SETTLE_MS}]
        array set st [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
        set ok [chk_pass $st([cp tune_err_sum]) $st([cp tune_status])]
        puts [format "\[scan\]   0x007=0x%02X : err=%-6d status=0x%02X %s" \
                  $cand $st([cp tune_err_sum]) $st([cp tune_status]) [expr {$ok ? "PASS" : "fail"}]]
        if {$ok} { set sanity_ok 1; break }
    }
    if {!$sanity_ok} {
        error "sanity FAIL: 候选点均未锁定 —— 回环未生效/TX 数据源未激活/链路异常。\
建议先跑 tx_handcheck.tcl 排查 (0x3F5 / vio_tx_type / tx_en / ENSM)"
    }
    puts "\[scan\] sanity PASS: 存在锁定点, 链路活性确认"

    #---- 16x16 全矩阵粗扫 -----------------------------------------------------
    puts "\[scan\] 开始扫描 16x16 矩阵 (每点 ${DWELL_MS}ms) ..."
    for {set c 0} {$c < 16} {incr c} {
        for {set d 0} {$d < 16} {incr d} {
            set reg [expr {($c << 4) | $d}]
            scan_point_setup $REG_TXD $reg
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
    puts "=========== AD9361_${CHIP} Tx Delay 校准矩阵 (o=PASS .=FAIL) ==========="
    puts "          DATA delay (0x007[3:0])"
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
    set csv [file join $rep_dir scan_tx_${CHIP}_${ts}.csv]
    set fh [open $csv w]
    puts $fh "clk_dly,dat_dly,reg_0x007,err_cnt,status,pass"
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
        set cc [lindex $cur 0]
        set dd [lindex $cur 1]
        foreach dir { {1 0} {-1 0} {0 1} {0 -1} } {
            set nc [expr {$cc + [lindex $dir 0]}]
            set nd [expr {$dd + [lindex $dir 1]}]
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
        error "矩阵中无任何通过点 —— 请检查回环使能/链路/校验器 (tx_handcheck.tcl 排查)"
    }
    set ::BEST_007 -1
    set best_margin 0
    set rank 0
    foreach item [lsort -integer -decreasing -index 0 $cand] {
        set m  [lindex $item 0]
        set c  [lindex $item 1]
        set d  [lindex $item 2]
        set reg [expr {($c << 4) | $d}]
        if {$rank < 10} {
            puts [format "\[scan\] 候选: 0x007=0x%02X (CLK=%X DATA=%X) margin=%d LSB" $reg $c $d $m]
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
        set m [lindex $item 0]
        if {$m < 2} { continue }
        set c  [lindex $item 1]
        set d  [lindex $item 2]
        set reg [expr {($c << 4) | $d}]
        puts "\[scan\] soak: 0x007=0x[format %02X $reg] (margin=$m) ... ${SOAK_S}s"
        scan_point_setup $REG_TXD $reg
        after [expr {$SOAK_S * 1000 + $SETTLE_MS}]
        array set st [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
        puts "\[scan\] soak 结果: err=$st([cp tune_err_sum]) status=[format 0x%02X $st([cp tune_status])]"
        incr n_soak
        if {[chk_pass $st([cp tune_err_sum]) $st([cp tune_status])]} {
            set ::BEST_007 $reg
            set best_margin $m
            break
        }
        if {$n_soak >= 3} { break }
    }
    if {$::BEST_007 < 0} {
        set item [lindex [lsort -integer -decreasing -index 0 $cand] 0]
        set ::BEST_007 [expr {([lindex $item 1] << 4) | [lindex $item 2]}]
        set best_margin [lindex $item 0]
        puts "\[scan\] 警告: 无高余量点通过精验, 报告原始最佳点 (建议人工复核矩阵)"
    }

    #---- 结论 -----------------------------------------------------------------
    set bc [expr {$::BEST_007 >> 4}]
    set bd [expr {$::BEST_007 & 0xF}]
    puts ""
    puts "=========================== 扫描结论 ==========================="
    puts [format " AD9361_${CHIP} 推荐 0x007 = 0x%02X  (FB_CLK delay=%X, TX DATA delay=%X)" $::BEST_007 $bc $bd]
    puts [format " 余量评估  = %d LSB (约 %.1f ns)" $best_margin [expr {$best_margin * 0.3}]]
    puts [format " 原始值    = 0x%02X ; RX 固化 = 0x%02X ; 模式 = %s" $ORIG_007 $RX_FIXED $MODE]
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
if {$MODE eq "apply" && [info exists ::BEST_007] && $::BEST_007 >= 0} {
    puts "\[scan\] 已把最优值 0x[format %02X $::BEST_007] 写入 0x007 (掉电丢失)"
} else {
    puts "\[scan\] 已还原: 0x3F5 回原值(回环关), 0x3F4=0(BIST 关), 0x007=0x08, 0x006=0x08, tx_type=0, 计数关闭, SPI 释放"
}
puts "\[scan\] 完成"
exit 0
