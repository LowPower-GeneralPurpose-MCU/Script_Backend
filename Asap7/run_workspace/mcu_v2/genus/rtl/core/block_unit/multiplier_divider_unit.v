//==================================================================================================
// File: multiplier_divider_unit.v
//==================================================================================================
`timescale 1ns / 1ps

module multiplier (
    input clk,
    input reset_n,
    input stall_id_ex,
    input md_type,
    input [31:0] alu_in1,
    input [31:0] alu_in2,
    input [2:0] md_operation,
    output [31:0] md_result,
    output md_alu_stall,
    output md_alu_done
);

    // -------------------------------------------------------------------------
    // E1 (2026-12-03) - BO NHAN PIPELINE 2 TANG.
    //
    // Truoc: shift-add 4 bit / chu ky -> 9 chu ky tu start toi DONE (8 BUSY),
    // CoreMark RV32IM mat ~78k chu ky muldiv stall.
    //
    // Nay: START -> MUL1 -> MUL2 -> DONE, latency 3 (stall 3 chu ky thay vi 9).
    //   START (IDLE): chot toan hang 33 bit da mo rong dau theo loai lenh.  Chi
    //                 la day + 1 cong AND sau mux forward - KHONG them gi vao duong
    //                 forward ->  bo nhan (truoc day con co bo dao dau 32 bit o day).
    //   MUL1        : bon tich rieng 17x17 tu flop (aL*bL, aH*bL, aL*bH, aH*bH,
    //                 voi a = aH*2^16 + aL, aH co dau 17 bit, aL khong dau 16 bit)
    //                 -> 4 thanh ghi tich rieng (32 + 3*34 bit).
    //   MUL2        : cong 4 tich rieng da dich (64 bit) -> chon nua cao/thap ->
    //                 md_result_reg.
    //   DONE        : nhu cu - giu ket qua toi khi ID/EX nha lenh.
    // Nhan co dau tren 33 bit nen khong con buoc lay tri tuyet doi / dao dau ket
    // qua (hai bo dao dau 32 + 64 bit cu).  MUL chi lay 32 bit thap, khong phu
    // thuoc dau -> dung nhanh khong dau.
    //
    // Huy lenh: nhu cu, md_type/md_operation khong con la MUL o MUL1/MUL2 ->
    // ve IDLE, md_result_reg khong doi.
    // -------------------------------------------------------------------------
    wire mul_inst_w = md_type & (~md_operation[2]);

    localparam STATE_IDLE = 2'b00;
    localparam STATE_MUL1 = 2'b01;
    localparam STATE_MUL2 = 2'b11;
    localparam STATE_DONE = 2'b10;

    reg [1:0]  state;
    reg [32:0] a_q, b_q;
    reg        hi_q;               // 1: MULH/MULHSU/MULHU lay [63:32]
    reg [31:0] pp_ll;              // aL * bL (khong dau)
    reg [33:0] pp_hl, pp_lh, pp_hh;// co dau
    reg [31:0] md_result_reg;

    wire start_mul = (state == STATE_IDLE) && mul_inst_w;

    // md_operation: 000 MUL, 001 MULH (s*s), 010 MULHSU (s*u), 011 MULHU (u*u)
    wire a_sgn = (md_operation == 3'b001) || (md_operation == 3'b010);
    wire b_sgn = (md_operation == 3'b001);

    wire        [15:0] aL = a_q[15:0];
    wire        [15:0] bL = b_q[15:0];
    wire signed [16:0] aH = a_q[32:16];
    wire signed [16:0] bH = b_q[32:16];

    wire        [31:0] pp_ll_w = aL * bL;
    wire signed [33:0] pp_hl_w = aH * $signed({1'b0, bL});
    wire signed [33:0] pp_lh_w = $signed({1'b0, aL}) * bH;
    wire signed [33:0] pp_hh_w = aH * bH;

    wire [63:0] prod = {32'b0, pp_ll}
                     + ({{30{pp_hl[33]}}, pp_hl} << 16)
                     + ({{30{pp_lh[33]}}, pp_lh} << 16)
                     + ({{30{pp_hh[33]}}, pp_hh} << 32);

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            state         <= STATE_IDLE;
            a_q           <= 33'b0;
            b_q           <= 33'b0;
            hi_q          <= 1'b0;
            pp_ll         <= 32'b0;
            pp_hl         <= 34'b0;
            pp_lh         <= 34'b0;
            pp_hh         <= 34'b0;
            md_result_reg <= 32'b0;
        end else begin
            case (state)
                STATE_IDLE: if (start_mul) begin
                    a_q   <= {a_sgn & alu_in1[31], alu_in1};
                    b_q   <= {b_sgn & alu_in2[31], alu_in2};
                    hi_q  <= (md_operation[1:0] != 2'b00);
                    state <= STATE_MUL1;
                end
                STATE_MUL1: if (!mul_inst_w) begin
                    state <= STATE_IDLE;
                end else begin
                    pp_ll <= pp_ll_w;
                    pp_hl <= pp_hl_w;
                    pp_lh <= pp_lh_w;
                    pp_hh <= pp_hh_w;
                    state <= STATE_MUL2;
                end
                STATE_MUL2: if (!mul_inst_w) begin
                    state <= STATE_IDLE;
                end else begin
                    md_result_reg <= hi_q ? prod[63:32] : prod[31:0];
                    state         <= STATE_DONE;
                end
                // Chi thoat khi ID/EX nha lenh.
                STATE_DONE: if (!stall_id_ex) state <= STATE_IDLE;
            endcase
        end
    end

    assign md_alu_done  = (state == STATE_DONE);
    assign md_alu_stall = (state == STATE_MUL1) || (state == STATE_MUL2) || start_mul;
    assign md_result    = md_result_reg;

endmodule


module divider (
    input clk,
    input reset_n,
    input stall_id_ex,
    input md_type,
    input [31:0] alu_in1,
    input [31:0] alu_in2,
    input [2:0] md_operation,
    output [31:0] md_result,
    output md_alu_stall,
    output md_alu_done
);

    localparam BITS_PER_CYCLE = 2;

    wire is_div_op = md_operation[2];
    wire is_div = is_div_op && (md_operation[1:0] == 2'b00);
    wire is_divu = is_div_op && (md_operation[1:0] == 2'b01);
    wire is_rem = is_div_op && (md_operation[1:0] == 2'b10);
    wire is_remu = is_div_op && (md_operation[1:0] == 2'b11);

    wire signed_op = is_div | is_rem;
    wire div_inst = is_div | is_divu;

    localparam STATE_IDLE = 2'b00;
    localparam STATE_BUSY = 2'b01;
    localparam STATE_FINAL = 2'b10;
    localparam STATE_DONE = 2'b11;

    reg [1:0] state;

    reg [31:0] dividend_orig;
    reg [31:0] dividend_abs;
    reg [31:0] divisor_abs;
    reg [31:0] quotient;
    reg [31:0] remainder;
    reg [31:0] mask;
    reg invert_res;
    reg div_inst_q;
    
    reg [31:0] rem_tmp;
    reg [31:0] quo_tmp;
    reg [31:0] mask_tmp;

    integer step;

    reg [31:0] md_result_reg;
    reg [31:0] md_result_next;
    reg md_alu_stall_next;
    reg md_alu_done_next;

    wire start_div = (state == STATE_IDLE) && md_type && is_div_op;

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            state <= STATE_IDLE;
            md_result_reg <= 32'd0;
            dividend_orig <= 32'd0;
            dividend_abs <= 32'd0;
            divisor_abs <= 32'd0;
            quotient <= 32'd0;
            remainder <= 32'd0;
            mask <= 32'd0;
            invert_res <= 1'b0;
            div_inst_q <= 1'b0;
        end else begin
            md_result_reg <= md_result_next;

            case (state)
                STATE_IDLE: begin
                    if (start_div) begin
                        dividend_orig <= alu_in1;

                        if (signed_op) begin
                            if (alu_in1[31]) begin
                                dividend_abs <= -alu_in1;
                            end else begin
                                dividend_abs <= alu_in1;
                            end
                            
                            if (alu_in2[31]) begin
                                divisor_abs <= -alu_in2;
                            end else begin
                                divisor_abs <= alu_in2;
                            end
                        end else begin
                            dividend_abs <= alu_in1;
                            divisor_abs <= alu_in2;
                        end

                        quotient <= 32'd0;
                        remainder <= 32'd0;
                        mask <= 32'h8000_0000;

                        invert_res <= (is_div && (alu_in1[31] ^ alu_in2[31]) && (alu_in2 != 32'd0)) ||
                                      (is_rem && alu_in1[31]);
                        
                        div_inst_q <= div_inst;

                        state <= STATE_BUSY;
                    end
                end

                STATE_BUSY: begin
                    remainder <= rem_tmp;
                    quotient <= quo_tmp;
                    mask <= mask_tmp;

                    if (mask_tmp == 32'd0) begin
                        state <= STATE_FINAL;
                    end
                end

                STATE_FINAL: begin
                    state <= STATE_DONE;
                end

                STATE_DONE: begin
                    if (!stall_id_ex) state <= STATE_IDLE;
                end

            endcase
        end
    end

    always @(*) begin
        md_result_next = md_result_reg;
        md_alu_stall_next = 1'b0;
        md_alu_done_next = 1'b0;

        rem_tmp = remainder;
        quo_tmp = quotient;
        mask_tmp = mask;

        case (state)
            STATE_IDLE: begin
                if (start_div) begin
                    md_alu_stall_next = 1'b1;
                    md_alu_done_next = 1'b0;
                end
            end
            
            STATE_BUSY: begin
                for (step = 0; step < BITS_PER_CYCLE; step = step + 1) begin
                    if (mask_tmp != 32'd0) begin
                        if (dividend_abs & mask_tmp) begin
                            rem_tmp = (rem_tmp << 1) | 1'b1;
                        end else begin
                            rem_tmp = (rem_tmp << 1);
                        end

                        if ((rem_tmp >= divisor_abs) && (divisor_abs != 32'd0)) begin
                            rem_tmp = rem_tmp - divisor_abs;
                            quo_tmp = quo_tmp | mask_tmp;
                        end

                        mask_tmp = mask_tmp >> 1;
                    end
                end

                md_alu_stall_next = 1'b1;
                md_alu_done_next = 1'b0;
            end

            STATE_FINAL: begin
                md_alu_stall_next = 1'b1;
                md_alu_done_next = 1'b0;

                if (divisor_abs == 32'd0) begin
                    if (div_inst_q) begin
                        md_result_next = 32'hFFFF_FFFF;
                    end else begin
                        md_result_next = dividend_orig;
                    end
                end else if (div_inst_q) begin
                    if (invert_res) begin
                        md_result_next = -quotient;
                    end else begin
                        md_result_next = quotient;
                    end
                end else begin
                    if (invert_res) begin
                        md_result_next = -remainder;
                    end else begin
                        md_result_next = remainder;
                    end
                end
            end

            STATE_DONE: begin
                md_alu_stall_next = 1'b0;
                md_alu_done_next  = 1'b1;
                md_result_next    = md_result_reg;
            end
        endcase
    end
    
    assign md_result = md_result_reg;
    assign md_alu_stall = (state == STATE_BUSY) || (state == STATE_FINAL) || start_div;
    assign md_alu_done = (state == STATE_DONE);

endmodule
