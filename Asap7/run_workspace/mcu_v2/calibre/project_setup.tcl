############################################################
## Bien cho buoc Calibre DRC / LVS cua top_soc.
## Cung khung voi pv/project_setup.tcl cua thay (bien HGVAR_*): scripts/gen_env.tcl
## doi chung thanh scripts/sourceme cho run_drc.sh / run_lvs.sh, scripts/v2lvs.tcl
## source thang file nay.
##
## Duong dan thu vien lay tu chinh innovus/tcl/project_config.tcl nen trung voi
## file Genus/Innovus da dung (ASAP7_ROOT, ASAP7_STDCELL_ROOT ... van ghi de duoc
## nhu o flow chinh).  Moi bien CAL_* / LVS_* / DRC_* duoi day ghi de duoc tu
## dong lenh make (xem Makefile).
############################################################

set CAL_DIR [file dirname [file normalize [info script]]]
set MCU_DIR [file dirname $CAL_DIR]

source [file join $MCU_DIR innovus tcl project_config.tcl]

proc cal_env {name default_value} {
    if {[info exists ::env($name)] && $::env($name) ne ""} {
        return $::env($name)
    }
    return $default_value
}

set HGVAR_DESIGN $TOP
set HGVAR_CORES  [cal_env CAL_CORES 4]
# Mac dinh = dong lenh duy nhat da lay duoc license tren may nay (DRC
# 2026-10-21: -turbo 4 -hyper).  2026-10-25 chay -turbo 2 khong -hyper thi ca 5
# nhom dung o "Unable to acquire the first license".  CAL_HYPER=0 tat -hyper
# (moi pseudo HDB giu mot ban du lieu: 2026-10-22 ca deck mot lan het RAM 13 GB).
set HGVAR_HYPER  [expr {[cal_env CAL_HYPER 1] ? "-hyper" : ""}]
set HGVAR_CALIBRE [cal_env CALIBRE calibre]
set HGVAR_V2LVS   [cal_env V2LVS v2lvs]
set HGVAR_V2LVS_OPTS [cal_env V2LVS_OPTS "-64 -sn"]

# Dau ra cua KHOI 16 (mcu_v2 khong co eco/): GDS, netlist co
# VDD/VSS + filler/tap (saveNetlist -includePowerGround -includePhysicalInst),
# DEF (chi lay TRACKS cho offset luat track cua deck DRC).
set CAL_OUTPUTS [file join $MCU_DIR innovus outputs]
set HGVAR_SIGNOFF_GDS \
    [file normalize [cal_env CAL_GDS [file join $CAL_OUTPUTS ${TOP}.gds]]]
set HGVAR_SIGNOFF_NETLIST_PWR \
    [file normalize [cal_env CAL_NETLIST [file join $CAL_OUTPUTS ${TOP}_pnr_pg.v]]]
set HGVAR_SIGNOFF_DEF \
    [file normalize [cal_env CAL_DEF [file join $CAL_OUTPUTS ${TOP}_pnr.def]]]

# Deck lay ban trong repo: repo asap7sc7p5t_28 goc da bo file .rul (EULA SVRF).
set CAL_RUL_DIR [file normalize [file join $MCU_DIR .. .. asap7 asap7sc7p5t_28 rul]]
set HGVAR_DRC_RULE_FILE \
    [file normalize [cal_env CAL_DRC_DECK [file join $CAL_RUL_DIR calibreDRC.rul]]]
set HGVAR_LVS_RULE_FILE \
    [file normalize [cal_env CAL_LVS_DECK [file join $CAL_RUL_DIR calibreLVS.rul]]]
set HGVAR_DRC_MAX_RESULTS [cal_env DRC_MAX_RESULTS 1000]
# EXCLUDE CELL: mcu_v2 merge GDS THAT cua 2 macro OpenFinRAM (KHOI 16), nhung
# DRC/LVS cua chinh macro chua sach (run OpenFinRAM 2026-12-03: "LVS failed") -
# do la viec cua sram_gen, khong phai cua chip.  Mac dinh khong kiem ben trong
# 2 master SRAM; day route cua top noi vao chan SRAM van duoc kiem.
# DRC_EXCLUDE_CELLS=NONE = kiem ca SRAM (de xem macro con bao nhieu loi).
set HGVAR_DRC_EXCLUDE_CELLS [cal_env DRC_EXCLUDE_CELLS [list $SRAM_MASTER $SRAM_TAG_MASTER]]
if {[string toupper $HGVAR_DRC_EXCLUDE_CELLS] eq "NONE"} {
    set HGVAR_DRC_EXCLUDE_CELLS {}
}

# CDL std cell: netlist dung ca RVT (_R) lan LVT (_L).  SRAM, filler va tap
# khong co CDL: v2lvs.tcl sinh .SUBCKT rong cho chung tu cac LEF ben duoi
# (dung LEF Innovus da doc).
set CAL_CDL_DIR [cal_env CAL_CDL_DIR [file join $STDCELL_ROOT CDL LVS]]
set HGVAR_STDCELL_CDL [list \
    [file normalize [file join $CAL_CDL_DIR asap7sc7p5t_28_R.cdl]] \
    [file normalize [file join $CAL_CDL_DIR asap7sc7p5t_28_L.cdl]]]
set HGVAR_SRAM_CDL  {}
set HGVAR_FLASH_CDL {}
set HGVAR_STUB_LEFS [concat $CELL_LEFS [list $SRAM_LEF $SRAM_TAG_LEF]]

# LVS BOX: 2 master SRAM OpenFinRAM.  GDS cua macro la layout that (bitcell 6T +
# ctrl_decode) nhung LVS cua chinh macro dang loi (da biet), nen chip LVS chi so
# chan cua hop: nhan TEXT trong GDS macro (A[i] D[i] Q[i] clk ce_n we_n oe_n
# sdel[i] vdd vss, M3/M5 datatype 251) phai trung ten chan LEF ma v2lvs.tcl dung
# cho .SUBCKT stub.  Mac dinh KHONG box filler/tap: TAPCELL la noi duy nhat noi
# well/substrate vao VDD/VSS.  LVS_BOX_PHYS=1 box them moi master filler/tap
# (LEF CLASS CORE SPACER / WELLTAP) khong co CDL - v2lvs.tcl ghi danh sach cuoi
# vao run_lvs/lvs_box.list.
set HGVAR_LVS_BOX [list $SRAM_MASTER $SRAM_TAG_MASTER]
set HGVAR_LVS_BOX_PHYS [cal_env LVS_BOX_PHYS 0]

# Mien tat duoc PD_ACC (MCU_POWER_INTENT=1): std cell trong u_pd_acc lay nguon
# tu VDD_ACC (ra cua chuoi switch HDRSWx1).  3 cell low-power tu lam (upf/cells)
# khong co GDS va CDL: v2lvs.tcl sinh stub rong, bo khoi source nhu filler; phia
# layout Calibre cung bo cell rong.  He qua: LVS KHONG kiem switch va 71
# isolation (chi kiem day noi hai phia cua chung).  VDD_ACC khai la net nguon.
set HGVAR_LVS_EXTRA_POWER [expr {$MCU_POWER_INTENT ? [cal_env LVS_EXTRA_POWER VDD_ACC] : [cal_env LVS_EXTRA_POWER ""]}]

# hcell: top + moi std cell co CDL ma netlist dung (v2lvs.tcl tu dem).
set HGVAR_HCELL_LIST_FILE       hcell.list
set HGVAR_LVS_HCELL_LIST_APPEND {}
set HGVAR_LVS_HCELL_LIST_FILES  {}
