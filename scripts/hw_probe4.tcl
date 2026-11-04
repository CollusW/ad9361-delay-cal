#==============================================================================
# hw_probe4.tcl —— 完整链路验证: load_features + open_hw + JTAG 链
# @author Collus Wang, WorkBuddy-GLM   @date 2026-11-03
#==============================================================================
load_features labtools
if {[llength [info commands open_hw]]} {
    catch { open_hw }
}
connect_hw_server
open_hw_target
puts "targets: [get_hw_targets]"
puts "devices: [get_hw_devices]"
foreach d [get_hw_devices] {
    puts "device [get_property NAME $d] : part=[get_property PART $d]"
}
exit 0
