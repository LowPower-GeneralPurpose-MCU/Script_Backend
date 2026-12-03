`timescale 1ns / 1ps
// =========================================================================
// APB slave chi gom TRNG 128-bit + RO-PUF 128-bit (khong co ASCON).
// Dung lam TOP cho luong ASIC rieng (Genus/Innovus run_workspace/trng).
// Ban do thanh ghi GIONG HET apb_ascon.v o cac offset cua TRNG/PUF, nen
// firmware/driver dung chung duoc.
//
//   0x000 CTRL       RW  [2] TRNG_RST (muc CAO, khong tu xoa) [3] TRNG_EN
//   0x004 STATUS     RO  [2] TRNG_VALID
//   0x070-0x07C      RO  TRNG_RAND[127:0] (0x070 = bit 127:96)
//   0x080 PUF_CTRL   RW  [0] START (tu xoa) [1] SCAN [12:8] WIN_LOG2 [23:16] CHAL
//   0x084 PUF_STATUS RO  [0] BUSY [1] DONE [2] LAST_BIT
//   0x088/0x08C      RO  PUF_CNT_A / PUF_CNT_B
//   0x090-0x09C      RO  PUF_RESP[127:0] (0x090 = bit 127:96)
// =========================================================================
module apb_trng_puf (
    input  wire        PCLK,
    input  wire        PRESETn,
    input  wire        PSEL,
    input  wire        PENABLE,
    input  wire        PWRITE,
    input  wire [11:0] PADDR,
    input  wire [31:0] PWDATA,
    output wire [31:0] PRDATA,
    output wire        PREADY,
    output wire        PSLVERR,
    output wire        o_active     // giu clock gate mo khi TRNG/PUF dang chay
);
    assign PREADY = 1'b1;

    wire write_en = PSEL & PENABLE &  PWRITE;
    wire read_en  = PSEL & PENABLE & ~PWRITE;

    wire addr_wr_ok = (PADDR == 12'h000) || (PADDR == 12'h080);
    wire addr_rd_ok = (PADDR == 12'h000) || (PADDR == 12'h004) ||
                      (PADDR == 12'h070) || (PADDR == 12'h074) ||
                      (PADDR == 12'h078) || (PADDR == 12'h07C) ||
                      (PADDR == 12'h080) || (PADDR == 12'h084) ||
                      (PADDR == 12'h088) || (PADDR == 12'h08C) ||
                      (PADDR == 12'h090) || (PADDR == 12'h094) ||
                      (PADDR == 12'h098) || (PADDR == 12'h09C);
    assign PSLVERR = (write_en & ~addr_wr_ok) | (read_en & ~addr_rd_ok);

    reg [3:0]  ctrl_reg;        // chi giu bit 3:2 co nghia
    reg [31:0] puf_ctrl_reg;
    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            ctrl_reg     <= 4'h0;
            puf_ctrl_reg <= 32'h0;
        end else begin
            puf_ctrl_reg[0] <= 1'b0;                       // START tu xoa
            if (write_en && PADDR == 12'h000) ctrl_reg     <= PWDATA[3:0];
            if (write_en && PADDR == 12'h080) puf_ctrl_reg <= PWDATA;
        end
    end

    wire [127:0] trng_rand_out;
    wire         trng_valid;
    wire         puf_busy, puf_done, puf_last_bit;
    wire [23:0]  puf_cnt_a, puf_cnt_b;
    wire [127:0] puf_resp;

    trng_128b u_trng (
        .clock    (PCLK),
        .reset    (~PRESETn | ctrl_reg[2]),
        .enable   (ctrl_reg[3]),
        .valid    (trng_valid),
        .rand_out (trng_rand_out)
    );

    ro_puf #(
        .N_PAIRS  (128),
        .N_STAGES (7),
        .CNT_W    (24)
    ) u_puf (
        .clk      (PCLK),
        .rst_n    (PRESETn),
        .start    (puf_ctrl_reg[0]),
        .scan     (puf_ctrl_reg[1]),
        .chal     (puf_ctrl_reg[23:16]),
        .win_log2 (puf_ctrl_reg[12:8]),
        .busy     (puf_busy),
        .done     (puf_done),
        .last_bit (puf_last_bit),
        .cnt_a    (puf_cnt_a),
        .cnt_b    (puf_cnt_b),
        .resp     (puf_resp)
    );

    reg [31:0] prdata_reg;
    always @(*) begin
        case (PADDR)
            12'h000: prdata_reg = {28'h0, ctrl_reg};
            12'h004: prdata_reg = {29'h0, trng_valid, 2'b00};
            12'h070: prdata_reg = trng_rand_out[127:96];
            12'h074: prdata_reg = trng_rand_out[95:64];
            12'h078: prdata_reg = trng_rand_out[63:32];
            12'h07C: prdata_reg = trng_rand_out[31:0];
            12'h080: prdata_reg = puf_ctrl_reg;
            12'h084: prdata_reg = {29'h0, puf_last_bit, puf_done, puf_busy};
            12'h088: prdata_reg = {8'h0, puf_cnt_a};
            12'h08C: prdata_reg = {8'h0, puf_cnt_b};
            12'h090: prdata_reg = puf_resp[127:96];
            12'h094: prdata_reg = puf_resp[95:64];
            12'h098: prdata_reg = puf_resp[63:32];
            12'h09C: prdata_reg = puf_resp[31:0];
            default: prdata_reg = 32'h0;
        endcase
    end
    assign PRDATA   = read_en ? prdata_reg : 32'h0;
    assign o_active = ctrl_reg[3] | puf_ctrl_reg[0] | puf_busy;
endmodule
