set_db init_hdl_search_path {/home/user1/Desktop/OpenFinRAM/build/tech/verilog_sp}
read_libs {/home/user1/Desktop/OpenFinRAM/build/tech/lib/asap7sc7p5t_AO_RVT_TT.lib /home/user1/Desktop/OpenFinRAM/build/tech/lib/asap7sc7p5t_INVBUF_RVT_TT.lib /home/user1/Desktop/OpenFinRAM/build/tech/lib/asap7sc7p5t_OA_RVT_TT.lib /home/user1/Desktop/OpenFinRAM/build/tech/lib/asap7sc7p5t_SEQ_RVT_TT.lib /home/user1/Desktop/OpenFinRAM/build/tech/lib/asap7sc7p5t_SIMPLE_RVT_TT.lib }
read_hdl -sv {sram_control.v delay_cell.v}
elaborate ctrl_decode -parameters { {ADDR_WIDTH 10} {NUM_WL 128} {NUM_BANK 1} {COLUMN_MUX 4}}
catch { rename_obj [get_db designs] ctrl_decode }
create_clock -name clk -period 0.2 [get_ports clk]
set_clock_uncertainty 0.02 [get_clocks clk]
set_input_transition 0.01 [all_inputs]
foreach c {AOI211xp5_ASAP7_75t_R OAI221xp5_ASAP7_75t_R OAI31xp33_ASAP7_75t_R OAI32xp33_ASAP7_75t_R } { catch { set_db [get_db lib_cells */$c] .dont_use true } }
syn_generic
syn_map
syn_opt
catch { ungroup -all -flatten }
catch { update_names -verilog }
report_area > /home/user1/Desktop/OpenFinRAM/build/tmp/syn_20261203_191539/genus_area.rpt
write_hdl > /home/user1/Desktop/OpenFinRAM/build/tmp/syn_20261203_191539/netlist.v
write_sdc > /home/user1/Desktop/OpenFinRAM/build/tmp/syn_20261203_191539/timing.sdc
exit
