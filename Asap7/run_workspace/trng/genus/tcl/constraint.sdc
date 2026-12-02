############################################################
## SDC khoi TRNG (trng_128b), mot clock `clock`.
##
## Cong: clock, reset (muc CAO), enable -> valid, rand_out[127:0].
## Ring oscillator KHONG khai bao clock: tap RO -> D cua 128 FF Ring Generator
## la lay mau BAT DONG BO co chu y (nguon entropy). genus.tcl cat vong o NAND
## B->Y va false_path -through moi chan ra cua cell RO (giong mcu).
##
## DON VI: thu vien ASAP7 dung ps / fF. Moi so trong file nay la ps / fF
## (giong mcu/genus/tcl/constraint.sdc). Lan chay 2026-12-02 11:45 viet theo ns
## nen Genus hieu chu ky = 4 ps -> 399 duong vi pham, 60k max_tran, LVT + x4 FF.
############################################################
set_units -time 1.0ps -capacitance 1.0fF

set CLK_PERIOD 4000.0
if {[info exists ::CLK_PERIOD_NS]} {
    set CLK_PERIOD [expr {1000.0 * $::CLK_PERIOD_NS}]
}
if {$CLK_PERIOD < 500.0} {
    error "SDC: CLK_PERIOD = $CLK_PERIOD ps - nghi sai don vi (ns thay vi ps)"
}

create_clock -name CLK_SYS -period $CLK_PERIOD [get_ports clock]
set_clock_uncertainty -setup 150.0 [get_clocks CLK_SYS]
set_clock_uncertainty -hold   40.0 [get_clocks CLK_SYS]
set_clock_transition -min 10.0 [get_clocks CLK_SYS]
set_clock_transition -max 40.0 [get_clocks CLK_SYS]

# Trong SoC, enable / valid / rand_out noi vao thanh ghi APB (cung mcu: 25 % vao, 30 % ra)
set_input_delay  -clock CLK_SYS -max [expr {0.25 * $CLK_PERIOD}] [get_ports {enable reset}]
set_input_delay  -clock CLK_SYS -min [expr {0.10 * $CLK_PERIOD}] [get_ports {enable reset}]
set_output_delay -clock CLK_SYS -max [expr {0.30 * $CLK_PERIOD}] [all_outputs]
set_output_delay -clock CLK_SYS -min [expr {0.15 * $CLK_PERIOD}] [all_outputs]
set_input_transition -min 10.0 [get_ports {enable reset}]
set_input_transition -max 40.0 [get_ports {enable reset}]
set_load 10.0 -pin_load [all_outputs]

# reset = ~PRESETn | TRNG_RST: dong bo o SoC, nhung RG dung reset DONG BO nen
# van kiem timing nhu mot input thuong (khong false_path).

set_max_transition 300.0 [current_design]
set_max_fanout 20 [current_design]
