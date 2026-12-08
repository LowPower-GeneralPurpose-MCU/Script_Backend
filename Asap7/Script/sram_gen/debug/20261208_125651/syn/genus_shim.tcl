set_db init_hdl_search_path {/home/user1/Desktop/OpenFinRAM/build/tech/verilog_sp}
read_libs {/home/user1/Desktop/OpenFinRAM/build/tech/lib/asap7sc7p5t_AO_RVT_TT.lib /home/user1/Desktop/OpenFinRAM/build/tech/lib/asap7sc7p5t_INVBUF_RVT_TT.lib /home/user1/Desktop/OpenFinRAM/build/tech/lib/asap7sc7p5t_OA_RVT_TT.lib /home/user1/Desktop/OpenFinRAM/build/tech/lib/asap7sc7p5t_SEQ_RVT_TT.lib /home/user1/Desktop/OpenFinRAM/build/tech/lib/asap7sc7p5t_SIMPLE_RVT_TT.lib }
read_hdl -sv {sram_control.v delay_cell.v}
elaborate ctrl_decode -parameters { {ADDR_WIDTH 10} {NUM_WL 128} {NUM_BANK 1} {COLUMN_MUX 4}}
catch { rename_obj [get_db designs] ctrl_decode }
create_clock -name clk -period 0.2 [get_ports clk]
set_clock_uncertainty 0.02 [get_clocks clk]
set_input_transition 0.01 [all_inputs]
foreach c {AOI211xp5_ASAP7_75t_R OAI221xp5_ASAP7_75t_R OAI31xp33_ASAP7_75t_R OAI32xp33_ASAP7_75t_R } { catch { set_db [get_db lib_cells */$c] .dont_use true } }
# DC goc: set_dont_touch [get_cells {*u_phase_*/*u_*}].  Thieu dong nay Genus
# xoa het chuoi delay WL/SAE (buffer "thua") va mux chon tap theo sdel[3:0]:
# run 2026-12-04 19:49 netlist khong con u_phase_*, sdel lo lung, Spectre doc
# sai 3/6 va leakage 261 uW / macro.  Giu hinst + moi inst ben trong.
set ofr_ph {}
catch { set ofr_ph [get_db hinsts -if {.base_name == *u_phase_*}] }
set ofr_leaf {}
foreach h $ofr_ph { catch { set ofr_leaf [concat $ofr_leaf [get_db insts [get_db $h .name]/*]] } }
puts "dc_shell-shim: preserve [llength $ofr_ph] hinst u_phase_*, [llength $ofr_leaf] inst ben trong"
# Hinst chua map het khong nhan 'true' (TUI-214, run 2026-12-04 21:02):
# thu true -> map_size_ok -> size_ok cho tung doi tuong.
set ofr_kept 0
foreach o [concat $ofr_ph $ofr_leaf] {
  foreach v {true map_size_ok size_ok} {
    if {![catch { set_db $o .preserve $v }]} { incr ofr_kept; break }
  }
}
puts "dc_shell-shim: preserve dat cho $ofr_kept / [llength [concat $ofr_ph $ofr_leaf]] doi tuong"
syn_generic
syn_map
syn_opt
# Mo khoa hinst de ungroup duoc; inst ben trong van preserve.
if {[llength $ofr_ph]} { catch { set_db $ofr_ph .preserve false } }
catch { ungroup -all -flatten }
catch { update_names -verilog }
report_area > /home/user1/Desktop/OpenFinRAM/build/tmp/syn_20261208_125651/genus_area.rpt
write_hdl > /home/user1/Desktop/OpenFinRAM/build/tmp/syn_20261208_125651/netlist.v
write_sdc > /home/user1/Desktop/OpenFinRAM/build/tmp/syn_20261208_125651/timing.sdc
exit
