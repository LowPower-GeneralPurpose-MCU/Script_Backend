############################################################
## Bien Calibre cho cell thu vien IO (asap7_iolib).  Cung khung pv/ cua thay
## (bien HGVAR_*): mcu_v2/calibre/scripts/gen_env.tcl doi chung thanh
## scripts/sourceme.  Cell chon bang IOLIB_CELL (Makefile: make ... CELL=...).
############################################################
set CAL_DIR   [file dirname [file normalize [info script]]]
set ASAP7_DIR [file normalize [file join $CAL_DIR .. .. ..]]

proc cal_env {name default_value} {
    if {[info exists ::env($name)] && $::env($name) ne ""} {
        return $::env($name)
    }
    return $default_value
}

set TOP [cal_env IOLIB_CELL ESD_N_TEST]
set HGVAR_DESIGN      $TOP
set HGVAR_CORES       [cal_env CAL_CORES 4]
set HGVAR_HYPER       [expr {[cal_env CAL_HYPER 1] ? "-hyper" : ""}]
set HGVAR_CALIBRE     [cal_env CALIBRE calibre]
set HGVAR_V2LVS       [cal_env V2LVS v2lvs]
set HGVAR_V2LVS_OPTS  [cal_env V2LVS_OPTS "-64 -sn"]

set IOLIB_TEST_DIR [file join $ASAP7_DIR asap7 iolib test]
# Cell thu: iolib/test/<cell>.gds; cell thu vien IO_*: asap7_iolib.gds (nhieu top).
set IOLIB_GDS [file join $IOLIB_TEST_DIR ${TOP}.gds]
if {![file exists $IOLIB_GDS]} {
    set IOLIB_GDS [file join $ASAP7_DIR asap7 iolib asap7_iolib.gds]
}
set HGVAR_SIGNOFF_GDS [file normalize [cal_env CAL_GDS $IOLIB_GDS]]
# lvs_cell doc CDL truc tiep, khong co netlist Verilog / DEF.
set HGVAR_SIGNOFF_NETLIST_PWR ""
set HGVAR_SIGNOFF_DEF         [cal_env CAL_DEF ""]

set CAL_RUL_DIR [file join $ASAP7_DIR asap7 asap7sc7p5t_28 rul]
set HGVAR_DRC_RULE_FILE \
    [file normalize [cal_env CAL_DRC_DECK [file join $CAL_RUL_DIR calibreDRC.rul]]]
set HGVAR_LVS_RULE_FILE \
    [file normalize [cal_env CAL_LVS_DECK [file join $CAL_RUL_DIR calibreLVS.rul]]]
set HGVAR_DRC_MAX_RESULTS   [cal_env DRC_MAX_RESULTS 1000]
set HGVAR_DRC_EXCLUDE_CELLS ""
set HGVAR_LVS_EXTRA_POWER   VDDIO

set HGVAR_STDCELL_CDL {}
set HGVAR_SRAM_CDL    {}
set HGVAR_FLASH_CDL   {}
set HGVAR_STUB_LEFS   {}
set HGVAR_LVS_BOX     {}
set HGVAR_LVS_BOX_PHYS 0
set HGVAR_HCELL_LIST_FILE       hcell.list
set HGVAR_LVS_HCELL_LIST_APPEND {}
set HGVAR_LVS_HCELL_LIST_FILES  {}
