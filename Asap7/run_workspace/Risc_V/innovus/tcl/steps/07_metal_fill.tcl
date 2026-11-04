# =============================================================================
# Step 07: metal fill and post-fill checks.
#
# Paste after 06_route:
#   source ./tcl/steps/07_metal_fill.tcl
#
# Default: configure ASAP7-compatible legacy Innovus fill rules and run
# addMetalFill.  If the educational ASAP7 LEF reports fill DRCs in your setup,
# rerun with:
#   set ::env(INNOVUS_RUN_LEGACY_METAL_FILL) 0
#
# Pad fill is intentionally disabled by default.  Enable it only when the
# signoff deck requires Pad density:
#   set ::env(INNOVUS_RUN_PAD_FILL) 1
# =============================================================================

riscv_step_banner "STEP 07: metal fill"

set RUN_LEGACY_METAL_FILL [env_flag INNOVUS_RUN_LEGACY_METAL_FILL 1]
set RUN_PAD_METAL_FILL    [env_flag INNOVUS_RUN_PAD_FILL 0]

file delete -force \
    ./verify_rpt/drc_after_metal_fill.rpt \
    ./verify_rpt/connectivity_after_metal_fill.rpt

if {$RUN_LEGACY_METAL_FILL} {
    puts "INFO: Configuring ASAP7 legacy metal-fill rules."

    foreach fill_shape {fillwire fillwireopc} {
        set fill_objs [dbGet top.nets.sWires.shape $fill_shape -p]
        if {$fill_objs ne "" && $fill_objs ne "0x0"} {
            dbDeleteObj $fill_objs
        }
    }

    # Lengths are 1x um through riscv_len (config.tcl); densities are percent.
    # The 1x numbers are the old 4x ones divided by 4, and equal the mcu
    # SOC_FILL_LAYERS_1X rows for M1-M7 and Pad.

    # M1-M3: width table starts at 0.018um (1x).
    setMetalFill -layer { M1 M2 M3 } \
        -maxWidth      [riscv_len 0.234] \
        -minWidth      [riscv_len 0.018] \
        -maxLength     [riscv_len 1.25] \
        -minLength     [riscv_len 0.037] \
        -decrement     [riscv_len 0.072] \
        -activeSpacing [riscv_len 0.036] \
        -gapSpacing    [riscv_len 0.036] \
        -maxDensity 60 \
        -minDensity 25 \
        -preferredDensity 40

    # M4-M5: width table starts at 0.024um (1x).
    setMetalFill -layer { M4 M5 } \
        -maxWidth      [riscv_len 0.312] \
        -minWidth      [riscv_len 0.024] \
        -maxLength     [riscv_len 1.25] \
        -minLength     [riscv_len 0.096] \
        -decrement     [riscv_len 0.096] \
        -activeSpacing [riscv_len 0.048] \
        -gapSpacing    [riscv_len 0.048] \
        -maxDensity 35 \
        -minDensity 10 \
        -preferredDensity 25

    # M6-M7: keep fill away from the PG mesh with the wider spacing.
    setMetalFill -layer { M6 M7 } \
        -maxWidth      [riscv_len 0.416] \
        -minWidth      [riscv_len 0.032] \
        -maxLength     [riscv_len 1.25] \
        -minLength     [riscv_len 0.128] \
        -decrement     [riscv_len 0.128] \
        -activeSpacing [riscv_len 0.075] \
        -gapSpacing    [riscv_len 0.075] \
        -maxDensity 55 \
        -minDensity 25 \
        -preferredDensity 40

    # M8-M9: use min-width-only fill first; widen only if density is still low.
    setMetalFill -layer { M8 M9 } \
        -maxWidth      [riscv_len 0.040] \
        -minWidth      [riscv_len 0.040] \
        -maxLength     [riscv_len 1.25] \
        -minLength     [riscv_len 0.240] \
        -activeSpacing [riscv_len 0.080] \
        -gapSpacing    [riscv_len 0.080] \
        -maxDensity 55 \
        -minDensity 25 \
        -preferredDensity 40

    if {$RUN_PAD_METAL_FILL} {
        puts "INFO: Pad metal fill enabled by INNOVUS_RUN_PAD_FILL=1."

        setMetalFill -layer { Pad } \
            -maxWidth      [riscv_len 2.0] \
            -minWidth      [riscv_len 0.2] \
            -maxLength     [riscv_len 2.24] \
            -minLength     [riscv_len 2.24] \
            -decrement     [riscv_len 0.040] \
            -activeSpacing [riscv_len 2.04] \
            -gapSpacing    [riscv_len 2.04] \
            -maxDensity 30 \
            -minDensity 10 \
            -preferredDensity 25
    } else {
        puts "INFO: Pad metal fill disabled. Set INNOVUS_RUN_PAD_FILL=1 only if Pad density is required."
    }

    addMetalFill -snap -squareShape

    verify_drc -report ./verify_rpt/drc_after_metal_fill.rpt
    verifyConnectivity -type all -error 1000 -warning 50 \
        -report ./verify_rpt/connectivity_after_metal_fill.rpt
    assert_clean_drc_report ./verify_rpt/drc_after_metal_fill.rpt
    assert_clean_connectivity_report ./verify_rpt/connectivity_after_metal_fill.rpt

    report_area  > ./reports/area_metal_fill.rpt
    report_power > ./reports/power_metal_fill.rpt
    saveDesign ./saved/${TOP}_metalFill.enc

    riscv_step_banner "STEP 07 DONE: saved/${TOP}_metalFill.enc"
} else {
    write_skipped_report ./verify_rpt/drc_after_metal_fill.rpt \
        "Legacy addMetalFill skipped by INNOVUS_RUN_LEGACY_METAL_FILL=0. Use Pegasus/signoff fill for production signoff."
    write_skipped_report ./verify_rpt/connectivity_after_metal_fill.rpt \
        "Skipped because legacy metal fill was not run."

    puts "INFO: Legacy addMetalFill skipped by INNOVUS_RUN_LEGACY_METAL_FILL=0."
    riscv_step_banner "STEP 07 SKIPPED: metal fill was not run"
}
