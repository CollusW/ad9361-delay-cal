#==============================================================================
# selfcheck.tcl —— 换产品后的上电自检 (正式扫描前的强制前置)
#
# C1 JTAG 设备唯一
# C2 探针隔离: 写 magic 到 TR, 再从 T 读, 必须读不到 magic
# C3 两片 BBPLL 锁定 (0x05E[7]=1)
# C4 两片 ENSM 能进 FDD1 (state=10)
# C5 两片 RX 口有真实数据 (BIST 开 + 回环关, ILA 看 adc_i 不同值数)
#
# 用法: vivado -mode batch -source scripts/selfcheck.tcl -tclargs <产品编号>
#
# @author      Collus Wang, WorkBuddy-均衡
# @date        2026-11-12
#==============================================================================

set script_dir [file dirname [file normalize [info script]]]
set proj_dir   [file normalize [file join $script_dir ..]]
source [file join $script_dir ad9361_spi.tcl]

set rep_dir [file join $proj_dir reports]
file mkdir $rep_dir
set STAMP [clock format [clock seconds] -format %Y%m%d_%H%M%S]
set SN "UNKNOWN"
if {[info exists argv]} {
    if {[llength $argv] >= 1} { set SN [lindex $argv 0] }
}
set LOGF [file join $rep_dir "selfcheck_${SN}_${STAMP}.log"]
set LOG [open $LOGF w]
set FAILS 0

proc L {s} {
    global LOG
    puts $s
    puts $LOG $s
    flush $LOG
}

proc chk {name cond detail} {
    global FAILS
    if {$cond} {
        L "\[ck\] PASS  $name  ($detail)"
    } else {
        L "\[ck\] FAIL  $name  ($detail)"
        incr FAILS
    }
}

# adc_i 列不同值计数: 返回 uniq 值数, 失败返回 -1
proc csv_uniq {path colpat} {
    if {![file exists $path]} { return -1 }
    set fp [open $path r]
    set hdr [gets $fp]
    set cols [split $hdr ,]
    set ci -1
    set k 0
    foreach h $cols {
        if {[string match $colpat $h]} { set ci $k }
        incr k
    }
    if {$ci < 0} { close $fp; return -1 }
    set seen [dict create]
    while {[gets $fp line] >= 0} {
        set f [split $line ,]
        if {$ci < [llength $f]} {
            dict set seen [lindex $f $ci] 1
        }
    }
    close $fp
    return [dict size $seen]
}

# 抓一次 ILA 到 CSV, 返回 csv 路径或空串
proc grab_ila {chip} {
    global rep_dir STAMP
    set out ""
    foreach il [get_hw_ilas -quiet] {
        set probes [get_hw_probes -quiet -of_objects $il]
        set has_adc 0
        foreach p $probes {
            set nm [get_property NAME $p]
            if {[string match *adc_i* $nm]} { set has_adc 1 }
        }
        if {$has_adc == 0} { continue }
        set csv [file join $rep_dir "sc_${chip}_${STAMP}.csv"]
        if {[catch {
            run_hw_ila $il
            after 400
            write_hw_ila_data -force -csv_file $csv [upload_hw_ila_data $il]
        } em]} {
            L "\[sc\] $chip ILA [get_property NAME $il] 读取异常: $em"
            continue
        }
        set out $csv
        L "\[sc\] $chip ILA [get_property NAME $il] -> [file tail $csv]"
    }
    return $out
}

set RET [catch {

    load_features labtools
    catch { open_hw }
    connect_hw_server
    catch { set_property PARAM.FREQ 5000000 [get_hw_targets] }
    open_hw_target

    set DEV [get_hw_devices -quiet xc7k325t*]
    if {[llength $DEV] != 1} {
        error "JTAG 设备数不等于 1"
    }
    L "\[sc\] JTAG: [get_property PART $DEV]  SN=$SN"

    set BIT ""
    set TMAX 0
    foreach f [glob -nocomplain [file join $proj_dir cal_top.runs impl_* cal_top.bit]] {
        set t [file mtime $f]
        if {$t > $TMAX} {
            set TMAX $t
            set BIT $f
        }
    }
    if {$BIT eq ""} { error "未找到 cal_top.bit" }
    set LTX [file rootname $BIT].ltx
    if {![file exists $LTX]} { set LTX [file join $proj_dir cal_top.ltx] }
    L "\[sc\] bit=[file tail $BIT] 时间=[clock format $TMAX -format {%Y-%m-%d %H:%M}]"
    set_property PROGRAM.FILE $BIT $DEV
    set_property PROBES.FILE $LTX $DEV
    program_hw_devices $DEV
    after 3000
    for {set i 0} {$i < 5} {incr i} {
        if {![catch { refresh_hw_device $DEV }]} { break }
        after 2000
    }
    after 3000

    # C2 探针隔离
    ad9361_set_chip TR
    ad9361_spi_takeover
    ad9361_wr 0x021 0x5A
    ad9361_wr 0x3DF 0xC3
    ad9361_set_chip T
    set r21 [ad9361_rd 0x021]
    set r3d [ad9361_rd 0x3DF]
    set det [format "写 TR 0x021=0x5A/0x3DF=0xC3, 读 T 得 0x%02X/0x%02X" $r21 $r3d]
    if {$r21 == 0x5A} { set det "$det  (撞 magic, 探针串扰)" }
    chk "C2 探针隔离" [expr {$r21 != 0x5A && $r3d != 0xC3}] $det
    ad9361_set_chip TR
    ad9361_wr 0x021 0x0A
    ad9361_wr 0x3DF 0x01

    # C3 / C4
    foreach chip {T TR} {
        ad9361_set_chip $chip
        ad9361_ensure_clk
        set v5e [ad9361_rd 0x05E]
        set d3 [format "0x05E=0x%02X" $v5e]
        chk "C3 $chip BBPLL" [expr {($v5e & 0x80) != 0}] $d3

        tune_set_multi [list [cp vio_rtx_ctrl] 1 [cp vio_rx_en] 1 [cp vio_tx_en] 0]
        after 50
        set ok4 [ad9361_ensm_fdd]
        set st [expr {[ad9361_rd 0x017] & 0x0F}]
        chk "C4 $chip ENSM" $ok4 "state=$st (期望 10)"
        tune_set_multi [list [cp vio_rtx_ctrl] 1 [cp vio_rx_en] 0 [cp vio_tx_en] 0]
        after 20
    }

    # C5 RX 口真实数据 (BIST 单音, 回环关)
    foreach chip {T TR} {
        ad9361_set_chip $chip
        ad9361_ensure_clk
        tune_set_multi [list [cp vio_rtx_ctrl] 1 [cp vio_rx_en] 1 [cp vio_tx_en] 0]
        after 50
        ad9361_ensm_fdd
        ad9361_rx_frame_align
        ad9361_wr 0x3F5 0x00
        ad9361_wr 0x3F4 0x09
        after 300
        set csv [grab_ila $chip]
        set uq -1
        if {$csv ne ""} { set uq [csv_uniq $csv *adc_i*] }
        chk "C5 $chip RX口" [expr {$uq > 4}] "adc_i 不同值=$uq (BIST 单音应为16档)"
        ad9361_wr 0x3F4 0x00
        tune_set_multi [list [cp vio_rtx_ctrl] 1 [cp vio_rx_en] 0 [cp vio_tx_en] 0]
        after 20
    }

    L "\[sc\] ===== 自检完成: FAIL=$FAILS ====="

} em]

close $LOG

if {$RET != 0} {
    puts "SELFCHECK_ERROR: $em"
    exit 1
}
if {$FAILS != 0} {
    puts "SELFCHECK_RESULT=FAIL($FAILS)"
    exit 2
}
puts "SELFCHECK_RESULT=PASS"
exit 0
