############################################################
## Bien Calibre DRC / LVS cho chip_top (chip_v2).  Cung khung HGVAR_* voi
## mcu_v2/calibre/project_setup.tcl; script dung chung o mcu_v2/calibre/scripts
## (Makefile o day dat CAL_SCRIPTS va include Makefile cua mcu_v2, CAL_ROOT =
## thu muc nay nen reports/, logs/, run_*/ khong de len ket qua top_soc).
##
## Khac top_soc (spec §6):
##   * HGVAR_DESIGN chip_top; GDS / netlist / DEF tu chip_v2/innovus/outputs.
##   * Netlist LVS = chip_top_lvs.v (chip_top.tcl ghep top_soc_pnr_pg.v cua
##     mcu_v2 + chip_top_pnr_pg.v): top_soc la LEF macro trong chip.
##   * CDL them Asap7/asap7/iolib/asap7_iolib.cdl (cell IO co LVS ben trong).
##   * LVS_EXTRA_POWER mac dinh VDDIO (+ VDD_ACC neu core co PD_ACC).
##   * SRAM van LVS BOX + EXCLUDE DRC nhu mcu_v2; top_soc KHONG box.
## Ban nhanh 2026-12-18: CHUA CHAY.  DRC con loi M4-M7.AUX.2 da biet o cell IO.
############################################################

set CAL_DIR   [file dirname [file normalize [info script]]]
set CHIP_DIR  [file dirname $CAL_DIR]
set RW_DIR    [file dirname $CHIP_DIR]
set MCU_DIR   [file join $RW_DIR mcu_v2]
set IOLIB_DIR [file normalize [file join $RW_DIR .. asap7 iolib]]

# STDCELL_ROOT, CELL_LEFS, SRAM_*, MCU_POWER_INTENT ... cua mcu_v2.
source [file join $MCU_DIR innovus tcl project_config.tcl]

proc cal_env {name default_value} {
    if {[info exists ::env($name)] && $::env($name) ne ""} {
        return $::env($name)
    }
    return $default_value
}

set HGVAR_DESIGN chip_top
set HGVAR_CORES  [cal_env CAL_CORES 4]
set HGVAR_HYPER  [expr {[cal_env CAL_HYPER 1] ? "-hyper" : ""}]
set HGVAR_CALIBRE [cal_env CALIBRE calibre]
set HGVAR_V2LVS   [cal_env V2LVS v2lvs]
set HGVAR_V2LVS_OPTS [cal_env V2LVS_OPTS "-64 -sn"]

set CAL_OUTPUTS [file join $CHIP_DIR innovus outputs]
set HGVAR_SIGNOFF_GDS \
    [file normalize [cal_env CAL_GDS [file join $CAL_OUTPUTS chip_top.gds]]]
set HGVAR_SIGNOFF_NETLIST_PWR \
    [file normalize [cal_env CAL_NETLIST [file join $CAL_OUTPUTS chip_top_lvs.v]]]
set HGVAR_SIGNOFF_DEF \
    [file normalize [cal_env CAL_DEF [file join $CAL_OUTPUTS chip_top_pnr.def]]]

set CAL_RUL_DIR [file normalize [file join $RW_DIR .. asap7 asap7sc7p5t_28 rul]]
set HGVAR_DRC_RULE_FILE \
    [file normalize [cal_env CAL_DRC_DECK [file join $CAL_RUL_DIR calibreDRC.rul]]]
set HGVAR_LVS_RULE_FILE \
    [file normalize [cal_env CAL_LVS_DECK [file join $CAL_RUL_DIR calibreLVS.rul]]]
set HGVAR_DRC_MAX_RESULTS [cal_env DRC_MAX_RESULTS 1000]
set HGVAR_DRC_EXCLUDE_CELLS [cal_env DRC_EXCLUDE_CELLS [list $SRAM_MASTER $SRAM_TAG_MASTER]]
if {[string toupper $HGVAR_DRC_EXCLUDE_CELLS] eq "NONE"} {
    set HGVAR_DRC_EXCLUDE_CELLS {}
}

set CAL_CDL_DIR [cal_env CAL_CDL_DIR [file join $STDCELL_ROOT CDL LVS]]
set HGVAR_STDCELL_CDL [list \
    [file normalize [file join $CAL_CDL_DIR asap7sc7p5t_28_R.cdl]] \
    [file normalize [file join $CAL_CDL_DIR asap7sc7p5t_28_L.cdl]] \
    [file normalize [file join $IOLIB_DIR asap7_iolib.cdl]]]
set HGVAR_SRAM_CDL  {}
set HGVAR_FLASH_CDL {}
# Stub .SUBCKT rong cho cell khong co CDL (SRAM, filler, tap, cell LP tu lam).
# KHONG dua top_soc.lef vao day: module top_soc co trong chip_top_lvs.v.
set HGVAR_STUB_LEFS [concat $CELL_LEFS [list $SRAM_LEF $SRAM_TAG_LEF]]
if {[info exists LP_CELL_LEF] && [file isfile $LP_CELL_LEF]} {
    lappend HGVAR_STUB_LEFS $LP_CELL_LEF
}

set HGVAR_LVS_BOX [list $SRAM_MASTER $SRAM_TAG_MASTER]
set HGVAR_LVS_BOX_PHYS [cal_env LVS_BOX_PHYS 0]
set HGVAR_LVS_EXTRA_POWER [cal_env LVS_EXTRA_POWER \
    [expr {$MCU_POWER_INTENT ? "VDDIO VDD_ACC" : "VDDIO"}]]

set HGVAR_HCELL_LIST_FILE       hcell.list
set HGVAR_LVS_HCELL_LIST_APPEND {}
set HGVAR_LVS_HCELL_LIST_FILES  {}
