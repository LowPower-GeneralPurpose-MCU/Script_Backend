`timescale 1ns / 1ps
// =============================================================================
// tb_riscv_pipeline.sv - test block-level cho core/riscv_pipeline.v
//     python gen_riscv_pipeline_mem.py && COV=1 ./run_block_sim.sh riscv_pipeline
//
// Harness (DUT, bo nho hanh vi, mo hinh I/D-cache, hop thu, debugger) nam trong
// tests/rvp_core_tb.svh.  Chuong trinh chay HAI pha:
//   pha 0: D-cache 1 chu ky stall/truy cap, I-cache khong stall, riscv_start tre 10 chu ky
//   pha 1: stall ngau nhien I-cache (25 %) va D-cache (1..4 chu ky)
// Moi pha so chu ky trong bo nho voi riscv_pipeline_sig.mem (vplan/riscv_pipeline.csv).
// =============================================================================
module tb_riscv_pipeline;
    `include "tests/rvp_core_tb.svh"

    initial begin
        $display("=== tb_riscv_pipeline ===");
        run_core_suite();
        report();
    end
endmodule
