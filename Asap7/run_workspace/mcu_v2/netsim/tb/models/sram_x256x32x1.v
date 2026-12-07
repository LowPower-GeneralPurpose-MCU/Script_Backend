// =============================================================================
// sram_x256x32x1 - model macro OpenFinRAM CHI CHO NETSIM (project_setup.tcl NS_SRAM_MODELS).
//
// Chuc nang giong mcu_v2/macros/sim/sram_x256x32x1.v (da so voi RTL cu: tb_ofr_wrapper,
// 39985 lan so, 0 sai), viet theo tech/verilog_sp/sram_control.v cua OpenFinRAM:
//   - ce_n/we_n/oe_n/A/D chot o canh len clk; ghi: ce_n=0 & we_n=0.
//   - doc: ce_n=0 & we_n=1 & oe_n=0 -> Q hop le trong chu ky ngay sau canh do.
//   - chu ky khong doc: Q = X (macro that khong giu Q); wrapper asap7_sram_1rw /
//     cache_sram_array giu du lieu bang q_hold.
// Khac ban macros/sim: Q qua specify path posedge clk -> Q (mac dinh tCQ), de
// SDF cua KHOI 16 (IOPATH tu .lib) annotate de len.  Ban clk->q = 0 cho phep
// flop doc Q voi clock skew that chot du lieu MOI cung canh (race hold gia) -
// cung ly do voi model srambank cua mcu/netsim/tb/models.
// sdel[3:0] (tap tre doc) khong anh huong chuc nang.
// =============================================================================
`timescale 1ns / 1ps
`celldefine
module sram_x256x32x1 (
    input              clk,
    input              ce_n,
    input              we_n,
    input              oe_n,
    input  [3:0]       sdel,
    input  [9:0]  A,
    input  [31:0] D,
    output [31:0] Q
);
    reg [31:0] mem [0:1023];
    reg [31:0] q_r;

    always @(posedge clk) begin
        if (!ce_n && !we_n)
            mem[A] <= D;
        if (!ce_n && we_n && !oe_n)
            q_r <= mem[A];
        else
            q_r <= {32{1'bx}};
    end

    assign Q = q_r;

    specify
        specparam tCQ = 0.3;   // ns, chi dung khi SDF khong annotate
        (posedge clk *> (Q : D)) = (tCQ, tCQ);
    endspecify
endmodule
`endcelldefine
