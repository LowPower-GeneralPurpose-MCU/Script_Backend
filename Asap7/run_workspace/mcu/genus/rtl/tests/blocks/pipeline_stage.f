# top: tb_pipeline_stage
# Cac tang IF/ID/EX/MEM/WB + riscv_c_decompressor; chay trong core that (harness
# tests/rvp_core_tb.svh) + test don vi decompressor / execute / memory_access
core/block_unit/control_unit.v
core/block_unit/forwarding_unit.v
core/block_unit/pipeline_control_unit.v
core/block_unit/branch_prediction_unit.v
core/block_unit/multiplier_divider_unit.v
core/block_unit/pmp_unit.v
core/block_unit/floating_point_unit.v
core/register_file/register_file.v
core/pipeline_register/pipeline_register.v
core/pipeline_stage/pipeline_stage.v
core/riscv_pipeline.v
tests/tb_pipeline_stage.sv
