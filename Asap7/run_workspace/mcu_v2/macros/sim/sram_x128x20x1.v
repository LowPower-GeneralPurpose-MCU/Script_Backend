`timescale 1ns / 1ps
// SIMULATION ONLY - model hanh vi cua macro OpenFinRAM sram_x128x20x1 (viet tay theo
// tech/verilog_sp/sram_control.v cua OpenFinRAM @751afff):
//   - ce_n/we_n/oe_n/A/D chot o canh len clk.
//   - ghi: ce_n=0 & we_n=0 (bat ke oe_n).
//   - doc: ce_n=0 & we_n=1 & oe_n=0 -> Q hop le trong chu ky ngay sau canh do.
//   - chu ky khong doc: Q = X (macro that khong giu Q - oe_out = read_q), de mo
//     phong bat duoc logic nao con dua vao Q cu.  Wrapper mcu_v2 giu bang q_hold.
// Trong synthesis/PnR macro la hard macro (.lib/.lef), KHONG dua file nay vao RTL_FILES.
module sram_x128x20x1 (
    input              clk,
    input              ce_n,
    input              we_n,
    input              oe_n,
    input  [3:0]       sdel,
    input  [8:0]  A,
    input  [19:0] D,
    output reg [19:0] Q
);
    reg [19:0] mem [0:511];
    always @(posedge clk) begin
        if (!ce_n && !we_n)
            mem[A] <= D;
        if (!ce_n && we_n && !oe_n)
            Q <= mem[A];
        else
            Q <= {20{1'bx}};
    end
endmodule
