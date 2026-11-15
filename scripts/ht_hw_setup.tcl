#==============================================================================
# ht_hw_setup.tcl —— 高低温会话: 硬件连接 / 编程 / 预检
#
#   ht_find_firmware        定位 bit+ltx (包内 firmware\ 优先, 工程目录回退)
#   ht_open_target          连 hw_server -> 设 JTAG 频率 -> open target -> 设备唯一
#   ht_program_device       program + 3s 等待 + refresh 重试 (长缆经验)
#   ht_program_retry_low    5 MHz 失败自动降 2.5 MHz 重试 (温箱长缆余量)
#   ht_wait_ad9361_boot     等 9361 上电配置完成 (0x006 读回 COE 现值 0x08)
#   ht_preflight            预检 C2~C4 (探针隔离/双片 BBPLL/双片 ENSM)
#
# 依赖: ad9361_spi.tcl 已 source
# 产出全局: ht_dev (设备句柄), ht_jtag_mhz (实际使用频率)
#
# @author      Collus Wang, WorkBuddy-均衡
# @date        2026-11-14
#==============================================================================

#------------------------------------------------------------------------------
# 定位 bit / ltx
#   优先: 包内布局 <root>\firmware\cal_top.bit (root = 脚本目录上级)
#   回退: 工程布局 <root>\cal_top.runs\impl_*\cal_top.bit (取最新 mtime)
# 返回: {bit ltx}; 找不到抛 error
#------------------------------------------------------------------------------
proc ht_find_firmware {} {
    set script_dir [file dirname [file normalize [info script]]]
    set root [file normalize [file join $script_dir ..]]

    set bit ""
    set cand [file join $root firmware cal_top.bit]
    if {[file exists $cand]} {
        set bit $cand
    } else {
        set tmax 0
        foreach f [glob -nocomplain [file join $root cal_top.runs impl_* cal_top.bit]] {
            set t [file mtime $f]
            if {$t > $tmax} { set tmax $t; set bit $f }
        }
    }
    if {$bit eq ""} { error "cal_top.bit not found (run build on dev machine first, or check firmware dir in package)" }

    set ltx [file rootname $bit].ltx
    if {![file exists $ltx]} {
        foreach f [glob -nocomplain [file join $root firmware cal_top.ltx] \
                              [file join $root cal_top.ltx]] {
            if {[file exists $f]} { set ltx $f; break }
        }
    }
    if {![file exists $ltx]} { error "cal_top.ltx not found (must pair with bit)" }
    return [list $bit $ltx]
}

#------------------------------------------------------------------------------
# 连接 hw_server + 打开 target (freq_mhz: 5 或 2.5)
# 返回: 设备对象; 全局 ht_dev / ht_jtag_mhz / ht_target 已设
#------------------------------------------------------------------------------
proc ht_open_target {{freq_mhz 5}} {
    global ht_dev ht_target ht_jtag_mhz

    load_features labtools
    catch { open_hw }
    connect_hw_server

    # 等目标出现 (板上电可能比软件晚, 最多 60s)
    set found 0
    for {set i 0} {$i < 30} {incr i} {
        if {[llength [get_hw_targets -quiet]] > 0} { set found 1; break }
        if {$i == 0} { puts "\[hw\] waiting for JTAG target (up to 60s, is board powered?) ..." }
        after 2000
    }
    if {!$found} { error "no JTAG target within 60s: check board power / JTAG cable (chamber port) / JTAG adapter" }

    catch { set_property PARAM.FREQ [expr {int($freq_mhz * 1000000)}] [get_hw_targets] }
    open_hw_target
    set ht_target [get_hw_targets]
    set ht_dev    [get_hw_devices -quiet xc7k325t*]
    set ht_jtag_mhz $freq_mhz
    if {[llength $ht_dev] != 1} {
        error "JTAG anomaly: [llength $ht_dev] xc7k325t found (expect 1)"
    }
    puts "\[hw\] connected [get_property PART $ht_dev] @ JTAG ${freq_mhz} MHz"
    return $ht_dev
}

#------------------------------------------------------------------------------
# 编程 + 等 PL/9361/MMCM 就绪 + refresh (重试 5 次)
# 返回: 1 成功 / 0 失败
#------------------------------------------------------------------------------
proc ht_program_device {dev bit ltx} {
    set_property PROGRAM.FILE $bit $dev
    set_property PROBES.FILE $ltx $dev
    puts "\[hw\] programming FPGA: [file tail $bit]"
    program_hw_devices $dev
    # 关键: 等 PL 启动 + COE 配 9361 + MMCM 锁定再 refresh (314 长缆经验)
    puts "\[hw\] wait PL/9361/MMCM ready (3s) ..."
    after 3000
    set ok 0
    for {set i 0} {$i < 5} {incr i} {
        if {![catch { refresh_hw_device $dev } em]} { set ok 1; break }
        puts "\[hw\] refresh failed (attempt [expr {$i+1}]): $em"
        after 2000
    }
    return $ok
}

#------------------------------------------------------------------------------
# 编程总入口: 5 MHz 尝试; refresh 反复失败则降 2.5 MHz 重来一次
# 返回: 1 成功 / 0 失败
#------------------------------------------------------------------------------
proc ht_program_with_fallback {bit ltx} {
    global ht_dev ht_jtag_mhz

    foreach freq {5 2.5} {
        if {$freq != 5} {
            puts "\[hw\] 5 MHz unstable, retry at ${freq} MHz (close and reopen target) ..."
            catch { close_hw_target }
            catch { disconnect_hw_server }
        }
        ht_open_target $freq
        if {[ht_program_device $ht_dev $bit $ltx]} {
            set ht_jtag_mhz $freq
            return 1
        }
    }
    return 0
}

#------------------------------------------------------------------------------
# 等 AD9361 上电配置完成 (0x006 读回 COE 现值 0x08, 最多 12s)
# 返回: 1 / 0
#------------------------------------------------------------------------------
proc ht_wait_ad9361_boot {chip} {
    ad9361_set_chip $chip
    ad9361_spi_takeover
    set ok 0
    set v -1
    for {set i 0} {$i < 24} {incr i} {
        set v [ad9361_rd 0x006]
        if {$v == 0x08} { set ok 1; break }
        after 500
    }
    if {$ok} {
        puts "\[hw\] $chip 0x006 reads 0x08 (COE consistent, SPI control loop OK)"
    } else {
        puts "\[hw\] $chip 0x006 abnormal read 0x[format %02X $v] (SPI channel or config error)"
    }
    return $ok
}

#------------------------------------------------------------------------------
# 预检 C2~C4 (C1 设备唯一已在连接时校验)
#   C2 探针隔离: 写 magic 到 TR, 从 T 读, 必须读不到
#   C3 双片 BBPLL 锁定
#   C4 双片 ENSM 进数据态
# 返回: {c2_ok c3_T c3_TR c4_T c4_TR} (全 1 = 预检通过)
#------------------------------------------------------------------------------
proc ht_preflight {} {
    # C2
    ad9361_set_chip TR
    ad9361_wr 0x021 0x5A
    ad9361_wr 0x3DF 0xC3
    ad9361_set_chip T
    set r21 [ad9361_rd 0x021]
    set r3d [ad9361_rd 0x3DF]
    set c2 [expr {$r21 != 0x5A && $r3d != 0xC3}]
    puts [format "\[pf\] C2 probe isolation: T reads 0x%02X/0x%02X -> %s" $r21 $r3d \
              [expr {$c2 ? "PASS" : "FAIL (probe crosstalk!)"}]]
    ad9361_set_chip TR
    catch { ad9361_wr 0x021 0x0A }
    catch { ad9361_wr 0x3DF 0x01 }

    # C3 / C4
    set c3T 1 ; set c3R 1 ; set c4T 1 ; set c4R 1
    foreach chip {T TR} {
        ad9361_set_chip $chip
        ad9361_ensure_clk
        set v5e [ad9361_rd 0x05E]
        set c3 [expr {($v5e & 0x80) != 0}]
        puts [format "\[pf\] C3 %s BBPLL: 0x05E=0x%02X -> %s" $chip $v5e \
                  [expr {$c3 ? "PASS" : "FAIL"}]]
        if {$chip eq "T"} { set c3T $c3 } else { set c3R $c3 }

        tune_set_multi [list [cp vio_rtx_ctrl] 1 [cp vio_rx_en] 1 [cp vio_tx_en] 0]
        after 50
        set ok4 [ad9361_ensm_fdd]
        set st [expr {[ad9361_rd 0x017] & 0x0F}]
        puts [format "\[pf\] C4 %s ENSM: state=%d -> %s" $chip $st \
                  [expr {$ok4 ? "PASS" : "FAIL"}]]
        if {$chip eq "T"} { set c4T $ok4 } else { set c4R $ok4 }
        tune_set_multi [list [cp vio_rtx_ctrl] 1 [cp vio_rx_en] 0 [cp vio_tx_en] 0]
        after 20
    }
    return [list $c2 $c3T $c3R $c4T $c4R]
}
