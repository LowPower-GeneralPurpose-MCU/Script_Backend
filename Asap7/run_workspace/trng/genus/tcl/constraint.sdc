############################################################
## SDC khoi TRNG (trng_128b), mot clock `clock`.
##
## Cong: clock, reset (muc CAO), enable -> valid, rand_out[127:0].
## Ring oscillator KHONG khai bao clock: tap RO -> D cua 128 FF Ring Generator
## la lay mau BAT DONG BO co chu y (nguon entropy). genus.tcl cat vong o NAND
## B->Y va false_path -through moi chan ra cua cell RO (giong mcu).
############################################################
set CLK_PERIOD 4.0
if {[info exists ::CLK_PERIOD_NS]} {
    set CLK_PERIOD $::CLK_PERIOD_NS
}

create_clock -name CLK_SYS -period $CLK_PERIOD [get_ports clock]
set_clock_uncertainty -setup 0.100 [get_clocks CLK_SYS]
set_clock_uncertainty -hold  0.030 [get_clocks CLK_SYS]
set_clock_transition 0.050 [get_clocks CLK_SYS]

# Trong SoC, enable / valid / rand_out noi vao thanh ghi APB: 40 % chu ky
set IO_DELAY [expr {0.4 * $CLK_PERIOD}]
set_input_delay  $IO_DELAY -clock CLK_SYS [get_ports enable]
set_output_delay $IO_DELAY -clock CLK_SYS [all_outputs]
set_input_transition 0.050 [all_inputs]
set_load 0.005 [all_outputs]

# reset = ~PRESETn | TRNG_RST: dong bo o SoC, nhung RG dung reset DONG BO nen
# van kiem timing nhu mot input thuong (khong false_path).
set_input_delay $IO_DELAY -clock CLK_SYS [get_ports reset]

set_max_transition 0.300 [current_design]
set_max_fanout 32 [current_design]
