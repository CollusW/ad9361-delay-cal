# tcl_syntax_check.tcl - 检查目标脚本括号/引号完备性 (info complete)
foreach f $argv {
    set fh [open $f r]
    set body [read $fh]
    close $fh
    if {[info complete $body]} {
        puts "OK   : [file tail $f]"
    } else {
        puts "FAIL : [file tail $f] (括号/引号不完整)"
    }
}
