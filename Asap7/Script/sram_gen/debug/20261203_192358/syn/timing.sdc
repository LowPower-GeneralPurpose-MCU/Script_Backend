# ####################################################################

#  Created by Genus(TM) Synthesis Solution 23.14-s090_1 on Thu Dec 03 19:24:30 JST 2026

# ####################################################################

set sdc_version 2.0

set_units -capacitance 1000fF
set_units -time 1000ps

# Set the current design
current_design ctrl_decode

create_clock -name "clk" -period 0.2 -waveform {0.0 0.1} [get_ports clk]
set_clock_gating_check -setup 0.0 
set_input_transition 0.01 [get_ports clk]
set_input_transition 0.01 [get_ports ce_n]
set_input_transition 0.01 [get_ports we_n]
set_input_transition 0.01 [get_ports oe_n]
set_input_transition 0.01 [get_ports {sdel[3]}]
set_input_transition 0.01 [get_ports {sdel[2]}]
set_input_transition 0.01 [get_ports {sdel[1]}]
set_input_transition 0.01 [get_ports {sdel[0]}]
set_input_transition 0.01 [get_ports {A[10]}]
set_input_transition 0.01 [get_ports {A[9]}]
set_input_transition 0.01 [get_ports {A[8]}]
set_input_transition 0.01 [get_ports {A[7]}]
set_input_transition 0.01 [get_ports {A[6]}]
set_input_transition 0.01 [get_ports {A[5]}]
set_input_transition 0.01 [get_ports {A[4]}]
set_input_transition 0.01 [get_ports {A[3]}]
set_input_transition 0.01 [get_ports {A[2]}]
set_input_transition 0.01 [get_ports {A[1]}]
set_input_transition 0.01 [get_ports {A[0]}]
set_wire_load_mode "enclosed"
set_dont_use true [get_lib_cells asap7sc7p5t_AO_RVT_TT/AOI211xp5_ASAP7_75t_R]
set_dont_use true [get_lib_cells asap7sc7p5t_OA_RVT_TT/OAI221xp5_ASAP7_75t_R]
set_dont_use true [get_lib_cells asap7sc7p5t_OA_RVT_TT/OAI31xp33_ASAP7_75t_R]
set_dont_use true [get_lib_cells asap7sc7p5t_OA_RVT_TT/OAI32xp33_ASAP7_75t_R]
set_clock_uncertainty -setup 0.02 [get_clocks clk]
set_clock_uncertainty -hold 0.02 [get_clocks clk]
