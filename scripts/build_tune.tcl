#==============================================================================
# build_tune.tcl —— 扫描工具批处理构建 (综合/实现/bitgen)
#
# !! 已废弃 (v1.2.1) !!
#   本脚本 open_project 依赖本机生成的 AD9361_CFG.xpr，而 .xpr 是构建产物、
#   按规范不入库，干净 clone 下来跑必然报「找不到工程文件」。README §8 曾写作
#   「*.xpr 由 build_tune.tcl 重建」，与实际相反，已一并更正。
#   请改用仓库根目录的 build.tcl（从 src/ + ip/*.xci 重建整个工程）。
#   保留本文件仅为记录当时的增量构建步骤，逻辑不再维护。
#
# 用法: vivado -mode batch -source scripts/build_tune.tcl
# 动作:
#   1. 打开工程, 添加 ad9361_prbs_chk.v (若未添加)
#   2. 创建/配置 vio_tune VIO IP (2 出: clr/en; 2 入: err_sum[32]/status[8])
#   3. 复位活动 synth run, 重新实现直到 bitgen
#   4. 打印 bit 与 ltx 输出路径
#
# @author Collus Wang, WorkBuddy-GLM   @date 2026-10-30
#==============================================================================

set script_dir [file dirname [file normalize [info script]]]
set proj_dir   [file normalize [file join $script_dir ..]]
set xpr        [file join $proj_dir AD9361_CFG.xpr]

if {![file exists $xpr]} { error "找不到工程文件: $xpr" }
open_project $xpr

#------------------------------------------------------------------------------
# 1. 添加 PRBS 校验器源文件
#------------------------------------------------------------------------------
set chk_src [file join $proj_dir AD9361_CFG.srcs sources_1 new AD9361 ad9361_prbs_chk.v]
if {![file exists $chk_src]} { error "找不到校验器源文件: $chk_src" }
if {[llength [get_files -quiet ad9361_prbs_chk.v]] == 0} {
    add_files $chk_src
    puts "\[build\] 已添加源文件: $chk_src"
} else {
    puts "\[build\] 源文件已在工程中"
}

#------------------------------------------------------------------------------
# 2. 创建 / 配置 vio_tune IP
#------------------------------------------------------------------------------
if {[llength [get_ips -quiet vio_tune]] == 0} {
    create_ip -name vio -vendor xilinx.com -library ip -version 3.0 -module_name vio_tune
    puts "\[build\] 已创建 vio_tune IP"
}
set_property -dict [list \
    CONFIG.C_NUM_PROBE_OUT   {2}  \
    CONFIG.C_NUM_PROBE_IN    {2}  \
    CONFIG.C_PROBE_OUT0_WIDTH {1} \
    CONFIG.C_PROBE_OUT1_WIDTH {1} \
    CONFIG.C_PROBE_IN0_WIDTH  {32} \
    CONFIG.C_PROBE_IN1_WIDTH  {8}  \
] [get_ips vio_tune]
generate_target all [get_ips vio_tune]
puts "\[build\] vio_tune IP 配置完成"

update_compile_order -fileset sources_1

#------------------------------------------------------------------------------
# 3. 重建 (自动选择编号最大的 synth_/impl_ run; 本工程为 synth_2/impl_2)
#------------------------------------------------------------------------------
set synth_run ""
set impl_run  ""
set synth_num -1
set impl_num  -1
foreach r [get_runs] {
    set n [get_property NAME $r]
    if {[regexp {^synth_(\d+)$} $n -> num] && $num > $synth_num} {
        set synth_run $n; set synth_num $num
    }
    if {[regexp {^impl_(\d+)$} $n -> num] && $num > $impl_num} {
        set impl_run $n; set impl_num $num
    }
}
if {$synth_run eq "" || $impl_run eq ""} { error "未找到 synth_/impl_ run" }
puts "\[build\] 目标 run: $synth_run / $impl_run"

reset_run $synth_run
launch_runs $impl_run -to_step write_bitstream -jobs 8
wait_on_run  $impl_run

#------------------------------------------------------------------------------
# 4. 状态检查 + 输出产物路径
#------------------------------------------------------------------------------
set r_obj    [get_runs $impl_run]
set prog     [get_property PROGRESS $r_obj]
set status   [get_property STATUS   $r_obj]
puts "\[build\] $impl_run: PROGRESS=$prog STATUS=$status"
if {$prog ne "100%"} {
    error "构建未完成: $status —— 请检查 Vivado 日志"
}

set run_dir [get_property DIRECTORY $r_obj]
set bit     [file join $run_dir AD9361_CFG.bit]
set ltx     [file join $run_dir AD9361_CFG.ltx]
if {![file exists $bit]} { error "bit 未生成: $bit" }
puts "\[build\] BIT: $bit"
puts "\[build\] LTX: $ltx"

close_project
puts "\[build\] 构建成功"
