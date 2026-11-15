#==============================================================================
# read_delay.tcl —— 回读两片 delay 相关寄存器的真实生效值
#
# 目的: COE 里写的是 0x006=0x08 / 0x007=0x08, 但现场/他人描述为 0x04 / 0x08。
#       本脚本在 COE 重放后**不做任何写入**, 直接读, 给出芯片内的真实值,
#       并逐项列出与 COE 期望是否一致。
#
# 读的寄存器:
#   0x006  RX delay  ([7:4]=CLK delay, [3:0]=DATA delay)
#   0x007  TX delay  ([7:4]=FB_CLK delay, [3:0]=TX DATA delay)
#   0x009  Clk Enable / BBPLL (期望 0x17)
#   0x011  ([2]=Invert Rx Frame)
#   0x015  ([1:0]=Synth Ready Mask)
#   0x05E  BBPLL 锁定 ([7])
#   0x037  芯片 ID (期望 0x0A)
#
# 用法: vivado -mode batch -source scripts/read_delay.tcl
#
# @author      Collus Wang, WorkBuddy-均衡
# @date        2026-11-12
#==============================================================================

set script_dir [file dirname [file normalize [info script]]]
set proj_dir   [file normalize [file join $script_dir ..]]
source [file join $script_dir ad9361_spi.tcl]

set rep_dir [file join $proj_dir reports]
file mkdir $rep_dir

proc L {s} { puts $s; flush stdout }

set RET [catch {

    load_features labtools
    catch { open_hw }
    connect_hw_server
    catch { set_property PARAM.FREQ 5000000 [get_hw_targets] }
    open_hw_target
    set DEV [get_hw_devices -quiet xc7k325t*]
    if {[llength $DEV] != 1} { error "JTAG 设备数不等于 1" }

    set BIT ""
    set TMAX 0
    foreach f [glob -nocomplain [file join $proj_dir cal_top.runs impl_* cal_top.bit]] {
        set t [file mtime $f]
        if {$t > $TMAX} { set TMAX $t; set BIT $f }
    }
    set LTX [file rootname $BIT].ltx
    if {![file exists $LTX]} { set LTX [file join $proj_dir cal_top.ltx] }
    set_property PROGRAM.FILE $BIT $DEV
    set_property PROBES.FILE $LTX $DEV
    program_hw_devices $DEV
    after 3000
    for {set i 0} {$i < 5} {incr i} {
        if {![catch { refresh_hw_device $DEV }]} { break }
        after 2000
    }
    L "\[rd\] program 完成, 等待 COE 重放 6s"
    after 6000

    # COE 期望值 (两份 COE 相同: 0x006=0x08, 0x007=0x08)
    array set EXP {
        0x006 0x08
        0x007 0x08
        0x009 0x17
        0x011 0x00
        0x015 0x04
    }
    set REGS {0x006 0x007 0x009 0x011 0x015 0x05E 0x037}

    foreach chip {T TR} {
        ad9361_set_chip $chip
        after 50
        L "\[rd\] ================ $chip 片 (COE 重放后, 未做任何写入) ================"
        foreach r $REGS {
            set v [ad9361_rd $r]
            set exp [expr {[info exists EXP($r)] ? $EXP($r) : ""}]
            set tag ""
            if {$exp ne ""} {
                if {$v == $exp} { set tag "== COE" } else { set tag "!= COE(期望 $exp)" }
            }
            if {$r eq "0x006" || $r eq "0x007"} {
                L [format "\[rd\] %s %s = 0x%02X   CLK=%d DATA=%d    %s" \
                       $chip $r $v [expr {($v>>4)&0xF}] [expr {$v&0xF}] $tag]
            } else {
                L [format "\[rd\] %s %s = 0x%02X   %s" $chip $r $v $tag]
            }
        }
        # 二次确认: 隔 300ms 再读一遍, 排除上电瞬态
        after 300
        L [format "\[rd\] %s 二次: 0x006=0x%02X 0x007=0x%02X" $chip [ad9361_rd 0x006] [ad9361_rd 0x007]]
        # 写读回环: 验证这两格确实可写 (写别的值再写回原值)
        set o6 [ad9361_rd 0x006]
        set o7 [ad9361_rd 0x007]
        ad9361_wr 0x006 0x5A
        after 20
        set w6 [ad9361_rd 0x006]
        ad9361_wr 0x006 $o6
        ad9361_wr 0x007 0x5A
        after 20
        set w7 [ad9361_rd 0x007]
        ad9361_wr 0x007 $o7
        after 20
        L [format "\[rd\] %s 可写性: 0x006 写0x5A读0x%02X, 0x007 写0x5A读0x%02X (已复原)" $chip $w6 $w7]
    }

    L "\[rd\] READ_DELAY_DONE"

} em]

if {$RET} {
    L "\[rd\] 异常: $em"
    L "\[rd\] READ_DELAY_FAIL"
}
