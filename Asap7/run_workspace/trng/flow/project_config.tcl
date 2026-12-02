############################################################
## Cau hinh chung Genus + Innovus cho khoi TRNG (trng_128b, ASAP7)
##
## Duong dan thu vien / LEF / QRC / GDS va cac derate lay THANG tu
## mcu/genus/rtl/flow/project_config.tcl (mot nguon duy nhat cho ca repo), sau
## do ghi de nhung gi khac: TOP, bo thu vien KHONG co SRAM, so cell RO.
############################################################

if {![info exists FLOW_ROOT]} {
    set FLOW_ROOT [file dirname [file dirname [file normalize [info script]]]]
}
# mcu/project_config.tcl dung FLOW_ROOT/../../asap7 de tim PDK: trng nam cung
# cap voi mcu trong run_workspace nen duong dan do van dung.
set MCU_PROJECT_CONFIG [file normalize \
    [file join $FLOW_ROOT .. mcu genus rtl flow project_config.tcl]]
if {![file isfile $MCU_PROJECT_CONFIG]} {
    error "Khong thay $MCU_PROJECT_CONFIG - trng phai nam canh mcu trong run_workspace"
}
source $MCU_PROJECT_CONFIG

# ---------------------------------------------------------------- thiet ke
# Chi TRNG (khong APB, khong PUF) theo yeu cau 2026-12-02
set TOP "trng_128b"

# 250 MHz giong MCU (mot clock duy nhat tu 2026-09-11)
set CLK_PERIOD_NS 4.0

# Khoi nay KHONG co SRAM: chi std cell. Ghi de danh sach timing lib cua mcu
# (mcu gop them 2 .lib SRAM) va bo derate SRAM.
set ALL_TIMING_LIBS    $STD_LIBS
set ALL_TIMING_LIBS_SS $STD_LIBS_SS
set ALL_TIMING_LIBS_FF $STD_LIBS_FF

# Ring oscillator TRNG (instantiate thang cell ASAP7 qua `define ASAP7):
#   1 RO x (1 NAND2x1 + 10 INVx1) = 11 cell, 1 NAND
set RO_TRNG_CELLS     11
set RO_EXPECTED_CELLS $RO_TRNG_CELLS
set RO_EXPECTED_NANDS 1
set RO_INV_CELL  INVx1_ASAP7_75t_R
set RO_NAND_CELL NAND2x1_ASAP7_75t_R

puts "============================================================"
puts "TRNG ASAP7 CONFIGURATION"
puts " - Top     : $TOP  (${CLK_PERIOD_NS} ns)"
puts " - Scale   : ${MCU_SCALE}x"
puts " - Tech LEF: $TECH_LEF"
puts " - RO cell : $RO_EXPECTED_CELLS ($RO_EXPECTED_NANDS NAND2x1)"
puts "============================================================"
