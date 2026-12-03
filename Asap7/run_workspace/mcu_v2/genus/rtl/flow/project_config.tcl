############################################################
## Shared MCU / ASAP7 project configuration
############################################################

if {![info exists FLOW_ROOT]} {
    set FLOW_ROOT [file dirname [file dirname [file normalize [info script]]]]
}

set TOP "top_soc"

proc mcu_resolve_path {variable_name environment_names fallback} {
    foreach environment_name $environment_names {
        if {[info exists ::env($environment_name)] &&
            $::env($environment_name) ne ""} {
            return [file normalize $::env($environment_name)]
        }
    }

    upvar #0 $variable_name configured_value
    if {[info exists configured_value] && $configured_value ne ""} {
        return [file normalize $configured_value]
    }

    return [file normalize $fallback]
}

proc mcu_genus_collateral_root_is_complete {root} {
    return [expr {
        [file isfile [file join $root asap7sc7p5t_28 LIB CCS \
            asap7sc7p5t_SIMPLE_RVT_TT_ccs_211120.lib]] &&
        [file isfile [file join $root asap7sc7p5t_28 LEF asap7sc7p5t_28_R_1x_220121a.lef]]
    }]
}

# These revisions are the collateral baseline used to build this flow.
set ASAP7_STDCELL_REVISION "f970bd3c3292b79ae4d022a3ec80533534614066"
set ASAP7_SRAM_REVISION    "522eeccbccefcd66e61893fa1059df24d95e9f86"

set ASAP7_ROOT_SOURCE ""
if {[info exists ::env(ASAP7_ROOT)] && $::env(ASAP7_ROOT) ne ""} {
    set ASAP7_ROOT [file normalize $::env(ASAP7_ROOT)]
    set ASAP7_ROOT_SOURCE "environment ASAP7_ROOT"
} elseif {[info exists ::env(ASAP7_HOME)] && $::env(ASAP7_HOME) ne ""} {
    set ASAP7_ROOT [file normalize $::env(ASAP7_HOME)]
    set ASAP7_ROOT_SOURCE "environment ASAP7_HOME"
} elseif {[info exists ASAP7_ROOT] && $ASAP7_ROOT ne ""} {
    set ASAP7_ROOT [file normalize $ASAP7_ROOT]
    set ASAP7_ROOT_SOURCE "Tcl variable ASAP7_ROOT"
} else {
    set repository_asap7_root \
        [file normalize [file join $FLOW_ROOT .. .. asap7]]
    set root_candidates [list \
        $repository_asap7_root \
        /home/user1/Desktop/asap7]

    set ASAP7_ROOT ""
    foreach candidate $root_candidates {
        if {[mcu_genus_collateral_root_is_complete $candidate]} {
            set ASAP7_ROOT [file normalize $candidate]
            set ASAP7_ROOT_SOURCE "auto-detected complete collateral"
            break
        }
    }

    if {$ASAP7_ROOT eq ""} {
        foreach candidate $root_candidates {
            if {[file isdirectory $candidate]} {
                set ASAP7_ROOT [file normalize $candidate]
                set ASAP7_ROOT_SOURCE "auto-detected incomplete collateral"
                break
            }
        }
    }

    if {$ASAP7_ROOT eq ""} {
        set ASAP7_ROOT [file normalize /home/user1/Desktop/asap7]
        set ASAP7_ROOT_SOURCE "legacy fallback"
    }
}

set STDCELL_ROOT [mcu_resolve_path STDCELL_ROOT \
    {ASAP7_STDCELL_ROOT} \
    [file join $ASAP7_ROOT asap7sc7p5t_28]]
set SRAM_ROOT [mcu_resolve_path SRAM_ROOT \
    {ASAP7_SRAM_ROOT} \
    [file join $ASAP7_ROOT asap7_sram_0p0]]

set STD_LIB_DIR [mcu_resolve_path STD_LIB_DIR \
    {ASAP7_STD_LIB_DIR} \
    [file join $STDCELL_ROOT LIB CCS]]
set STD_LIBS [list \
    [file join $STD_LIB_DIR asap7sc7p5t_SIMPLE_RVT_TT_ccs_211120.lib] \
    [file join $STD_LIB_DIR asap7sc7p5t_INVBUF_RVT_TT_ccs_220122.lib] \
    [file join $STD_LIB_DIR asap7sc7p5t_AO_RVT_TT_ccs_211120.lib] \
    [file join $STD_LIB_DIR asap7sc7p5t_OA_RVT_TT_ccs_211120.lib] \
    [file join $STD_LIB_DIR asap7sc7p5t_SEQ_RVT_TT_ccs_220123.lib] \
    [file join $STD_LIB_DIR asap7sc7p5t_SIMPLE_LVT_TT_ccs_211120.lib] \
    [file join $STD_LIB_DIR asap7sc7p5t_INVBUF_LVT_TT_ccs_220122.lib] \
    [file join $STD_LIB_DIR asap7sc7p5t_AO_LVT_TT_ccs_211120.lib] \
    [file join $STD_LIB_DIR asap7sc7p5t_OA_LVT_TT_ccs_211120.lib] \
    [file join $STD_LIB_DIR asap7sc7p5t_SEQ_LVT_TT_ccs_220123.lib]]

# -----------------------------------------------------------------------------
# F2 - danh sach thu vien cho hai goc con lai.
#
# ASAP7 phat hanh cung mot bo file cho ca ba goc, ten chi khac hai chu:
#   asap7sc7p5t_AO_RVT_TT_ccs_211120.lib
#   asap7sc7p5t_AO_RVT_SS_ccs_211120.lib
#   asap7sc7p5t_AO_RVT_FF_ccs_211120.lib
# nen suy ra bang thay chuoi thay vi liet ke lai hai lan muoi dong. Neu ban PDK
# tren may khong co du SS/FF thi genus.tcl phat hien va quay ve mot goc, khong
# gay flow - xem khoi F2 trong tcl/genus.tcl.
#
# CANH BAO: `srambank_256x4x32_6t122.lib` va `srambank_128x4x20_6t122.lib` chi
# duoc sinh o MOT goc. Ca ba library_set deu tro toi cung hai file do, nen do
# tre cua 84 macro KHONG doi theo goc. Day la gioi han cua PDK, khong phai loi cau hinh - phai nho dieu nay khi
# doc ket qua hold o goc FF.
# -----------------------------------------------------------------------------
proc mcu_corner_lib_list {libs corner} {
    set out {}
    foreach lib $libs {
        lappend out [string map [list "_TT_ccs_" "_${corner}_ccs_"] $lib]
    }
    return $out
}
set STD_LIBS_SS [mcu_corner_lib_list $STD_LIBS SS]
set STD_LIBS_FF [mcu_corner_lib_list $STD_LIBS FF]

# -----------------------------------------------------------------------------
# Ti le hinh hoc: 1 = kich thuoc that 7 nm (mac dinh), 4 = ban phong to 4x.
#
# ASAP7 ship CA HAI bo: tech LEF, LEF cell, LEF SRAM va QRC deu co ban 1x va
# ban 4x.  Ban 4x co de cong cu APR ban quyen hoc thuat chay duoc; server nay
# co license invs_7nm (Innovus_7nm_Opt, smoke_1x.tcl 2026-09-25 lay duoc) nen
# chay thang 1x.  Giu 4 lam moc doi chieu voi cac run 4x cu (2026-09-17..22).
#
# Tech LEF 1x la 1000 dbu/um (1 dbu = 1 nm = MANUFACTURINGGRID), 4x la 4000.
# Doi bien nay phai chay lai tu Genus: moi so hinh hoc cua floorplan nhan theo.
#   export MCU_SCALE=4
# -----------------------------------------------------------------------------
set MCU_SCALE 1
if {[info exists ::env(MCU_SCALE)] && $::env(MCU_SCALE) ne ""} {
    set MCU_SCALE $::env(MCU_SCALE)
}
if {$MCU_SCALE ne "1" && $MCU_SCALE ne "4"} {
    error "MCU_SCALE phai la 1 hoac 4, dang la '$MCU_SCALE'"
}
if {$MCU_SCALE == 1} {
    set mcu_tech_lef_name asap7_tech_1x_201209.lef
    set mcu_cell_lef_dir  [file join $STDCELL_ROOT LEF]
    set mcu_cell_lef_tag  1x
    set mcu_qrc_name      qrcTechFile_typ03_unscaledV02
} else {
    set mcu_tech_lef_name asap7_tech_4x_201209.lef
    set mcu_cell_lef_dir  [file join $STDCELL_ROOT LEF scaled]
    set mcu_cell_lef_tag  4x
    set mcu_qrc_name      qrcTechFile_typ03_scaled4xV06
}

# LEF 1x DA SUA nam trong repo (Asap7/asap7/asap7sc7p5t_28/techlef_misc), sinh
# boi innovus/scripts/make_1x_lef.py tu nhung file 4x da chay sach:
#   asap7_tech_1x_201209.fixed.lef   = tech 1x goc + cac sua cua ban 4x repo
#                                      (tat LEF58_ENCLOSURE V3/V4/V5, V6, M7, Pad)
#   srambank_<m>.fixed.lef           = LEF SRAM 4x cua repo chia 4
# Nam trong repo nen git pull la co tren may chay Innovus.  Thieu thi quay ve
# file goc cua PDK va IN CANH BAO: tech 1x goc co Pad pitch 0.08 (IMPTR-2101)
# va LEF58_ENCLOSURE V3/V4 lam mat via rail M1->M5.
set MCU_REPO_LEF_DIR [file normalize \
    [file join $FLOW_ROOT .. .. asap7 asap7sc7p5t_28 techlef_misc]]
proc mcu_repo_lef {name fallback} {
    if {$::MCU_SCALE == 1} {
        set repo [file join $::MCU_REPO_LEF_DIR $name]
        if {[file isfile $repo]} {
            return $repo
        }
        puts "WARNING: khong co $repo (sinh bang innovus/scripts/make_1x_lef.py)\
 - dung file goc $fallback"
    }
    return $fallback
}

set TECH_LEF [mcu_resolve_path TECH_LEF \
    {ASAP7_TECH_LEF_FILE} \
    [mcu_repo_lef asap7_tech_1x_201209.fixed.lef \
        [file join $STDCELL_ROOT techlef_misc $mcu_tech_lef_name]]]
set RVT_CELL_LEF [mcu_resolve_path RVT_CELL_LEF \
    {ASAP7_RVT_LEF_FILE} \
    [file join $mcu_cell_lef_dir "asap7sc7p5t_28_R_${mcu_cell_lef_tag}_220121a.lef"]]
set LVT_CELL_LEF [mcu_resolve_path LVT_CELL_LEF \
    {ASAP7_LVT_LEF_FILE} \
    [file join $mcu_cell_lef_dir "asap7sc7p5t_28_L_${mcu_cell_lef_tag}_220121a.lef"]]
set CELL_LEFS [list \
    $RVT_CELL_LEF \
    $LVT_CELL_LEF]
# QRC 1x la V02, 4x la V06 - hai phien ban khac nhau, khong chi khac ti le.
set QRC_FILE [mcu_resolve_path QRC_FILE \
    {ASAP7_QRC_FILE} \
    [file join $STDCELL_ROOT qrc $mcu_qrc_name]]

# Two generated SRAM masters (asap7_sram_0p0 @522eecc ships 36 variants,
# 64/128/256 rows x 4 x 16..80 bits, all with the same pins):
#   srambank_256x4x32_6t122 : 1024 words x 32 bits = 4 KiB, LEF 30.348 x 43.2 (1x)
#   srambank_128x4x20_6t122 :  512 words x 20 bits,         LEF 16.000 x 30.24 (1x)
# Ban 4x lon gap 4.  preflight.tcl so SIZE trong LEF voi so nay x MCU_SCALE.
# mcu_v2: macro OpenFinRAM.  So nay chi la gia tri dau; ngay duoi khoi duong
# dan LEF, SIZE THAT doc tu macros/<m>.lef (mcu_ofr_lef_size) se ghi de len.
# 256x32: run 2026-12-03 19:15 cho SIZE 30.888 x 50.328 (1x).
set SRAM_SIZE_1X     {30.888 50.328}
set SRAM_TAG_SIZE_1X {0 0}
#
# Macro budget, 256x4x32 (SRAM_MASTER) = 80:
#   main AXI RAM 256 KiB : 64, as 2 x 128 KiB slave ports of 32
#   I-cache data 16 KiB  : 2 ways x 2 = 4
#   D-cache data 16 KiB  : 2 ways x 2 = 4
#   ITCM / DTCM 16 KiB   : 4 + 4
# Macro budget, 128x4x20 (SRAM_TAG_MASTER) = 4:
#   I-cache tag : 2 ways x 1 (512 sets x 19 bits)
#   D-cache tag : 2 ways x 1
#
# The tags used to sit in 256x4x32 as well, at 29.7% use (512 x 19 of
# 1024 x 32).  128x4x20 holds them at 95% and is 7741 um^2 instead of 20976,
# about 52900 um^2 less over the 4 tag macros.  Every way still needs its own
# macro so a lookup can read all ways in one cycle.
#
# The caches were 32 KiB (10 + 12 = 22 macros).  For an IoT-class workload the
# extra 16 KiB per cache buys roughly 1-2 % hit rate while costing 8 macros of
# area and the leakage of their tag arrays, so both were halved.
set SRAM_MASTER         "sram_x256x32x1"
set SRAM_TAG_MASTER     "sram_x128x20x1"
set SRAM_MACRO_BYTES    [expr {1024 * 4}]

set SRAM_RAM_COUNT        64
set SRAM_ICACHE_COUNT     4
set SRAM_DCACHE_COUNT     4
set SRAM_ITCM_COUNT       4
set SRAM_DTCM_COUNT       4
set SRAM_ICACHE_TAG_COUNT 2
set SRAM_DCACHE_TAG_COUNT 2
set SRAM_CACHE_COUNT    [expr {$SRAM_ICACHE_COUNT + $SRAM_DCACHE_COUNT}]
set SRAM_TCM_COUNT      [expr {$SRAM_ITCM_COUNT + $SRAM_DTCM_COUNT}]
set SRAM_EXPECTED_COUNT [expr {$SRAM_RAM_COUNT + $SRAM_CACHE_COUNT + $SRAM_TCM_COUNT}]
set SRAM_TAG_EXPECTED_COUNT [expr {$SRAM_ICACHE_TAG_COUNT + $SRAM_DCACHE_TAG_COUNT}]
set SRAM_CAPACITY_BYTES [expr {$SRAM_RAM_COUNT * $SRAM_MACRO_BYTES}]

# Floorplan grids, left to right: RAM island at the core edge, then the cache
# island (cache data + TCM, the 400 MHz macros), then one column of tag macros
# next to the logic block, since the tag compare is on the cache hit path.
#   RAM   : 8 x 8 = 64 x 256x4x32
#   cache : 8 x 2 = 16 x 256x4x32 (4 I-data + 4 D-data + 4 ITCM + 4 DTCM)
#   tag   : 4 x 1 =  4 x 128x4x20
# The old cache grid was 8 x 3 for 20 macros (12 cache incl. tags + 8 TCM).
set SRAM_RAM_ROWS       8
set SRAM_RAM_COLS       8
set SRAM_CACHE_ROWS     8
set SRAM_CACHE_COLS     2
set SRAM_TAG_ROWS       4
set SRAM_TAG_COLS       1

# LEF SRAM goc cua ASAP7 co toa do lech manufacturing grid 0.004 va khong khai
# SITE.  LEF la nguon DUY NHAT cua hinh SRAM khi streamOut -outputMacros (ASAP7
# khong ship GDS cho SRAM), nen hinh sai di thang vao GDS -
# soc_require_sram_lef_clean o KHOI 16 chan lai.  scripts/fix_sram_lef.py --fix
# xuat ban da sua ra "<ten>.fixed.lef".
#
# Vi sao doi mac dinh (2026-09-21): run 18:45 dung o KHOI 16 voi
#   "srambank_128x4x20_6t122.lef.4x.lef: 3907 toa do lech manufacturing grid
#    0.004, SITE khong dinh nghia (coreSite)"
# sau khi da chay sach het KHOI 0-15 (~1.5 tieng).  Lan chay sach 02:34 cung
# ngay dung ban .fixed.lef - khac biet duy nhat la shell hom do co export
# ASAP7_SRAM_TAG_LEF_FILE.  Mot bien moi truong phai nho set moi dung thi som
# muon cung quen; de ban da sua lam MAC DINH khi no ton tai.
# Bien moi truong van thang, de con ep ve ban goc khi can so sanh.
proc mcu_prefer_fixed_lef {path} {
    set fixed "[file rootname $path].fixed[file extension $path]"
    if {[file isfile $fixed]} {
        return $fixed
    }
    return $path
}

# 1x: <repo>/<m>.fixed.lef (mcu_repo_lef), roi PDK generated/LEF/<m>.lef.
# 4x: generated/LEF/4xLEF/<m>.lef.4x.lef.
# Ban 1x goc lech luoi CA HAI macro (256x4x32: 11213, 128x4x20: 3908 toa do nua
# nm) va tech LEF 1x la 1000 dbu/um nen nua nm khong bieu dien duoc.  Ban
# <m>.fixed.lef trong repo = ban 4x da route sach chia 4: tag khop ban 1x goc
# tung RECT, lech <= 0.0005 um (make_1x_lef.py --ref).  256x4x32 thi KHONG so
# duoc tung dong vi ban 4x cua repo da doi cau truc (32 wd/dataout, bo sdel;
# ban goc 64/64/5).
proc mcu_sram_lef_path {sram_root master} {
    if {$::MCU_SCALE == 1} {
        return [mcu_repo_lef "$master.fixed.lef" \
            [file join $sram_root generated LEF "$master.lef"]]
    }
    return [file join $sram_root generated LEF 4xLEF "$master.lef.4x.lef"]
}

# -----------------------------------------------------------------------------
# mcu_v2: macro SRAM THAT sinh boi OpenFinRAM (Asap7/Script/sram_gen).
# sram_gen/export_macros.sh chep LEF/LIB/GDS vao run_workspace/mcu_v2/macros/:
#   macros/sram_x256x32x1.{lef,lib,gds}   (--num-wls 128 --num-data-bits 32)
#   macros/sram_x128x20x1.{lef,lib,gds}   (--num-wls 64  --num-data-bits 20)
# LEF/GDS cua OpenFinRAM la 1x, dung voi MCU_SCALE=1 (mac dinh).  MCU_SCALE=4
# can macros/<m>.4x.lef (innovus/scripts/scale_lef.py <in> <out> 4).
# .lib chi la UOC LUONG (OpenFinRAM --skip-characterization: TT, clk->Q 0.218 ns
# hang so): timing qua macro de dinh huong, KHONG phai signoff.
# -----------------------------------------------------------------------------
set MCU_MACRO_DIR [mcu_resolve_path MCU_MACRO_DIR {MCU_MACRO_DIR}     [file join $FLOW_ROOT macros]]
# Noi macro dang nam trong repo (nguoi dung chep tay 2026-12-03):
#   Asap7/Script/sram_gen/macros/<m>/<m>.{lef,lib,gds}
set MCU_OFR_MACRO_DIR [mcu_resolve_path MCU_OFR_MACRO_DIR {MCU_OFR_MACRO_DIR}     [file join $FLOW_ROOT .. .. Script sram_gen macros]]
# Tim file macro: macros/<m>.<ext> cua mcu_v2 (export_macros.sh) truoc, roi
# Script/sram_gen/macros/<m>/<m>.<ext>.
proc mcu_ofr_file {master ext} {
    foreach f [list [file join $::MCU_MACRO_DIR "$master.$ext"]                     [file join $::MCU_OFR_MACRO_DIR $master "$master.$ext"]] {
        if {[file isfile $f]} { return [file normalize $f] }
    }
    return [file normalize [file join $::MCU_OFR_MACRO_DIR $master "$master.$ext"]]
}
proc mcu_ofr_lef {master} {
    if {$::MCU_SCALE == 1} {
        # <m>.abs.lef = abstract chi tiet sinh tu GDS (innovus/scripts/
        # ofr_lef_abstract.py): OBS M3/M4/M5 theo hinh that, rail M4 la chan
        # vdd/vss.  LEF goc OpenFinRAM phu OBS kin M1..M5 -> D/Q khong route
        # duoc, khong dat duoc cap M5 nguon tren than.
        set abs [mcu_ofr_file $master abs.lef]
        if {[file isfile $abs]} {
            return $abs
        }
        puts "WARNING: khong co $abs - dung LEF goc OpenFinRAM (OBS kin M1..M5)"
        return [mcu_ofr_file $master lef]
    }
    return [mcu_ofr_file $master 4x.lef]
}
# SIZE w h cua LEF, quy ve micron 1x ({} neu chua co file).
proc mcu_ofr_lef_size {lef} {
    if {![file isfile $lef]} { return {} }
    set fp [open $lef r]; set t [read $fp]; close $fp
    if {[regexp {SIZE\s+([0-9.]+)\s+BY\s+([0-9.]+)} $t -> w h]} {
        return [list [expr {$w / double($::MCU_SCALE)}] \
                     [expr {$h / double($::MCU_SCALE)}]]
    }
    return {}
}

set SRAM_LIB [mcu_resolve_path SRAM_LIB {ASAP7_SRAM_LIB_FILE} \
    [mcu_ofr_file $SRAM_MASTER lib]]
set SRAM_LEF [mcu_resolve_path SRAM_LEF {ASAP7_SRAM_LEF_FILE} \
    [mcu_ofr_lef $SRAM_MASTER]]
set SRAM_GDS [mcu_resolve_path SRAM_GDS {ASAP7_SRAM_GDS_FILE} \
    [mcu_ofr_file $SRAM_MASTER gds]]

set SRAM_TAG_LIB [mcu_resolve_path SRAM_TAG_LIB {ASAP7_SRAM_TAG_LIB_FILE} \
    [mcu_ofr_file $SRAM_TAG_MASTER lib]]
set SRAM_TAG_LEF [mcu_resolve_path SRAM_TAG_LEF {ASAP7_SRAM_TAG_LEF_FILE} \
    [mcu_ofr_lef $SRAM_TAG_MASTER]]
set SRAM_TAG_GDS [mcu_resolve_path SRAM_TAG_GDS {ASAP7_SRAM_TAG_GDS_FILE} \
    [mcu_ofr_file $SRAM_TAG_MASTER gds]]

# Chan nguon cua macro OpenFinRAM ten chu thuong (vdd/vss), std cell la VDD/VSS.
set SRAM_PG_PINS {vdd vss}

foreach {var lef} [list SRAM_SIZE_1X $SRAM_LEF SRAM_TAG_SIZE_1X $SRAM_TAG_LEF] {
    set sz [mcu_ofr_lef_size $lef]
    if {[llength $sz] == 2} { set $var $sz }
}

# Ca hai .lib SRAM chi co o goc TT; ca ba library_set dung chung.
set ALL_TIMING_LIBS    [concat $STD_LIBS    [list $SRAM_LIB $SRAM_TAG_LIB]]
set ALL_TIMING_LIBS_SS [concat $STD_LIBS_SS [list $SRAM_LIB $SRAM_TAG_LIB]]
set ALL_TIMING_LIBS_FF [concat $STD_LIBS_FF [list $SRAM_LIB $SRAM_TAG_LIB]]

# -----------------------------------------------------------------------------
# Power intent - mien tat duoc PD_ACC (CORDIC + ASCON/TRNG), giai doan 2.
#
#   MCU_POWER_INTENT = 1 (mac dinh): Genus doc upf/top_soc.upf, chen 71 cell
#     isolation; Innovus doc cung file, dat fence PD_ACC + chuoi header switch
#     (KHOI 8B).  RTL duoc doc voi `define MCU_UPF (pd_iso_cell thanh day noi,
#     pd_power_switch giu cho BUFx2 cho net ack).
#   MCU_POWER_INTENT = 0: flow cu, mot mien, isolation la AND/OR trong RTL.
#     export MCU_POWER_INTENT=0
# Phai chay lai tu Genus khi doi: netlist hai che do khac nhau.
#
# ASAP7 7.5T khong co cell switch / isolation -> 3 cell tu lam trong
# upf/cells (mo hinh viet tay, xem README.md o do).  Chi co LEF 1x.
# -----------------------------------------------------------------------------
set MCU_POWER_INTENT 1
if {[info exists ::env(MCU_POWER_INTENT)] && $::env(MCU_POWER_INTENT) ne ""} {
    set MCU_POWER_INTENT [expr {$::env(MCU_POWER_INTENT) ? 1 : 0}]
}
set MCU_UPF_DIR [file normalize [file join $FLOW_ROOT upf]]
set MCU_UPF_FILE [mcu_resolve_path MCU_UPF_FILE {MCU_UPF_FILE} \
    [file join $MCU_UPF_DIR top_soc.upf]]
set LP_CELL_DIR [file join $MCU_UPF_DIR cells]
set LP_CELL_LIBS [list [file join $LP_CELL_DIR asap7_lp_cells_RVT_TT_ccs_hand.lib]]
set LP_CELL_LEF  [file join $LP_CELL_DIR asap7_lp_cells_1x.lef]
# Ten cell va ten chan: UPF (map_*), genus.tcl va innovus KHOI 8B dung chung.
set LP_SWITCH_CELL   HDRSWx1_ASAP7_75t_R
set LP_SWITCH_EN_IN  NSLEEPIN
set LP_SWITCH_EN_OUT NSLEEPOUT
set LP_ISO_CELLS     {ISOLOx1_ASAP7_75t_R ISOHIx1_ASAP7_75t_R}
# 71 bit ra cua pd_acc.v: prdata 32 + 32, pready/pslverr/active x2, irq.
set LP_ISO_EXPECTED  71
set LP_PD_TOP        PD_TOP
set LP_PD_ACC        PD_ACC
set LP_PD_ACC_INST   u_pd_acc
set LP_VDD_ACC       VDD_ACC
set LP_EN_NET        acc_pwr_en
set LP_ACK_NET       acc_pwr_ack
set LP_ISO_NET       acc_iso_en
# BUFx2 giu cho net ack trong netlist Genus (pd_power_switch.v, MCU_UPF).
set LP_ACK_HOLDER    u_sw_acc/u_ack_ph

if {$MCU_POWER_INTENT} {
    if {$MCU_SCALE != 1} {
        error "MCU_POWER_INTENT=1 chi co LEF 1x cho cell tu lam ($LP_CELL_LEF) -\
 dat MCU_SCALE=1 hoac MCU_POWER_INTENT=0"
    }
    set ALL_TIMING_LIBS    [concat $ALL_TIMING_LIBS    $LP_CELL_LIBS]
    set ALL_TIMING_LIBS_SS [concat $ALL_TIMING_LIBS_SS [mcu_corner_lib_list $LP_CELL_LIBS SS]]
    set ALL_TIMING_LIBS_FF [concat $ALL_TIMING_LIBS_FF [mcu_corner_lib_list $LP_CELL_LIBS FF]]
    lappend CELL_LEFS $LP_CELL_LEF
}

# -----------------------------------------------------------------------------
# Derate bu cho goc .lib con thieu cua 84 macro SRAM.
#
# Ba library_set o tren deu tro toi CUNG hai file .lib, nen 84 macro co dung
# mot bo so tre o view_ss, view_tt va view_ff.  Hau qua:
#   - o SS : macro qua NHANH -> setup lac quan.  Run 2026-09-12 05:50 co bon
#            duong te thu 4..7 (4 ps) ket thuc tai u_dtcm/.../u_sram/wd[31],
#            tuc dung o chan du lieu macro; 4 ps do khong that.
#   - o FF : macro qua CHAM -> hold lac quan sau CTS.
#
# Derate duoi day chi ap cho macro, khong dung toi standard cell (chung da co
# .lib rieng tung goc nen derate them la phat hai lan).  Huong luon BI QUAN nen
# no khong bao gio giau duoc mot vi pham - cung lam, la bao thua.
#
# Con so: ASAP7 TT = 0.70 V / 25 C, SS = 0.63 V / 100 C, FF = 0.77 V / 0 C.
# 1.30 / 0.75 la muc thuong dung cho macro thieu goc o muc chenh PVT nay.
# KHI NAO PDK sinh du .lib SRAM cho SS/FF: dat ca hai ve 1.0, roi xoa khoi 9c
# trong genus/tcl/genus.tcl va khoi derate trong innovus/tcl/innovus.tcl.
#
# Genus va Innovus PHAI dung cung hai con so nay, neu khong hold o FF sau CTS
# se lac quan hon setup o SS ma khong ai nhan ra.  Do la ly do chung nam o day
# chu khong nam trong tung flow.
set SRAM_DERATE_SS 1.30
set SRAM_DERATE_FF 0.75

# -----------------------------------------------------------------------------
# Derate bu cho MOT lib std cell goc FF bi dac trung o dien ap thap.
#
# asap7sc7p5t_SIMPLE_RVT_FF_ccs_211120.lib la process FF nhung do o 0.7 V / 25 C
# (header PVT_0P7V_25C, dc_current cua ban ccsn chay -0.7..1.4), trong khi chin
# lib FF con lai la 0.77 V / 0 C.  Kiem tren may Linux 2026-10-11: bang tre dau
# tien = 0.822 x TT; file .7z trong git cua PDK (HEAD 875fd1e) va ban goc tren
# GitHub cung 0.7 V -> KHONG co file dung de thay (innovus/scripts/fix_ff_lib.py).
#
# Hau qua: o view_ff cell cua lib nay (33865 instance, 23.9 % thiet ke) CHAM hon
# silicon FF that -> hold lac quan.  Bu bang derate -early tren dc_ff cho rieng
# cell cua lib nay; huong luon bi quan nhu derate SRAM o tren.
#   - chi -cell_delay: lib SIMPLE khong co cell tuan tu nen khong co cell_check.
#   - khong dung toi -late: dc_ff chi dung cho hold, o do duong late (clock
#     capture) cham hon thuc te la bi quan san.
#
# Con so do bang
#     python3 innovus/scripts/fix_ff_lib.py --derate
# = (FF/TT cua mot lib FF dung dien ap) / (FF/TT cua file nay, 0.839 tren 438
# bang).  Ket qua 2026-10-12:
#   cung Vt RVT, ho cell khac : AO 0.872, OA 0.868, INVBUF 0.886, SEQ 0.857
#   cung cell, Vt khac        : SLVT 0.925, LVT 0.897, SRAM 0.834
# He so giam deu theo Vt, RVT nam giua LVT va SRAM; nhom cung Vt la uoc luong
# sat nhat (~0.87).  0.85 = so nho nhat cua nhom cung Vt lam tron xuong, cung
# che duoc do tan tung cell (~ +/-3 % quanh trung vi).  0.83 la can duoi tuyet
# doi (Vt SRAM cao hon RVT), doi lai them buffer hold.  So TAM 0.90 dung truoc
# do (run Tempus / ECO 2026-10-12 12:34) la lac quan.
# 1.0 = tat.  KHI NAO co lib dung dien ap: dat ve 1.0.
#
# Tempus, Innovus va buoc ECO goi chung mot proc de ba ben khong troi ra khac
# nhau.  Genus KHONG goi: hold chi duoc sua tu sau CTS.
set STD_FF_LOWV_LIB    "asap7sc7p5t_SIMPLE_RVT_FF_ccs_211120"
set STD_FF_LOWV_DERATE 0.85
if {![string is double -strict $STD_FF_LOWV_DERATE] ||
    $STD_FF_LOWV_DERATE <= 0.0 || $STD_FF_LOWV_DERATE > 1.0} {
    error "STD_FF_LOWV_DERATE phai nam trong (0, 1], dang la '$STD_FF_LOWV_DERATE'"
}

proc mcu_ff_lowv_derate_on {} {
    return [expr {$::STD_FF_LOWV_DERATE < 1.0}]
}

# Dat derate tren; tra ve mot cau mo ta de ghi vao file tom tat ("" khi tat).
# Goi SAU derate OCV chung: derate theo doi tuong THAY THE (khong nhan voi)
# derate chung, nen he so OCV early dang dung phai dua vao qua $ocv_early.
# Chi dung lenh chung cua Innovus va Tempus.
proc mcu_apply_ff_lowv_derate {{ocv_early 1.0}} {
    if {![mcu_ff_lowv_derate_on]} {
        return ""
    }
    set lib $::STD_FF_LOWV_LIB
    set factor [format %.4g [expr {$::STD_FF_LOWV_DERATE * $ocv_early}]]
    set lib_cells [get_lib_cells -quiet "$lib/*"]
    set cell_count [sizeof_collection $lib_cells]
    if {$cell_count == 0} {
        error "Derate lib FF dien ap thap: khong co lib cell nao khop '$lib/*' -\
 lib khong duoc nap vao libset_ff, hoac ten library ben trong file khac ten file"
    }

    # Lib cell: cell do optDesign tao them sau nay cung duoc derate.
    if {![catch {set_timing_derate -delay_corner dc_ff -early -cell_delay \
            $factor $lib_cells} derate_err]} {
        return "$cell_count lib cell cua $lib, dc_ff early cell_delay x$factor"
    }

    # Tool khong nhan lib cell: dat tren instance, la dang da chay duoc voi 84
    # macro SRAM.  Cell tao SAU lenh nay khong co derate.
    set inst_count 0
    foreach name [get_object_name $lib_cells] {
        set insts [get_cells -quiet -hierarchical -filter "ref_name == [file tail $name]"]
        if {[sizeof_collection $insts] > 0} {
            set_timing_derate -delay_corner dc_ff -early -cell_delay $factor $insts
            incr inst_count [sizeof_collection $insts]
        }
    }
    if {$inst_count == 0} {
        error "Derate lib FF dien ap thap: set_timing_derate khong nhan lib cell\
 ($derate_err) va khong instance nao dung cell cua $lib"
    }
    return "$inst_count instance dung cell cua $lib, dc_ff early cell_delay x$factor\
 (lib cell bi tu choi: $derate_err; cell tao sau lenh nay KHONG duoc derate)"
}

# Lenh Cadence co the in **ERROR ma khong nem loi Tcl (init_design, analyze_rail
# da tung nhu vay), nen cau tra ve cua proc tren chua phai bang chung.  Dem trong
# file 'report_timing_derate' so dong tre cua dc_ff mang dung he so do:
#    0 = co phan dc_ff nhung khong dong nao mang he so -> derate KHONG co hieu luc
#   -1 = file khong co phan dc_ff nao (hoac khong doc duoc) -> KHONG ket luan duoc
# Cung $ocv_early da dua cho mcu_apply_ff_lowv_derate.
#
# Dinh dang, doc tu run 2026-10-12: derate tren instance in "Cell (leaf): <inst>"
# + " Cell Delay ..."; derate tren lib cell in "LibraryCell: <lib>/<cell>" +
# " Cell_delay ..." (gach duoi).  Tempus 23.15 in ca dc_ss lan dc_ff; Innovus
# 23.14 chi in dc_ss du derate dc_ff CO hieu luc (delay cell SIMPLE_RVT o view_ff
# = x0.916 so voi truoc, cac ho khac x1.000) - nen voi Innovus phai goi them
# 'report_timing_derate -delay_corner dc_ff' roi moi doc.
proc mcu_ff_lowv_derate_reported {rpt {ocv_early 1.0}} {
    if {![file isfile $rpt]} {
        return -1
    }
    # Cung he so ma mcu_apply_ff_lowv_derate dua cho tool ('%.4g'); bao cao in 3
    # so le.  So bang gia tri, sai lech toi nua don vi chu so cuoi: so chuoi
    # 'format %.3f' da bao "KHONG thay" sai o Tempus OCV 2026-10-21 15:04 - tich
    # 0.85 x 0.95 = 0.80749999... ra 0.807, con Tempus in 0.808.
    set want [format %.4g [expr {$::STD_FF_LOWV_DERATE * $ocv_early}]]
    set corner ""
    set seen_ff 0
    set count 0
    set fp [open $rpt r]
    while {[gets $fp line] >= 0} {
        if {[regexp {DC Corner:\s*(\S+)} $line -> corner]} {
            if {$corner eq "dc_ff"} {
                set seen_ff 1
            }
            continue
        }
        if {$corner ne "dc_ff" || ![regexp {^\s*Cell[ _][Dd]elay\s} $line]} {
            continue
        }
        foreach field [regexp -all -inline {\S+} $line] {
            if {[string is double -strict $field] && abs($field - $want) <= 0.0006} {
                incr count
                break
            }
        }
    }
    close $fp
    return [expr {$seen_ff ? $count : -1}]
}

# The macro data/control pins have a 0.320 ns Liberty max-transition.
set SIGNAL_MAX_TRANSITION_PS 300.0
set SIGNAL_MAX_TRANSITION_NS 0.300

puts "============================================================"
puts "MCU ASAP7 CONFIGURATION"
puts " - Root source  : $ASAP7_ROOT_SOURCE"
puts " - ASAP7 root   : $ASAP7_ROOT"
puts " - Stdcell root : $STDCELL_ROOT"
puts " - SRAM root    : $SRAM_ROOT"
puts " - Top          : $TOP"
puts "============================================================"
