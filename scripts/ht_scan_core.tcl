#==============================================================================
# ht_scan_core.tcl —— 高低温会话: 扫描与 delay 比对核心
#
# 从 scan_rx.tcl / scan_tx.tcl / final_verify.tcl 提取的可复用 proc
# (原脚本保留不动, 开发机独立使用不受影响):
#   ht_chk_rx / ht_chk_tx     通过判据 (TX 含 o_static 抗伪锁位)
#   ht_scan_rx_chip           单片 RX 0x006 全矩阵扫描 + CSV + BFS 余量
#   ht_scan_tx_chip           单片 TX 0x007 全矩阵扫描 (数字回环, RX 固化)
#   ht_lb_setup / teardown    数字回环搭建与复原
#   ht_lb_compare             cal(0x77/0x4B) vs legacy(0x04/0x08) 比对 + 负对照
#
# 依赖: ad9361_spi.tcl 已 source; 设备已 program+refresh
#       调用前先 ad9361_set_chip <chip>
#
# @author      Collus Wang, WorkBuddy-均衡
# @date        2026-11-14
#==============================================================================

set HT_SETTLE_MS 2      ;# BIST/PRBS 帧重锁定裕量(ms)

#------------------------------------------------------------------------------
# 通过判据 (与 scan_rx / scan_tx 完全一致)
#   RX: err=0 && lock(bit4) && !oos(bit6)
#   TX: 再加 !static(bit0) —— 常量输入伪锁防护, 不能省
#------------------------------------------------------------------------------
proc ht_chk_rx {err sts} {
    expr {$err == 0 && ($sts & 0x10) != 0 && ($sts & 0x40) == 0}
}

proc ht_chk_tx {err sts} {
    expr {$err == 0 && ($sts & 0x10) != 0 && ($sts & 0x40) == 0 && ($sts & 0x01) == 0}
}

#------------------------------------------------------------------------------
# 16x16 全矩阵粗扫 (通用, reg = 0x006 或 0x007)
# 参数: reg       延迟寄存器地址
#       chk       判据 proc 名 (ht_chk_rx / ht_chk_tx)
#       dwell_ms  每点驻留
#       Mname     调用方数组名 (upvar, 写入 err,sts,pass 三组)
# 返回: 无 (矩阵数据在调用方数组)
#------------------------------------------------------------------------------
proc ht_scan_matrix {reg chk dwell_ms Mname} {
    upvar 1 $Mname M
    puts "\[scan\] start 16x16 matrix scan (reg 0x006/0x007=$reg, ${dwell_ms}ms per point) ..."
    for {set c 0} {$c < 16} {incr c} {
        for {set d 0} {$d < 16} {incr d} {
            set rv [expr {($c << 4) | $d}]
            scan_point_setup $reg $rv
            after [expr {$dwell_ms + $::HT_SETTLE_MS}]
            array set st [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
            set M(err,$c,$d) $st([cp tune_err_sum])
            set M(sts,$c,$d) $st([cp tune_status])
            set M(pass,$c,$d) [$chk $st([cp tune_err_sum]) $st([cp tune_status])]
        }
        puts -nonewline [format "\r\[scan\] CLK=%X/15" $c]
        flush stdout
    }
    puts ""
}

#------------------------------------------------------------------------------
# 矩阵控制台打印
#------------------------------------------------------------------------------
proc ht_matrix_print {chip dir Mname} {
    upvar 1 $Mname M
    puts ""
    puts "=========== AD9361_${chip} ${dir} delay matrix (o=PASS .=FAIL) ==========="
    puts "        0  1  2  3  4  5  6  7  8  9  a  b  c  d  e  f"
    for {set c 0} {$c < 16} {incr c} {
        set line [format "CLK %X : " $c]
        for {set d 0} {$d < 16} {incr d} {
            append line [expr {$M(pass,$c,$d) ? " o " : " . "}]
        }
        puts $line
    }
    puts "===================================================================="
}

#------------------------------------------------------------------------------
# 矩阵 CSV 导出 (列格式与现有 scan_rx/scan_tx CSV 完全一致, 兼容 csv2scanjson.py)
#------------------------------------------------------------------------------
proc ht_matrix_csv {path reg_name Mname} {
    upvar 1 $Mname M
    set fh [open $path w]
    puts $fh "clk_dly,dat_dly,${reg_name},err_cnt,status,pass"
    for {set c 0} {$c < 16} {incr c} {
        for {set d 0} {$d < 16} {incr d} {
            puts $fh [format "%d,%d,0x%02X,%d,0x%02X,%d" $c $d \
                          [expr {($c<<4)|$d}] $M(err,$c,$d) $M(sts,$c,$d) \
                          [expr {$M(pass,$c,$d) ? 1 : 0}]]
        }
    }
    close $fh
    puts "\[scan\] CSV: $path"
}

#------------------------------------------------------------------------------
# BFS 余量评估 (与 scan_rx/scan_tx 同算法): 返回按余量降序的 {margin c d} 列表
#------------------------------------------------------------------------------
proc ht_bfs_margin {Mname} {
    upvar 1 $Mname M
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
    return [lsort -integer -decreasing -index 0 $cand]
}

#------------------------------------------------------------------------------
# 单片 RX 扫描 (0x006, BIST 注入 PRBS)
# 前置: 已 ad9361_set_chip; 设备已连接编程
# 返回: {best margin n_pass n_ge2 best_ok anomaly}
#   best=0x..; best_ok=最优点 10s soak 复验是否零误码; anomaly=异常描述或 ""
# CSV 由调用方传路径
#------------------------------------------------------------------------------
proc ht_scan_rx_chip {chip csv_path {dwell_ms 100}} {
    ad9361_set_chip $chip
    ad9361_spi_takeover
    if {![ad9361_ensure_clk]} { return [list 0 0 0 0 0 "BBPLL unlocked"] }

    # 引脚接管: 复活 Rx 数据口 (rx_en=1, tx_en=0)
    tune_set_multi [list [cp vio_rtx_ctrl] 1 [cp vio_rx_en] 1 [cp vio_tx_en] 0]
    after 50
    if {![ad9361_ensm_fdd]} { return [list 0 0 0 0 0 "ENSM not in data state"] }
    ad9361_rx_frame_align

    # BIST PRBS + 计数
    ad9361_wr 0x3F4 0x09
    tune_set [cp tune_chk_en] 1

    # sanity: COE 现值或候选点至少一个锁定 (链路活性)
    set anomaly ""
    set sanity_ok 0
    foreach cand {0x08 0x04 0x40 0x44 0x4A 0x94 0x73 0xB3 0xC9 0xDA 0x77} {
        scan_point_setup 0x006 $cand
        after 500
        array set st [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
        if {[ht_chk_rx $st([cp tune_err_sum]) $st([cp tune_status])]} { set sanity_ok 1; break }
    }
    if {!$sanity_ok} {
        # 全不锁定: 仍是有效数据, 完整落盘零通过矩阵后由调用方标记
        set anomaly "sanity: no candidate locked (link activity uncertain, scan archived anyway)"
        puts "\[scan\] WARN: $anomaly"
    }

    # 16x16 矩阵
    ht_scan_matrix 0x006 ht_chk_rx $dwell_ms M
    ht_matrix_print $chip RX M
    ht_matrix_csv $csv_path reg_0x006 M

    set cand [ht_bfs_margin M]
    set n_pass 0
    foreach item $cand { incr n_pass }
    set n_ge2 0
    foreach item $cand { if {[lindex $item 0] >= 2} { incr n_ge2 } }

    set best -1 ; set best_margin 0 ; set best_ok 0
    if {[llength $cand] == 0} {
        set anomaly "$anomaly zero pass points in matrix (valid data: window may have drifted out at this temp)"
        set best 0
    } else {
        # 取最高余量点做 10s 复验 (HT 会话以存档为主, 不做长 soak)
        lassign [lindex $cand 0] m c d
        set best [expr {($c << 4) | $d}]
        set best_margin $m
        puts "\[scan\] best-point recheck: 0x006=0x[format %02X $best] (margin=$m) 10s ..."
        scan_point_setup 0x006 $best
        after 10000
        array set st [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
        set best_ok [ht_chk_rx $st([cp tune_err_sum]) $st([cp tune_status])]
        puts "\[scan\] recheck result: err=$st([cp tune_err_sum]) status=0x[format %02X $st([cp tune_status])] -> [expr {$best_ok ? "PASS" : "FAIL"}]"
    }

    # 复原 (BIST 关, 计数关, 引脚释放; 0x006 由会话层统一管理)
    catch { ad9361_wr 0x3F4 0x00 }
    catch { tune_set [cp tune_chk_en] 0 }
    catch { tune_set_multi [list [cp vio_rx_en] 0 [cp vio_tx_en] 0 [cp vio_rtx_ctrl] 0] }

    return [list $best $best_margin $n_pass $n_ge2 $best_ok [string trim $anomaly]]
}

#------------------------------------------------------------------------------
# 单片 TX 扫描 (0x007, 数字回环, 0x006 固化 rx_fixed)
# 返回: {best margin n_pass n_ge2 best_ok anomaly}
#------------------------------------------------------------------------------
proc ht_scan_tx_chip {chip rx_fixed csv_path {dwell_ms 100}} {
    ad9361_set_chip $chip
    ad9361_spi_takeover

    # 回环搭建
    set svs [ht_lb_setup $chip]
    if {[llength $svs] == 0} { return [list 0 0 0 0 0 "loopback setup failed"] }
    # RX 固化 + BIST 关
    ad9361_wr 0x006 $rx_fixed
    ad9361_wr 0x3F4 0x00

    # sanity
    set anomaly ""
    set sanity_ok 0
    foreach cand {0x08 0x04 0x40 0x44 0x4A 0x4B 0x94 0x73 0xB3 0xC9 0xDA} {
        scan_point_setup 0x007 $cand
        after 500
        array set st [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
        if {[ht_chk_tx $st([cp tune_err_sum]) $st([cp tune_status])]} { set sanity_ok 1; break }
    }
    if {!$sanity_ok} {
        set anomaly "sanity: no candidate locked (loopback activity uncertain, scan archived anyway)"
        puts "\[scan\] WARN: $anomaly"
    }

    # 16x16 矩阵
    ht_scan_matrix 0x007 ht_chk_tx $dwell_ms M
    ht_matrix_print $chip TX M
    ht_matrix_csv $csv_path reg_0x007 M

    set cand [ht_bfs_margin M]
    set n_pass 0
    foreach item $cand { incr n_pass }
    set n_ge2 0
    foreach item $cand { if {[lindex $item 0] >= 2} { incr n_ge2 } }

    set best -1 ; set best_margin 0 ; set best_ok 0
    if {[llength $cand] == 0} {
        set anomaly "$anomaly zero pass points in matrix (valid data: window may have drifted out at this temp)"
        set best 0
    } else {
        lassign [lindex $cand 0] m c d
        set best [expr {($c << 4) | $d}]
        set best_margin $m
        puts "\[scan\] best-point recheck: 0x007=0x[format %02X $best] (margin=$m) 10s ..."
        scan_point_setup 0x007 $best
        after 10000
        array set st [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
        set best_ok [ht_chk_tx $st([cp tune_err_sum]) $st([cp tune_status])]
        puts "\[scan\] recheck result: err=$st([cp tune_err_sum]) status=0x[format %02X $st([cp tune_status])] -> [expr {$best_ok ? "PASS" : "FAIL"}]"
    }

    # 复原
    ht_lb_teardown $chip $svs
    catch { ad9361_wr 0x006 0x08 }

    return [list $best $best_margin $n_pass $n_ge2 $best_ok [string trim $anomaly]]
}

#------------------------------------------------------------------------------
# 数字回环搭建 (取自 scan_tx.tcl L171~217 + final_verify.tcl 流程)
# 前置: 已 ad9361_set_chip
# 返回: 复原信息 list {orig_002 orig_003 orig_lb orig_012}; 失败返回空 list
#   搭建内容: 通道对齐 -> ensure_clk -> 双口引脚 -> ENSM FDD -> 帧对齐
#             -> 0x012 Full Port -> tx_type=04 (PRBS) -> 0x3F5 D0=1 -> 计数开
#------------------------------------------------------------------------------
proc ht_lb_setup {chip} {
    # 通道对齐 (数字回环要求 Tx/Rx 同通道; ad9361_loopback_channels 自动取)
    lassign [ad9361_loopback_channels] orig_002 orig_003
    set orig_012 [ad9361_rd 0x012]
    set orig_lb  [ad9361_rd 0x3F5]

    if {![ad9361_ensure_clk]} { return {} }
    tune_set_multi [list [cp vio_rtx_ctrl] 1 [cp vio_rx_en] 1 [cp vio_tx_en] 1]
    after 50
    if {![ad9361_ensm_fdd]} { return {} }
    ad9361_rx_frame_align
    # 0x012 D1 = Full Port (BIST FAQ: Rx 走一口 / Tx 走另一口 的前置)
    ad9361_wr 0x012 [expr {$orig_012 | 0x02}]
    after 20
    # TX 数据源切 PRBS
    tune_set [cp vio_tx_type] 04
    after 100
    # 数字回环开 (保留原值其他位)
    ad9361_wr 0x3F5 [expr {$orig_lb | 0x01}]
    # 计数开
    tune_set [cp tune_chk_en] 1
    puts [format "\[lb\] %s loopback ready: 0x3F5=0x%02X 0x012=0x%02X ENSM=0x%02X" \
              $chip [ad9361_rd 0x3F5] [ad9361_rd 0x012] [ad9361_rd 0x017]]
    return [list $orig_002 $orig_003 $orig_lb $orig_012]
}

#------------------------------------------------------------------------------
# 数字回环复原 (restore 全部, 与 final_verify 复原一致)
#------------------------------------------------------------------------------
proc ht_lb_teardown {chip svs} {
    if {[llength $svs] < 4} { return }
    lassign $svs orig_002 orig_003 orig_lb orig_012
    catch { ad9361_wr 0x3F5  $orig_lb }
    catch { ad9361_wr 0x002  $orig_002 }
    catch { ad9361_wr 0x003  $orig_003 }
    catch { ad9361_wr 0x012  $orig_012 }
    catch { ad9361_wr 0x006  0x08 }
    catch { ad9361_wr 0x007  0x08 }
    catch { tune_set [cp vio_tx_type] 00 }
    catch { tune_set [cp tune_chk_en] 0 }
    catch { tune_set_multi [list [cp vio_rx_en] 0 [cp vio_tx_en] 0 [cp vio_rtx_ctrl] 0] }
    catch { ad9361_spi_release }
    puts "\[lb\] ${chip} loopback restored"
}

#------------------------------------------------------------------------------
# delay 配置比对: cal (rx/tx) vs legacy (rx/tx) + 界外负对照
# 每配置: 写 0x006+0x007 -> settle 1s -> soak_s (1/3 与 2/3 处读中间值)
# -> 终值判 ht_chk_tx. 中间值用于观察误码是否累积性
# 返回: records list, 每条 {chip config rx tx err_mid1 err_mid2 err status sts pass}
#       末条为负对照 {chip negctl ...}, 期望 pass=0 (界外必须 FAIL, 否则判别力存疑)
#------------------------------------------------------------------------------
proc ht_lb_compare {chip rx_cal tx_cal rx_leg tx_leg soak_s csv_path {neg_pt 0x45}} {
    ad9361_set_chip $chip
    ad9361_spi_takeover
    set svs [ht_lb_setup $chip]
    if {[llength $svs] == 0} {
        return [list [list $chip setup_fail 0 0 -1 -1 -1 -1 0 0]]
    }
    ad9361_wr 0x3F4 0x00

    set records {}
    set fh [open $csv_path w]
    puts $fh "chip,config,rx006,tx007,err_mid1,err_mid2,err,status,pass,soak_s"

    foreach cfg [list [list cal   $rx_cal $tx_cal   "cal"] \
                      [list legacy $rx_leg $tx_leg "legacy"]] {
        lassign $cfg name rxv txv label
        # 显式写两寄存器 + 清计数 (scan_point_setup 只清计数, 寄存器单独写)
        ad9361_wr 0x006 $rxv
        scan_point_setup 0x007 $txv
        after 1000
        set t0 [clock seconds]
        set emid1 -1 ; set emid2 -1
        while {1} {
            set el [expr {[clock seconds] - $t0}]
            if {$el >= $soak_s} { break }
            if {$emid1 < 0 && $el >= $soak_s/3} {
                array set s [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
                set emid1 $s([cp tune_err_sum])
            }
            if {$emid2 < 0 && $el >= 2*$soak_s/3} {
                array set s [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
                set emid2 $s([cp tune_err_sum])
            }
            after 1000
        }
        array set s [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
        set ok [ht_chk_tx $s([cp tune_err_sum]) $s([cp tune_status])]
        set rec [list $chip $label $rxv $txv $emid1 $emid2 \
                     $s([cp tune_err_sum]) $s([cp tune_status]) $ok $soak_s]
        lappend records $rec
        puts [format "\[cmp\] %s %-6s 0x006=0x%02X 0x007=0x%02X: mid err %d/%d final err=%-6d status=0x%02X -> %s" \
                  $chip $label $rxv $txv $emid1 $emid2 \
                  $s([cp tune_err_sum]) $s([cp tune_status]) \
                  [expr {$ok ? "PASS" : "FAIL"}]]
        puts $fh [format "%s,%s,0x%02X,0x%02X,%d,%d,%d,0x%02X,%d,%d" \
                     $chip $label $rxv $txv $emid1 $emid2 \
                     $s([cp tune_err_sum]) $s([cp tune_status]) $ok $soak_s]
    }

    #---- 界外负对照 (10s): 必须 FAIL, 否则该温度点比对数据不可信 --------------
    ad9361_wr 0x006 $rx_cal
    scan_point_setup 0x007 $neg_pt
    after 10000
    array set s [tune_get_multi [list [cp tune_err_sum] [cp tune_status]]]
    set ok [ht_chk_tx $s([cp tune_err_sum]) $s([cp tune_status])]
    lappend records [list $chip negctl $rx_cal $neg_pt -1 -1 \
                         $s([cp tune_err_sum]) $s([cp tune_status]) $ok 10]
    puts [format "\[cmp\] %s negctl 0x007=0x%02X: err=%-6d status=0x%02X -> %s (expect FAIL)" \
              $chip $neg_pt $s([cp tune_err_sum]) $s([cp tune_status]) \
              [expr {$ok ? "PASS(checker broken!)" : "FAIL"}]]
    puts $fh [format "%s,negctl,0x%02X,0x%02X,%d,%d,%d,0x%02X,%d,%d" \
                 $chip $rx_cal $neg_pt -1 -1 \
                 $s([cp tune_err_sum]) $s([cp tune_status]) $ok 10]
    close $fh

    ht_lb_teardown $chip $svs
    return $records
}
