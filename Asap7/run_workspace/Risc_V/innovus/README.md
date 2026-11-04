# ASAP7 RISC-V Innovus Flow

This directory contains the Innovus backend flow for the Genus-mapped
`riscv_pipeline` design.

## Required Genus Outputs

Run Genus first from `../genus`. Innovus reads these files directly:

- `../genus/outputs/riscv_pipeline_syn.v`
- `../genus/outputs/riscv_pipeline_syn.sdc`
- `../genus/outputs/riscv_pipeline_syn.spef` is kept as a reference only

## Main Scripts

- `innovus.tcl`: top-level wrapper for convenient launch from this directory
- `tcl/innovus.tcl`: stage driver
- `tcl/config.tcl`: top name, ASAP7 paths, LEF/Lib/GDS lists, floorplan constants
- `tcl/innovus.globals`: `init_design` inputs
- `tcl/viewDefinition.tcl`: TT 0.7 V 25 C MMMC view
- `tcl/innovus_hierFP.tcl`: hierarchy-aware floorplan stage
- `tcl/innovus_PnR.tcl`: power plan, placement, CTS, route, extraction, export
- `tcl/pins.tcl`: top-level RISC-V pin assignment
- `tcl/streamOut.map`: ASAP7 GDS layer map

## Running

From `Asap7/run_workspace/Risc_V/innovus`:

```bash
innovus -stylus -files innovus.tcl
```

For manual hierarchy-floorplan review:

```bash
INNOVUS_STAGE=hierfp innovus -stylus -files innovus.tcl
INNOVUS_STAGE=pnr    innovus -stylus -files innovus.tcl
```

`INNOVUS_STAGE=all` is the default and runs both stages in one session.

## Expected Outputs

- `saved/riscv_pipeline_hierFP.enc`
- `saved/riscv_pipeline_final.enc`
- `outputs/riscv_pipeline.gds`
- `outputs/riscv_pipeline.lef`
- `outputs/riscv_pipeline_pnr.def`
- `outputs/riscv_pipeline_pnr.sdc`
- `outputs/riscv_pipeline_pnr.spef`
- `outputs/riscv_pipeline_pnr_sta.v`
- `outputs/riscv_pipeline_pnr_pg.v`

## Scale (1x since 2026-11-04)

The flow runs at real 7 nm size (`RISCV_SCALE=1`, default) with the same
collateral as `mcu/`: the repo tech LEF
`Asap7/asap7/asap7sc7p5t_28/techlef_misc/asap7_tech_1x_201209.fixed.lef`,
1x cell LEFs, QRC `qrcTechFile_typ03_unscaledV02`, GDS units 2000.  Every
length in `tcl/config.tcl` and the steps is written in 1x um through
`riscv_len`; `RISCV_SCALE=4` reproduces the old 4x numbers exactly (comparison
only, its GDS cannot go through Calibre).  The outputs in `outputs/` dated
2026-08-12 are from the 4x run.  `tcl/innovus_PnR.tcl` is the old monolithic
script, not used by `tcl/innovus.tcl`, and is still 4x.

## Calibre

After `steps/08_export.tcl`:

```bash
cd ../calibre && make drc
```

`../calibre` reuses `mcu/calibre` (Makefile + scripts) with its own
`project_setup.tcl`; reports go to `../calibre/reports`.  It runs all six rule
groups, aux4 included, and refuses a 4x DEF/GDS.

## Notes

The current Genus result maps BPU, BTB/BHT, and the register file into
standard cells. This Innovus flow therefore does not load SRAM macro LEF/Lib/GDS
collateral. If those blocks are later changed to hard SRAM macros, add their
LEF/Lib/GDS files in `tcl/config.tcl` and add macro floorplanning before power
planning.
