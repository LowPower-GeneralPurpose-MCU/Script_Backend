############################################################
## chip_top (chip_v2) = pad ring asap7_iolib + core top_soc (mcu_v2) cung.
## Flow Innovus BATCH, physical-only (khong MMMC, khong timing): muc tieu la ra
## GDS full chip mo duoc trong Virtuoso.  Kiem tra (DRC, connectivity) chi BAO
## CAO, khong chan flow - ban nhanh 2026-12-18, sua dung sai sau.
##
##   cd Asap7/run_workspace/chip_v2/innovus
##   innovus -no_gui -files tcl/chip_top.tcl -log logs/chip_top.log
##
## Dau vao (kiem truoc init_design):
##   ../chip_top.v, ../chip_top.io          (gen_chip_top.py)
##   Asap7/asap7/iolib/asap7_iolib.{lef,gds}
##   mcu_v2/innovus/outputs/top_soc.{lef,gds}  (KHOI 16 cua mcu_v2)
##   mcu_v2/innovus/outputs/top_soc_pnr_pg.v   (tuy chon: de ghep netlist LVS)
## Ghi de duong dan core: CHIP_CORE_LEF / CHIP_CORE_GDS / CHIP_CORE_NETLIST.
## Moi session Innovus chi chay MOT lan (xem mcu_v2 init_common.tcl, IMPSYT-7329).
##
## Dau ra: outputs/chip_top.gds (+ _gds.map), chip_top_pnr.v, chip_top_pnr_pg.v,
## chip_top_lvs.v (core + chip, cho Calibre), chip_top_pnr.def;
## reports/chip_top_summary.rpt; saved/chip_top_final.enc.
############################################################

# Thu muc chip_v2/innovus: tu [info script] khi chay bang -files / source;
# khi PASTE tung dong vao console thi [info script] rong -> lay [pwd] (phai
# dang dung trong chip_v2/innovus).
if {[info script] ne ""} {
    set CHIP_INN [file normalize [file join [file dirname [info script]] ..]]
} else {
    set CHIP_INN [file normalize [pwd]]
}
if {![file isfile [file join $CHIP_INN tcl chip_top.tcl]]} {
    error "Khong xac dinh duoc thu muc chip_v2/innovus (dang o [pwd]).
  cd Asap7/run_workspace/chip_v2/innovus roi:  source tcl/chip_top.tcl"
}
set CHIP_DIR  [file dirname $CHIP_INN]
set RW_DIR    [file dirname $CHIP_DIR]
set ASAP7_DIR [file dirname $RW_DIR]
set MCU2_INN  [file join $RW_DIR mcu_v2 innovus]

# TECH_LEF, CELL_LEFS, STD_GDS_FILES, MCU_SCALE, STDCELL_ROOT ... cua mcu_v2:
# cung thu vien core da dung.
set MCU2_CONFIG [file join $MCU2_INN tcl project_config.tcl]
if {![file isfile $MCU2_CONFIG]} {
    error "Khong co $MCU2_CONFIG"
}
source $MCU2_CONFIG
foreach v {MCU_SCALE TOP TECH_LEF CELL_LEFS STD_GDS_FILES} {
    if {![info exists $v]} {
        error "Nap $MCU2_CONFIG xong ma chua co bien $v - xem loi phia tren"
    }
}
set CORE_TOP $TOP
set TOP chip_top

proc chip_env {name default_value} {
    if {[info exists ::env($name)] && $::env($name) ne ""} {
        return [file normalize $::env($name)]
    }
    return [file normalize $default_value]
}

set CORE_LEF     [chip_env CHIP_CORE_LEF     [file join $MCU2_INN outputs ${CORE_TOP}.lef]]
set CORE_GDS     [chip_env CHIP_CORE_GDS     [file join $MCU2_INN outputs ${CORE_TOP}.gds]]
set CORE_NETLIST [chip_env CHIP_CORE_NETLIST [file join $MCU2_INN outputs ${CORE_TOP}_pnr_pg.v]]
set IOLIB_DIR    [file join $ASAP7_DIR asap7 iolib]
set IOLIB_LEF    [file join $IOLIB_DIR asap7_iolib.lef]
set IOLIB_GDS    [file join $IOLIB_DIR asap7_iolib.gds]
set CHIP_NETLIST [file join $CHIP_DIR chip_top.v]
set CHIP_IO      [file join $CHIP_DIR chip_top.io]

# ----------------------------------------------------------------- so lieu
# Moi so tinh bang nm nguyen (khong sai so dau phay dong).
set DIE_NM     1270080      ;# 294 x 4.32 um (spec §3)
set IO_H_NM    120960       ;# chieu cao pad = canh corner
set CORE_GRID  8640         ;# BCNN pitch 48/54/64/80 nm: goc top_soc trung track
set SITE       asap7sc7p5t
set SITE_W_NM  54
set ROW_H_NM   270
# Core ring quanh top_soc: M8 ngang (tren/duoi), M9 doc (trai/phai).  Rong
# 1.8 um < 1.805 (M8 MINIMUMCUT 2 WIDTH 1.805) va <= 2 um (M8/M9.W.5).
set RING_W_NM      1800
set RING_S_NM      1800
set RING_OFFSET_NM 4320
set RING_SPAN_NM   [expr {$RING_OFFSET_NM + 2 * $RING_W_NM + $RING_S_NM}]
set IO_FILLERS     {IO_FILL4 IO_FILL2 IO_FILL1}
set IO_FILL_EXPECT 28       ;# 14 + 14 (canh E, W) theo gen_chip_top.py
set TIE_INST       u_tie_sdram_dq
set TAP_CELL       TAPCELL_ASAP7_75t_R
set STD_FILLERS    {FILLER_ASAP7_75t_R FILLERxp5_ASAP7_75t_R}
set GDS_UNITS      20000    ;# nhu mcu_v2 SOC_GDS_UNITS (GDS OpenFinRAM 4000 dbu/um)
# Bang lop GDS: chep tu mcu_v2/innovus/tcl/manual/soc_fp_config.tcl (SOC_GDS_LAYERS).
set GDS_LAYERS {
    M1 19 V1 21 M2 20 V2 25 M3 30 V3 35 M4 40 V4 45 M5 50
    V5 55 M6 60 V6 65 M7 70 V7 75 M8 80 V8 85 M9 90 V9 95 Pad 96
}
set GDS_PIN_TEXT 251

proc um {nm} { return [format %.3f [expr {$nm / 1000.0}]] }
proc nm {um} { return [expr {round($um * 1000.0)}] }
proc snap_dn {v g} { return [expr {int(floor(double($v) / $g)) * $g}] }
proc snap_up {v g} { return [expr {int(ceil(double($v) / $g)) * $g}] }

set CHIP_LOG {}
proc chip_note {msg} {
    lappend ::CHIP_LOG $msg
    puts "CHIP: $msg"
}
proc chip_step {name body} {
    puts "CHIP: ===== $name ====="
    set t0 [clock seconds]
    if {[catch {uplevel 1 $body} err opts]} {
        puts "CHIP: LOI o buoc '$name': $err"
        return -options $opts $err
    }
    puts "CHIP: ----- $name xong sau [expr {[clock seconds] - $t0}] s"
}
# Thu lan luot tung bo tham so cua mot lenh (cu phap tung ban Innovus khac
# nhau); tra ve bo da chay, hoac "" neu het.
proc chip_try {label variants} {
    foreach v $variants {
        if {![catch {uplevel 1 $v} err]} {
            chip_note "$label: OK ($v)"
            return $v
        }
        puts "CHIP: $label thu '$v' loi: $err"
    }
    chip_note "$label: KHONG chay duoc bo tham so nao - xem log"
    return ""
}
proc chip_swire_count {net} {
    set n [dbGet -e -p top.nets.name $net]
    if {$n eq "" || $n eq "0x0"} { return 0 }
    return [llength [dbGet -e $n.sWires]]
}

# Kich thuoc top_soc doc thang tu LEF (khong phu thuoc thuoc tinh dbGet).
proc lef_macro_size {lef macro} {
    set f [open $lef r]
    set in 0
    while {[gets $f line] >= 0} {
        if {[regexp "^\\s*MACRO\\s+$macro\\s*$" $line]} { set in 1; continue }
        if {$in && [regexp {^\s*SIZE\s+([\d.]+)\s+BY\s+([\d.]+)} $line -> w h]} {
            close $f
            return [list [nm $w] [nm $h]]
        }
        if {$in && [regexp "^\\s*END\\s+$macro\\s*$" $line]} { break }
    }
    close $f
    error "khong thay SIZE cua MACRO $macro trong $lef"
}

# ----------------------------------------------------------------- KIEM DAU VAO
chip_step "kiem dau vao" {
    if {$MCU_SCALE != 1} {
        error "chip_top chi chay 1x (MCU_SCALE=$MCU_SCALE)"
    }
    foreach f [concat [list $TECH_LEF] $CELL_LEFS $STD_GDS_FILES \
                   [list $IOLIB_LEF $IOLIB_GDS $CHIP_NETLIST $CHIP_IO $CORE_LEF $CORE_GDS]] {
        if {![file isfile $f] || [file size $f] == 0} {
            error "thieu $f\n  top_soc.lef/.gds: chay KHOI 16 cua mcu_v2 (write_lef_abstract + streamOut)\
 hoac dat CHIP_CORE_LEF / CHIP_CORE_GDS.\n  chip_top.v/.io: python -I Asap7/run_workspace/chip_v2/gen_chip_top.py"
        }
    }
    if {![file isfile $CORE_NETLIST]} {
        chip_note "CANH BAO: khong co $CORE_NETLIST - se khong ghep duoc chip_top_lvs.v"
    }
    lassign [lef_macro_size $CORE_LEF $CORE_TOP] CORE_W_NM CORE_H_NM
    set inner [expr {$DIE_NM - 2 * $IO_H_NM}]
    foreach d [list $CORE_W_NM $CORE_H_NM] {
        if {$d + 2 * ($RING_SPAN_NM + 20000) > $inner} {
            error "top_soc [um $CORE_W_NM] x [um $CORE_H_NM] um khong vua vung trong\
 [um $inner] um (tru core ring + 20 um cho day)"
        }
    }
    chip_note "top_soc [um $CORE_W_NM] x [um $CORE_H_NM] um tu [file tail $CORE_LEF]"
    foreach dir {outputs reports logs saved} { file mkdir $dir }
}

# ----------------------------------------------------------------- INIT
chip_step "init_design" {
    set in_mem ""
    catch {set in_mem [dbGet -e top.name]}
    if {$in_mem ne "" && $in_mem ne "0x0" && $in_mem ne "0"} {
        error "Da co thiet ke '$in_mem' trong RAM: init_design se bi bo qua (IMPSYT-7329). Thoat Innovus, mo lai."
    }
    setLibraryUnit -time 1ns -cap 1pf
    set ::init_lef_file [concat [list $TECH_LEF] $CELL_LEFS [list $IOLIB_LEF $CORE_LEF]]
    set ::init_verilog  $CHIP_NETLIST
    set ::init_top_cell $TOP
    set ::init_pwr_net  {VDD VDDIO}
    set ::init_gnd_net  {VSS}
    set ::init_design_settop 1
    init_design
    if {[dbGet top.name] ne $TOP} {
        error "init_design khong nap $TOP"
    }
    setDesignMode -process 7
    foreach net {VDD VDDIO VSS} {
        globalNetConnect $net -type pgpin -pin $net -inst * -verbose
    }
    globalNetConnect VDD -type tiehi -inst * -verbose
    globalNetConnect VSS -type tielo -inst * -verbose
    applyGlobalNets
}

# ----------------------------------------------------------------- FLOORPLAN + PAD
chip_step "floorplan + pad" {
    set m [um $IO_H_NM]
    floorPlan -site $SITE -d [um $DIE_NM] [um $DIE_NM] $m $m $m $m
    loadIoFile $CHIP_IO
    set n_io [llength [dbGet -e top.insts.cell.name IO_*]]
    set n_fixed 0
    foreach i [dbGet -e -p2 top.insts.cell.name IO_*] {
        if {[dbGet $i.pStatus] eq "fixed"} { incr n_fixed }
    }
    chip_note "pad + corner: $n_io instance, $n_fixed fixed (doi 70)"
    # Row: bo het, chi tao lai dai nho cho TIELO o buoc "core ring + tie" (phan
    # con lai cua vung trong khong co std cell nao).
    deleteRow -all
}

# ----------------------------------------------------------------- CORE
chip_step "dat top_soc" {
    set inner [expr {$DIE_NM - 2 * $IO_H_NM}]
    set CORE_X0 [expr {$IO_H_NM + [snap_dn [expr {($inner - $CORE_W_NM) / 2}] $CORE_GRID]}]
    set CORE_Y0 [expr {$IO_H_NM + [snap_dn [expr {($inner - $CORE_H_NM) / 2}] $CORE_GRID]}]
    set CORE_X1 [expr {$CORE_X0 + $CORE_W_NM}]
    set CORE_Y1 [expr {$CORE_Y0 + $CORE_H_NM}]
    placeInstance u_core [um $CORE_X0] [um $CORE_Y0] R0 -fixed
    chip_note "u_core tai ([um $CORE_X0], [um $CORE_Y0]) - ([um $CORE_X1], [um $CORE_Y1])"
}

chip_step "IO filler" {
    addIoFiller -cell $IO_FILLERS -prefix IOFILL
    set n_fill [llength [dbGet -e top.insts.name IOFILL*]]
    chip_note "IO filler: $n_fill (doi $IO_FILL_EXPECT)"
    foreach net {VDD VDDIO VSS} {
        globalNetConnect $net -type pgpin -pin $net -inst * -verbose
    }
    applyGlobalNets
}

# ----------------------------------------------------------------- NGUON
chip_step "core ring + dai TIELO" {
    addRing -nets {VDD VSS} -type block_rings -around each_block \
        -layer {top M8 bottom M8 left M9 right M9} \
        -width [um $RING_W_NM] -spacing [um $RING_S_NM] -offset [um $RING_OFFSET_NM]
    # Dai 4 hang std cell ngay tren mep tren cua top_soc, ben trong core ring:
    # pin sdram_dq_i nam o canh tren cua core (soc_pins.tcl).  Rail M1 cua dai
    # keo ra hai doan doc M9 cua ring.  Toa do bam luoi site tinh tu goc die
    # (vung core 120.96 = 2240 x 0.054 = 448 x 0.27).
    set ROW_X0 [snap_up [expr {$CORE_X0 - $RING_OFFSET_NM}] $SITE_W_NM]
    set ROW_X1 [snap_dn [expr {$CORE_X1 + $RING_OFFSET_NM}] $SITE_W_NM]
    set ROW_Y0 [snap_up [expr {$CORE_Y1 + 1080}] $ROW_H_NM]
    set ROW_Y1 [expr {$ROW_Y0 + 4 * $ROW_H_NM}]
    createRow -site $SITE -area [list [um $ROW_X0] [um $ROW_Y0] [um $ROW_X1] [um $ROW_Y1]]
    chip_note "dai TIELO ([um $ROW_X0], [um $ROW_Y0]) - ([um $ROW_X1], [um $ROW_Y1]),\
 [llength [dbGet -e top.fPlan.rows]] row"
    catch {addWellTap -cell $TAP_CELL -cellInterval 25 -prefix CHIP_WELLTAP} tap_err
    chip_note "well tap: [llength [dbGet -e top.insts.name CHIP_WELLTAP*]] ($tap_err)"
    if {[catch {placeDesign} perr]} {
        chip_note "placeDesign loi ($perr) - dat TIELO bang tay"
        placeInstance $TIE_INST [um [expr {($ROW_X0 + $ROW_X1) / 2 / $SITE_W_NM * $SITE_W_NM}]] \
            [um $ROW_Y0] R0 -placed
        catch {refinePlace}
    }
    chip_note "TIELO: [dbGet [dbGet -p top.insts.name $TIE_INST].pStatus]\
 tai [dbGet [dbGet -p top.insts.name $TIE_INST].pt]"
    catch {addFiller -cell $STD_FILLERS -prefix CHIP_FILLER}
    foreach net {VDD VSS} {
        globalNetConnect $net -type pgpin -pin $net -inst * -verbose
    }
    applyGlobalNets
}

chip_step "sroute" {
    set before [list [chip_swire_count VDD] [chip_swire_count VSS]]
    # Chan PG M8/M9 cua top_soc (soc_add_pg_pins) -> block ring.
    chip_try "sroute blockPin" {
        {sroute -connect {blockPin} -nets {VDD VSS} -blockPin useLef \
             -blockPinTarget {nearestTarget} -layerChangeRange {M8 M9} \
             -allowLayerChange 1 -allowJogging 1}
        {sroute -connect {blockPin} -nets {VDD VSS} -layerChangeRange {M8 M9}}
    }
    # Chan trong cua IO_VDD / IO_VSS -> block ring.  VDDIO chi o pad ring.
    chip_try "sroute padPin" {
        {sroute -connect {padPin} -nets {VDD VSS} -padPinPortConnect {allPort oneGeom} \
             -padPinTarget {blockring} -layerChangeRange {M8 M9} \
             -allowLayerChange 1 -allowJogging 1}
        {sroute -connect {padPin} -nets {VDD VSS} -padPinPortConnect {allPort oneGeom} \
             -padPinTarget {nearestTarget} -layerChangeRange {M8 M9} \
             -allowLayerChange 1 -allowJogging 1}
        {sroute -connect {padPin} -nets {VDD VSS}}
    }
    # Rail M1 cua dai TIELO -> doan doc M9 cua block ring.
    chip_try "sroute corePin" {
        {sroute -connect {corePin} -nets {VDD VSS} -corePinTarget {blockring} \
             -layerChangeRange {M1 M9} -allowLayerChange 1 -allowJogging 1}
        {sroute -connect {corePin} -nets {VDD VSS} -corePinTarget {firstAfterRowEnd} \
             -layerChangeRange {M1 M9} -allowLayerChange 1}
        {sroute -connect {corePin} -nets {VDD VSS}}
    }
    chip_note "special wire VDD/VSS: $before -> [chip_swire_count VDD] [chip_swire_count VSS]"
}

# ----------------------------------------------------------------- ROUTE
chip_step "route tin hieu" {
    # Chan pad tren M5, chan core tren M7: route M2..M7, de M8/M9 cho nguon.
    setNanoRouteMode -routeBottomRoutingLayer 2 -routeTopRoutingLayer 7 \
        -routeWithTimingDriven false -routeWithSiDriven false
    routeDesign -globalDetail
}

# ----------------------------------------------------------------- KIEM (chi bao cao)
chip_step "kiem tra (khong chan)" {
    set drc_n "?"
    if {![catch {verify_drc -limit 100000 -report reports/drc.rpt}]} {
        if {![catch {open reports/drc.rpt r} f]} {
            set t [read $f]
            close $f
            if {[regexp {(\d+)\s+[Vv]iol} $t -> n]} {
                set drc_n $n
            } elseif {[regexp -nocase {no drc violations} $t]} {
                set drc_n 0
            }
        }
    }
    chip_note "verify_drc: $drc_n vi pham (reports/drc.rpt)"
    catch {verifyConnectivity -type regular -error 100000 -report reports/conn_signal.rpt}
    catch {verifyConnectivity -nets {VDD VDDIO VSS} -type special -error 100000 \
               -report reports/conn_pg.rpt}
    chip_note "connectivity: reports/conn_signal.rpt, reports/conn_pg.rpt"
    catch {checkPlace reports/check_place.rpt}
}

# ----------------------------------------------------------------- XUAT
chip_step "xuat" {
    saveNetlist outputs/${TOP}_pnr.v -excludeLeafCell
    saveNetlist outputs/${TOP}_pnr_pg.v -includePowerGround -includePhysicalInst -excludeLeafCell
    # Netlist LVS: top_soc la LEF macro (leaf) trong chip -> ghep module top_soc
    # tu netlist PnR cua mcu_v2 vao truoc.
    if {[file isfile $CORE_NETLIST]} {
        set out [open outputs/${TOP}_lvs.v w]
        puts $out "// chip_top_lvs.v = [file tail $CORE_NETLIST] + ${TOP}_pnr_pg.v (chip_top.tcl)"
        foreach src [list $CORE_NETLIST outputs/${TOP}_pnr_pg.v] {
            set f [open $src r]
            fcopy $f $out
            close $f
            puts $out ""
        }
        close $out
        chip_note "outputs/${TOP}_lvs.v ghep tu [file tail $CORE_NETLIST]"
    }
    defOut -floorplan -netlist -routing outputs/${TOP}_pnr.def

    set fp [open outputs/${TOP}_gds.map w]
    foreach {layer num} $GDS_LAYERS {
        if {[string match {V[0-9]} $layer]} {
            set types {VIA VIAFILL}
        } else {
            set types {NET SPNET PIN LEFPIN FILL VIA VIAFILL}
        }
        foreach t $types { puts $fp "$layer $t $num 0" }
        if {![string match {V[0-9]} $layer]} {
            puts $fp "NAME $layer/PIN $num $GDS_PIN_TEXT"
        }
    }
    close $fp
    setStreamOutMode -labelAllPinShape true -pinTextOrientation automatic \
        -virtualConnection false -textSize 1
    # top_soc.gds da chua std cell + SRAM cua core; GDS std cell them vao cho
    # TIELO / tap / filler cua chip va std cell ben trong pad (iolib chi tham
    # chieu theo ten).  Ten trung bi bo (IMPOGDS-4004) - cung mot cell.
    streamOut outputs/${TOP}.gds -mapFile outputs/${TOP}_gds.map \
        -merge [concat [list $CORE_GDS $IOLIB_GDS] $STD_GDS_FILES] \
        -units $GDS_UNITS -dieAreaAsBoundary
    saveDesign saved/${TOP}_final.enc
}

# ----------------------------------------------------------------- TOM TAT
set f [open reports/chip_top_summary.rpt w]
puts $f "chip_top (chip_v2) - [clock format [clock seconds] -format {%Y-%m-%d %H:%M}]"
puts $f "core: $CORE_LEF"
foreach l $CHIP_LOG { puts $f $l }
close $f
puts "CHIP: XONG - reports/chip_top_summary.rpt, outputs/${TOP}.gds"
