# imc -exec mcu_merge_report.tcl  (chay trong thu muc out/, run_xcelium.sh tu cd)
# Merge moi database cov_work/mcu/<mode> -> cov_work/mcu/all, xuat report text.
# Moi lenh report boc trong catch: ten option IMC khac nhau tung ban; bien the
# loi in "IMC_WARN" roi thu bien the ke tiep.
set scope  cov_work/mcu
set merged $scope/all
set rpt    reports
file mkdir $rpt

set runs {}
foreach d [lsort [glob -nocomplain -type d $scope/*]] {
  if {[file tail $d] ne "all"} { lappend runs $d }
}
if {[llength $runs] == 0} { puts "IMC_ERROR: khong co database trong $scope"; exit }
puts "IMC_INFO: merge [llength $runs] run: $runs"
# cac mode co top khac nhau -> union cay thiet ke
if {[catch {eval merge $runs -overwrite -initial_model union_all -out $merged} msg]} {
  puts "IMC_WARN: merge union_all loi ($msg), thu merge thuong"
  eval merge $runs -overwrite -out $merged
}
load -run $merged

proc try_report {tag variants} {
  foreach v $variants {
    if {![catch {uplevel #0 $v} msg]} { puts "IMC_INFO: $tag OK : $v"; return 1 }
    puts "IMC_WARN: $tag loi : $v -> $msg"
  }
  return 0
}

try_report summary [list \
  "report -summary -inst -metrics overall:block:expression:fsm:toggle:assertion -out $rpt/summary.txt" \
  "report_metrics -summary -out $rpt/summary.txt" \
  "report -summary -out $rpt/summary.txt" ]
try_report summary_module [list \
  "report -summary -type -metrics block:expression:fsm:toggle -out $rpt/summary_by_module.txt" \
  "report_metrics -summary -type -out $rpt/summary_by_module.txt" ]
try_report code_holes [list \
  "report -detail -metrics block:expression:fsm:toggle -uncovered -out $rpt/code_holes.txt" \
  "report_metrics -detail -metrics block:expression:fsm:toggle -uncovered -out $rpt/code_holes.txt" ]
try_report assert_detail [list \
  "report -detail -metrics assertion -all -out $rpt/assert_detail.txt" \
  "report_metrics -detail -metrics assertion -out $rpt/assert_detail.txt" ]
puts "IMC_INFO: report trong $rpt"
exit
