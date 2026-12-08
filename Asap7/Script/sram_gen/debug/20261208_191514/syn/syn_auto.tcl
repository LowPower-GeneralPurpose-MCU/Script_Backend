# Design Compiler synthesis script (Version 2)
# Configuration:
#   ADDR_WIDTH=10
#   NUM_WL=128
#   NUM_BANK=1
#   WL_BUF=5
#   SAE_BUF=10

set_app_var search_path "$search_path /home/user1/Desktop/OpenFinRAM/build/tech/db /home/user1/Desktop/OpenFinRAM/build/tech/verilog_sp"
set_app_var target_library "asap7sc7p5t_AO_RVT_TT.db asap7sc7p5t_INVBUF_RVT_TT.db asap7sc7p5t_OA_RVT_TT.db asap7sc7p5t_SEQ_RVT_TT.db asap7sc7p5t_SIMPLE_RVT_TT.db"
set_app_var link_library "* asap7sc7p5t_AO_RVT_TT.db asap7sc7p5t_INVBUF_RVT_TT.db asap7sc7p5t_OA_RVT_TT.db asap7sc7p5t_SEQ_RVT_TT.db asap7sc7p5t_SIMPLE_RVT_TT.db"

# Analyze and elaborate
analyze -f sverilog {sram_control.v delay_cell.v}
elaborate ctrl_decode -parameters "ADDR_WIDTH=10,NUM_WL=128,NUM_BANK=1,COLUMN_MUX=4"
rename_design [current_design] ctrl_decode
link

create_clock -name clk -period 0.2 [get_ports clk]
set_clock_uncertainty 0.02 [get_clocks clk]
set_input_transition 0.01 [all_inputs]

# Prevent delay cells from being optimized
set DELAY_CELLS [get_cells {*u_phase_*/*u_*}]
set_dont_touch $DELAY_CELLS true

set_dont_use asap7sc7p5t_AO_RVT_TT/AOI211xp5_ASAP7_75t_R
set_dont_use asap7sc7p5t_OA_RVT_TT/OAI31xp33_ASAP7_75t_R
set_dont_use asap7sc7p5t_OA_RVT_TT/OAI32xp33_ASAP7_75t_R
set_dont_use asap7sc7p5t_OA_RVT_TT/OAI221xp5_ASAP7_75t_R

# Output load settings (predicted capacitance)
set_load 1.947981 [get_ports blprechbn*]
set_load 1.947981 [get_ports blprechtn*]
set_load 2.335151 [get_ports oe_out*]
set_load 2.335151 [get_ports oeb_out*]
set_load 2.335151 [get_ports sae*]
set_load 2.335151 [get_ports saprechn*]
set_load 1.764611 [get_ports wlb*]
set_load 1.764611 [get_ports wlt*]
set_load 1.629084 [get_ports wrena*]
set_load 1.629084 [get_ports wrenan*]
set_load 1.100953 [get_ports yselb*]
set_load 1.100953 [get_ports yselbn*]
set_load 1.100953 [get_ports yselt*]
set_load 1.100953 [get_ports yseltn*]

set_fix_multiple_port_nets -all -buffer_constants [get_designs *] 

# Compile and generate netlist
compile
report_qor > qor_report.txt
ungroup -all -flatten
define_name_rules NO_CASE_CONFLICT -case_insensitive -allowed "A-Za-z0-9_"
change_names -rules NO_CASE_CONFLICT -hierarchy
change_names -rules verilog -hierarchy
write_file -hierarchy -format verilog -output /home/user1/Desktop/OpenFinRAM/build/tmp/syn_20261208_191514/netlist.v
write_sdc ./timing.sdc
exit
