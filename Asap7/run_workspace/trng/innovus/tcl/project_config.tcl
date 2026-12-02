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

# SDC Genus o ps/fF; Innovus bo qua set_units (TCLCMD-1461) va dung 1ns/1pF
# (setLibraryUnit) -> phai doi so sang ns/pF bang bo chuyen cua mcu, neu khong
# clock 4000 se thanh 4000 ns. innovus.globals sinh file nay truoc init_design.
set INNOVUS_SDC         [file join $INNOVUS_DIR outputs ${TOP}_syn.innovus.sdc]
set INNOVUS_PATH_GROUPS [file join $INNOVUS_DIR outputs ${TOP}_syn.innovus_groups.tcl]
set PREPARE_SDC_TCL     [file join $FLOW_ROOT .. mcu innovus tcl prepare_innovus_sdc.tcl]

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
# Run 2026-12-02 12:2x: util 0.50 + MIN_CORE 15 -> loi 15 um, mat do 44 %, giua trong.
# Nay util 0.70 (~12 um); MIN_CORE chi con la san cho 33 pin/canh (34 x 0.144 = 4.9 um).
set TARGET_UTIL 0.70
set MIN_CORE    [trng_len 6.0]

# Core -> die = 2.5 row. Tu LOI ra: spacing 0.5 row | VDD 0.5 row | spacing 0.5 row
# | VSS 0.5 row | khe 0.5 row toi mep die. Pin dai dung bang khe -> cham VSS.
# Luoi mfg 1x = 0.001; Innovus noi rong le len chan (0.135 -> 0.136, IMPPP-152)
# nen dung W 0.136 + S 0.134 = dung 1 row moi cap -> mep ring trung bien row.
set RING_WIDTH    [trng_len 0.136]
set RING_SPACING  [trng_len 0.134]
set RING_OFFSET   [trng_len 0.134]   ;# loi -> mep trong VDD (0.5 row, chinh duoc)
# floorPlan lam tron margin len boi 0.036 (track M2/M3): 0.675 -> 0.684 = 2.53 row
# (IMPFP-4026, run 2026-12-02 12:11). Lay boi lon nhat cua 0.108 (= BCNN cua
# 0.036 va site 0.054) <= 2.5 row -> 0.648 um = 2.4 row, khong bi lam tron.
set CORE_MARGIN_MAX_ROWS 2.5
set MARGIN_SNAP   [trng_len 0.108]
set CORE_MARGIN   [expr {floor($CORE_MARGIN_MAX_ROWS * $ROW_H / $MARGIN_SNAP + 1e-9) * $MARGIN_SNAP}]
# mep ngoai VSS tinh tu loi: offset + VDD + spacing + VSS (= 2 row khi offset 0.134)
set RING_OUTER    [expr {$RING_OFFSET + 2 * $RING_WIDTH + $RING_SPACING}]

# Pin: 132 port chia deu 4 canh; trai/phai M4 (ngang), tren/duoi M5 (doc)
# M4/M5 LEF58_WIDTHTABLE = 0.024 0.12 0.216 ... -> 0.032 sai: 132 WIDTH (run 12-02 23:05)
set PIN_WIDTH     [trng_len 0.024]
set PIN_STEP_GRID [trng_len 0.144]   ;# boi chung cua pitch M4/M5 (0.048) va site

# RO TRNG: 11 cell lien nhau tren 1 row, cach mep duoi / trai loi
set RO_X_OFFSET [trng_len 2.160]
set RO_Y_OFFSET [trng_len 2.160]

# Luoi nguon (so lieu cua Risc_V/innovus/tcl/config.tcl - khoi 1x khong SRAM)
set M67_WIDTH     [trng_len 0.160]
set M67_SPACING   [trng_len 0.072]
set M67_SET_PITCH [trng_len 4.320]   ;# loi ~12 um: 3 cap thay vi 1 cap o pitch 8.64
set M67_OFFSET    [trng_len 2.160]
set M5_WIDTH      [trng_len 0.024]
set M5_SPACING    [trng_len 0.072]
set M5_SET_PITCH  [trng_len 6.480]
set M5_OFFSET     [trng_len 3.240]

set TAP_CELL      TAPCELL_ASAP7_75t_R
set TAP_INTERVAL  [trng_len 12.5]
set TAP_OFFSET    [trng_len 0.27]
set FILLER_CELLS  {FILLER_ASAP7_75t_R FILLERxp5_ASAP7_75t_R}
set TIE_CELLS     {TIEHIx1_ASAP7_75t_R TIELOx1_ASAP7_75t_R}
