#==============================================================================
# ad9361_spi.tcl —— VIO 驱动的 AD9361 SPI 寄存器读写原语 (JTAG / hw_server)
#
# K7 双片版: 所有探针经 ::AD9361_CHIP (T/TR) 加实例前缀, 调用方先执行:
#   ad9361_set_chip T    或    ad9361_set_chip TR
# 探针路径 = u_chip_<T|TR>/<net>, 通配模式 *u_chip_T/<net> 与 TR 片天然互斥
#
# 依赖条件: 设备已 program + refresh_hw_device, ltx 已加载
# 调试核 (cal_core 内 VIO_AD9361):
#   probe_out4 = vio_spi_ctrl         SPI 仲裁接管(最高优先级)
#   probe_out5 = vio_spi_wdata_valid  发帧请求(电平采样, 重复发帧为同值幂等)
#   probe_out6 = vio_spi_wdata[23:0]  指令字 [23]=1写/0读 [17:8]=地址 [7:0]=数据
#   probe_in0  = spi_rdata[7:0]       SPI 读回数据
#
# 说明: VIO 输出经 JTAG 更新, 每次置位/清零在 FPGA 内持续 ms 量级,
#       期间 CfgReg 会重复发送同一指令字 —— 同值重写幂等, 无副作用。
#
# @author      Collus Wang, WorkBuddy-均衡 (芯片前缀化)
# @date        2026-11-11
# @remark      基于 314 v1.2.0 ad9361_spi.tcl (WorkBuddy-GLM) 改编
#==============================================================================

#------------------------------------------------------------------------------
# 芯片选择: T / TR -> 设置探针实例前缀
#------------------------------------------------------------------------------
proc ad9361_set_chip {chip} {
    if {$chip ne "T" && $chip ne "TR"} {
        error "chip arg must be T or TR, got: $chip"
    }
    set ::AD9361_CHIP $chip
    puts "\[spi\] target chip = AD9361_${chip} (prefix *u_chip_${chip}/)"
    # 2026-11-12 实测教训: 每片有独立的 vio_spi_ctrl, 切换芯片后必须重新接管,
    # 否则该片 SPI 总线不受 FPGA 控制, 读寄存器恒 0x00 (会被误判成芯片没上电)。
    # 这里自动接管; program_hw_devices 之前调用会因无 VIO 而跳过。
    catch { ad9361_spi_takeover }
    return
}

# 芯片前缀探针模式: cp vio_spi_ctrl -> *u_chip_T/vio_spi_ctrl
proc cp {name} {
    if {![info exists ::AD9361_CHIP]} { error "ad9361_set_chip not called, select chip T/TR first" }
    return "*u_chip_${::AD9361_CHIP}/$name"
}

#------------------------------------------------------------------------------
# 探针定位: 按通配模式唯一匹配, 失败即报错
#------------------------------------------------------------------------------
proc tune_probe {pat} {
    set p [get_hw_probes -quiet $pat]
    if {[llength $p] == 1} { return $p }

    # 兜底: 少数情况下探针名含核实例段 (u_chip_T/VIO_AD9361/vio_xxx) —— 按末段做名字包含匹配
    set key ""
    if {[llength $p] == 0} { set key [lindex [split [string trim $pat *] /] end] }
    if {$key ne ""} {
        set hits {}
        foreach hp [get_hw_probes -quiet] {
            if {[string first $key [get_property NAME $hp]] >= 0} { lappend hits $hp }
        }
        if {[llength $hits] == 1} { return $hits }
    }

    error "probe locate failed: $pat matched [llength $p] (expect 1). Is device program+refresh done? chip selected?"
}

#------------------------------------------------------------------------------
# VIO 输出置位(单探针): set value -> commit
# 注意: 2019.1 的 get_hw_vios -of_objects 不支持 hw_probe, 只能全量 commit;
#       刷新时各 VIO 模型值已从硬件上传, 全量提交对其余核为幂等空操作
#------------------------------------------------------------------------------
proc tune_set {pat value} {
    set p [tune_probe $pat]
    set_property OUTPUT_VALUE $value $p
    commit_hw_vio [get_hw_vios]
    return
}

#------------------------------------------------------------------------------
# VIO 输入读取(单探针): refresh -> get (十六进制字符串转整数)
#------------------------------------------------------------------------------
proc tune_get {pat} {
    set p [tune_probe $pat]
    refresh_hw_vio [get_hw_vios]
    return [tune_hex2int [get_property INPUT_VALUE $p]]
}

#------------------------------------------------------------------------------
# 多探针联合置位: {pat1 val1 pat2 val2 ...} 全部 set 后统一 commit
#------------------------------------------------------------------------------
proc tune_set_multi {kvlist} {
    array set kv $kvlist
    foreach pat [array names kv] {
        set p [tune_probe $pat]
        set_property OUTPUT_VALUE $kv($pat) $p
    }
    commit_hw_vio [get_hw_vios]
    return
}

#------------------------------------------------------------------------------
# 刷新并读取多个探针: {pat1 pat2 ...} -> dict pat value (整数)
#------------------------------------------------------------------------------
proc tune_hex2int {s} {
    set s [string trim $s]
    if {$s eq ""} { return 0 }
    if {[regexp {^0[xX]} $s]} {
        return [expr $s]
    }
    if {[scan $s %x v] == 1} { return $v }
    return -code error "cannot parse probe value: $s"
}

proc tune_get_multi {patlist} {
    refresh_hw_vio [get_hw_vios]
    set result {}
    foreach pat $patlist {
        lappend result $pat [tune_hex2int [get_property INPUT_VALUE [tune_probe $pat]]]
    }
    return $result
}

#==============================================================================
#                          AD9361 SPI 读写
#==============================================================================

#------------------------------------------------------------------------------
# SPI 总线仲裁接管
#------------------------------------------------------------------------------
proc ad9361_spi_takeover {} {
    tune_set [cp vio_spi_ctrl] 1
    after 5
}

#------------------------------------------------------------------------------
# SPI 总线释放
#------------------------------------------------------------------------------
proc ad9361_spi_release {} {
    tune_set [cp vio_spi_ctrl] 0
    after 5
}

#------------------------------------------------------------------------------
# 写 AD9361 寄存器 (24bit 指令字: bit23=1 写)
# 注意: 24bit 探针的 OUTPUT_VALUE 必须是 6 位十六进制字符串
#------------------------------------------------------------------------------
proc ad9361_wr {addr data} {
    set w [expr {0x800000 | (($addr & 0x3FF) << 8) | ($data & 0xFF)}]
    tune_set [cp vio_spi_wdata] [format %06X $w]
    after 2
    tune_set [cp vio_spi_wdata_valid] 1
    after 2
    tune_set [cp vio_spi_wdata_valid] 0
    after 2
    return
}

#------------------------------------------------------------------------------
# 读 AD9361 寄存器 (bit23=0 读, 结果 8bit)
#------------------------------------------------------------------------------
proc ad9361_rd {addr} {
    set w [expr {($addr & 0x3FF) << 8}]
    tune_set [cp vio_spi_wdata] [format %06X $w]
    after 2
    tune_set [cp vio_spi_wdata_valid] 1
    after 2
    tune_set [cp vio_spi_wdata_valid] 0
    after 5
    return [tune_get [cp spi_rdata]]
}

#------------------------------------------------------------------------------
# 时钟/BBPLL 使能保障 (2026-11-12 上板实测新增)
#
# 现象: COE 第 5 字 0x009=0x17 (数字上电 D2 + BBPLL 使能 D0) 在芯片上未能落地,
#       读回 0x10 (出厂默认) -> BBPLL 不锁 (0x05E bit7=0) -> ENSM 卡 SLEEP ->
#       LVDS DATA_CLK 不出 -> MMCM 不锁 -> 校准/PRBS 全流程死。
#       同批次 0x2A6/0x2A8/0x2AB/0x2AC 均正常, 仅此字受影响, 疑与软复位后
#       POR 窗口有关, 统一在本函数里补写一次并校验锁定状态。
# 返回: 1 = BBPLL 已锁
#------------------------------------------------------------------------------
proc ad9361_ensure_clk {{tries 5}} {
    set v [ad9361_rd 0x009]
    if {($v & 0x03) != 0x03} {
        puts "\[spi\] 0x009 clock/BBPLL not enabled (read 0x[format %02X $v]), rewrite 0x17"
        ad9361_wr 0x009 0x17
        after 20
        set v [ad9361_rd 0x009]
        puts "\[spi\] 0x009 after rewrite = 0x[format %02X $v]"
    }
    for {set i 0} {$i < $tries} {incr i} {
        set e [ad9361_rd 0x05E]
        if {($e & 0x80)} {
            puts "\[spi\] BBPLL locked (0x05E=0x[format %02X $e])"
            return 1
        }
        after 100
    }
    puts "\[spi\] WARN: BBPLL not locked (0x05E=0x[format %02X $e])"
    return 0
}

#------------------------------------------------------------------------------
# ENSM 推进到数据态 (2026-11-12 上板实测新增, 关键)
#
# 现象: 0x017 恒读 0x05, Rx 数据口一个跳变都没有, PRBS 恒 OOS, err 恒 0。
# 依据 UG-570 Table 13: 0=SLEEP 1-4=CAL 5=ALERT1 6=Tx1 7=TxFLUSH
#                       8=Rx1 9=RxFLUSH 10=FDD1 11=FDDFLUSH
#       -> 0x05 = ALERT1 = "合成器已开, 信号链未使能", 数据口不可能有输出。
# 依据 UG-671 0x015:
#       D1 = Rx Synth Ready Mask, D0 = Tx Synth Ready Mask
#       为 0 时 ENSM 必须等对应 RF VCO 校准成功才允许推进; 本板 VCO 校准未完成,
#       于是永远停在 ALERT1。
#       实测: 只置 Rx mask(0x86) 仍卡 0x05; 两个 mask 都置(0x87 或 0x07) 才进 0x0A。
# 推进手段: COE 的 0x014 = 0x2B 已含 D5(Force Tx On), 在 FDD 模式下 D5 即
#       "推到 FDD1", 无需额外改写; 此处仅显式保证 D5 置位。
# 返回: 1 = 已进入 6/8/10 任一数据态
#------------------------------------------------------------------------------
proc ad9361_ensm_fdd {{tries 8}} {
    set v15 [ad9361_rd 0x015]
    set n15 [expr {$v15 | 0x03}]
    if {$n15 != $v15} {
        ad9361_wr 0x015 $n15
        puts "\[spi\] 0x015 add Synth Ready Mask: 0x[format %02X $v15] -> 0x[format %02X $n15]"
    }
    after 10
    set st -1
    # 实测: 仅保证 D5=1 无效 —— 必须真正执行一次 "清 D5 -> 置 D5" 的写动作,
    #       状态机才会从 ALERT1 走 flush 再进 FDD1 (同值重写不触发)
    #       偶发一次踢不动, 最多重踢 3 次
    for {set kick 0} {$kick < 3} {incr kick} {
        set v14 [ad9361_rd 0x014]
        ad9361_wr 0x014 [expr {$v14 & ~0x20 & 0xFF}]
        after 30
        set v14 [ad9361_rd 0x014]
        ad9361_wr 0x014 [expr {$v14 | 0x20}]
        after 40
        for {set i 0} {$i < $tries} {incr i} {
            after 120
            set s  [ad9361_rd 0x017]
            set st [expr {$s & 0x0F}]
            if {$st == 6 || $st == 8 || $st == 10} {
                puts "\[spi\] ENSM enters state=$st (0x017=0x[format %02X $s]) data port should be active (kick [expr {$kick+1}])"
                return 1
            }
        }
    }
    puts "\[spi\] WARN: ENSM stuck at state=$st (expect 6/8/10), no data port output"
    return 0
}

#------------------------------------------------------------------------------
# Rx 帧极性对齐 (2026-11-12 上板实测新增, 关键)
#
# 依据 UG-570 Figure 79 (1R1T, DDR, FDD, LVDS):
#   每个 DATA_CLK 传 R_I[11:6] + R_Q[11:6]; 下一个 DATA_CLK 传 R_I[5:0] + R_Q[5:0]
#   -> 帧内 "高 6 位在前, 低 6 位在后"
# PHY 采用 "首半字 = 低 6bit" 拼装, 顺序相反 -> 12bit 字的两半错位,
# 实测表现为: 两个半字各自都是完美的 1bit/样本滑动窗口, 但拼接处
# (I[n+1][6] vs I[n][5]) 只有 ~50%, 度-17 递推 ~12%, PRBS 永不锁定。
#
# 修正: 0x011 D2 = Invert Rx Frame, 半字顺序翻转。
# 实测效果: 接缝 100.0%, 递推 100.00%, 校验器 status 0x14 (lock=1, oos=0)。
#
# 注: 该位是易失寄存器, 掉电丢失 —— 量产 COE 应直接生成 0x011 = 0x04;
#     本工程为了不重编译 bit, 统一在脚本层写入。
#------------------------------------------------------------------------------
proc ad9361_rx_frame_align {{invert 1}} {
    set v [ad9361_rd 0x011]
    if {$invert} {
        if {($v & 0x04) == 0} {
            ad9361_wr 0x011 [expr {$v | 0x04}]
            after 20
            puts "\[spi\] Rx frame invert (0x011): 0x[format %02X $v] -> 0x[format %02X [ad9361_rd 0x011]] halfword order fixed"
        }
    } else {
        if {($v & 0x04) != 0} {
            ad9361_wr 0x011 [expr {$v & ~0x04 & 0xFF}]
            after 20
            puts "\[spi\] Rx frame invert clear (0x011): 0x[format %02X $v] -> 0x[format %02X [ad9361_rd 0x011]] (for TX loopback)"
        }
    }
    return 1
}

#------------------------------------------------------------------------------
# 数字回环通道对齐 (2026-11-12 上板实测定位)
#
# 现象: TR 片 COE(1T2A) 只把 0x002 配成 0x92 (Tx2 使能), 0x003 仍是 0x56 (Rx1)。
#       0x3F5[D0]=1 打开数字回环后, Rx 数据口输出恒 0xFFF (ILA 零跳变),
#       而校验器在常量全 1 输入下会伪锁 -> 整张 0x007 矩阵"256 点全 PASS"。
# 根因: 数字回环要求 Tx 与 Rx 处于**同一通道**; 跨通道时回环数据回不到 Rx 数据口。
#       实测 (ILA 看 ch1_adc_i 跳变数):
#         0x92+0x56 (Tx2+Rx1 跨通道) -> 恒 0xFFF, 死
#         0x52+0x56 (Tx1+Rx1 同通道) -> 2447 个不同值, 通
#         0x92+0x96 (Tx2+Rx2 同通道) -> 2337 个不同值, 通
# 取法: T  片 0x52+0x56 (与 COE 一致, 天然同通道)
#       TR 片 0x92+0x96 (保留产品真实发射通道 Tx2, 借用未使用的 Rx2 闭合回环)
# 注: 0x006/0x007 是**数据口级**延迟, 与通道无关, 故借用 Rx2 不影响校准结果;
#     量产 COE 不改 (保持 Tx2+Rx1), 本对齐只在校准脚本里临时生效。
#------------------------------------------------------------------------------
proc ad9361_loopback_channels {{chip ""}} {
    if {$chip eq ""} { set chip $::AD9361_CHIP }
    if {$chip eq "T"} {
        set v002 0x52 ; set v003 0x56
    } else {
        set v002 0x92 ; set v003 0x96
    }
    set o002 [ad9361_rd 0x002]
    set o003 [ad9361_rd 0x003]
    if {$o002 != $v002} { ad9361_wr 0x002 $v002 ; after 20 }
    if {$o003 != $v003} { ad9361_wr 0x003 $v003 ; after 20 }
    puts [format "\[lb\] %s loopback channel align: 0x002 0x%02X->0x%02X  0x003 0x%02X->0x%02X  (Tx/Rx must be same channel)" \
          $chip $o002 [ad9361_rd 0x002] $o003 [ad9361_rd 0x003]]
    return [list $o002 $o003]
}

#------------------------------------------------------------------------------
# 扫描点快速设置: 写 delay 寄存器 + 保持计数器清零(两次 VIO 事务/点)
#------------------------------------------------------------------------------
proc scan_point_setup {reg_addr reg_val} {
    set w [expr {0x800000 | (($reg_addr & 0x3FF) << 8) | ($reg_val & 0xFF)}]
    tune_set_multi [list [cp vio_spi_wdata] [format %06X $w] \
                         [cp vio_spi_wdata_valid] 1 \
                         [cp tune_chk_clr] 1]
    after 2
    tune_set_multi [list [cp vio_spi_wdata_valid] 0 \
                         [cp tune_chk_clr] 0]
    after 2
    return
}
