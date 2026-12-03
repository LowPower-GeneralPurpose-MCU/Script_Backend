############################################################
## Innovus: khoi TRNG (trng_128b, khong APB / PUF) tren ASAP7 - chay mot mach
##   cd run_workspace/trng/innovus ; innovus -no_gui -files tcl/innovus.tcl
## Tham khao mcu/innovus/tcl (init_common.tcl, innovus.tcl) va Risc_V (luoi
## nguon khoi 1x khong SRAM). Moi buoc luu checkpoint trong saved/.
##
## RO TRNG (11 cell: 1 NAND2x1 + 10 INVx1, ds tu genus/outputs/ro_cells.txt):
## dontTouch + dat FIXED lien nhau tren MOT row truoc placement -> vong ngan,
## tan so on dinh giua cac lan chay, optDesign khong duoc resize / chen buffer.
############################################################

foreach dir {outputs reports verify_rpt saved logs} {
    file mkdir $dir
}
source ./tcl/innovus.globals
set init_design_uniquify 1

# Chan nap de len thiet ke dang co trong RAM (mcu run 2026-09-21: 500000 DRC)
set in_mem ""
catch {set in_mem [dbGet -e top.name]}
if {$in_mem ne "" && $in_mem ne "0x0" && $in_mem ne "0"} {
    error "Da co thiet ke '$in_mem' trong RAM - thoat Innovus roi chay lai"
}

# ==========================================================================
# BUOC 0 - Nap thiet ke
# ==========================================================================
init_design
# group_path khong duoc doc trong SDC cua constraint mode (TA-976) -> source rieng
if {[file isfile $INNOVUS_PATH_GROUPS]} { source $INNOVUS_PATH_GROUPS }
setDesignMode -process 7
setDesignMode -bottomRoutingLayer 2 -topRoutingLayer 7
setAnalysisMode -analysisType onChipVariation -cppr both
catch {setSIMode -enable_glitch_report true}

set CPUS 1
if {![catch {open "/proc/cpuinfo" r} cpu_fp]} {
    set CPUS [regexp -all -line {^processor\s*:} [read $cpu_fp]]
    close $cpu_fp
}
if {[info exists ::env(INNOVUS_CPUS)] && $::env(INNOVUS_CPUS) ne ""} {
    set CPUS $::env(INNOVUS_CPUS)
}
if {![string is integer -strict $CPUS] || $CPUS < 1} { set CPUS 1 }
if {$CPUS > 8} { set CPUS 8 }
setMultiCpuUsage -acquireLicense $CPUS -localCpu $CPUS

proc trng_pg_connect {} {
    globalNetConnect VDD -type pgpin -pin VDD -inst * -verbose
    globalNetConnect VSS -type pgpin -pin VSS -inst * -verbose
    globalNetConnect VDD -type tiehi -inst * -verbose
    globalNetConnect VSS -type tielo -inst * -verbose
}
trng_pg_connect

# Derate lib FF dien ap thap - dung chung proc voi mcu/Tempus/ECO
if {[lsearch -exact $MCU_HOLD_VIEWS view_ff] >= 0} {
    set ff_note [mcu_apply_ff_lowv_derate 1.0]
    if {$ff_note ne ""} { puts "Derate lib FF dien ap thap: $ff_note" }
}

# ---------------------------------------------------------------- RO cells
# Tra ten -> con tro bang dict (ten co the chua [] - khong dung mau dbGet).
# `dbGet top.insts` da tra con tro; `dbGet -p` ma khong co mau -> IMPTCM-113.
# `.name` co [] bi boc {} (memory innovus-dbget) -> lindex.
set inst_by_name [dict create]
foreach p [dbGet top.insts] {
    dict set inst_by_name [lindex [dbGet $p.name] 0] $p
}
set RO_PTRS {}
set fp [open $RO_LIST r]
foreach name [split [string trim [read $fp]] "\n"] {
    set name [string trim $name]
    if {$name eq ""} { continue }
    if {![dict exists $inst_by_name $name]} {
        error "Cell RO '$name' (ro_cells.txt) khong co trong netlist"
    }
    lappend RO_PTRS [dict get $inst_by_name $name]
}
close $fp
if {[llength $RO_PTRS] != $RO_TRNG_CELLS} {
    error "RO TRNG: [llength $RO_PTRS] cell, doi $RO_TRNG_CELLS"
}
foreach p $RO_PTRS {
    if {[catch {dbSet $p.dontTouch true}]} {
        set_dont_touch [get_cells [dbGet $p.name]] true
    }
}
puts "RO TRNG: dontTouch $RO_TRNG_CELLS cell"

# ==========================================================================
# BUOC 1 - Floorplan + pin
# ==========================================================================
proc trng_snap {v grid} {
    return [expr {ceil(double($v) / $grid - 1e-9) * $grid}]
}
set ro_w 0.0
foreach p $RO_PTRS {
    set ro_w [expr {$ro_w + [dbGet $p.cell.size_x]}]
}
set std_area 0.0
foreach p [dbGet top.insts] {
    set std_area [expr {$std_area + [dbGet $p.cell.size_x] * [dbGet $p.cell.size_y]}]
}
set side [expr {max(sqrt($std_area / $TARGET_UTIL), $MIN_CORE, $ro_w + 2 * $RO_X_OFFSET)}]
set core_w [trng_snap $side $SITE_W]
set core_h [trng_snap $side $ROW_H]
floorPlan -s $core_w $core_h $CORE_MARGIN $CORE_MARGIN $CORE_MARGIN $CORE_MARGIN
puts [format "Floorplan: std %.1f um^2, loi %.2f x %.2f um (util %.2f), RO dai %.3f um" \
    $std_area $core_w $core_h [expr {$std_area / ($core_w * $core_h)}] $ro_w]

# floorPlan co the lam tron margin -> do lai tung canh, phai nam trong 2..2.5 row
# va con cho cho pin ngoai ring (mep ngoai VSS o RING_OUTER tu loi).
set die_box  [lindex [dbGet top.fPlan.box] 0]
set core_box [lindex [dbGet top.fPlan.coreBox] 0]
set MARGIN [dict create \
    Left   [expr {[lindex $core_box 0] - [lindex $die_box 0]}] \
    Bottom [expr {[lindex $core_box 1] - [lindex $die_box 1]}] \
    Right  [expr {[lindex $die_box 2] - [lindex $core_box 2]}] \
    Top    [expr {[lindex $die_box 3] - [lindex $core_box 3]}]]
dict for {s m} $MARGIN {
    set rows [expr {$m / $ROW_H}]
    puts [format "Core->die %-6s: %.4f um = %.3f row" $s $m $rows]
    if {$rows < 2.0 - 1e-6 || $rows > 2.5 + 1e-6} {
        error [format "Core->die canh %s = %.3f row, can 2..2.5 row" $s $rows]
    }
    if {$m - $RING_OUTER < 0.001} {
        error [format "Canh %s: ring VSS (%.3f um) cham/vuot mep die (%.3f um)" $s $RING_OUTER $m]
    }
}

# ==========================================================================
# BUOC 2 - Luoi nguon: ring M8/M9 + mesh M6/M7 (giong Risc_V/mcu)
# Tu loi ra: RING_OFFSET | VDD | spacing | VSS (0.5 row moi phan); mep ngoai
# VSS o RING_OUTER tu loi. Khong snap tam day vao grid: snap se dich mep.
# ==========================================================================
# Cach dat nguon theo Multiplier (Script/innovus/innovus.tcl): mot addRing cho ca
# {VDD VSS} - net dau danh sach nam TRONG (sat loi), roi PG pin M9 o goc duoi-trai,
# stripe M7 -> M8, M6 -> M7, M5 -> M6 (moi lop chi via len lop ngay tren).
setAddStripeMode -reset
setAddStripeMode -trim_antenna_back_to_shape core_ring
setAddStripeMode -split_vias true
setAddStripeMode -via_using_exact_crossover_size false
addRing -nets {VDD VSS} -type core_rings -follow core \
    -layer {top M8 bottom M8 left M9 right M9} \
    -width $RING_WIDTH -spacing $RING_SPACING -offset $RING_OFFSET \
    -snap_wire_center_to_grid None

# Kiem: hop bao ring VSS phai dung bang loi -/+ RING_OUTER (bat IMPPP-152 noi rong)
set vss_box {}
set vss_net [dbGet -p top.nets.name VSS]
if {$vss_net eq "" || $vss_net eq "0x0"} { error "Khong co net VSS" }
foreach b [dbGet -e $vss_net.sWires.box] {
    if {$vss_box eq ""} {
        set vss_box $b
    } else {
        set vss_box [list [expr {min([lindex $vss_box 0], [lindex $b 0])}] \
                          [expr {min([lindex $vss_box 1], [lindex $b 1])}] \
                          [expr {max([lindex $vss_box 2], [lindex $b 2])}] \
                          [expr {max([lindex $vss_box 3], [lindex $b 3])}]]
    }
}
if {$vss_box eq ""} { error "Khong thay ring VSS sau addRing" }
set want [list [expr {[lindex $core_box 0] - $RING_OUTER}] [expr {[lindex $core_box 1] - $RING_OUTER}] \
               [expr {[lindex $core_box 2] + $RING_OUTER}] [expr {[lindex $core_box 3] + $RING_OUTER}]]
foreach got $vss_box exp $want {
    if {abs($got - $exp) > 0.0005} {
        error "Ring VSS ngoai cung lech: co {$vss_box}, can {$want}"
    }
}
puts "Ring: VSS ngoai cung tai {$vss_box}"

# PG pin tren M9, phu dung o vuong giao M9 trai x M8 duoi cua moi ring (Multiplier)
# -> LEF abstract co pin VDD/VSS de khoi tren noi vao.
set cx [lindex $core_box 0]
set cy [lindex $core_box 1]
set vdd_in  $RING_OFFSET
set vdd_out [expr {$vdd_in + $RING_WIDTH}]
set vss_in  [expr {$vdd_out + $RING_SPACING}]
set vss_out [expr {$vss_in + $RING_WIDTH}]
createPGPin VDD -net VDD -geom M9 \
    [expr {$cx - $vdd_out}] [expr {$cy - $vdd_out}] [expr {$cx - $vdd_in}] [expr {$cy - $vdd_in}]
createPGPin VSS -net VSS -geom M9 \
    [expr {$cx - $vss_out}] [expr {$cy - $vss_out}] [expr {$cx - $vss_in}] [expr {$cy - $vss_in}]

# ==========================================================================
# BUOC 2b - Pin: 132 port chia deu 4 canh, dai tu mep die toi cham ring VSS
# ==========================================================================
set all_pins {clock reset enable valid}
for {set i 0} {$i < 128} {incr i} { lappend all_pins "rand_out\[$i\]" }
set n_side [expr {[llength $all_pins] / 4}]          ;# 33 moi canh
set core_w_act [expr {[lindex $core_box 2] - [lindex $core_box 0]}]
set core_h_act [expr {[lindex $core_box 3] - [lindex $core_box 1]}]
setPinAssignMode -pinEditInBatch true
set k 0
foreach {side layer len} [list Left M4 $core_h_act Top M5 $core_w_act \
                               Right M4 $core_h_act Bottom M5 $core_w_act] {
    set pins [lrange $all_pins [expr {$k * $n_side}] [expr {($k + 1) * $n_side - 1}]]
    # buoc chia deu tren chieu dai loi, lam tron xuong boi PIN_STEP_GRID
    set step [expr {round(floor($len / ($n_side + 1) / $PIN_STEP_GRID) * $PIN_STEP_GRID * 1000.0) / 1000.0}]
    if {$step < $PIN_STEP_GRID} { error "Canh $side qua ngan cho $n_side pin" }
    # do sau = khe mep die -> mep ngoai ring VSS, lam tron len luoi mfg 0.001
    set depth [expr {ceil(([dict get $MARGIN $side] - $RING_OUTER) * 1000.0 - 1e-6) / 1000.0}]
    editPin -pinWidth $PIN_WIDTH -pinDepth $depth -fixOverlap 1 \
        -side $side -layer $layer -spreadType center -spacing $step -pin $pins
    puts [format "Pin %-6s: %d pin %s, buoc %.3f um, sau %.3f um" $side [llength $pins] $layer $step $depth]
    incr k
}
setPinAssignMode -pinEditInBatch false
saveFPlan ./outputs/FloorPlan.fp
setAddStripeMode -reset
setAddStripeMode -trim_antenna_back_to_shape core_ring -split_vias true -allow_jog none
setAddStripeMode -stacked_via_bottom_layer M7 -stacked_via_top_layer M8
addStripe -nets {VDD VSS} -layer M7 -direction vertical \
    -width $M67_WIDTH -spacing $M67_SPACING -set_to_set_distance $M67_SET_PITCH \
    -start_from left -start_offset $M67_OFFSET -snap_wire_center_to_grid grid
setAddStripeMode -stacked_via_bottom_layer M6 -stacked_via_top_layer M7
addStripe -nets {VDD VSS} -layer M6 -direction horizontal \
    -width $M67_WIDTH -spacing $M67_SPACING -set_to_set_distance $M67_SET_PITCH \
    -start_from bottom -start_offset $M67_OFFSET -snap_wire_center_to_grid grid
editTrim -nets {VDD VSS}

# ==========================================================================
# BUOC 3 - Dat co dinh RO TRNG (TRUOC well tap va placement)
# ==========================================================================
set core_llx [dbGet top.fPlan.coreBox_llx]
set core_lly [dbGet top.fPlan.coreBox_lly]
set row_orient [dict create]
foreach r [dbGet top.fPlan.rows] {
    dict set row_orient [format %.4f [dbGet $r.box_lly]] [dbGet $r.orient]
}
# Thu tu tang: NAND (tang 0) roi gen_inv[0..9] (tang 1..10)
proc trng_stage {name} {
    if {[regexp {nand} $name]} { return 0 }
    if {[regexp {gen_inv\D?(\d+)} $name -> s]} { return [expr {$s + 1}] }
    error "Khong doc duoc tang RO tu ten '$name'"
}
set x [expr {$core_llx + [trng_snap $RO_X_OFFSET $SITE_W]}]
set y [expr {$core_lly + [trng_snap $RO_Y_OFFSET $ROW_H]}]
set key [format %.4f $y]
if {![dict exists $row_orient $key]} {
    error "Khong co row tai y = $y"
}
set ro_cells {}
foreach p $RO_PTRS {
    lappend ro_cells [list [trng_stage [dbGet $p.name]] $p]
}
set ro_x0 $x
foreach c [lsort -integer -index 0 $ro_cells] {
    set p [lindex $c 1]
    dbSet $p.orient [dict get $row_orient $key]
    dbSet $p.pt_x $x
    dbSet $p.pt_y $y
    dbSet $p.pStatus fixed
    set x [expr {$x + [dbGet $p.cell.size_x]}]
}
# Blockage mem 1 row quanh RO: logic khac han che chen sat vong
createPlaceBlockage -type soft -name ro_trng \
    -box [list $ro_x0 [expr {$y - $ROW_H}] $x [expr {$y + 2 * $ROW_H}]]
puts [format "RO TRNG: 11 cell FIXED tai (%.3f, %.3f) .. %.3f" $ro_x0 $y $x]

addWellTap -cell $TAP_CELL -cellInterval $TAP_INTERVAL -inRowOffset $TAP_OFFSET -prefix WELLTAP
trng_pg_connect
saveDesign ./saved/${TOP}_floorplan.enc

# ==========================================================================
# BUOC 4 - Placement
# ==========================================================================
setDelayCalMode -SIAware false -equivalent_waveform_model none
setOptMode -fixFanoutLoad true
setPlaceMode -reset
setPlaceMode -place_global_cong_effort high -place_detail_preroute_as_obs {2 3}
place_opt_design
setTieHiLoMode -reset
setTieHiLoMode -cell $TIE_CELLS -maxFanout 8
addTieHiLo
trng_pg_connect

# Rail M1 + stripe M5 cho std cell (Risc_V: lam SAU placement)
setAddStripeMode -reset
setAddStripeMode -trim_antenna_back_to_shape core_ring -split_vias true -allow_jog none -break_at none
# M5 -> M6 nhu Multiplier; rail M1 -> M5 do sroute dat via (viaConnectToShape stripe)
setAddStripeMode -stacked_via_bottom_layer M5 -stacked_via_top_layer M6
addStripe -nets {VDD VSS} -layer M5 -direction vertical \
    -width $M5_WIDTH -spacing $M5_SPACING -set_to_set_distance $M5_SET_PITCH \
    -start_from left -start_offset $M5_OFFSET -snap_wire_center_to_grid Grid
setSrouteMode -reset
setSrouteMode -viaConnectToShape {stripe}
sroute -nets {VDD VSS} -connect {corePin} -corePinTarget {stripe} -corePinCheckStdcellGeoms \
    -allowJogging 0 -allowLayerChange 0
editTrim -nets {VDD VSS}
# Kiem PG som (Multiplier): open o day = loi luoi nguon, khong phai loi route tin hieu
verifyConnectivity -type special -nets {VDD VSS} -error 1000 -warning 50 \
    -report ./verify_rpt/connectivity_pg_after_sroute.rpt
checkPlace ./verify_rpt/checkPlace_place.rpt
timeDesign -preCTS -outDir ./reports/timing_preCTS -prefix place
saveDesign ./saved/${TOP}_placed.enc

# ==========================================================================
# BUOC 5 - CTS (cung thong so mcu)
# ==========================================================================
foreach {rt bot top} {trng_leaf M3 M5 trng_trunk M5 M7 trng_top M6 M7} {
    catch {create_route_type -name $rt -bottom_preferred_layer $bot -top_preferred_layer $top}
}
set_ccopt_property -net_type leaf  route_type trng_leaf
set_ccopt_property -net_type trunk route_type trng_trunk
set_ccopt_property -net_type top   route_type trng_top
set_ccopt_property buffer_cells {BUFx4_ASAP7_75t_R BUFx8_ASAP7_75t_R BUFx12_ASAP7_75t_R BUFx16f_ASAP7_75t_R}
set_ccopt_property inverter_cells {CKINVDCx8_ASAP7_75t_R CKINVDCx12_ASAP7_75t_R CKINVDCx16_ASAP7_75t_R}
set_ccopt_property use_inverters auto
set_ccopt_property target_max_trans 40ps
set_ccopt_property target_skew 30ps
clock_opt_design
set_interactive_constraint_modes [all_constraint_modes -active]
set_propagated_clock [all_clocks]
set_interactive_constraint_modes {}
# Hold du 10 ps (don vi ns): run 12-02 23:05 con 9 duong reg2reg -0.000 ns voi muc tieu 0
setOptMode -fixFanoutLoad true -fixTran true -fixCap true -holdTargetSlack 0.010
optDesign -postCTS -setup -hold -drv -prefix postCTS
timeDesign -postCTS       -outDir ./reports/timing_postCTS      -prefix postCTS
timeDesign -postCTS -hold -outDir ./reports/timing_postCTS_hold -prefix postCTS
saveDesign ./saved/${TOP}_cts.enc

# ==========================================================================
# BUOC 6 - Route + toi uu sau route
# ==========================================================================
setDelayCalMode -SIAware true -equivalent_waveform_model propagation
setExtractRCMode -engine postRoute -effortLevel medium
setNanoRouteMode -reset
setNanoRouteMode -route_with_timing_driven true -route_with_si_driven true \
    -route_with_via_only_for_stdcell_pin true -route_detail_fix_antenna true \
    -route_detail_end_iteration 20
routeDesign -globalDetail
routeDesign -viaOpt -wireOpt
setOptMode -fixCap true -fixTran true -fixFanoutLoad true -holdTargetSlack 0.010
optDesign -postRoute -setup -hold -drv -prefix postRoute
saveDesign ./saved/${TOP}_routed.enc

# ==========================================================================
# BUOC 7 - Filler, kiem tra, bao cao
# ==========================================================================
setFillerMode -reset
setFillerMode -core $FILLER_CELLS -add_fillers_with_drc false -fitGap true
addFiller -cell $FILLER_CELLS -prefix FILLER -honorPrerouteAsObs true -diffCellViol true
ecoRoute -fix_drc
saveDesign ./saved/${TOP}_prefill.enc

# Metal fill M1-M9 + Pad: bang so 1x cua mcu (soc_fp_config.tcl SOC_FILL_LAYERS_1X,
# mcu chay sach o 1x). Cot: layer wmin wmax decr lmin lmax gap active minD maxD prefD
# Fill loi -> sua bang roi restoreDesign saved/${TOP}_prefill.enc.dat.
set TRNG_FILL_LAYERS {
    M1  0.018 0.234 0.072 0.037 1.25 0.036 0.036  25 60 40
    M2  0.018 0.234 0.072 0.037 1.25 0.036 0.036  25 60 40
    M3  0.018 0.234 0.072 0.037 1.25 0.036 0.036  25 60 40
    M4  0.024 0.312 0.096 0.096 1.25 0.048 0.048  10 35 25
    M5  0.024 0.312 0.096 0.096 1.25 0.048 0.048  15 90 25
    M6  0.032 0.416 0.128 0.128 1.25 0.075 0.075  25 55 40
    M7  0.032 0.416 0.128 0.128 1.25 0.075 0.075  25 55 40
    M8  0.040 0.625 0.040 0.240 1.25 0.160 0.160  25 55 40
    M9  0.040 0.625 0.040 0.240 1.25 0.160 0.160  25 55 40
    Pad 0.200 2.000 0.040 2.240 2.24 2.040 2.040  20 80 25
}
set fill_layers {}
foreach {layer wmin wmax decr lmin lmax gap active dmin dmax dpref} $TRNG_FILL_LAYERS {
    setMetalFill -layer $layer \
        -minWidth [trng_len $wmin] -maxWidth [trng_len $wmax] -decrement [trng_len $decr] \
        -minLength [trng_len $lmin] -maxLength [trng_len $lmax] \
        -activeSpacing [trng_len $active] -gapSpacing [trng_len $gap] \
        -minDensity $dmin -maxDensity $dmax -preferredDensity $dpref
    lappend fill_layers $layer
}
addMetalFill -layer $fill_layers -snap -squareShape
# addMetalFill tu ghi ./${TOP}.metalfill.rpt (window duoi/vuot nguong tung layer)
# - phai DOC file do (memory mcu-innovus-fill: flow tung bao sach khi M2-M7 hong).
# Tech LEF chi khai MINIMUMDENSITY that o M5 (15 %) va Pad -> chi kiem M5.
catch {verifyMetalDensity -layer {M5} -report ./verify_rpt/density_M5.rpt}

verify_drc -limit 100000 -report ./verify_rpt/drc_final.rpt
verifyConnectivity -type all -error 100000 -warning 1000 -report ./verify_rpt/connectivity_final.rpt
catch {verifyProcessAntenna -report ./verify_rpt/antenna_final.rpt}
# -rule bat buoc (IMPVFG-18, run 12-02 23:2x); 30 um nhu mcu SOC_TAP_RULE
catch {verifyWellTap -cell $TAP_CELL -rule [trng_len 30.0] -report ./verify_rpt/welltap_final.rpt}
timeDesign -postRoute       -outDir ./reports/timing_final      -prefix final
timeDesign -postRoute -hold -outDir ./reports/timing_final_hold -prefix final
report_area  > ./reports/area_final.rpt
report_power > ./reports/power_final.rpt
catch {summaryReport -outdir ./reports/summary}

# RO phai con nguyen: dung loai cell va van FIXED tai cho
set ro_bad 0
foreach p $RO_PTRS {
    if {[dbGet $p.pStatus] ne "fixed" ||
        [dbGet $p.cell.name] ni [list $RO_INV_CELL $RO_NAND_CELL]} {
        incr ro_bad
    }
}
if {$ro_bad > 0} {
    puts "ERROR: $ro_bad cell RO bi doi loai hoac khong con FIXED"
}

# ==========================================================================
# BUOC 8 - Dau ra
# ==========================================================================
saveNetlist ./outputs/${TOP}_pnr.v -excludeLeafCell
saveNetlist ./outputs/${TOP}_pnr_pg.v -includePowerGround -includePhysicalInst -excludeLeafCell
write_sdf -view view_tt ./outputs/${TOP}_pnr_tt.sdf
catch {write_sdf -view view_ss ./outputs/${TOP}_pnr_ss.sdf}
catch {write_sdf -view view_ff ./outputs/${TOP}_pnr_ff.sdf}
defOut -floorplan -netlist -routing ./outputs/${TOP}_pnr.def
setStreamOutMode -labelAllPinShape true -pinTextOrientation automatic -virtualConnection false -textSize 1
streamOut ./outputs/${TOP}.gds -mapFile ./tcl/streamOut.map -merge $STD_GDS_FILES \
    -units $GDS_UNITS -dieAreaAsBoundary
write_lef_abstract -noCutObs ./outputs/${TOP}.lef
saveDesign ./saved/${TOP}_final.enc

puts "============================================================"
puts "INNOVUS TRNG XONG"
puts " - RO giu nguyen : [expr {$RO_TRNG_CELLS - $ro_bad}] / $RO_TRNG_CELLS"
puts " - DRC           : verify_rpt/drc_final.rpt"
puts " - Timing        : reports/timing_final*, reports/summary"
puts " - GDS / LEF     : outputs/${TOP}.gds, outputs/${TOP}.lef"
puts "============================================================"
