#==============================================================================
# ht_temp_read.tcl —— 高低温会话: 双通道温度读取
#
#   1) AD9361 AuxADC 温度传感器 (SPI 寄存器 0x00B~0x00F)
#      依据 UG-570 Table 46 配置序列 + UG-671 语义:
#        - 读温度前 0x01D[D0]=0 (禁用通用 AuxADC, 否则读数无效)
#        - 0x00C[D0] 启动转换, 不自清零, 再次测量须先清 0 再置 1
#        - 结果在 0x00E (温度字), 加 0x00B 偏移; 斜率约 1.14~1.16 LSB/degC
#        - 读的是芯片结温, 非温箱环境温度
#      全程 save/restore, 不留寄存器残留
#   2) K7 XADC 结温 (JTAG 专有通道, 免 RTL, 与 bit 内容无关)
#      2019.1 命令名用双 API 探测链 (get_hw_sysmons / get_hw_xadcs),
#      均失败则返回 "" 不阻断流程 (JSON 标记 missing)
#
# 依赖: ad9361_spi.tcl 已 source; 设备已 program+refresh; 先 ad9361_set_chip
#
# 斜率说明: UG-570 说 1.14, UG-671 说 1.16, 两文档矛盾 —— 本模块同时记录
#           两种换算值, 最终口径由数据分析阶段决定 (单点标定字段见会话 JSON)
#
# @author      Collus Wang, WorkBuddy-均衡
# @date        2026-11-14
#==============================================================================

#------------------------------------------------------------------------------
# AD9361 温度读取 (当前 ::AD9361_CHIP 片)
# 返回: {raw c114 c116}  raw=0x00E 原码; c114/c116=两种斜率换算温度(degC,1位小数)
# 异常: 抛 error (调用方 catch 并记录 anomaly)
#------------------------------------------------------------------------------
proc ad9361_read_temp {} {
    #---- 寄存器组 save -------------------------------------------------------
    foreach r {0x00B 0x00C 0x00D 0x00F 0x01D 0x035 0x036} {
        set sv($r) [ad9361_rd $r]
    }

    if {[catch {
        #---- Table 46 配置序列 (偏移清零/抽取率最小/单次模式/auxdac 量程) ------
        ad9361_wr 0x00B 0x00          ;# 温度偏移 = 0
        ad9361_wr 0x00F 0x00          ;# Decimation = 256 (最小, 转换最快)
        ad9361_wr 0x00D 0x00          ;# 单次手动模式 (关周期测量)
        ad9361_wr 0x036 0xFF          ;# AuxADC 满量程
        ad9361_wr 0x035 0x1E          ;# AuxADC 时钟分频 (Table 46 值)

        #---- 读温前置: 禁用通用 AuxADC (0x01D D0=0), 保证温度读数有效 ----------
        set v1d [ad9361_rd 0x01D]
        ad9361_wr 0x01D [expr {$v1d & ~0x01 & 0xFF}]
        after 5

        #---- 启动转换: 0x00C[D0] 先清后置 (不自清零, 重测须手动清) --------------
        set v0c [ad9361_rd 0x00C]
        ad9361_wr 0x00C [expr {$v0c & ~0x01 & 0xFF}]
        after 5
        ad9361_wr 0x00C [expr {$v0c | 0x01}]
        # 转换时间: 256 x 抽取 @ BBPLL/64 (~2.08 MHz) 约 0.12 ms, 留 100 ms 裕量
        after 100

        set raw [ad9361_rd 0x00E]
    } em]} {
        #---- 异常也要 restore ---------------------------------------------------
        foreach r {0x01D 0x035 0x036 0x00D 0x00F 0x00C 0x00B} {
            catch { ad9361_wr $r $sv($r) }
        }
        error "ad9361_read_temp failed: $em"
    }

    #---- restore (倒序写回原值) ----------------------------------------------
    foreach r {0x01D 0x035 0x036 0x00D 0x00F 0x00C 0x00B} {
        catch { ad9361_wr $r $sv($r) }
    }
    after 5

    #---- 换算: 0x00B 已写 0, 原码即无偏移温度字; 双斜率记录 --------------------
    set c114 [expr {round($raw / 1.14 * 10.0) / 10.0}]
    set c116 [expr {round($raw / 1.16 * 10.0) / 10.0}]
    return [list $raw $c114 $c116]
}

#------------------------------------------------------------------------------
# K7 XADC 结温读取 (JTAG 专有通道)
# 返回: 温度 degC (浮点字符串) 或 "" (API 均不可用, 不阻断)
#------------------------------------------------------------------------------
proc ht_xadc_temp {} {
    global ht_dev

    # 探测链 1: get_hw_sysmons (2017+ 命令名)
    set objs {}
    catch { set objs [get_hw_sysmons -quiet -of_objects $ht_dev] }
    if {[llength $objs] >= 1} {
        if {![catch { refresh_hw_sysmon [lindex $objs 0] }]} {
            if {![catch { set t [get_property TEMPERATURE [lindex $objs 0]] }]} {
                return $t
            }
        }
    }

    # 探测链 2: get_hw_xadcs (旧命令名)
    set objs {}
    catch { set objs [get_hw_xadcs -quiet -of_objects $ht_dev] }
    if {[llength $objs] >= 1} {
        if {![catch { refresh_hw_xadc [lindex $objs 0] }]} {
            if {![catch { set t [get_property TEMPERATURE [lindex $objs 0]] }]} {
                return $t
            }
        }
    }

    # 兜底: report_hw_sysmon 输出到文件再解析第一行数字
    global ht_tmp_dir
    if {![info exists ht_tmp_dir]} { set ht_tmp_dir [pwd] }
    set rep [file join $ht_tmp_dir xadc_report.log]
    if {![catch { report_hw_sysmon -log $rep } ]} {
        if {[file exists $rep]} {
            set fh [open $rep r]
            while {[gets $fh line] >= 0} {
                if {[regexp {([-0-9]+\.[0-9]+)} $line -> t]} {
                    # 只认含 temperature 字样的行
                    if {[string match -nocase *temp* $line]} { close $fh; return $t }
                }
            }
            close $fh
        }
    }
    return ""
}

#------------------------------------------------------------------------------
# 三路温度快照: XADC + 9361_T + 9361_TR
# 参数: tag  会话内标识 (t0 / t_mid / t1 ...)
# 返回: list {tag xadc_c T_raw T_c114 T_c116 TR_raw TR_c114 TR_c116}
#       任一通道失败该字段为 "" (9361 失败同时打警告)
# 同时把一行追加到 ::HT_TEMPS_CSV 指定的 CSV 文件 (已建好表头)
#------------------------------------------------------------------------------
proc ht_temps_snapshot {tag} {
    global ht_sn ht_setpoint

    #---- XADC ----------------------------------------------------------------
    set xadc ""
    catch { set xadc [ht_xadc_temp] }
    if {$xadc eq ""} { puts "\[tmp\] WARN: K7 XADC read unavailable (non-blocking, JSON marks missing)" }

    #---- 两片 AD9361 -----------------------------------------------------------
    set traw "" ; set t114 "" ; set t116 ""
    set rraw "" ; set r114 "" ; set r116 ""
    ad9361_set_chip T
    if {[catch { lassign [ad9361_read_temp] traw t114 t116 } em]} {
        puts "\[tmp\] WARN: chip T temp read failed: $em"
    }
    ad9361_set_chip TR
    if {[catch { lassign [ad9361_read_temp] rraw r114 r116 } em]} {
        puts "\[tmp\] WARN: chip TR temp read failed: $em"
    }
    ad9361_set_chip T

    #---- CSV 落盘 (冗余记录, 便于 Excel 复核) ----------------------------------
    if {[info exists ::HT_TEMPS_CSV] && $::HT_TEMPS_CSV ne ""} {
        if {![catch {
            set fh [open $::HT_TEMPS_CSV a]
            puts $fh [format "%s,%s,%s,%s,%s,%s,%s,%s" \
                          $tag $xadc $traw $t114 $t116 $rraw $r114 $r116]
            close $fh
        } em2]} { } else {
            puts "\[tmp\] WARN: temp CSV append failed: $em2"
        }
    }

    return [list $tag $xadc $traw $t114 $t116 $rraw $r114 $r116]
}
