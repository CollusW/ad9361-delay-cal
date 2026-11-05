#==============================================================================
# tone_scan.tcl —— AD9361 单音 16x16 Delay 全矩阵自动化测试 (ILA 真实采集)
#
# 用法:
#   vivado -mode batch -source scripts/tone_scan.tcl -tclargs [settle_ms] [board_tag]
#     settle_ms : 每点 delay 设置后的稳定时间(ms), 默认 50 (单音连续, 无需重锁定)
#     board_tag : 板卡标签(仅用于目录命名, 如 314B2601007), 默认空
#
# 前提: 板卡已上电, JTAG 已连接 (bit 由 build_tune.tcl 生成, 取最新 mtime)
#
# 流程: 连接 -> 编程 -> 等9361配置 -> SPI/引脚接管 -> BIST单音(0x5B) ->
#       sanity活性检查@0x40 -> 16x16全矩阵扫描(每点ILA抓1024点IQ) -> 复原
# 产物: reports/tone_scan_<tag><时间戳>/ 下:
#         c{CLK}_d{DATA}.csv  —— 256 个 ILA 原始数据文件
#         scan_meta.txt       —— 本次扫描元信息
# 后处理: python scripts/tone_scan_analyze.py  (自动找最新扫描目录)
#
# 设计依据:
#   - 连接/编程/接管/复原骨架复自已验证的 scan_rx.tcl (2026-11-03 上板通过)
#   - ILA 采集链路复自 p2_diag2.tcl (真实抓到 3.125MHz 单音)
#   - sanity 活性检查防"数据口被门控/全零假阳性"(PRBS 总结坑1/坑2)
#
# @author Collus Wang, WorkBuddy-GLM-5.3   @date 2026-11-04
#==============================================================================

set script_dir [file dirname [file normalize [info script]]]
set proj_dir   [file normalize [file join $script_dir ..]]
source [file join $script_dir ad9361_spi.tcl]

#------------------------------------------------------------------------------
# 参数
#------------------------------------------------------------------------------
set SETTLE_MS 50
set BOARD_TAG ""
set REG_DELAY 0x006
set REG_BIST  0x3F4
set BIST_TONE 0x5B      ;# Control Point=10(Rx), Tone, Enable; freq=Fs/16(3.125MHz@50MSPS), 幅度FS/2
set BIST_OFF  0x00
if {[info exists argv] && [llength $argv] >= 1} { set SETTLE_MS [lindex $argv 0] }
if {[info exists argv] && [llength $argv] >= 2} { set BOARD_TAG [lindex $argv 1] }

puts "=================================================================="
puts " AD9361 单音 Delay 全矩阵扫描: settle=${SETTLE_MS}ms tag='$BOARD_TAG'"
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
puts "\[tone\] BIT: $bit"
puts "\[tone\] LTX: $ltx"

#------------------------------------------------------------------------------
# 输出目录
#------------------------------------------------------------------------------
set ts [clock format [clock seconds] -format %Y%m%d_%H%M%S]
set outdir [file join $proj_dir reports tone_scan_${BOARD_TAG}${ts}]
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
# ILA 采集: 立即触发 + 等待 + 上传 + 导出 CSV (带重试)
#   依据踩坑总结 E1/E2: 需先 upload 得到 hw_ila_data 对象; don't-care 条件立即触发
#------------------------------------------------------------------------------
proc ila_capture {csv_path} {
    set f ""
    for {set try 1} {$try <= 3} {incr try} {
        if {$try > 1} {
            puts "    ILA 第 ${try} 次尝试 ..."
            after 1000
        }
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
        puts "    ILA 输出文件异常 (大小 [file exists $csv_path ? 0 : 0])"
    }
    if {$f eq ""} { error "ILA 采集反复失败: $csv_path" }
    return $f
}

#------------------------------------------------------------------------------
# CSV 活性检查: ch1_adc_i 列不同取值数 (防数据口门控/全零假阳性)
#   返回不同取值个数; <8 视为数据死亡
#------------------------------------------------------------------------------
proc csv_liveness {csv_path} {
    set fh [open $csv_path r]
    set header [gets $fh]              ;# 行1: 列名
    gets $fh                            ;# 行2: Radix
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
        if {$v eq "" } { continue }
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

    #---- 连接硬件 (骨架同 scan_rx.tcl, 2026-11-03 验证) ---------------------
    load_features labtools
    catch { open_hw }
    connect_hw_server
    catch { set_property PARAM.FREQ 5000000 [get_hw_targets] }
    open_hw_target
    set DEV [get_hw_devices -quiet xc7a100t*]
    if {[llength $DEV] != 1} { error "JTAG 设备异常: 找到 [llength $DEV] 个 xc7a100t (期望 1)" }
    set_property PROGRAM.FILE $bit $DEV
    set_property PROBES.FILE $ltx $DEV
    puts "\[tone\] 编程 FPGA ..."
    program_hw_devices $DEV
    # 等 PL 启动 + COE 配置 9361 + MMCM 锁定 (调试核时钟就绪) 再 refresh
    puts "\[tone\] 等待 PL/9361/MMCM 就绪 ..."
    after 3000
    set refresh_ok 0
    for {set i 0} {$i < 5} {incr i} {
        if {![catch { refresh_hw_device $DEV } em]} { set refresh_ok 1; break }
        puts "\[tone\] refresh 失败(第 [expr {$i+1}] 次): $em"
        after 2000
    }
    if {!$refresh_ok} { error "refresh_hw_device 反复失败: 调试核时钟可能未就绪" }

    #---- 等待 9361 上电配置完成 (读 0x006 应为 COE 现值 0x40) ----------------
    puts "\[tone\] 等待 AD9361 上电配置完成 ..."
    after 3000
    ad9361_spi_takeover
    set boot_ok 0
    for {set i 0} {$i < 24} {incr i} {
        set v [ad9361_rd $REG_DELAY]
        if {$v == 0x40} { set boot_ok 1; break }
        after 500
    }
    if {!$boot_ok} { error "0x006 读回非 0x40 (得 [format 0x%02X $v]): SPI 读通道或配置异常, 停止" }
    puts "\[tone\] 0x006 读回 = [format 0x%02X $ORIG_006] (与 COE 一致, 控制环 OK)"

    #---- 引脚接管: 复活 Rx 数据口 (不接管则数据恒 0, 假阳性) ------------------
    tune_set_multi [list */vio_rtx_ctrl 1 */vio_rx_en 1 */vio_tx_en 0]
    after 200
    puts "\[tone\] 引脚接管完成 (rtx_ctrl=1 rx_en=1 tx_en=0)"

    #---- BIST 单音注入 --------------------------------------------------------
    ad9361_wr $REG_BIST $BIST_TONE
    after 300
    puts "\[tone\] BIST 单音已注入 (0x3F4=[format 0x%02X $BIST_TONE], 3.125MHz @ 50MSPS)"

    #---- sanity: @0x40 抓一次, 检查数据活性 ------------------------------------
    puts "\[tone\] sanity 检查 @0x40 ..."
    set sanity_csv [file join $outdir sanity_0x40.csv]
    ila_capture $sanity_csv
    set live [csv_liveness $sanity_csv]
    if {$live < 8} {
        error "sanity FAIL: ch1_adc_i 仅 ${live} 个不同取值 —— 数据口可能未复活或单音未注入, 停止"
    }
    puts "\[tone\] sanity PASS: ch1_adc_i 活性 OK (${live}+ 个不同取值)"

    #---- 16x16 全矩阵扫描 ------------------------------------------------------
    puts "\[tone\] 开始扫描 16x16 矩阵 (每点 ${SETTLE_MS}ms 稳定 + ILA 采集) ..."
    set npts 0
    for {set c 0} {$c < 16} {incr c} {
        set t_row [clock seconds]
        for {set d 0} {$d < 16} {incr d} {
            set reg [expr {($c << 4) | $d}]
            scan_point_setup $REG_DELAY $reg
            after $SETTLE_MS
            ila_capture [file join $outdir [format "c%X_d%X.csv" $c $d]]
            incr npts
        }
        set row_s [expr {[clock seconds] - $t_row}]
        set eta_m [expr {(15 - $c) * $row_s / 60}]
        puts "\[tone\] CLK=%X/15 行完成 (本行 ${row_s}s, 预计剩余 ~${eta_m} 分钟)" [expr $c]
    }

    #---- 元信息 ----------------------------------------------------------------
    set mf [open [file join $outdir scan_meta.txt] w]
    puts $mf "start_time      [clock format $t_start -format {%Y-%m-%d %H:%M:%S}]"
    puts $mf "end_time        [clock format [clock seconds] -format {%Y-%m-%d %H:%M:%S}]"
    puts $mf "board_tag       $BOARD_TAG"
    puts $mf "bit             $bit"
    puts $mf "settle_ms       $SETTLE_MS"
    puts $mf "bist_reg        0x3F4=0x[format %02X $BIST_TONE] (tone, Fs/16, FS/2)"
    puts $mf "fs_hz           50000000"
    puts $mf "tone_freq_hz    3125000"
    puts $mf "ila_depth       1024"
    puts $mf "points          $npts"
    puts $mf "orig_0x006      0x40"
    close $mf

} err_msg]

#------------------------------------------------------------------------------
# 复原 + 退出
#------------------------------------------------------------------------------
set ret2 [catch { restore_all } err2]
if {$ret != 0} {
    puts "\[tone\] 异常终止: $err_msg"
    if {$ret2 != 0} { puts "\[tone\] 复原亦异常(可能已断链): $err2" }
    exit 1
}
if {$ret2 != 0} { puts "\[tone\] 复原异常: $err2" }
puts "\[tone\] 已还原: 0x3F4=0(BIST 关), 0x006=0x40, 引脚释放, SPI 释放"
puts "\[tone\] 数据目录: $outdir"
puts "\[tone\] 完成, 用 python scripts/tone_scan_analyze.py 生成报告"
exit 0
