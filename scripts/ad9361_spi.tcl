#==============================================================================
# ad9361_spi.tcl —— VIO 驱动的 AD9361 SPI 寄存器读写原语 (JTAG / hw_server)
#
# 依赖条件: 设备已 program + refresh_hw_device, ltx 已加载
# 复用工程现有 VIO_AD9361 调试核 (零 RTL 改动):
#   probe_out5 = vio_spi_ctrl        SPI 仲裁接管(最高优先级)
#   probe_out6 = vio_spi_wdata_valid 发帧请求(电平采样, 重复发帧为同值幂等)
#   probe_out7 = vio_spi_wdata[23:0] 完整指令字 [23]=1写/0读 [17:8]=地址 [7:0]=数据
#   probe_in0  = spi_rdata[7:0]      SPI 读回数据
#
# 说明: VIO 输出经 JTAG 更新, 每次置位/清零在 FPGA 内持续 ms 量级,
#       期间 CfgRegXBand 会重复发送同一指令字 —— 同值重写幂等, 无副作用。
#
# @author Collus Wang, WorkBuddy-GLM   @date 2026-10-30
#==============================================================================

#------------------------------------------------------------------------------
# 探针定位: 按通配模式唯一匹配, 失败即报错
#------------------------------------------------------------------------------
proc tune_probe {pat} {
    set p [get_hw_probes -quiet $pat]
    if {[llength $p] != 1} {
        error "探针定位失败: $pat 匹配 [llength $p] 个 (期望 1)。设备是否已 program+refresh?"
    }
    return $p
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
# 注意: INPUT_VALUE 返回十六进制字符串, 统一转十进制整数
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
# SPI 总线仲裁接管 (压制跳频/自检的 SPI 请求)
#------------------------------------------------------------------------------
proc ad9361_spi_takeover {} {
    tune_set */vio_spi_ctrl 1
    after 5
}

#------------------------------------------------------------------------------
# SPI 总线释放 (恢复业务仲裁)
#------------------------------------------------------------------------------
proc ad9361_spi_release {} {
    tune_set */vio_spi_ctrl 0
    after 5
}

#------------------------------------------------------------------------------
# 写 AD9361 寄存器 (24bit 指令字: bit23=1 写)
# 注意: 24bit 探针的 OUTPUT_VALUE 必须是 6 位十六进制字符串
#------------------------------------------------------------------------------
proc ad9361_wr {addr data} {
    set w [expr {0x800000 | (($addr & 0x3FF) << 8) | ($data & 0xFF)}]
    tune_set */vio_spi_wdata [format %06X $w]
    after 2
    tune_set */vio_spi_wdata_valid 1
    after 2
    tune_set */vio_spi_wdata_valid 0
    after 2
    return
}

#------------------------------------------------------------------------------
# 读 AD9361 寄存器 (bit23=0 读, 结果 8bit)
# 注意: 读期间指令字会重复发送, rdata 反复刷新为同一值, 结果稳定
#------------------------------------------------------------------------------
proc ad9361_rd {addr} {
    set w [expr {($addr & 0x3FF) << 8}]
    tune_set */vio_spi_wdata [format %06X $w]
    after 2
    tune_set */vio_spi_wdata_valid 1
    after 2
    tune_set */vio_spi_wdata_valid 0
    after 5
    return [tune_get */spi_rdata]
}

#------------------------------------------------------------------------------
# 扫描点快速设置: 写 0x006 + 保持计数器清零(两次 VIO 事务/点)
#   第一步: wdata/valid/clr 同步置位 -> 重复发同值帧, 计数器保持清零态
#   第二步: valid/clr 同步清零       -> 帧值稳定, 校验器重锁定, 计数开始
#------------------------------------------------------------------------------
proc scan_point_setup {reg_addr reg_val} {
    set w [expr {0x800000 | (($reg_addr & 0x3FF) << 8) | ($reg_val & 0xFF)}]
    tune_set_multi [list */vio_spi_wdata [format %06X $w] \
                         */vio_spi_wdata_valid 1 \
                         */tune_chk_clr 1]
    after 2
    tune_set_multi [list */vio_spi_wdata_valid 0 \
                         */tune_chk_clr 0]
    after 2
    return
}
