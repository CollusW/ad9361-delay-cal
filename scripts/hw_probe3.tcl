#==============================================================================
# hw_probe3.tcl —— load_features labtools 后验证 JTAG 链
# @author Collus Wang, WorkBuddy-GLM   @date 2026-11-03
#==============================================================================
load_features labtools
puts "hw cmds: [lsort [info commands *hw*]]"
open_hw_manager
connect_hw_server
open_hw_target
puts "targets: [get_hw_targets]"
puts "devices: [get_hw_devices]"
foreach d [get_hw_devices] {
    puts "device [get_property NAME $d] : part=[get_property PART $d]"
}
exit 0
