############################################################
## chip_top (chip_v2) - KHUNG Innovus, chua hoan thien.  Xem ../README.md.
## Chay tu Asap7/run_workspace/chip_v2/innovus:  innovus -files tcl/chip_top.tcl
############################################################
set CHIP_DIR  [file normalize [file join [file dirname [info script]] .. ..]]
set RW_DIR    [file dirname $CHIP_DIR]
set IOLIB_DIR [file normalize [file join $RW_DIR .. asap7 iolib]]

set CORE_LEF [file join $RW_DIR mcu_v2 innovus outputs top_soc.lef]
set CORE_GDS [file join $RW_DIR mcu_v2 innovus outputs top_soc.gds]
foreach f [list $CORE_LEF $CORE_GDS \
               [file join $IOLIB_DIR asap7_iolib.lef] [file join $IOLIB_DIR asap7_iolib.gds] \
               [file join $CHIP_DIR chip_top.v] [file join $CHIP_DIR chip_top.io]] {
    if {![file isfile $f]} {
        error "chip_top.tcl: thieu $f (core mcu_v2 phai sach DRC/LVS va da xuat abstract truoc)"
    }
}

# Thu tu buoc (spec §6) - moi buoc con la TODO:
#   1. LEF tech 1x + std cell + SRAM + top_soc.lef + asap7_iolib.lef; MMMC them asap7_iolib_*.lib
#   2. init_verilog chip_top.v / init_top_cell chip_top / init_io_file chip_top.io; init_design
#   3. floorPlan -d 1270.08 1270.08 ...; placeInstance u_core <x> <y> R0 -fixed
#   4. addIoFiller -cell {IO_FILL4 IO_FILL2 IO_FILL1} -prefix IOFILL
#   5. globalNetConnect VDD/VDDIO/VSS; core ring quanh u_core; sroute -padPin cho IO_VDD/IO_VSS
#   6. route tin hieu pad <-> u_core
#   7. streamOut -merge {std cell, SRAM, top_soc.gds, asap7_iolib.gds}
error "chip_top.tcl: khung chua hoan thien (plan 2 chi lam netlist + file IO)"
