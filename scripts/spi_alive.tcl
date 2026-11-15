#==============================================================================
# spi_alive.tcl —— SPI 链路最小探活 (换板后第一件事)
#
# 判据:
#   A1 同片回环: 写 T 的 0x021=0x5A 读回 0x5A  -> SPI 收发通路 OK
#   A2 芯片 ID : 读 0x037 应为 0x0A (AD9361)
#   A3 只读寄存器: 0x000 (SPI config) / 0x05E (BBPLL lock)
#   A4 双片隔离: 写 TR 的 0x021=0xA5, 读 T 不应等于 0xA5
#
# 用法: vivado -mode batch -source scripts/spi_alive.tcl
#
# @author      Collus Wang, WorkBuddy-均衡
# @date        2026-11-12
#==============================================================================

set script_dir [file dirname [file normalize [info script]]]
set proj_dir   [file normalize [file join $script_dir ..]]
source [file join $script_dir ad9361_spi.tcl]

set rep_dir [file join $proj_dir reports]
file mkdir $rep_dir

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
    # 给 COE 重放充分时间 (2048 条 SPI 写, 之后再留 1s 余量)
    puts "\[sa\] program 完成, 等待 COE 重放 5s"
    after 5000

    ad9361_set_chip T
    ad9361_spi_takeover
    after 50

    puts "\[sa\] ---- T 片 ----"
    set orig21 [ad9361_rd 0x021]
    puts [format "\[sa\] T 0x021 原值 = 0x%02X" $orig21]
    ad9361_wr 0x021 0x5A
    after 20
    set rd21 [ad9361_rd 0x021]
    puts [format "\[sa\] A1 同片回环: 写 0x5A 读 0x%02X  -> %s" $rd21 \
        [expr {$rd21 == 0x5A ? "PASS" : "FAIL"}]]
    ad9361_wr 0x021 $orig21

    set id [ad9361_rd 0x037]
    puts [format "\[sa\] A2 芯片 ID (0x037) = 0x%02X  -> %s" $id \
        [expr {$id == 0x0A ? "PASS (AD9361)" : "FAIL"}]]

    set v000 [ad9361_rd 0x000]
    set v05e [ad9361_rd 0x05E]
    set v009 [ad9361_rd 0x009]
    set v017 [ad9361_rd 0x017]
    puts [format "\[sa\] A3 0x000=0x%02X 0x009=0x%02X 0x017=0x%02X 0x05E=0x%02X" \
        $v000 $v009 $v017 $v05e]

    puts "\[sa\] ---- TR 片 ----"
    ad9361_set_chip TR
    set orig21b [ad9361_rd 0x021]
    puts [format "\[sa\] TR 0x021 原值 = 0x%02X" $orig21b]
    ad9361_wr 0x021 0xA5
    after 20
    set rdb [ad9361_rd 0x021]
    puts [format "\[sa\] TR 同片回环: 写 0xA5 读 0x%02X  -> %s" $rdb \
        [expr {$rdb == 0xA5 ? "PASS" : "FAIL"}]]
    ad9361_wr 0x021 $orig21b

    ad9361_set_chip T
    set rdb2 [ad9361_rd 0x021]
    puts [format "\[sa\] A4 双片隔离: TR 写 0xA5 后读 T = 0x%02X  -> %s" $rdb2 \
        [expr {$rdb2 != 0xA5 ? "PASS" : "FAIL(串扰)"}]]

    ad9361_set_chip TR
    set id2 [ad9361_rd 0x037]
    puts [format "\[sa\] TR 芯片 ID (0x037) = 0x%02X  -> %s" $id2 \
        [expr {$id2 == 0x0A ? "PASS (AD9361)" : "FAIL"}]]

} em]

if {$RET != 0} {
    puts "SPI_ALIVE_ERROR: $em"
    exit 1
}
puts "SPI_ALIVE_DONE"
exit 0
