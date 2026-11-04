############################################################
## Bien cho buoc Calibre DRC / LVS cua riscv_pipeline (Risc_V, KHONG co SRAM).
## Cung khung HGVAR_* voi mcu/calibre/project_setup.tcl; script dung chung nam
## o mcu/calibre/scripts (Makefile o day include Makefile cua mcu va tro
## CAL_SCRIPTS ve do), con reports/, logs/, run_*/ nam o thu muc nay nen khong
## de len ket qua cua top_soc.
##
## Duong dan thu vien lay tu Risc_V/innovus/tcl/config.tcl - cung file Innovus
## da doc.  Moi bien CAL_* / LVS_* / DRC_* ghi de duoc tu dong lenh make.
############################################################

set CAL_DIR    [file dirname [file normalize [info script]]]
set RISCV_DIR  [file dirname $CAL_DIR]

source [file join $RISCV_DIR innovus tcl config.tcl]

proc cal_env {name default_value} {
    if {[info exists ::env($name)] && $::env($name) ne ""} {
        return $::env($name)
    }
    return $default_value
}

# Deck DRC/LVS do kich thuoc that (1x).  GDS cua ban 4x se bi doc to gap 4.
if {$RISCV_SCALE != 1} {
    error "Calibre chi chay voi RISCV_SCALE=1 (dang la $RISCV_SCALE): deck ASAP7 la 1x"
}

set HGVAR_DESIGN $TOP
set HGVAR_CORES  [cal_env CAL_CORES 4]
# Nhu mcu: -turbo 4 -hyper la dong lenh da lay duoc license tren may nay.
set HGVAR_HYPER  [expr {[cal_env CAL_HYPER 1] ? "-hyper" : ""}]
set HGVAR_CALIBRE [cal_env CALIBRE calibre]
set HGVAR_V2LVS   [cal_env V2LVS v2lvs]
set HGVAR_V2LVS_OPTS [cal_env V2LVS_OPTS "-64 -sn"]

# Dau ra cua steps/08_export.tcl.
set CAL_OUTPUTS [file join $RISCV_DIR innovus outputs]
set HGVAR_SIGNOFF_GDS \
    [file normalize [cal_env CAL_GDS [file join $CAL_OUTPUTS ${TOP}.gds]]]
set HGVAR_SIGNOFF_NETLIST_PWR \
    [file normalize [cal_env CAL_NETLIST [file join $CAL_OUTPUTS ${TOP}_pnr_pg.v]]]
set HGVAR_SIGNOFF_DEF \
    [file normalize [cal_env CAL_DEF [file join $CAL_OUTPUTS ${TOP}_pnr.def]]]

# Chan GDS/DEF cua run 4x cu (2026-08-12) con nam trong outputs/: DEF 4x ghi
# 4000 dbu/um, DEF 1x ghi 1000 (tech LEF 1x).  Chi doc phan dau file DEF.
proc riscv_def_dbu {def_file} {
    if {![file isfile $def_file]} {
        return ""
    }
    set f [open $def_file r]
    set dbu ""
    for {set i 0} {$i < 200 && [gets $f line] >= 0} {incr i} {
        if {[regexp {^\s*UNITS\s+DISTANCE\s+MICRONS\s+(\d+)} $line -> dbu]} {
            break
        }
    }
    close $f
    return $dbu
}
set riscv_def_dbu [riscv_def_dbu $HGVAR_SIGNOFF_DEF]
if {$riscv_def_dbu ne "" && $riscv_def_dbu != 1000} {
    error "$HGVAR_SIGNOFF_DEF ghi $riscv_def_dbu dbu/um, khong phai 1000 cua\
 tech LEF 1x: day la dau ra cua run 4x cu - chay lai Innovus (RISCV_SCALE=1) truoc"
}

# Deck lay ban trong repo (giong mcu).
set CAL_RUL_DIR [file join $RISCV_REPO_ASAP7 asap7sc7p5t_28 rul]
set HGVAR_DRC_RULE_FILE \
    [file normalize [cal_env CAL_DRC_DECK [file join $CAL_RUL_DIR calibreDRC.rul]]]
set HGVAR_LVS_RULE_FILE \
    [file normalize [cal_env CAL_LVS_DECK [file join $CAL_RUL_DIR calibreLVS.rul]]]
set HGVAR_DRC_MAX_RESULTS [cal_env DRC_MAX_RESULTS 1000]

# CDL std cell RVT + LVT; filler/tap khong co CDL -> v2lvs.tcl sinh .SUBCKT
# rong tu LEF cell 1x.  Khong co SRAM nen khong co gi de LVS BOX.
set CAL_CDL_DIR [cal_env CAL_CDL_DIR [file join $PDK_ROOT CDL LVS]]
set HGVAR_STDCELL_CDL [list \
    [file normalize [file join $CAL_CDL_DIR asap7sc7p5t_28_R.cdl]] \
    [file normalize [file join $CAL_CDL_DIR asap7sc7p5t_28_L.cdl]]]
set HGVAR_SRAM_CDL  {}
set HGVAR_FLASH_CDL {}
set HGVAR_STUB_LEFS $CELL_LEFS

set HGVAR_LVS_BOX {}
set HGVAR_LVS_BOX_PHYS [cal_env LVS_BOX_PHYS 0]

set HGVAR_HCELL_LIST_FILE       hcell.list
set HGVAR_LVS_HCELL_LIST_APPEND {}
set HGVAR_LVS_HCELL_LIST_FILES  {}
