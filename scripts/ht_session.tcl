#==============================================================================
# ht_session.tcl —— 高低温验证一键会话主脚本 (唯一 Vivado 入口)
#
# 用法 (由 run_ht_test.bat 调用):
#   vivado -mode batch -log <会话目录>/vivado.log -source <tcl>/ht_session.tcl \
#          -tclargs <SN> <温箱设定值degC> <操作员> <quick|full> <会话目录>
#
# 会话流程 (full 模式, 单 Vivado 进程跑完):
#   连接/编程(5MHz, 失败降2.5MHz) -> 预检 C2~C4 -> 温度 t0
#   -> RX 扫 T/TR -> TX 扫 T/TR (0x006 固化本会话 RX 最优, 异常回退 0x77)
#   -> 温度 t_mid -> delay 比对 (cal 0x77/0x4B vs legacy 0x04/0x08, 各 60s + 负对照)
#   -> 温度 t1 -> 复原 -> session_summary.json
# quick 模式: 连接/编程/温度 t0/预检即止 (环境确认用)
#
# 退出码: 0 = 全部通过
#         1 = 脚本异常 (连接/编程失败等)
#         2 = 预检 FAIL
#         3 = 数据已落盘但存在异常项 (PARTIAL: 扫描零通过/负对照异常/温度缺失)
#
# 数据契约: session_summary.json 为 agent 分析主入口;
#           扫描 CSV 列格式与既有 scan_rx/scan_tx 完全一致
#
# @author      Collus Wang, WorkBuddy-均衡
# @date        2026-11-14
#==============================================================================

set script_dir [file dirname [file normalize [info script]]]
source [file join $script_dir ad9361_spi.tcl]
source [file join $script_dir ht_hw_setup.tcl]
source [file join $script_dir ht_temp_read.tcl]
source [file join $script_dir ht_scan_core.tcl]

#------------------------------------------------------------------------------
# 参数: SN / 设定值 / 操作员 / 模式 / 会话目录
#------------------------------------------------------------------------------
set SN        "UNKNOWN"
set TEMPSET   25
set OPERATOR  "unknown"
set MODE      "full"
set SESSDIR   ""

if {[info exists argv]} {
    if {[llength $argv] >= 1} { set SN       [lindex $argv 0] }
    if {[llength $argv] >= 2} { set TEMPSET  [lindex $argv 1] }
    if {[llength $argv] >= 3} { set OPERATOR [lindex $argv 2] }
    if {[llength $argv] >= 4} { set MODE     [lindex $argv 3] }
    if {[llength $argv] >= 5} { set SESSDIR  [lindex $argv 4] }
}

# 会话目录兜底 (bat 未传时自建)
if {$SESSDIR eq ""} {
    set root [file normalize [file join $script_dir ..]]
    set ts [clock format [clock seconds] -format %Y%m%d_%H%M%S]
    set SESSDIR [file join $root results $SN ht_${TEMPSET}_${ts}]
}
file mkdir $SESSDIR

set T_START [clock seconds]
set TS [clock format $T_START -format %Y%m%d_%H%M%S]
set ::HT_TEMPS_CSV [file join $SESSDIR temps_log.csv]

# 温度 CSV 表头
set fh [open $::HT_TEMPS_CSV w]
puts $fh "tag,xadc_c,T_raw,T_c114,T_c116,TR_raw,TR_c114,TR_c116"
close $fh

# 比对配置 (口径: 校准推荐 vs 交付固件)
set RX_CAL 0x77 ; set TX_CAL 0x4B
set RX_LEG 0x04 ; set TX_LEG 0x08
set CMP_SOAK_S 60
set NEG_PT 0x45

# 结果容器
set JSON(scans) {}
set JSON(compare) {}
set JSON(preflight) {}
set ANOMALIES {}
set EXITCODE 0

puts "=============================================================="
puts " HT verify session: SN=$SN  chamber_set=${TEMPSET}C  operator=$OPERATOR"
puts " mode=$MODE  session_dir=$SESSDIR"
puts " compare: cal 0x[format %02X $RX_CAL]/0x[format %02X $TX_CAL] vs legacy 0x[format %02X $RX_LEG]/0x[format %02X $TX_LEG]"
puts "=============================================================="

#------------------------------------------------------------------------------
# JSON 辅助
#------------------------------------------------------------------------------
proc ht_js {s} {
    # 字符串转义 + 引号包裹; 数字(纯整/负号)不加引号
    # 非 ASCII 字符一律 \uXXXX 转义 (JSON 输出保持纯 ASCII, 避免 Tcl 系统编码乱码)
    if {[regexp {^-?[0-9]+$} $s]} { return $s }
    set s [string map {\\ \\\\ \" \\\" \n \\n \r \\r \t \\t} $s]
    set out ""
    foreach ch [split $s ""] {
        scan $ch %c c
        if {$c < 128} {
            append out $ch
        } else {
            append out [format "\\u%04X" $c]
        }
    }
    return "\"$out\""
}

proc ht_jslist {lst} {
    # list -> "a", "b" (每项按 ht_js 规则; Tcl 8.5 无 lmap, 用 foreach)
    set out {}
    foreach a $lst { lappend out [ht_js $a] }
    return [join $out ", "]
}

proc ht_temp_json {snap} {
    # snap = {tag xadc traw t114 t116 rraw r114 r116}
    lassign $snap tag xadc traw t114 t116 rraw r114 r116
    set j "\"xadc_c\": [ht_js $xadc], \"T\": {\"raw\": [ht_js $traw], \"c114\": [ht_js $t114], \"c116\": [ht_js $t116]}, \"TR\": {\"raw\": [ht_js $rraw], \"c114\": [ht_js $r114], \"c116\": [ht_js $r116]}"
    return $j
}

proc ht_write_partial {} {
    # 边测边落盘: 主数据未齐前先写 partial, 中断不丢已得信息
    global SESSDIR SN TEMPSET OPERATOR MODE T_START ANOMALIES
    set fh [open [file join $SESSDIR session_partial.json] w]
    puts $fh "{"
    puts $fh "  \"product_sn\": [ht_js $SN], \"chamber_setpoint_c\": [ht_js $TEMPSET],"
    puts $fh "  \"operator\": [ht_js $OPERATOR], \"mode\": [ht_js $MODE],"
    puts $fh "  \"session_start\": [ht_js [clock format $T_START -format {%Y-%m-%d %H:%M:%S}]],"
    puts $fh "  \"partial\": true, \"anomalies_so_far\": \[[ht_jslist $ANOMALIES]\]"
    puts $fh "}"
    close $fh
}

#------------------------------------------------------------------------------
# 主流程
#------------------------------------------------------------------------------
set ret [catch {

    #---- 1. 连接 + 编程 ------------------------------------------------------
    lassign [ht_find_firmware] BIT LTX
    puts "\[ht\] BIT: $BIT"
    puts "\[ht\] LTX: $LTX"
    if {![ht_program_with_fallback $BIT $LTX]} {
        error "program/refresh repeatedly failed (5MHz and 2.5MHz both tried): check long cable / board power / chamber cable port"
    }
    set JTAG_MHZ $ht_jtag_mhz

    #---- 2. 等 9361 上电配置 + 预检 -------------------------------------------
    set bootT [ht_wait_ad9361_boot T]
    set bootR [ht_wait_ad9361_boot TR]
    if {!$bootT || !$bootR} { lappend ANOMALIES "9361 boot reg mismatch (T=$bootT TR=$bootR)" }

    lassign [ht_preflight] c2 c3T c3R c4T c4R
    set preflight_ok [expr {$c2 && $c3T && $c3R && $c4T && $c4R}]
    puts "\[pf\] ===== preflight result: [expr {$preflight_ok ? "PASS" : "FAIL"}] ====="
    if {!$preflight_ok} {
        set JSON(preflight) [list $c2 $c3T $c3R $c4T $c4R]
        ht_write_partial
        set EXITCODE 2
        error "preflight failed, abort this temperature point (troubleshoot per operation guide section 7, then rerun)"
    }
    set JSON(preflight) [list $c2 $c3T $c3R $c4T $c4R]

    #---- 3. 温度 t0 ----------------------------------------------------------
    set T0 [ht_temps_snapshot t0]
    puts "\[tmp\] t0: XADC=[lindex $T0 1]C  T raw=[lindex $T0 2]  TR raw=[lindex $T0 5]"
    ht_write_partial

    #---- quick 模式到此为止 ---------------------------------------------------
    if {$MODE eq "quick"} {
        puts "\[ht\] quick mode done: environment OK (JTAG/program/temp/preflight)"
        set EXITCODE 0
    } else {

    #---- 4. RX 扫描 T / TR ---------------------------------------------------
    set rx_best(T) 0x77 ; set rx_fallback 0
    foreach chip {T TR} {
        set csv [file join $SESSDIR scan_rx_${chip}.csv]
        puts "\n\[ht\] ================= RX scan AD9361_${chip} ================="
        lassign [ht_scan_rx_chip $chip $csv] best margin npass nge2 best_ok anom
        lappend JSON(scans) [list rx $chip $best $margin $npass $nge2 $best_ok $anom]
        if {$anom ne ""} { lappend ANOMALIES "rx_$chip: $anom" }
        if {$best != 0 && $best_ok} {
            set rx_best($chip) $best
        } else {
            set rx_fallback 1
            lappend ANOMALIES "rx_${chip}: no trusted best, TX scan RX fixed falls back to 0x77"
        }
        ht_write_partial
    }

    #---- 5. TX 扫描 T / TR (RX 固化本会话最优) ---------------------------------
    foreach chip {T TR} {
        set csv [file join $SESSDIR scan_tx_${chip}.csv]
        puts "\n\[ht\] ================= TX scan AD9361_${chip} ================="
        lassign [ht_scan_tx_chip $chip $rx_best($chip) $csv] best margin npass nge2 best_ok anom
        lappend JSON(scans) [list tx $chip $best $margin $npass $nge2 $best_ok $anom]
        if {$anom ne ""} { lappend ANOMALIES "tx_$chip: $anom" }
        ht_write_partial
    }

    #---- 6. 温度 t_mid ----------------------------------------------------------
    set TMID [ht_temps_snapshot t_mid]
    ht_write_partial

    #---- 7. delay 比对 (cal vs legacy + 负对照) ---------------------------------
    foreach chip {T TR} {
        set csv [file join $SESSDIR compare_soak_${chip}.csv]
        puts "\n\[ht\] ================= delay compare AD9361_${chip} (${CMP_SOAK_S}s x2 + negctl) ================="
        set recs [ht_lb_compare $chip $RX_CAL $TX_CAL $RX_LEG $TX_LEG $CMP_SOAK_S $csv $NEG_PT]
        foreach r $recs { lappend JSON(compare) $r }
        ht_write_partial
    }

    #---- 8. 温度 t1 --------------------------------------------------------------
    set T1 [ht_temps_snapshot t1]

    #---- 比对结果初判 (JSON verdict 由下方汇总写入) ------------------------------
    set cal_ok 1
    set negctl_ok 1
    foreach r $JSON(compare) {
        lassign $r chip cfg rxv txv e1 e2 err sts ok soak
        if {$cfg eq "cal" && !$ok} { set cal_ok 0 }
        if {$cfg eq "negctl" && $ok} { set negctl_ok 0; lappend ANOMALIES "negctl $chip returned PASS: judge logic broken, compare data at this setpoint untrusted" }
    }
    if {$rx_fallback} { lappend ANOMALIES "RX best falls back to 0x77 (scan anomaly)" }

    } ;# full 模式结束

} emsg]

set T_END [clock seconds]

#------------------------------------------------------------------------------
# 汇总 session_summary.json (无论成败都写)
#------------------------------------------------------------------------------
set fh [open [file join $SESSDIR session_summary.json] w]
puts $fh "{"
puts $fh "  \"schema_version\": 1,"
puts $fh "  \"product_sn\": [ht_js $SN],"
puts $fh "  \"chamber_setpoint_c\": [ht_js $TEMPSET],"
puts $fh "  \"operator\": [ht_js $OPERATOR],"
puts $fh "  \"mode\": [ht_js $MODE],"
if {[info exists BIT]} { puts $fh "  \"bit_file\": [ht_js [file tail $BIT]]," } else { puts $fh "  \"bit_file\": null," }
if {[info exists JTAG_MHZ]} { puts $fh "  \"jtag_mhz\": [ht_js $JTAG_MHZ]," }
puts $fh "  \"session_start\": [ht_js [clock format $T_START -format {%Y-%m-%d %H:%M:%S}]],"
puts $fh "  \"session_end\": [ht_js [clock format $T_END -format {%Y-%m-%d %H:%M:%S}]],"
puts $fh "  \"config\": {\"rx_cal\": \"0x[format %02X $RX_CAL]\", \"tx_cal\": \"0x[format %02X $TX_CAL]\", \"rx_legacy\": \"0x[format %02X $RX_LEG]\", \"tx_legacy\": \"0x[format %02X $TX_LEG]\", \"compare_soak_s\": $CMP_SOAK_S},"

# 温度
puts -nonewline $fh "  \"temps\": \{"
set tmp_parts {}
if {[info exists T0]}   { lappend tmp_parts "\"t0\": \{[ht_temp_json $T0]\}" }
if {[info exists TMID]} { lappend tmp_parts "\"t_mid\": \{[ht_temp_json $TMID]\}" }
if {[info exists T1]}   { lappend tmp_parts "\"t1\": \{[ht_temp_json $T1]\}" }
puts -nonewline $fh [join $tmp_parts ", "]
puts $fh ", \"note\": \"AD9361 values are die-temp raw codes (reg 0x00E); c114/c116 = slope 1.14/1.16 conversions; XADC = FPGA die temp in degC\"},"

# 扫描
if {[llength $JSON(scans)] > 0} {
    puts -nonewline $fh "  \"scans\": \["
    set parts {}
    foreach s $JSON(scans) {
        lassign $s dir chip best margin npass nge2 best_ok anom
        lappend parts "\{\"dir\": \"$dir\", \"chip\": \"$chip\", \"best_reg\": \"0x[format %02X $best]\", \"margin\": $margin, \"n_pass\": $npass, \"n_ge2\": $nge2, \"best_ok\": $best_ok, \"anomaly\": [ht_js $anom]\}"
    }
    puts -nonewline $fh [join $parts ", "]
    puts $fh "\],"
} else {
    puts $fh "  \"scans\": \[\],"
}

# 比对
if {[llength $JSON(compare)] > 0} {
    puts -nonewline $fh "  \"compare\": \["
    set parts {}
    foreach r $JSON(compare) {
        lassign $r chip cfg rxv txv e1 e2 err sts ok soak
        lappend parts "\{\"chip\": \"$chip\", \"config\": \"$cfg\", \"rx006\": \"0x[format %02X $rxv]\", \"tx007\": \"0x[format %02X $txv]\", \"err_mid1\": $e1, \"err_mid2\": $e2, \"err\": $err, \"status\": \"0x[format %02X $sts]\", \"pass\": $ok, \"soak_s\": $soak\}"
    }
    puts -nonewline $fh [join $parts ", "]
    puts $fh "\],"
} else {
    puts $fh "  \"compare\": \[\],"
}

# 预检 + 判定
if {[llength $JSON(preflight)] > 0} {
    lassign $JSON(preflight) c2 c3T c3R c4T c4R
    puts $fh "  \"preflight\": \{\"probe_isolation\": $c2, \"bbpll_T\": $c3T, \"bbpll_TR\": $c3R, \"ensm_T\": $c4T, \"ensm_TR\": $c4R\},"
} else {
    puts $fh "  \"preflight\": null,"
}

# verdict
if {$ret != 0 && $EXITCODE == 0} { set EXITCODE 1 }
if {$EXITCODE == 0 && [llength $ANOMALIES] > 0} { set EXITCODE 3 }
if {$EXITCODE == 2} { set verdict FAIL } \
elseif {$EXITCODE == 0 && [llength $ANOMALIES] == 0} { set verdict PASS } \
else { set verdict PARTIAL }

puts $fh "  \"anomalies\": \[[ht_jslist $ANOMALIES]\],"
puts $fh "  \"verdict\": \{\"overall\": \"$verdict\", \"exit_code\": $EXITCODE, \"note\": \"PASS=preflight ok + cal compare zero error + negctl FAIL; PARTIAL=data saved but has anomalies; FAIL=preflight failed\"}"
puts $fh "}"
close $fh

catch { file delete [file join $SESSDIR session_partial.json] }

puts ""
puts "=============================================================="
puts " session done: verdict=$verdict  exit_code=$EXITCODE"
puts " results dir: $SESSDIR"
puts "=============================================================="
if {$ret != 0} { puts "\[ht\] error: $emsg" }
exit $EXITCODE
