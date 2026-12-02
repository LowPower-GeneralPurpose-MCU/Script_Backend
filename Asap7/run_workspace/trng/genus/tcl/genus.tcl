############################################################
## Genus synthesis: khoi TRNG (trng_128b, khong APB / PUF) tren ASAP7
## Rut gon tu mcu/genus/tcl/genus.tcl: MMMC SS/TT/FF, RVT + LVT, PLE.
## Khong SRAM, khong boot ROM. Phan ring oscillator giu nguyen cach cua mcu.
##   cd run_workspace/trng/genus ; genus -files tcl/genus.tcl -log logs/genus
############################################################

# ------------------------------------------------------------------------
# 1. BIEN TOAN CUC
# ------------------------------------------------------------------------
set GENUS_TCL_DIR [file dirname [file normalize [info script]]]
set GENUS_DIR     [file dirname $GENUS_TCL_DIR]
set FLOW_ROOT     [file dirname $GENUS_DIR]
set RTL_ROOT      [file join $GENUS_DIR rtl]
set SDC_FILE      [file join $GENUS_TCL_DIR constraint.sdc]
set QRC_LAYER_MAP [file join $GENUS_TCL_DIR asap7_lef_to_qrc_layers.map]
cd $GENUS_DIR

source [file join $FLOW_ROOT flow project_config.tcl]
source [file join $GENUS_TCL_DIR rtl_filelist.tcl]

set SYN_EFFORT      high
set MULTI_CORNER    1
set MULTI_VT        1
set GENUS_PHYSICAL  1
set CLOCK_GATING    1
set EXPECTED_RTL    1
set EXPECTED_CLOCKS 1

# ------------------------------------------------------------------------
# 2. KIEM TRA DAU VAO
# ------------------------------------------------------------------------
if {[llength $RTL_FILES] != $EXPECTED_RTL} {
    error "Can $EXPECTED_RTL file RTL, thay [llength $RTL_FILES]"
}
foreach required [concat $RTL_FILES $ALL_TIMING_LIBS [list $SDC_FILE]] {
    if {![file isfile $required]} {
        error "Thieu file: [file normalize $required]"
    }
}
foreach dir {outputs reports logs} {
    file mkdir $dir
}
foreach stale [glob -nocomplain ./outputs/* ./reports/*] {
    file delete -force $stale
}

# ------------------------------------------------------------------------
# 3. DATABASE SETTINGS
# ------------------------------------------------------------------------
set_db / .init_lib_search_path [list $STD_LIB_DIR]
set_db / .script_search_path   [list $GENUS_TCL_DIR]
set_db / .init_hdl_search_path $RTL_INCLUDE_DIRS

# max_cpus_per_server > 0 bat super-threading -> run mcu 2026-09-12 chet.
set_db / .auto_super_thread    false
set_db / .super_thread_servers {}
set_db / .max_cpus_per_server  0

set_db / .hdl_unconnected_value      0
set_db / .hdl_track_filename_row_col true
set_db / .auto_ungroup               both
set_db / .lp_insert_clock_gating     $CLOCK_GATING
if {$CLOCK_GATING} {
    set_db / .lp_clock_gating_prefix "cg_icg_"
}

if {$GENUS_PHYSICAL} {
    set PHYSICAL_LEFS [concat [list $TECH_LEF] $CELL_LEFS]
    foreach required [concat $PHYSICAL_LEFS [list $QRC_LAYER_MAP $QRC_FILE]] {
        if {![file isfile $required]} {
            error "Thieu file vat ly: [file normalize $required]"
        }
    }
    set_db / .lef_library $PHYSICAL_LEFS
    # Map LEF -> QRC phai dat TRUOC khi doc QRC (PHYS-25)
    set_db / .extract_rc_lef_tech_file_map $QRC_LAYER_MAP
    set_db / .qrc_tech_file                $QRC_FILE
}

# ------------------------------------------------------------------------
# 4. MMMC (khong dat .library: neu dat, Genus bo qua library_set)
# ------------------------------------------------------------------------
create_constraint_mode -name mode_func -sdc_files $SDC_FILE

set CORNERS [list tt $ALL_TIMING_LIBS 25]
if {$MULTI_CORNER} {
    lappend CORNERS ss $ALL_TIMING_LIBS_SS 100 ff $ALL_TIMING_LIBS_FF 0
}
foreach {corner libs temperature} $CORNERS {
    foreach lib $libs {
        if {![file isfile $lib]} {
            error "Thieu Liberty goc $corner: [file normalize $lib]"
        }
    }
    create_library_set -name libset_$corner -timing $libs
    create_rc_corner -name rc_$corner \
        -pre_route_res 1.0 -post_route_res 1.0 \
        -pre_route_cap 1.0 -post_route_cap 1.0 -post_route_cross_cap 1.0 \
        -pre_route_clock_res 0.0 -pre_route_clock_cap 0.0 \
        -temperature $temperature
    create_timing_condition -name tc_$corner -library_sets libset_$corner
    create_delay_corner -name dc_$corner -timing_condition tc_$corner -rc_corner rc_$corner
    create_analysis_view -name view_$corner -constraint_mode mode_func -delay_corner dc_$corner
}
if {$MULTI_CORNER} {
    set SETUP_VIEWS {view_ss view_tt}
    set HOLD_VIEWS  {view_ff view_tt}
} else {
    set SETUP_VIEWS {view_tt}
    set HOLD_VIEWS  {view_tt}
}
set_analysis_view -setup $SETUP_VIEWS -hold $HOLD_VIEWS -leakage view_tt -dynamic view_tt

# ------------------------------------------------------------------------
# 5. MULTI-Vt: cam LVT o syn_generic/syn_map (tru ICG), mo lai o syn_opt
# ------------------------------------------------------------------------
set LVT_CELLS {}
if {$MULTI_VT} {
    foreach cell_obj [get_db lib_cells] {
        set leaf [file tail [get_db $cell_obj .name]]
        if {[string match "*_ASAP7_75t_L" $leaf] &&
            !($CLOCK_GATING && [string match "ICG*" $leaf])} {
            lappend LVT_CELLS $cell_obj
            set_db $cell_obj .dont_use true
        }
    }
}

# ------------------------------------------------------------------------
# 6. READ + ELABORATE (ASAP7: RO instantiate thang cell)
# ------------------------------------------------------------------------
foreach rtl $RTL_FILES {
    read_hdl -define {ASAP7 SYNTHESIS} $rtl
}
elaborate $TOP
uniquify $TOP
check_design -unresolved > ./reports/check_design_unresolved.rpt

# ------------------------------------------------------------------------
# 7. GIU HIERARCHY CUA RO (Genus bo qua DONT_TOUCH/KEEP_HIERARCHY cua Vivado)
# ------------------------------------------------------------------------
# trng_128b la TOP nen khong can (va khong the) dat ungroup_ok tren no
set PRESERVE_MODULES {
    RingOscillator RingGenerator
    xilinx_not xilinx_nand xilinx_primitive_not xilinx_primitive_nand
}
set ALL_MODULES [get_db modules]
foreach module_pattern $PRESERVE_MODULES {
    set matched 0
    foreach module_obj $ALL_MODULES {
        set module_name [get_db $module_obj .name]
        if {$module_name eq $module_pattern || [string match "${module_pattern}_*" $module_name]} {
            set_db $module_obj .ungroup_ok false
            incr matched
        }
    }
    if {$matched == 0} {
        error "preserve-hierarchy: khong module nao khop '$module_pattern'"
    }
}

# ------------------------------------------------------------------------
# 8. RING OSCILLATOR: .preserve tung cell (khong co thi TRNG ra toan 0)
# ------------------------------------------------------------------------
# Truoc syn_generic, cell ASAP7 duy nhat trong thiet ke la cell instantiate
# thang trong RTL = cell cua RO.
set RO_INSTS {}
set RO_NANDS {}
foreach inst_obj [get_db insts] {
    set cell_name ""
    catch {set cell_name [get_db [get_db $inst_obj .base_cell] .name]}
    if {[string match "*$RO_INV_CELL*" $cell_name]} {
        lappend RO_INSTS $inst_obj
    } elseif {[string match "*$RO_NAND_CELL*" $cell_name]} {
        lappend RO_INSTS $inst_obj
        lappend RO_NANDS $inst_obj
    }
}
if {[llength $RO_INSTS] != $RO_EXPECTED_CELLS || [llength $RO_NANDS] != $RO_EXPECTED_NANDS} {
    error "ring oscillator: can $RO_EXPECTED_CELLS cell / $RO_EXPECTED_NANDS NAND2x1, thay [llength $RO_INSTS] / [llength $RO_NANDS]"
}
foreach inst_obj $RO_INSTS {
    set_db $inst_obj .preserve true
}

init_design
set_interactive_constraint_modes mode_func

if {[sizeof_collection [get_clocks *]] != $EXPECTED_CLOCKS} {
    error "Can $EXPECTED_CLOCKS clock - xem SDC"
}
if {[info exists ::dc::sdc_failed_commands] && [llength $::dc::sdc_failed_commands] > 0} {
    set fp [open ./reports/failed_sdc_commands.rpt w]
    foreach failed $::dc::sdc_failed_commands {
        puts $fp $failed
    }
    close $fp
    error "SDC co lenh loi - xem reports/failed_sdc_commands.rpt"
}

# Cat vong o NAND B->Y; tap RO la bat dong bo (-through, TIM-316) - giong mcu.
foreach nand_obj $RO_NANDS {
    set_disable_timing -from B -to Y $nand_obj
}
set RO_TAP_PINS {}
foreach inst_obj $RO_INSTS {
    foreach pin_obj [get_db $inst_obj .pins] {
        if {[get_db $pin_obj .direction] in {out output}} {
            lappend RO_TAP_PINS $pin_obj
        }
    }
}
set_false_path -through $RO_TAP_PINS

report_hierarchy > ./reports/hierarchy_elaborated.rpt
check_timing_intent -verbose > ./reports/timing_intent_pre_syn.rpt

# ------------------------------------------------------------------------
# 9. SYNTHESIS
# ------------------------------------------------------------------------
if {$GENUS_PHYSICAL} {
    set_db / .interconnect_mode ple
}
set_db / .syn_generic_effort $SYN_EFFORT
syn_generic
set_db / .syn_map_effort $SYN_EFFORT
syn_map
foreach cell_obj $LVT_CELLS {
    set_db $cell_obj .dont_use false
}
if {[llength $LVT_CELLS] > 0} {
    set_db / .design_power_effort high
}
set_db / .syn_opt_effort $SYN_EFFORT
syn_opt

# ------------------------------------------------------------------------
# 10. KIEM RO SAU TONG HOP + DANH SACH CHO INNOVUS
# ------------------------------------------------------------------------
# Moi doi tuong RO ghi o khoi 8 phai con, dung loai cell. Ten Genus dang
# "inst:trng_128b/ro/..." -> bo tien to de Innovus dung thang.
set ro_names {}
set ro_lost 0
foreach inst_obj $RO_INSTS {
    if {[catch {set n [get_db $inst_obj .name]}] || $n eq ""} {
        incr ro_lost
        continue
    }
    set cell_name [file tail [get_db [get_db $inst_obj .base_cell] .name]]
    if {$cell_name ni [list $RO_INV_CELL $RO_NAND_CELL]} {
        incr ro_lost
        continue
    }
    regsub {^inst:[^/]+/} $n "" n
    lappend ro_names $n
}
if {$ro_lost > 0} {
    error "ring oscillator: $ro_lost / $RO_EXPECTED_CELLS cell bi xoa hoac doi loai sau syn_opt"
}
set fp [open ./outputs/ro_cells.txt w]
foreach n [lsort $ro_names] {
    puts $fp $n
}
close $fp

# ------------------------------------------------------------------------
# 11. OUTPUTS (ghi TRUOC bao cao)
# ------------------------------------------------------------------------
set MAPPED_NETLIST [file join $GENUS_DIR outputs ${TOP}_syn.v]
set MAPPED_SDC     [file join $GENUS_DIR outputs ${TOP}_syn.sdc]
write_hdl > $MAPPED_NETLIST
write_sdc -view view_tt > $MAPPED_SDC
write_do_lec -revised_design $MAPPED_NETLIST -logfile ./logs/lec_genus.log > ./outputs/genus_mapping_hints.do

# ------------------------------------------------------------------------
# 12. REPORTS (mot bao cao loi khong dung flow)
# ------------------------------------------------------------------------
set REPORTS {
    area_syn.rpt               {report_area}
    area_hierarchy_syn.rpt     {report_area -depth 4}
    timing_syn.rpt             {report_timing -max_paths 50}
    drc_syn.rpt                {report_design_rules}
    power_syn.rpt              {report_power}
    gates_syn.rpt              {report_gates}
    qor_syn.rpt                {report_qor}
    hierarchy_syn.rpt          {report_hierarchy}
    deleted_sequential_syn.rpt {report sequential -deleted}
    timing_intent_post_syn.rpt {check_timing_intent -verbose}
    messages_all.rpt           {report_messages -all}
}
foreach {rpt cmd} $REPORTS {
    if {[catch {eval "$cmd > ./reports/$rpt"} rpt_err]} {
        puts "WARNING: bao cao $rpt that bai: $rpt_err"
    }
}

# 128 flop cua Ring Generator khong duoc bi xoa
set deleted_ro_regs 0
if {[file isfile ./reports/deleted_sequential_syn.rpt]} {
    set fp [open ./reports/deleted_sequential_syn.rpt r]
    set deleted_ro_regs [regexp -all -line {stateReg} [read $fp]]
    close $fp
}
if {$deleted_ro_regs > 0} {
    error "$deleted_ro_regs flop cua Ring Generator bi xoa - xem reports/deleted_sequential_syn.rpt"
}

puts "============================================================"
puts "GENUS TRNG SYNTHESIS COMPLETED"
puts " - Netlist : [file normalize $MAPPED_NETLIST]"
puts " - RO      : [llength $ro_names] cell giu nguyen ($RO_EXPECTED_NANDS NAND2x1) -> outputs/ro_cells.txt"
puts "============================================================"
