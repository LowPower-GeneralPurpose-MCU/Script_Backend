############################################################
## Bien Calibre cho chip_top (chip_v2) - KHUNG.  Cung khung HGVAR_* voi
## mcu_v2/calibre/project_setup.tcl; script dung chung o mcu_v2/calibre/scripts
## (Makefile o day dat CAL_SCRIPTS va include Makefile cua mcu_v2).
##
## Khac top_soc (spec §6):
##   * HGVAR_DESIGN chip_top; GDS / netlist PG / DEF tu chip_v2/innovus/outputs.
##   * CDL them Asap7/asap7/iolib/asap7_iolib.cdl (cell IO co LVS ben trong).
##   * LVS_EXTRA_POWER mac dinh VDDIO (net nguon thu ba cua pad ring).
##   * SRAM van LVS BOX nhu mcu_v2; top_soc KHONG box (LVS phang ca core).
############################################################
set CAL_DIR   [file dirname [file normalize [info script]]]
set CHIP_DIR  [file dirname $CAL_DIR]
set RW_DIR    [file dirname $CHIP_DIR]
set IOLIB_DIR [file normalize [file join $RW_DIR .. asap7 iolib]]

proc cal_env {name default_value} {
    if {[info exists ::env($name)] && $::env($name) ne ""} {
        return $::env($name)
    }
    return $default_value
}

set HGVAR_DESIGN chip_top
set CAL_OUTPUTS [file join $CHIP_DIR innovus outputs]
set HGVAR_SIGNOFF_GDS \
    [file normalize [cal_env CAL_GDS [file join $CAL_OUTPUTS chip_top.gds]]]
set HGVAR_SIGNOFF_NETLIST_PWR \
    [file normalize [cal_env CAL_NETLIST [file join $CAL_OUTPUTS chip_top_pnr_pg.v]]]
set HGVAR_IOLIB_CDL [file join $IOLIB_DIR asap7_iolib.cdl]
set HGVAR_LVS_EXTRA_POWER [cal_env LVS_EXTRA_POWER VDDIO]

foreach f [list $HGVAR_SIGNOFF_GDS $HGVAR_SIGNOFF_NETLIST_PWR $HGVAR_IOLIB_CDL] {
    if {![file isfile $f]} {
        error "chip_v2/calibre: thieu $f (chay chip_v2/innovus truoc)"
    }
}

# TODO khi co GDS chip_top: chep phan con lai tu mcu_v2/calibre/project_setup.tcl
# (source mcu_v2/innovus/tcl/project_config.tcl de lay STDCELL_ROOT, SRAM_*, CELL_LEFS;
# deck; HGVAR_STDCELL_CDL them $HGVAR_IOLIB_CDL; HGVAR_LVS_BOX = SRAM masters;
# HGVAR_DRC_EXCLUDE_CELLS; HGVAR_HCELL_*).
error "chip_v2/calibre/project_setup.tcl: khung chua hoan thien"
