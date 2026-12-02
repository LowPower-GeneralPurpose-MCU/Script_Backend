# top: tb_riscv_pipeline
# Core RV32IMAFC 5 tang + CSR + PMP + debug + ngat (ENABLE_F=1, A bat bang defparam trong tb)
# Chuong trinh: tests/riscv_pipeline.mem (gen_riscv_pipeline_mem.py), harness tests/rvp_core_tb.svh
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
tests/tb_riscv_pipeline.sv
