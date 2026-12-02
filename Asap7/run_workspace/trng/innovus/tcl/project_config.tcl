############################################################
## Cau hinh Innovus cho khoi TRNG (goi tu trng/innovus)
############################################################
set INNOVUS_DIR [file dirname [file dirname [file normalize [info script]]]]
set FLOW_ROOT   [file dirname $INNOVUS_DIR]

source [file join $FLOW_ROOT flow project_config.tcl]

set SYN_NETLIST [file join $FLOW_ROOT genus outputs ${TOP}_syn.v]
set SYN_SDC     [file join $FLOW_ROOT genus outputs ${TOP}_syn.sdc]
set RO_LIST     [file join $FLOW_ROOT genus outputs ro_cells.txt]
foreach f [list $SYN_NETLIST $SYN_SDC $RO_LIST] {
    if {![file isfile $f]} {
        error "Thieu $f - chay Genus (trng/genus) truoc"
    }
}

# GDS std cell cho streamOut -merge (giong mcu)
set STD_GDS_FILES [list \
    [mcu_resolve_path RVT_CELL_GDS {ASAP7_RVT_GDS_FILE} \
        [file join $STDCELL_ROOT GDS asap7sc7p5t_28_R_220121a.gds]] \
    [mcu_resolve_path LVT_CELL_GDS {ASAP7_LVT_GDS_FILE} \
        [file join $STDCELL_ROOT GDS asap7sc7p5t_28_L_220121a.gds]]]
set GDS_UNITS [expr {$MCU_SCALE == 1 ? 2000 : 1000}]

# ---------------------------------------------------------------- floorplan
# Do dai viet o 1x um, nhan MCU_SCALE (giong soc_len cua mcu)
proc trng_len {um} {
    return [expr {$um * $::MCU_SCALE}]
}
set SITE_W      [trng_len 0.054]
set ROW_H       [trng_len 0.270]
set TARGET_UTIL 0.50                 ;# khoi nho, de cho RO + CTS
set CORE_MARGIN [trng_len 2.5]       ;# du cho ring M8/M9
set MIN_CORE    [trng_len 15.0]      ;# canh loi toi thieu (du cho luoi M6/M7 + pin)

# RO TRNG: 11 cell lien nhau tren 1 row, cach mep duoi / trai loi
set RO_X_OFFSET [trng_len 2.160]
set RO_Y_OFFSET [trng_len 2.160]

# Luoi nguon (so lieu cua Risc_V/innovus/tcl/config.tcl - khoi 1x khong SRAM)
set RING_WIDTH    [trng_len 0.120]
set RING_SPACING  [trng_len 0.120]
set RING_OFFSET   [trng_len 0.048]
set M67_WIDTH     [trng_len 0.160]
set M67_SPACING   [trng_len 0.072]
set M67_SET_PITCH [trng_len 8.640]
set M67_OFFSET    [trng_len 4.320]
set M5_WIDTH      [trng_len 0.024]
set M5_SPACING    [trng_len 0.072]
set M5_SET_PITCH  [trng_len 6.480]
set M5_OFFSET     [trng_len 3.240]

set TAP_CELL      TAPCELL_ASAP7_75t_R
set TAP_INTERVAL  [trng_len 12.5]
set TAP_OFFSET    [trng_len 0.27]
set FILLER_CELLS  {FILLER_ASAP7_75t_R FILLERxp5_ASAP7_75t_R}
set TIE_CELLS     {TIEHIx1_ASAP7_75t_R TIELOx1_ASAP7_75t_R}
