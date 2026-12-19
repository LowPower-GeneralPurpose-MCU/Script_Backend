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
# Core ring lon (giong frame cong nghiep): nam trong khe CORE_GAP giua mep
# trong cua hang IO (120.96) va vung core; 3 cap VDD/VSS xen ke = 6 day 1.8 +
# 5 khe 1.8 = 19.8 um < 25.92.
set CORE_GAP_NM    25920
set CORE_MARGIN_NM [expr {$IO_H_NM + $CORE_GAP_NM}]     ;# 146.88 = 34 x 4.32
set CORE_RING_BITS 3
# Luoi stripe M9 doc / M8 ngang phu vung core (tranh top_soc + ring cua no).
set STRIPE_W_NM    1800
set STRIPE_S_NM    1800
set STRIPE_PITCH_NM 43200
# Khoang trong quanh top_soc khong co row (ring cua core + 3.24 um).
set CORE_KEEPOUT_NM [expr {$RING_SPAN_NM + 3240}]
# Row phu CA vung trong frame (tru keepout quanh top_soc), do day decap +
# filler nhu frame chip cong nghiep.  Nguon cho row (cach mcu_v2 KHOI 10):
#   1. rail M1 followpin, KHONG via (nhanh, ca chip);
#   2. stripe M5 doc hep (W 0.024, S 0.12, pitch STD_M5_PITCH) chong via
#      M1 -> M8 bang via *_PG cua mcu_v2 (SOC_PG_STACK_VIAS), cat stripe M8.
# Run 2026-12-19 01:xx thu sroute corePin M1->M9 moi cho cat stripe: > 60 phut,
# 7 GB, IMPPP-610 -> KHONG dung cach do nua.
set STD_M5_W_NM     24
set STD_M5_S_NM     120
set STD_M5_PITCH_NM 25920
set STD_M5_GRID_NM  144     ;# tam stripe = track M3 0.036 va M5 0.048 (mcu_v2 SOC_M5_CGRID)
# Chong via M1->M5: ban *_PG cua tech LEF 1x (mieng du AREA); VIA12..45 mac
# dinh bi viaGen bo (IMPPP-4405) roi ra widePWR -> EndOfLine M3.  Chep tu
# mcu_v2 soc_fp_config.tcl SOC_PG_STACK_VIAS (khong source file do o day).
set STD_PG_STACK_VIAS {VIA12_PG VIA23_PG VIA34_PG VIA45_PG VIA56}
set IO_FILLERS     {IO_FILL4 IO_FILL2 IO_FILL1}
set IO_FILL_EXPECT 28       ;# 14 + 14 (canh E, W) theo gen_chip_top.py
set TIE_INST       u_tie_sdram_dq
set TAP_CELL       TAPCELL_ASAP7_75t_R
# Decap truoc (lon -> nho), filler lap khe con lai.  Cell nao khong co trong
# LEF da nap thi bo (chip_lib_cells).
set STD_DECAPS     {DECAPx10_ASAP7_75t_R DECAPx6_ASAP7_75t_R DECAPx4_ASAP7_75t_R
                    DECAPx2_ASAP7_75t_R DECAPx1_ASAP7_75t_R}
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
# Hop bao (nm) cac doan core ring (shape "ring") cua VDD/VSS; "" neu khong co.
proc chip_ring_bbox {} {
    set bb {}
    foreach net {VDD VSS} {
        set n [dbGet -e -p top.nets.name $net]
        if {$n eq "" || $n eq "0x0"} { continue }
        foreach w [dbGet -e -p $n.sWires.shape ring] {
            lassign [lindex [dbGet $w.box] 0] x0 y0 x1 y1
            set b [list [nm $x0] [nm $y0] [nm $x1] [nm $y1]]
            if {$bb eq ""} { set bb $b; continue }
            set bb [list [expr {min([lindex $bb 0], [lindex $b 0])}] \
                         [expr {min([lindex $bb 1], [lindex $b 1])}] \
                         [expr {max([lindex $bb 2], [lindex $b 2])}] \
                         [expr {max([lindex $bb 3], [lindex $b 3])}]]
        }
    }
    return $bb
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
    # Vung core = trong hang IO, chua khe CORE_GAP cho core ring.
    # Co cell PAD trong netlist thi le cua floorPlan -d tinh tu mep trong hang IO,
    # KHONG tu mep die: run 2026-12-19 13:20 dat CORE_MARGIN 146.88 -> bien core
    # 267.84 (= 120.96 + 146.88), ring o 245..1025, khe 120 um khong row.  Dat
    # CORE_GAP roi doc lai coreBox; neu Innovus tinh tu mep die thi lam lai.
    set m [um $CORE_GAP_NM]
    floorPlan -site $SITE -d [um $DIE_NM] [um $DIE_NM] $m $m $m $m
    set cb_x0 [nm [lindex [lindex [dbGet top.fPlan.coreBox] 0] 0]]
    if {abs($cb_x0 - $CORE_GAP_NM) < 10} {
        set m [um $CORE_MARGIN_NM]
        floorPlan -site $SITE -d [um $DIE_NM] [um $DIE_NM] $m $m $m $m
        set cb_x0 [nm [lindex [lindex [dbGet top.fPlan.coreBox] 0] 0]]
    }
    if {abs($cb_x0 - $CORE_MARGIN_NM) < 10} {
        chip_note "core box: [dbGet top.fPlan.coreBox] (bien [um $CORE_MARGIN_NM] dung)"
    } else {
        chip_note "core box: LOI [dbGet top.fPlan.coreBox] - doi bien [um $CORE_MARGIN_NM]"
    }
    loadIoFile $CHIP_IO
    set n_io [llength [dbGet -e top.insts.cell.name IO_*]]
    set n_fixed 0
    foreach i [dbGet -e -p2 top.insts.cell.name IO_*] {
        if {[dbGet $i.pStatus] eq "fixed"} { incr n_fixed }
    }
    chip_note "pad + corner: $n_io instance, $n_fixed fixed (doi 70)"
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
chip_step "row + TIELO" {
    # floorPlan tao row phu ca vung core; chi cat keepout quanh top_soc + ring.
    # Moc row (CORE_MARGIN 146.88) la boi cua 0.054 va 0.27 nen snap tu 0 van
    # trung row.
    set KO_X0 [snap_dn [expr {$CORE_X0 - $CORE_KEEPOUT_NM}] $SITE_W_NM]
    set KO_Y0 [snap_dn [expr {$CORE_Y0 - $CORE_KEEPOUT_NM}] $ROW_H_NM]
    set KO_X1 [snap_up [expr {$CORE_X1 + $CORE_KEEPOUT_NM}] $SITE_W_NM]
    set KO_Y1 [snap_up [expr {$CORE_Y1 + $CORE_KEEPOUT_NM}] $ROW_H_NM]
    cutRow -area [list [um $KO_X0] [um $KO_Y0] [um $KO_X1] [um $KO_Y1]]
    chip_note "row: [llength [dbGet -e top.fPlan.rows]] (cat keepout ([um $KO_X0], [um $KO_Y0]) - ([um $KO_X1], [um $KO_Y1]))"
    catch {addWellTap -cell $TAP_CELL -cellInterval 50 -prefix CHIP_WELLTAP} tap_err
    chip_note "well tap: [llength [dbGet -e top.insts.name CHIP_WELLTAP*]] ($tap_err)"
    if {[catch {placeDesign} perr]} {
        chip_note "placeDesign loi ($perr) - dat TIELO bang tay tren keepout"
        placeInstance $TIE_INST [um [snap_dn [expr {($CORE_X0 + $CORE_X1) / 2}] $SITE_W_NM]] \
            [um $KO_Y1] R0 -placed
        catch {refinePlace}
    }
    # Decap + filler o buoc "decap + filler" (sau route tin hieu, nhu mcu_v2
    # KHOI 15) de router con cho M1/M2.
    chip_note "TIELO: [dbGet [dbGet -p top.insts.name $TIE_INST].pStatus]\
 tai [dbGet [dbGet -p top.insts.name $TIE_INST].pt]"
    foreach net {VDD VSS} {
        globalNetConnect $net -type pgpin -pin $net -inst * -verbose
    }
    applyGlobalNets
}

chip_step "core ring + block ring + stripe" {
    # Core ring: 3 cap VDD/VSS xen ke, giua khe IO <-> vung core.
    # -offset tuong minh, KHONG -center 1: run 2026-12-19 11:54 -center 1 dat
    # ring o 223.38..1045.46 (giua vung core, khong o khe IO <-> core).
    # -follow core: offset tinh ra ngoai tu bien core (146.88) -> ring nam trong
    # [IO_H + off, CORE_MARGIN - off] voi off = (CORE_GAP - be rong ring) / 2.
    set RING_TOTAL_NM [expr {(4 * $CORE_RING_BITS - 1) * $RING_W_NM}]  ;# W = S
    set RING_GAP_OFF_NM [expr {($CORE_GAP_NM - $RING_TOTAL_NM) / 2}]
    set wg [list -use_wire_group 1 -use_wire_group_bits $CORE_RING_BITS \
        -use_interleaving_wire_group 1]
    set ring_common [list -nets {VDD VSS} -type core_rings \
        -layer {top M8 bottom M8 left M9 right M9} \
        -width [um $RING_W_NM] -spacing [um $RING_S_NM]]
    chip_try "core ring" [list \
        [concat addRing $ring_common [list -follow core -offset [um $RING_GAP_OFF_NM]] $wg] \
        [concat addRing $ring_common [list -follow io -offset [um $RING_GAP_OFF_NM]] $wg]]
    set rb [chip_ring_bbox]
    if {[llength $rb] == 4 && [lindex $rb 0] >= $IO_H_NM && [lindex $rb 0] < $CORE_MARGIN_NM} {
        chip_note "core ring: hop ([um [lindex $rb 0]], [um [lindex $rb 1]]) - ([um [lindex $rb 2]], [um [lindex $rb 3]]) - trong khe IO <-> core"
    } else {
        chip_note "core ring: LOI vi tri - hop {$rb} nm khong nam trong khe [um $IO_H_NM]..[um $CORE_MARGIN_NM]"
    }
    # Block ring quanh top_soc (noi chan PG cua core).
    addRing -nets {VDD VSS} -type block_rings -around each_block \
        -layer {top M8 bottom M8 left M9 right M9} \
        -width [um $RING_W_NM] -spacing [um $RING_S_NM] -offset [um $RING_OFFSET_NM]

    # Stripe chi o M8/M9, via chi giua M8 <-> M9 (khong khoan xuong M1).
    catch {setAddStripeMode -stacked_via_bottom_layer M8 -stacked_via_top_layer M9}
    # Bien: dung mep NGOAI core ring (stripe phu het ring -> co via, khong thua
    # dau).  Run 2026-12-19 dung IO_H + 0.5 um: 238 dau stripe M8/M9 treo
    # (IMPVFC-94) trong khe giua ring va pad.
    set rb [chip_ring_bbox]
    if {[llength $rb] == 4} {
        set lo [expr {min([lindex $rb 0], [lindex $rb 1])}]
        set hi [expr {max([lindex $rb 2], [lindex $rb 3])}]
    } else {
        set rw [expr {(4 * $CORE_RING_BITS - 1) * $RING_W_NM}]  ;# W = S
        set lo [expr {$IO_H_NM + ($CORE_GAP_NM - $rw) / 2}]
        set hi [expr {$DIE_NM - $lo}]
        chip_note "CANH BAO: khong doc duoc hop core ring - uoc tinh [um $lo]..[um $hi]"
    }
    chip_note "stripe tu mep ngoai core ring: [um $lo] .. [um $hi]"
    # Hop cua top_soc + block ring (stripe khong di vao).
    set BX0 [expr {$CORE_X0 - $RING_SPAN_NM}]
    set BY0 [expr {$CORE_Y0 - $RING_SPAN_NM}]
    set BX1 [expr {$CORE_X1 + $RING_SPAN_NM}]
    set BY1 [expr {$CORE_Y1 + $RING_SPAN_NM}]
    # Mep trong cua block ring: stripe tren/duoi (hoac trai/phai) cat vao ring do.
    set IX0 [expr {$CORE_X0 - $RING_OFFSET_NM}]
    set IY0 [expr {$CORE_Y0 - $RING_OFFSET_NM}]
    set IX1 [expr {$CORE_X1 + $RING_OFFSET_NM}]
    set IY1 [expr {$CORE_Y1 + $RING_OFFSET_NM}]
    set CB0 $CORE_MARGIN_NM
    set CB1 [expr {$DIE_NM - $CORE_MARGIN_NM}]
    # M9 doc: trai / phai top_soc (cao het), tren / duoi top_soc.  Tren / duoi
    # chi trong [IX0, IX1] (giua hai canh doc cua block ring): run 2026-12-19
    # lay [BX0, BX1] -> cap stripe dau de mot phan len canh M9 cua block ring,
    # MINSTEP M9 o (342.68, 844.13) / (342.68, 419.04).
    set v_areas [list \
        [list $CB0 $lo $BX0 $hi] [list $BX1 $lo $CB1 $hi] \
        [list $IX0 $IY1 $IX1 $hi] [list $IX0 $lo $IX1 $IY0]]
    # M8 ngang: tren / duoi top_soc (rong het), trai / phai top_soc chi trong
    # [IY0, IY1] (cung ly do, MINSTEP M8 o (341.28, 424.04)).
    set h_areas [list \
        [list $lo $BY1 $hi $CB1] [list $lo $CB0 $hi $BY0] \
        [list $lo $IY0 $IX0 $IY1] [list $IX1 $IY0 $hi $IY1]]
    set n0 [chip_swire_count VDD]
    foreach a $v_areas {
        lassign $a x0 y0 x1 y1
        if {$x1 - $x0 < $STRIPE_PITCH_NM || $y1 - $y0 < $STRIPE_PITCH_NM} { continue }
        chip_try "stripe M9 [um $x0],[um $y0]" [list [list addStripe -nets {VDD VSS} \
            -layer M9 -direction vertical -width [um $STRIPE_W_NM] \
            -spacing [um $STRIPE_S_NM] -set_to_set_distance [um $STRIPE_PITCH_NM] \
            -start_offset 5.0 -area [list [um $x0] [um $y0] [um $x1] [um $y1]]]]
    }
    foreach a $h_areas {
        lassign $a x0 y0 x1 y1
        if {$x1 - $x0 < $STRIPE_PITCH_NM || $y1 - $y0 < $STRIPE_PITCH_NM} { continue }
        chip_try "stripe M8 [um $x0],[um $y0]" [list [list addStripe -nets {VDD VSS} \
            -layer M8 -direction horizontal -width [um $STRIPE_W_NM] \
            -spacing [um $STRIPE_S_NM] -set_to_set_distance [um $STRIPE_PITCH_NM] \
            -start_offset 5.0 -area [list [um $x0] [um $y0] [um $x1] [um $y1]]]]
    }
    chip_note "stripe: special wire VDD $n0 -> [chip_swire_count VDD]"
}

chip_step "sroute" {
    set before [list [chip_swire_count VDD] [chip_swire_count VSS]]
    # Chan PG M8/M9 cua top_soc -> block ring.  (8 short voi OBS cua u_core
    # o run 2026-12-19: top_soc.lef xuat bang -noCutObs, OBS phu kin ca chan PG.
    # Da doi sang -cutObsMinSpacing o KHOI 16 mcu_v2 - can xuat lai top_soc.lef.)
    chip_try "sroute blockPin" {
        {sroute -connect {blockPin} -nets {VDD VSS} -blockPin useLef \
             -blockPinTarget {nearestTarget} -layerChangeRange {M8 M9} \
             -allowLayerChange 1 -allowJogging 1}
        {sroute -connect {blockPin} -nets {VDD VSS} -layerChangeRange {M8 M9}}
    }
    # Pad nguon -> core ring ngay sat pad: doan ngan thang.  Can PORT CLASS CORE
    # tren chan M8 cua IO_VDD / IO_VSS (asap7_iolib.lef, write_lef.CORE_PORT):
    # run 2026-12-19 lef cu khong co -> IMPSR-1256, "sroute created 0 wire" ma
    # van ghi OK.  Nay dem day: bo tham so nao khong tao day thi thu bo sau.
    set n_pad0 [expr {[chip_swire_count VDD] + [chip_swire_count VSS]}]
    set pad_ok ""
    foreach v {
        {sroute -connect {padPin} -nets {VDD VSS} -padPinPortConnect {allPort oneGeom} \
             -padPinTarget {ring} -layerChangeRange {M8 M9} \
             -allowLayerChange 1 -allowJogging 0}
        {sroute -connect {padPin} -nets {VDD VSS} -padPinPortConnect {allPort allGeom} \
             -padPinTarget {nearestTarget} -layerChangeRange {M8 M9} \
             -allowLayerChange 1 -allowJogging 1}
        {sroute -connect {padPin} -nets {VDD VSS}}
    } {
        if {[catch {uplevel #0 $v} err]} {
            puts "CHIP: sroute padPin thu '$v' loi: $err"
            continue
        }
        set n_pad [expr {[chip_swire_count VDD] + [chip_swire_count VSS] - $n_pad0}]
        if {$n_pad > 0} { set pad_ok $v; break }
        puts "CHIP: sroute padPin '$v' tao 0 day"
    }
    if {$pad_ok ne ""} {
        chip_note "sroute padPin: OK, $n_pad day ($pad_ok)"
    } else {
        chip_note "sroute padPin: LOI - 0 day tu pad nguon toi core ring (lef pad co PORT CLASS CORE chua? sinh lai: python -I Asap7/Script/iolib/gen_iolib.py)"
    }
    # Nguon cho row (xem STD_M5_*): followpin M1 khong via, roi stripe M5 hep
    # chong via M1 -> M8.  Tat ca hai: CHIP_RAILS=0.
    if {![info exists ::env(CHIP_RAILS)] || $::env(CHIP_RAILS) ne "0"} {
        setSrouteMode -reset
        catch {setSrouteMode -viaConnectToShape {noshape}}
        chip_try "sroute followpin" {
            {sroute -connect {corePin} -nets {VDD VSS} -corePinCheckStdcellGeoms \
                 -allowJogging 0 -allowLayerChange 0}
            {sroute -connect {corePin} -nets {VDD VSS} -allowJogging 0 -allowLayerChange 0}
        }
        setSrouteMode -reset
        # Stripe M5 chi trong vung row [CB0, CB1] (run 19:07 lay [lo, hi] cua
        # core ring -> 212 dau M5 treo o y 124.02), tranh keepout quanh top_soc.
        set m5_areas [list \
            [list $CB0 $CB0 $KO_X0 $CB1] [list $KO_X1 $CB0 $CB1 $CB1] \
            [list $KO_X0 $KO_Y1 $KO_X1 $CB1] [list $KO_X0 $CB0 $KO_X1 $KO_Y0]]
        set pg_vias {}
        foreach v $STD_PG_STACK_VIAS {
            if {[llength [dbGet -e head.vias.name $v]] > 0} { lappend pg_vias $v }
        }
        set n_m5 0
        foreach a $m5_areas {
            lassign $a x0 y0 x1 y1
            if {$x1 - $x0 < $STD_M5_PITCH_NM || $y1 - $y0 < $STD_M5_PITCH_NM} { continue }
            set x0 [snap_up $x0 $STD_M5_GRID_NM]
            set area [list [um $x0] [um $y0] [um $x1] [um $y1]]
            set base [list addStripe -nets {VDD VSS} -layer M5 -direction vertical \
                -width [um $STD_M5_W_NM] -spacing [um $STD_M5_S_NM] \
                -set_to_set_distance [um $STD_M5_PITCH_NM] \
                -start_offset [um [expr {10 * $STD_M5_GRID_NM}]] -area $area]
            # Innovus reset mode sau moi addStripe -> dat lai tung lan (mcu_v2).
            set pre [list setAddStripeMode -reset]
            set mode [list setAddStripeMode -allow_jog none -allow_nonpreferred_dir none \
                -break_at none -stacked_via_bottom_layer M1 -stacked_via_top_layer M8]
            set vp [expr {[llength $pg_vias] ? \
                [list setViaGenMode -disable_via_merging true -viarule_preference $pg_vias] : {}}]
            set ok [chip_try "stripe M5 [um $x0],[um $y0]" [list \
                [join [list $pre $mode $vp [concat $base {-snap_wire_center_to_grid Grid}]] "\n"] \
                [join [list $pre $mode $vp $base] "\n"] \
                [join [list $pre $mode $base] "\n"]]]
            if {$ok ne ""} { incr n_m5 }
            catch {setViaGenMode -reset}
        }
        setAddStripeMode -reset
        chip_note "stripe M5 std cell: $n_m5 vung, via [expr {[llength $pg_vias] ? $pg_vias : {mac dinh}}]"
    } else {
        chip_note "rail M1 + stripe M5: BO QUA (CHIP_RAILS=0)"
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

# ----------------------------------------------------------------- DECAP + FILLER
chip_step "decap + filler" {
    set have [dbGet -e head.libCells.name]
    set decaps {}
    foreach c $STD_DECAPS { if {$c in $have} { lappend decaps $c } }
    set fills {}
    foreach c $STD_FILLERS { if {$c in $have} { lappend fills $c } }
    if {[llength $decaps]} {
        # Decap lap truoc (cell lon nhat truoc), filler lap khe nho con lai.
        if {[catch {addFiller -cell $decaps -prefix CHIP_DECAP} err]} {
            chip_note "addFiller decap loi: $err"
        }
    } else {
        chip_note "CANH BAO: LEF khong co cell decap nao trong {$STD_DECAPS}"
    }
    if {[catch {addFiller -cell $fills -prefix CHIP_FILLER} err]} {
        chip_note "addFiller filler loi: $err"
    }
    foreach net {VDD VSS} {
        globalNetConnect $net -type pgpin -pin $net -inst * -verbose
    }
    applyGlobalNets
    chip_note "decap: [llength [dbGet -e top.insts.name CHIP_DECAP*]] ($decaps), filler: [llength [dbGet -e top.insts.name CHIP_FILLER*]]"
}

# ----------------------------------------------------------------- KIEM (chi bao cao)
proc chip_drc {rpt} {
    set drc_n "?"
    if {![catch {verify_drc -limit 100000 -report $rpt}]} {
        if {![catch {open $rpt r} f]} {
            set t [read $f]
            close $f
            if {[regexp {(\d+)\s+[Vv]iol} $t -> n]} {
                set drc_n $n
            } elseif {[regexp -nocase {no drc violations} $t]} {
                set drc_n 0
            }
        }
    }
    return $drc_n
}
chip_step "kiem tra (khong chan)" {
    # DRC TRUOC metal fill: chi loi that cua thiet ke.
    chip_note "verify_drc: [chip_drc reports/drc.rpt] vi pham (reports/drc.rpt)"
    catch {verifyConnectivity -type regular -error 100000 -report reports/conn_signal.rpt}
    catch {verifyConnectivity -nets {VDD VDDIO VSS} -type special -error 100000 \
               -report reports/conn_pg.rpt}
    chip_note "connectivity: reports/conn_signal.rpt, reports/conn_pg.rpt"
    catch {checkPlace reports/check_place.rpt}
}

# ----------------------------------------------------------------- METAL FILL
# MAC DINH BAT (CHIP_METAL_FILL=0 de tat).  Run 2026-12-19 03:07 goi
# addMetalFill voi tham so MAC DINH -> hinh 2 x 10 um lech track / sai rong tren
# lop RIGHTWAYONGRIDONLY + WIDTHTABLE cua ASAP7, ca trong hang pad: 98872
# OFFGRID + 1022 WIDTH.  Nay dung bo so setMetalFill cua mcu_v2
# (soc_fp_config.tcl SOC_FILL_LAYERS_1X, lay tu sram_axi: cung PDK / Innovus
# 23.14, drc_after_fill = "No DRC violations"), -snap -squareShape, va chi fill
# trong hang pad (-area).  DRC truoc fill: drc.rpt; sau fill: drc_fill.rpt.
#   layer wmin  wmax  decr  lmin  lmax gap   active minD maxD prefD
set CHIP_FILL_LAYERS {
    M1    0.018 0.234 0.072 0.037 1.25 0.036 0.036  25   60   40
    M2    0.018 0.234 0.072 0.037 1.25 0.036 0.036  25   60   40
    M3    0.018 0.234 0.072 0.037 1.25 0.036 0.036  25   60   40
    M4    0.024 0.312 0.096 0.096 1.25 0.048 0.048  10   35   25
    M5    0.024 0.312 0.096 0.096 1.25 0.048 0.048  15   90   25
    M6    0.032 0.416 0.128 0.128 1.25 0.075 0.075  25   55   40
    M7    0.032 0.416 0.128 0.128 1.25 0.075 0.075  25   55   40
    M8    0.040 0.625 0.040 0.240 1.25 0.160 0.160  25   55   40
    M9    0.040 0.625 0.040 0.240 1.25 0.160 0.160  25   55   40
}
if {![info exists ::env(CHIP_METAL_FILL)] || $::env(CHIP_METAL_FILL) ne "0"} {
    chip_step "metal fill" {
        catch {setMetalFill -reset}
        set fill_layers {}
        foreach {layer wmin wmax decr lmin lmax gap active dmin dmax dpref} $CHIP_FILL_LAYERS {
            setMetalFill -layer $layer \
                -minWidth $wmin -maxWidth $wmax -decrement $decr \
                -minLength $lmin -maxLength $lmax \
                -activeSpacing $active -gapSpacing $gap \
                -minDensity $dmin -maxDensity $dmax -preferredDensity $dpref
            lappend fill_layers $layer
        }
        set fa [list [um $IO_H_NM] [um $IO_H_NM] [um [expr {$DIE_NM - $IO_H_NM}]] \
                     [um [expr {$DIE_NM - $IO_H_NM}]]]
        chip_try "addMetalFill" [list \
            [list addMetalFill -layer $fill_layers -area $fa -snap -squareShape] \
            [list addMetalFill -layer $fill_layers -snap -squareShape]]
        chip_note "verify_drc sau fill: [chip_drc reports/drc_fill.rpt] vi pham (reports/drc_fill.rpt)"
    }
} else {
    chip_note "metal fill: BO QUA (CHIP_METAL_FILL=0)"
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
