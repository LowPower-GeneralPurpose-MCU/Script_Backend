`timescale 1ns / 1ps

// Generic single-port (1RW) memory array built from ASAP7 hard macros.
//
// mcu_v2: macro la sram_x256x32x1 (OpenFinRAM), cung 1024 x 32.
// One srambank_256x4x32_6t122 holds 1024 words x 32 bits (4 KiB).  Deeper
// arrays stack banks; the upper address bits select the bank and only the
// selected bank sees banksel asserted, so exactly one macro is active per
// request.
//
//   addr[ADDR_W-1:10] = bank number   (only when ADDR_W > 10)
//   addr[9:0]         = row inside the selected bank
//
// DATA_W may be narrower than 32.  Unused macro write bits are tied low and
// the unused read bits are dropped.  The cache tag arrays no longer come
// through here: they use srambank_128x4x20_6t122 (asap7_sram_tag_512x20 in
// cache_sram_array.v), which fits a 512 x 19-bit tag at 95% instead of 29.7%.
//
// The macro registers dataout: rdata is valid the cycle after `read` and holds
// its value until the next read.

module asap7_sram_1rw #(
    parameter ADDR_W = 10,
    parameter DATA_W = 32
)(
    input  wire               clk,
    input  wire               read,
    input  wire               write,
    input  wire [ADDR_W-1:0]  addr,
    input  wire [DATA_W-1:0]  wdata,
    output wire [DATA_W-1:0]  rdata
);

    localparam ROW_ADDR_W  = 10;
    // sdel cua OpenFinRAM: chon tap tre ngan/dai cho 4 pha noi (blprech, wl,
    // sae, saprech).  1111 = tap dai nhat = nhieu margin doc nhat.
    localparam [3:0] SRAM_SDEL = 4'b1111;
    localparam BANK_ADDR_W = (ADDR_W > ROW_ADDR_W) ? (ADDR_W - ROW_ADDR_W) : 1;
    localparam NUM_BANKS   = (ADDR_W > ROW_ADDR_W) ? (1 << (ADDR_W - ROW_ADDR_W)) : 1;

    wire [BANK_ADDR_W-1:0] bank_sel;
    wire [ROW_ADDR_W-1:0]  row_addr;

    generate
        if (ADDR_W > ROW_ADDR_W) begin : G_BANKED_ADDR
            assign bank_sel = addr[ADDR_W-1:ROW_ADDR_W];
            assign row_addr = addr[ROW_ADDR_W-1:0];
        end else begin : G_SINGLE_ADDR
            assign bank_sel = {BANK_ADDR_W{1'b0}};
            assign row_addr = {{(ROW_ADDR_W-ADDR_W){1'b0}}, addr};
        end
    endgenerate

    wire [31:0] macro_wdata;

    assign macro_wdata[DATA_W-1:0] = wdata;
    generate
        if (DATA_W < 32) begin : G_WDATA_PAD
            assign macro_wdata[31:DATA_W] = {(32-DATA_W){1'b0}};
        end
    endgenerate

    wire [31:0] bank_rdata [0:NUM_BANKS-1];
    wire [31:0] rdata_full;

    genvar i;
    generate
        for (i = 0; i < NUM_BANKS; i = i + 1) begin : G_SRAM_BANK
            // mcu_v2: OpenFinRAM macro sram_x256x32x1 (1024 x 32, A[9:0]) thay
            // cho srambank_256x4x32_6t122.  ce_n/we_n/oe_n tich cuc muc thap;
            // we_n=0 la ghi bat ke oe_n (write uu tien read nhu srambank).
            // Q cua OpenFinRAM chi hop le o chu ky ngay sau lenh doc, srambank
            // thi GIU dataout toi lan doc sau -> q_hold giu lai, khong them
            // latency (rdata van hop le chu ky sau `read`).
            wire        bank_hit = (bank_sel == i);
            wire        do_read  = read & ~write & bank_hit;
            wire [31:0] macro_q;
            reg         rd_q;
            reg  [31:0] q_hold;

            sram_x256x32x1 u_sram (
                .clk  (clk),
                .ce_n (~((read | write) & bank_hit)),
                .we_n (~write),
                .oe_n (~do_read),
                .sdel (SRAM_SDEL),
                .A    (row_addr),
                .D    (macro_wdata),
                .Q    (macro_q)
            );

            always @(posedge clk) begin
                rd_q <= do_read;
                if (rd_q)
                    q_hold <= macro_q;
            end

            assign bank_rdata[i] = rd_q ? macro_q : q_hold;
        end
    endgenerate

    generate
        if (NUM_BANKS == 1) begin : G_SINGLE_RDATA
            assign rdata_full = bank_rdata[0];
        end else begin : G_BANKED_RDATA
            // R6 - `read_bank_q` song trong nhanh nay, khong o muc module.
            //
            // Macro tra dataout MOT chu ky sau yeu cau nen phai nho bank da doc.
            // Nhung voi NUM_BANKS == 1 khong co gi de chon: khai bao o muc module
            // thi flop do CHET va Genus bao CDFG-508 (`Removing unused flip-flop
            // register 'read_bank_q'`) o MOI lan chay, cho ca hai mang tag
            // ADDR_W = 9. Dat trong nhanh > 1 bank thi canh bao bien mat ma hanh
            // vi khong doi mot bit nao.
            reg [BANK_ADDR_W-1:0] read_bank_q;

            always @(posedge clk) begin
                if (read)
                    read_bank_q <= bank_sel;
            end

            assign rdata_full = bank_rdata[read_bank_q];
        end
    endgenerate

    assign rdata = rdata_full[DATA_W-1:0];

endmodule
