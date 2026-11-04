#==============================================================================
# hw_probe2.tcl —— 深挖 hw 特性加载方式
# @author Collus Wang, WorkBuddy-GLM   @date 2026-11-03
#==============================================================================
puts "VERSION: [version -short]"
puts "hw   : [lsort [info commands *hw*]]"
puts "lab  : [lsort [info commands *lab*]]"
puts "rdi  : [lsort [info commands ::rdi::*]]"
puts "feat : [lsort [info commands *feature*]]"
foreach c {open_hw_manager open_hw open_hw_target connect_hw_server} {
    puts "$c : [llength [info commands $c]]"
}
# 尝试显式加载特性 (若存在此类命令)
foreach fc [info commands *load*feature*] {
    puts "try: $fc"
    if {[catch {$fc hw} em]} { puts "  -> $em" } else { puts "  -> OK" }
    puts "  hw now: [lsort [info commands *hw*]]"
}
exit 0
