#==============================================================================
# tone_capture.tcl —— AD9361 单音 IQ 采集 (指定 delay 点, ILA 真实数据, 简化版)
#
# 用法:
#   vivado -mode batch -source scripts/tone_capture.tcl -tclargs <delay1> [delay2 ...]
#     delayN : 0x006 寄存器值, 十六进制 (如 94 33, 可带 0x 前缀)
#              默认 94 33 (好点/坏点各一)
#
# 前提: 板卡已上电, JTAG 已连接 (bit 取最新 mtime)
# 流程: 连接 -> 编程 -> 等9361配置 -> SPI/引脚接管 -> BIST单音(0x5B) ->
#       逐点设 delay -> ILA 抓 1024 点 IQ (活性守护) -> 复原
# 产物: reports/tone_cap_<时间戳>/cap_0xXX.csv + scan_meta.txt
# 后处理: run_tone_test.bat 一键, 或 matlab -batch "tone_plot"
#
# 坏点选择依据: 0x73 实测在 PRBS 通带内 (2601005/2601007 均 PASS),
#               真坏带为 (DATA-CLK)mod16=0~6, 0x33 (差值0) 三份扫描全 FAIL
#
# @author Collus Wang, WorkBuddy-GLM-5.3   @date 2026-11-04
#==============================================================================

set script_dir [file dirname [file normalize [info script]]]
set proj_dir   [file normalize [file join $script_dir ..]]
source [file join $script_dir ad9361_spi.tcl]

#------------------------------------------------------------------------------
# 参数: delay 点列表
#------------------------------------------------------------------------------
set REG_DELAY 0x006
set REG_BIST  0x3F4
set BIST_TONE 0x5B      ;# Control Point=10(Rx), Tone, Enable; Fs/16=3.125MHz@50MSPS, 幅度FS/2
set BIST_OFF  0x00
set SETTLE_MS 100

set DELAYS {}
if {[info exists argv] && [llength $argv] >= 1} {
    foreach a $argv { lappend DELAYS $a }
} else {
    set DELAYS {94 33}
}
# 统一成整数 (接受 0x 前缀); 注: Vivado 2019.1 Tcl 8.5 无 lmap, 用 foreach
set dlyList {}
foreach a $DELAYS {
    if {[regexp {^0[xX]} $a]} { lappend dlyList [expr $a] } else { lappend dlyList [expr 0x$a] }
}
set dlyHex {}
foreach v $dlyList { lappend dlyHex [format 0x%02X $v] }
puts "=================================================================="
puts " AD9361 单音 IQ 采集: delay 点 = [join $dlyHex { }]"
puts "=================================================================="

#------------------------------------------------------------------------------
# 定位 bit / ltx (取最新 mtime)
#------------------------------------------------------------------------------
set bit ""
set tmax 0
foreach f [glob -nocomplain [file join $proj_dir AD9361_CFG.runs impl_* AD9361_CFG.bit]] {
    set t [file mtime $f]
    if {$t > $tmax} { set tmax $t; set bit $f }
}
if {$bit eq ""} { error "找不到 bit, 请先运行 build_tune.tcl" }
set ltx [file rootname $bit].ltx
if {![file exists $ltx]} { set ltx [file join $proj_dir AD9361_CFG.ltx] }
puts "\[cap\] BIT: $bit"
puts "\[cap\] LTX: $ltx"

#------------------------------------------------------------------------------
# 输出目录
#------------------------------------------------------------------------------
set ts [clock format [clock seconds] -format %Y%m%d_%H%M%S]
set outdir [file join $proj_dir reports tone_cap_${ts}]
file mkdir $outdir

#------------------------------------------------------------------------------
# 复原过程 (异常退出也尽力执行)
#------------------------------------------------------------------------------
set ORIG_006 0x40
proc restore_all {} {
    global REG_BIST BIST_OFF REG_DELAY ORIG_006
    catch { ad9361_wr $REG_BIST $BIST_OFF }
    catch { ad9361_wr $REG_DELAY $ORIG_006 }
    catch { tune_set */tune_chk_en   0 }
    catch { tune_set */vio_rx_en     0 }
    catch { tune_set */vio_tx_en     0 }
    catch { tune_set */vio_rtx_ctrl  0 }
    catch { ad9361_spi_release }
}

#------------------------------------------------------------------------------
# ILA 采集: 立即触发 + 等待 + 上传 + 导出 CSV (带重试; 依据踩坑总结 E1/E2)
#------------------------------------------------------------------------------
proc ila_capture {csv_path} {
    set f ""
    for {set try 1} {$try <= 3} {incr try} {
        if {$try > 1} { puts "    ILA 第 ${try} 次尝试 ..."; after 1000 }
        if {[catch {
            set ila ""
            foreach il [get_hw_ilas -quiet] {
                if {[llength [get_hw_probes -quiet *ch1_adc_i* -of_objects $il]] > 0} { set ila $il }
            }
            if {$ila eq ""} { error "未找到含 ch1_adc_i 探针的 ILA" }
            set tp [lindex [get_hw_probes -quiet *ch1_adc_i* -of_objects $ila] 0]
            catch { set_property TRIGGER_COMPARE_VALUE eq12'hXXX $tp }
            set_property CONTROL.TRIGGER_POSITION 0 $ila
            run_hw_ila $ila
            wait_on_hw_ila $ila
            set ila_data [upload_hw_ila_data $ila]
            file delete -force $csv_path
            write_hw_ila_data -csv_file $csv_path $ila_data
        } em]} {
            puts "    ILA 采集失败(第 ${try} 次): $em"
            continue
        }
        if {[file exists $csv_path] && [file size $csv_path] > 10000} { set f $csv_path; break }
        puts "    ILA 输出文件异常"
    }
    if {$f eq ""} { error "ILA 采集反复失败: $csv_path" }
    return $f
}

#------------------------------------------------------------------------------
# CSV 活性检查: ch1_adc_i 列不同取值数 (防数据口门控/全零, PRBS 总结坑1/坑2)
#------------------------------------------------------------------------------
proc csv_liveness {csv_path} {
    set fh [open $csv_path r]
    set header [gets $fh]
    gets $fh
    set cols [split $header ","]
    set idx -1
    for {set i 0} {$i < [llength $cols]} {incr i} {
        if {[string first "ch1_adc_i" [lindex $cols $i]] >= 0} { set idx $i; break }
    }
    if {$idx < 0} { close $fh; return -code error "CSV 中未找到 ch1_adc_i 列: $header" }
    set n 0
    array set seen {}
    while {[gets $fh line] >= 0} {
        set v [string trim [lindex [split $line ","] $idx]]
        if {$v eq ""} { continue }
        if {![info exists seen($v)]} { set seen($v) 1; incr n }
        if {$n >= 64} { break }
    }
    close $fh
    return $n
}

#------------------------------------------------------------------------------
# 主流程
#------------------------------------------------------------------------------
set t_start [clock seconds]
set ret [catch {

    #---- 连接硬件 (骨架同 scan_rx.tcl, 2026-11-03 上板验证) ------------------
    load_features labtools
    catch { open_hw }
    connect_hw_server
    catch { set_property PARAM.FREQ 5000000 [get_hw_targets] }
    open_hw_target
    set DEV [get_hw_devices -quiet xc7a100t*]
    if {[llength $DEV] != 1} { error "JTAG 设备异常: 找到 [llength $DEV] 个 xc7a100t (期望 1)" }
    set_property PROGRAM.FILE $bit $DEV
    set_property PROBES.FILE $ltx $DEV
    puts "\[cap\] 编程 FPGA ..."
    program_hw_devices $DEV
    # 等 PL 启动 + COE 配置 9361 + MMCM 锁定 (调试核时钟就绪) 再 refresh
    puts "\[cap\] 等待 PL/9361/MMCM 就绪 ..."
    after 3000
    set refresh_ok 0
    for {set i 0} {$i < 5} {incr i} {
        if {![catch { refresh_hw_device $DEV } em]} { set refresh_ok 1; break }
        puts "\[cap\] refresh 失败(第 [expr {$i+1}] 次): $em"
        after 2000
    }
    if {!$refresh_ok} { error "refresh_hw_device 反复失败: 调试核时钟可能未就绪" }

    #---- 等待 9361 上电配置完成 (读 0x006 应为 COE 现值 0x40) -----------------
    puts "\[cap\] 等待 AD9361 上电配置完成 ..."
    after 3000
    ad9361_spi_takeover
    set boot_ok 0
    for {set i 0} {$i < 24} {incr i} {
        set v [ad9361_rd $REG_DELAY]
        if {$v == 0x40} { set boot_ok 1; break }
        after 500
    }
    if {!$boot_ok} { error "0x006 读回非 0x40 (得 [format 0x%02X $v]): SPI 读通道或配置异常, 停止" }
    puts "\[cap\] 0x006 读回 = [format 0x%02X $ORIG_006] (与 COE 一致, 控制环 OK)"

    #---- 引脚接管: 复活 Rx 数据口 (不接管则数据恒 0) ---------------------------
    tune_set_multi [list */vio_rtx_ctrl 1 */vio_rx_en 1 */vio_tx_en 0]
    after 200
    puts "\[cap\] 引脚接管完成 (rtx_ctrl=1 rx_en=1 tx_en=0)"

    #---- BIST 单音注入 ---------------------------------------------------------
    ad9361_wr $REG_BIST $BIST_TONE
    after 300
    puts "\[cap\] BIST 单音已注入 (0x3F4=[format 0x%02X $BIST_TONE], 3.125MHz @ 50MSPS)"

    #---- 逐点采集 ---------------------------------------------------------------
    set first 1
    foreach dv $dlyList {
        puts "\[cap\] ---- delay = [format 0x%02X $dv] ----"
        scan_point_setup $REG_DELAY $dv
        after $SETTLE_MS
        set f [ila_capture [file join $outdir [format "cap_0x%02X.csv" $dv]]]
        set live [csv_liveness $f]
        if {$live < 8} {
            error "活性检查 FAIL @0x[format %02X $dv]: ch1_adc_i 仅 ${live} 个不同取值 —— 数据口未复活或单音未注入, 停止"
        }
        puts "\[cap\] 0x[format %02X $dv] 采集完成, 活性 OK (${live}+ 个不同取值)"
        set first 0
    }

    #---- 元信息 ------------------------------------------------------------------
    set mf [open [file join $outdir scan_meta.txt] w]
    puts $mf "start_time      [clock format $t_start -format {%Y-%m-%d %H:%M:%S}]"
    puts $mf "end_time        [clock format [clock seconds] -format {%Y-%m-%d %H:%M:%S}]"
    puts $mf "bit             $bit"
    puts $mf "delays          [join $dlyHex { }]"
    puts $mf "bist_reg        0x3F4=0x[format %02X $BIST_TONE] (tone, Fs/16, FS/2)"
    puts $mf "fs_hz           50000000"
    puts $mf "tone_freq_hz    3125000"
    puts $mf "ila_depth       1024"
    puts $mf "orig_0x006      0x40"
    close $mf

} err_msg]

#------------------------------------------------------------------------------
# 复原 + 退出
#------------------------------------------------------------------------------
set ret2 [catch { restore_all } err2]
if {$ret != 0} {
    puts "\[cap\] 异常终止: $err_msg"
    if {$ret2 != 0} { puts "\[cap\] 复原亦异常(可能已断链): $err2" }
    exit 1
}
if {$ret2 != 0} { puts "\[cap\] 复原异常: $err2" }
puts "\[cap\] 已还原: 0x3F4=0(BIST 关), 0x006=0x40, 引脚释放, SPI 释放"
puts "\[cap\] 数据目录: $outdir"
puts "\[cap\] 完成, 用 matlab -batch \"tone_plot\" 或 run_tone_test.bat 出图"
exit 0
