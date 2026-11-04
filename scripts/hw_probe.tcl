#==============================================================================
# hw_probe.tcl —— 探测 batch 模式下可用的硬件管理命令
# @author Collus Wang, WorkBuddy-GLM   @date 2026-11-03
#==============================================================================
puts "VERSION: [version -short]"
puts "hw cmds: [lsort [info commands *hw*]]"
puts "target cmds: [lsort [info commands *hw_target*]]"
puts "---"
puts "open_hw_manager : [llength [info commands open_hw_manager]]"
puts "open_hw         : [llength [info commands open_hw]]"
puts "connect_hw_server : [llength [info commands connect_hw_server]]"
puts "---"
# 尝试直接连接 (老式流程不经过 open_hw_manager)
if {[llength [info commands connect_hw_server]]} {
    if {[catch { connect_hw_server } em]} {
        puts "connect_hw_server FAIL: $em"
    } else {
        puts "connect_hw_server OK"
        if {[catch { open_hw_target } em2]} {
            puts "open_hw_target FAIL: $em2"
        } else {
            puts "open_hw_target OK"
            puts "targets: [get_hw_targets]"
            puts "devices: [get_hw_devices]"
        }
    }
}
exit 0
