// =============================================================================
// srambank_256x4x32_6t122 - model SRAM CHI CHO NETSIM (project_setup.tcl NS_SRAM_MODELS).
//
// Ban goc genus/rtl/tests/models/srambank_256x4x32_6t122.v (asap7_sram_0p0, dung cho mo phong RTL)
// doi dataout NGAY canh clk (clk->q = 0) va khong co khoi specify.  Netlist PnR
// + SDF co clock skew that: flop doc dataout ma clock toi SAU chan clk cua SRAM
// co the chot ngay du lieu MOI cung canh do (race hold) - STA thi tinh clk->q
// that trong .lib nen khong thay.  Nghi van (CHUA xac nhan) cho make func
// 2026-10-26: PA0 = X o t = 435 ns, truoc ca lan doc flash dau tien, trong khi
// make rtl / make syn (khong CTS) PASS va XSim netlist syn khong UDP init doc
// flash dung 1066 ns nhu RTL.
//
// Sua: dataout qua specify path posedge clk -> dataout, mac dinh tCQ; SDF co
// IOPATH cua SRAM (truoc day canh bao SDFNSB) thi annotate de len gia tri .lib.
// Chuc nang giu y nguyen ban goc.
// =============================================================================
`timescale 1ns / 1ps
`celldefine
module srambank_256x4x32_6t122 (
    input                 clk,
    input      [9:0] ADDRESS,
    input      [31:0] wd,
    input                 banksel,
    input                 read,
    input                 write,
    output     [31:0] dataout   // chot toi lan doc ke tiep, khong doi khi ghi
);
    reg [31:0] mem [0:1023];
    reg [31:0] dataout_q;

    always @(posedge clk) begin
        if (write & banksel)
            mem[ADDRESS] <= wd;
        else if (read & banksel)
            dataout_q <= mem[ADDRESS];
    end

    assign dataout = dataout_q;

    specify
        specparam tCQ = 0.3;   // ns, chi dung khi SDF khong annotate
        (posedge clk *> (dataout : wd)) = (tCQ, tCQ);
    endspecify
endmodule
`endcelldefine
