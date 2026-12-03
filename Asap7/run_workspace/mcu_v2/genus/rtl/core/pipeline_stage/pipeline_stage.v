//==================================================================================================
// File: pipeline_stage.v
//==================================================================================================
module riscv_c_decompressor (
    input wire [15:0] instr16,
    output reg [31:0] instr32
);
    localparam [31:0] NOP32 = 32'h00000013;

    function automatic [31:0] enc_r;
        input [6:0] funct7;
        input [4:0] rs2;
        input [4:0] rs1;
        input [2:0] funct3;
        input [4:0] rd;
        input [6:0] opcode;
        begin
            enc_r = {funct7, rs2, rs1, funct3, rd, opcode};
        end
    endfunction

    function automatic [31:0] enc_i;
        input [11:0] imm;
        input [4:0] rs1;
        input [2:0] funct3;
        input [4:0] rd;
        input [6:0] opcode;
        begin
            enc_i = {imm, rs1, funct3, rd, opcode};
        end
    endfunction

    function automatic [31:0] enc_s;
        input [11:0] imm;
        input [4:0] rs2;
        input [4:0] rs1;
        input [2:0] funct3;
        begin
            enc_s = {imm[11:5], rs2, rs1, funct3, imm[4:0], 7'b0100011};
        end
    endfunction

    wire [1:0] quadrant = instr16[1:0];
    wire [2:0] funct3_c = instr16[15:13];
    wire [4:0] crd      = instr16[11:7];
    wire [4:0] crs2     = instr16[6:2];
    wire [4:0] crd_p    = {2'b01, instr16[4:2]};     // x8-x15
    wire [4:0] crs1_p   = {2'b01, instr16[9:7]};     // x8-x15
    wire [4:0] crs2_p   = {2'b01, instr16[4:2]};     // x8-x15

    // Immediate encodings
    wire [11:0] ci_imm   = {{6{instr16[12]}}, instr16[12], instr16[6:2]};
    wire [11:0] cl_imm   = {5'b00000, instr16[5], instr16[12:10], instr16[6], 2'b00};
    wire [11:0] lwsp_imm = {4'b0000, instr16[3:2], instr16[12], instr16[6:4], 2'b00};
    wire [11:0] swsp_imm = {4'b0000, instr16[8:7], instr16[12:9], 2'b00};
    wire [11:0] shamt_imm = {7'b0000000, instr16[6:2]};

    // C.ADDI4SPN: nzuimm[5:4|9:6|2|3] → offset scaled by 4
    wire [11:0] ciw_imm  = {2'b00, instr16[10:7], instr16[12:11], instr16[5], instr16[6], 2'b00};

    // C.ADDI16SP: nzimm[9|4|6|8:7|5] → sign-extended, scaled by 16
    wire [11:0] c16sp_imm = {{3{instr16[12]}}, instr16[12], instr16[4:3], instr16[5], instr16[2], instr16[6], 4'b0000};

    // C.LUI: nzimm[17|16:12]
    wire [31:0] clui_imm = {{15{instr16[12]}}, instr16[12], instr16[6:2], 12'b0};

    // C.J / C.JAL: offset[11|4|9:8|10|6|7|3:1|5]
    wire [20:0] cj_imm_raw = {{10{instr16[12]}}, instr16[12], instr16[8], instr16[10:9], instr16[6],
                               instr16[7], instr16[2], instr16[11], instr16[5:3], 1'b0};
    // Encode as JAL rd, offset: imm[20|10:1|11|19:12]
    wire [31:0] cj_jal;
    assign cj_jal = {cj_imm_raw[20], cj_imm_raw[10:1], cj_imm_raw[11], cj_imm_raw[19:12]};

    // C.BEQZ / C.BNEZ: offset[8|4:3|7:6|2:1|5]
    wire [12:0] cb_imm_raw = {{5{instr16[12]}}, instr16[12], instr16[6:5], instr16[2], instr16[11:10], instr16[4:3], 1'b0};
    // Encode as B-type: imm[12|10:5] | rs2 | rs1 | funct3 | imm[4:1|11] | opcode
    wire [11:0] cb_imm_enc = {cb_imm_raw[12], cb_imm_raw[10:5], cb_imm_raw[4:1], cb_imm_raw[11]};

    always @(*) begin
        instr32 = NOP32;

        case (quadrant)
            // =========================================
            // Quadrant 0 (Q0)
            // =========================================
            2'b00: begin
                case (funct3_c)
                    3'b000: begin // C.ADDI4SPN: addi rd', x2, nzuimm
                        if (ciw_imm != 12'd0)
                            instr32 = enc_i(ciw_imm, 5'd2, 3'b000, crd_p, 7'b0010011);
                        else
                            instr32 = NOP32; // Reserved (nzuimm=0)
                    end
                    3'b010: instr32 = enc_i(cl_imm, crs1_p, 3'b010, crd_p, 7'b0000011); // C.LW
                    3'b110: instr32 = enc_s(cl_imm, crd_p, crs1_p, 3'b010);             // C.SW
                    default: instr32 = NOP32;
                endcase
            end

            // =========================================
            // Quadrant 1 (Q1)
            // =========================================
            2'b01: begin
                case (funct3_c)
                    3'b000: instr32 = enc_i(ci_imm, crd, 3'b000, crd, 7'b0010011);      // C.ADDI / C.NOP
                    3'b001: begin // C.JAL (RV32 only): jal x1, offset
                        instr32 = {cj_jal[19:0], 5'd1, 7'b1101111};
                    end
                    3'b010: instr32 = enc_i(ci_imm, 5'd0, 3'b000, crd, 7'b0010011);     // C.LI
                    3'b011: begin // C.LUI / C.ADDI16SP
                        if (crd == 5'd2) begin // C.ADDI16SP
                            if (c16sp_imm != 12'd0)
                                instr32 = enc_i(c16sp_imm, 5'd2, 3'b000, 5'd2, 7'b0010011);
                            else
                                instr32 = NOP32; // Reserved (nzimm=0)
                        end else if (crd != 5'd0) begin // C.LUI
                            instr32 = {clui_imm[31:12], crd, 7'b0110111};
                        end else begin
                            instr32 = NOP32; // Reserved (rd=0)
                        end
                    end
                    3'b100: begin // C.SRLI, C.SRAI, C.ANDI, C.SUB, C.XOR, C.OR, C.AND
                        case (instr16[11:10])
                            2'b00: begin // C.SRLI
                                instr32 = enc_i({7'b0000000, instr16[6:2]}, crs1_p, 3'b101, crs1_p, 7'b0010011);
                            end
                            2'b01: begin // C.SRAI
                                instr32 = enc_i({7'b0100000, instr16[6:2]}, crs1_p, 3'b101, crs1_p, 7'b0010011);
                            end
                            2'b10: begin // C.ANDI
                                instr32 = enc_i(ci_imm, crs1_p, 3'b111, crs1_p, 7'b0010011);
                            end
                            2'b11: begin // C.SUB, C.XOR, C.OR, C.AND
                                case ({instr16[12], instr16[6:5]})
                                    3'b000: instr32 = enc_r(7'b0100000, crs2_p, crs1_p, 3'b000, crs1_p, 7'b0110011); // C.SUB
                                    3'b001: instr32 = enc_r(7'b0000000, crs2_p, crs1_p, 3'b100, crs1_p, 7'b0110011); // C.XOR
                                    3'b010: instr32 = enc_r(7'b0000000, crs2_p, crs1_p, 3'b110, crs1_p, 7'b0110011); // C.OR
                                    3'b011: instr32 = enc_r(7'b0000000, crs2_p, crs1_p, 3'b111, crs1_p, 7'b0110011); // C.AND
                                    default: instr32 = NOP32;
                                endcase
                            end
                        endcase
                    end
                    3'b101: begin // C.J: jal x0, offset
                        instr32 = {cj_jal[19:0], 5'd0, 7'b1101111};
                    end
                    3'b110: begin // C.BEQZ: beq rs1', x0, offset
                        instr32 = {cb_imm_enc[11:5], 5'd0, crs1_p, 3'b000, cb_imm_enc[4:0], 7'b1100011};
                    end
                    3'b111: begin // C.BNEZ: bne rs1', x0, offset
                        instr32 = {cb_imm_enc[11:5], 5'd0, crs1_p, 3'b001, cb_imm_enc[4:0], 7'b1100011};
                    end
                endcase
            end

            // =========================================
            // Quadrant 2 (Q2)
            // =========================================
            2'b10: begin
                case (funct3_c)
                    3'b000: instr32 = enc_i(shamt_imm, crd, 3'b001, crd, 7'b0010011);   // C.SLLI
                    3'b010: instr32 = (crd != 5'd0) ?
                                      enc_i(lwsp_imm, 5'd2, 3'b010, crd, 7'b0000011) :
                                      NOP32;                                             // C.LWSP
                    3'b100: begin
                        if (!instr16[12]) begin
                            if (crs2 == 5'd0 && crd != 5'd0) begin
                                // C.JR: jalr x0, rs1, 0
                                instr32 = enc_i(12'd0, crd, 3'b000, 5'd0, 7'b1100111);
                            end else if (crs2 != 5'd0 && crd != 5'd0) begin
                                // C.MV: add rd, x0, rs2
                                instr32 = enc_r(7'b0000000, crs2, 5'd0, 3'b000, crd, 7'b0110011);
                            end else begin
                                instr32 = NOP32;
                            end
                        end else begin
                            if (crs2 == 5'd0 && crd == 5'd0) begin
                                // C.EBREAK
                                instr32 = 32'h00100073;
                            end else if (crs2 == 5'd0 && crd != 5'd0) begin
                                // C.JALR: jalr x1, rs1, 0
                                instr32 = enc_i(12'd0, crd, 3'b000, 5'd1, 7'b1100111);
                            end else if (crs2 != 5'd0 && crd != 5'd0) begin
                                // C.ADD: add rd, rd, rs2
                                instr32 = enc_r(7'b0000000, crs2, crd, 3'b000, crd, 7'b0110011);
                            end else begin
                                instr32 = NOP32;
                            end
                        end
                    end
                    3'b110: instr32 = enc_s(swsp_imm, crs2, 5'd2, 3'b010);             // C.SWSP
                    default: instr32 = NOP32;
                endcase
            end

            default: instr32 = NOP32;
        endcase
    end
endmodule

module instruction_fetch (
    input wire reset_n,
    input wire flush_temp,
    input wire trap_enter,
    input wire mret_exec,
    input wire [31:0] reset_vector_in,
    input wire [31:0] mtvec_in,
    input wire [31:0] mepc_in,
    input wire [31:0] ex_mem_branch_target,
    input wire [31:0] id_ex_jal_target,
    input wire [31:0] pc_in,
    input wire [31:0] ex_mem_pc_in,
    input wire [31:0] ex_mem_pc_plus_4,
    input wire ex_mem_jalr,
    input wire [31:0] ex_mem_jalr_target,
    input wire id_ex_jal,
    input wire btb_hit,
    input wire predict_taken,
    input wire actual_taken,
    input wire bpu_correct,
    input wire [31:0] predict_target,
    input wire fetch_two_valid,

    input wire clk,
    // G1 - giao thuc pipeline voi icache.v / ITCM (xem ghi chu ben duoi)
    input wire icache_stall_in,   // = yeu cau chu ky nay KHONG duoc nhan
    input wire icache_rvalid_in,  // = phan hoi cho yeu cau dang bay
    input wire icache_error_in,   // B3 - loi bus, dong bien voi icache_rvalid_in
    input wire fetch_enable,

    // G1 - pc_reg (o riscv_pipeline.v) duoc ghi chu ky nay
    input  wire pc_we,            // pc_reg <= pc_out hoac <= gia tri ep
    input  wire pc_force,         // pc_reg <= reset_vector / dpc (khong phai pc_out)
    input  wire if_accept,        // khong dung nua - giu cho tuong thich
    output wire realign_stall,    // G1 - luon 0 (fetch buffer da ghep san)
    output wire fetch_avail,      // G1 - lenh tai pc_in da du byte trong chu ky nay

    output reg [31:0] pc_out,
    output wire [31:0] pc_plus_4,
    output wire [31:0] pc_plus_8,
    output wire [31:0] instr,
    output wire [31:0] instr_lane1,
    output wire instr_fault,
    output wire icache_read_req,
    output wire icache_read_req_lane1,
    output wire [31:0] icache_addr,
    output wire [31:0] icache_addr_lane1,
    input wire [31:0] icache_read_data,
    input wire [31:0] icache_read_data_lane1
);

    localparam [31:0] IF_NOP = 32'h00000013;

    // =============================================================================
    // G1 (2026-12-03) - FETCH BUFFER, 1 LENH / CHU KY.
    //
    // Truoc day IF phat pc_in vao I-cache va CHO tra loi (2 chu ky / lenh ke ca
    // hit), them 1 chu ky "realign" moi khi lenh 32 bit vat qua hai word (F3).
    // Bay gio tach hai viec:
    //
    //   1. LAY WORD: moi chu ky phat dia chi WORD ke tiep (tuan tu +4, KHONG phu
    //      thuoc du lieu lenh) vao cache; cache tra word o chu ky sau.  Toi da 1
    //      yeu cau dang bay (ifl_*).
    //   2. GHEP LENH: hang doi 3 word q[0..2] lien tiep, q[0] luon la word chua
    //      pc_in.  Phan hoi chi duoc nhan khi dia chi cua no la word ke tiep ma
    //      hang doi can (rsp_match) - moi phan hoi lac duong (sau doi huong, sau
    //      du doan nhanh ma lenh chua duoc nhan...) bi BO, tu lanh.
    //
    // Lenh tai pc_in lay tu "cua so" v0/v1 = hang doi, voi phan hoi dang ve noi
    // tiep vao cuoi (bypass, khong ton chu ky).  Lenh 32 bit vat bien chi can
    // v0 va v1 cung co mat - khong con chu ky realign.
    //
    // Dia chi yeu cau CHI phu thuoc flop (pc_in, qn, ifl_*) va cac nguon doi
    // huong da dang ky (ex_mem_*, id_ex_jal, BTB tra theo pc_in) - KHONG phu
    // thuoc du lieu tra ve tu cache, nen khong tao duong SRAM -> SRAM.
    //
    // Doi huong phat dia chi dich NGAY trong chu ky doi huong:
    //   * back-end (trap/mret/jalr/nhanh sai/jal): khong cho !dcache_stall; neu
    //     pc_reg chua doi (dang dong bang) thi phan hoi dich bi bo, phat lai.
    //   * BTB du doan nhay: chi khi cac word cua lenh nhanh da co / dang bay
    //     (neu khong se bo doi chinh lenh nhanh -> livelock).
    // =============================================================================

    // ---------------------------------------------------------------- hang doi
    reg  [31:0] q_data [0:2];
    reg  [2:0]  q_flt;
    reg  [1:0]  qn;                   // so word hop le, 0..3
    reg         ifl_v;                // co yeu cau dang bay
    reg  [29:0] ifl_a;                // dia chi word cua no

    wire [29:0] a0      = pc_in[31:2];
    wire [29:0] a_next  = a0 + {28'd0, qn};          // word hang doi dang can
    wire        ifl_ok  = ifl_v && (ifl_a == a_next); // yeu cau dang bay la word do
    wire        rsp_match = icache_rvalid_in && ifl_ok;

    // Cua so v0 / v1 (bypass phan hoi)
    wire [31:0] v0   = (qn != 2'd0) ? q_data[0] : icache_read_data;
    wire        v0_f = (qn != 2'd0) ? q_flt[0]  : icache_error_in;
    wire        v0_ok = (qn != 2'd0) || rsp_match;
    wire [31:0] v1   = (qn >= 2'd2) ? q_data[1] : icache_read_data;
    wire        v1_f = (qn >= 2'd2) ? q_flt[1]  : icache_error_in;
    wire        v1_ok = (qn >= 2'd2) || ((qn == 2'd1) && rsp_match);

    // ---------------------------------------------------------------- ghep lenh
    wire [15:0] half0 = pc_in[1] ? v0[31:16] : v0[15:0];
    wire        instr0_compressed = (half0[1:0] != 2'b11);
    wire        need_v1 = pc_in[1] && !instr0_compressed && !v0_f;

    assign fetch_avail = fetch_enable && v0_ok && (!need_v1 || v1_ok);
    assign realign_stall = 1'b0;

    wire [31:0] instr0_expanded;
    riscv_c_decompressor C_DEC0 (
        .instr16(half0),
        .instr32(instr0_expanded)
    );

    wire flt = v0_f || (need_v1 && v1_f);
    assign instr_fault = fetch_avail & flt;

    // B3 - word loi la rac: ep NOP, bit instr_fault moi la thu sinh trap.
    assign instr = (!fetch_avail)     ? IF_NOP :
                   flt                ? IF_NOP :
                   instr0_compressed  ? instr0_expanded :
                   pc_in[1]           ? {v1[15:0], v0[31:16]} :
                                        v0;

    // P1 - hai bo cong song song, mux 2:1 o cuoi (xem CORE_FIX_PLAN.md Phase C).
    wire [31:0] pc_p2 = pc_in + 32'd2;
    wire [31:0] pc_p4 = pc_in + 32'd4;
    wire [31:0] seq_pc = instr0_compressed ? pc_p2 : pc_p4;

    // ---------------------------------------------------------------- next PC
    // redirect_pc KHONG chua seq_pc: no di vao dia chi I-cache va khong duoc
    // phu thuoc du lieu tra ve tu chinh I-cache.
    wire backend_redirect = trap_enter | mret_exec | ex_mem_jalr | !bpu_correct | id_ex_jal;
    wire btb_redirect     = btb_hit && predict_taken;
    reg  [31:0] redirect_pc;
    always @(*) begin
        if (trap_enter)                         redirect_pc = mtvec_in;
        else if (mret_exec)                     redirect_pc = mepc_in;
        else if (ex_mem_jalr)                   redirect_pc = ex_mem_jalr_target;
        else if (!bpu_correct && actual_taken)  redirect_pc = ex_mem_branch_target;
        else if (!bpu_correct && !actual_taken) redirect_pc = ex_mem_pc_plus_4;
        else if (id_ex_jal)                     redirect_pc = id_ex_jal_target;
        else                                    redirect_pc = predict_target;
    end
    wire pc_out_seq = !(backend_redirect || btb_redirect);

    always @(*) begin
        if (!reset_n)        pc_out = reset_vector_in;
        else if (pc_out_seq) pc_out = seq_pc;
        else                 pc_out = redirect_pc;
    end

    // ---------------------------------------------------------------- yeu cau
    // Word cua lenh tai pc_in da co hoac dang bay (chi tu flop):
    //   have0 = word a0, have1 = word a0+1.
    wire have0 = (qn != 2'd0) || ifl_ok;
    wire have1 = (qn >= 2'd2) || ((qn == 2'd1) && ifl_ok);
    wire btb_req_ok = btb_redirect && (pc_in[1] ? have1 : have0);
    wire req_redirect = backend_redirect || btb_req_ok;

    // Tuan tu: word ke tiep chua co va chua bay.  Gioi han 3 word (hang doi day
    // thi khong con cho de nhan).
    wire [2:0]  seq_cnt  = {1'b0, qn} + {2'd0, ifl_ok};
    wire [29:0] seq_a    = a0 + {27'd0, seq_cnt};
    wire        seq_room = (seq_cnt <= 3'd2);

    wire [29:0] req_a = req_redirect ? redirect_pc[31:2] : seq_a;
    assign icache_read_req = fetch_enable && (req_redirect || seq_room);
    assign icache_addr     = {req_a, 2'b00};
    wire   req_gnt         = icache_read_req && !icache_stall_in;

    // ---------------------------------------------------------------- cap nhat
    // pop: lenh tai pc_in duoc nhan va pc tien tuan tu - bo word dau neu PC moi
    // sang word ke tiep (moi truong hop tru lenh nen o nua thap).
    wire flush_q = pc_we && (pc_force || !pc_out_seq);
    wire pop     = pc_we && !pc_force && pc_out_seq && (pc_in[1] || !instr0_compressed);

    integer k;
    reg [31:0] l_data [0:3];
    reg [3:0]  l_flt;
    reg [2:0]  ln;
    always @(*) begin
        // danh sach logic = hang doi + phan hoi khop, roi bo `pop` word dau
        for (k = 0; k < 4; k = k + 1) begin
            l_data[k] = (k < 3) ? q_data[k] : 32'd0;
            l_flt[k]  = (k < 3) ? q_flt[k]  : 1'b0;
        end
        if (rsp_match) begin
            l_data[qn] = icache_read_data;
            l_flt[qn]  = icache_error_in;
        end
        ln = {1'b0, qn} + {2'd0, rsp_match};
        if (pop) begin
            for (k = 0; k < 3; k = k + 1) begin
                l_data[k] = l_data[k+1];
                l_flt[k]  = l_flt[k+1];
            end
            ln = ln - 3'd1;
        end
    end

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            qn    <= 2'd0;
            q_flt <= 3'd0;
            ifl_v <= 1'b0;
            ifl_a <= 30'd0;
            for (k = 0; k < 3; k = k + 1) q_data[k] <= 32'd0;
        end else begin
            if (flush_q) begin
                qn <= 2'd0;
            end else begin
                qn <= (ln > 3'd3) ? 2'd3 : ln[1:0];
                for (k = 0; k < 3; k = k + 1) begin
                    q_data[k] <= l_data[k];
                    q_flt[k]  <= l_flt[k];
                end
            end

            if (req_gnt) begin
                ifl_v <= 1'b1;
                ifl_a <= req_a;
            end else if (icache_rvalid_in) begin
                ifl_v <= 1'b0;
            end
        end
    end

    assign instr_lane1 = IF_NOP;
    assign icache_read_req_lane1 = 1'b0;
    assign icache_addr_lane1 = 32'd0;

    wire _unused_if = &{1'b0, fetch_two_valid, flush_temp, if_accept, icache_read_data_lane1};
    // Ten `pc_plus_4` giu cho tuong thich; gia tri that la PC lenh KE TIEP.
    assign pc_plus_4 = seq_pc;
    assign pc_plus_8 = pc_in + 32'd8;

endmodule


module instruction_decode #(
    // Truyen xuong main_control_unit. Truoc day tham so do chi dat duoc bang
    // `defparam` tu testbench, nen khong co cach nao bat F tu tang top - va do
    // la mot phan ly do duong F chua bao gio duoc bat.
    parameter ENABLE_F_EXTENSION = 0
) (
    input [31:0] if_id_pc_in,
    input [31:0] if_id_instr,
    output [31:0] ext_imm, 
    output reg [4:0] rs1,
    output reg [4:0] rs2,
    output reg [4:0] rd,
    output reg [2:0] funct3,
    output reg [6:0] opcode,
    output reg [6:0] funct7,
    output [31:0] jal_target,
    output [31:0] branch_target,
    output reg_write,
    output alu_src,
    output mem_write,
    output mem_read,
    output mem_to_reg,
    output branch,
    output jal,
    output jalr,
    output lui,
    output auipc,
    output mem_unsigned,
    output [1:0] alu_op,
    output [1:0] mem_size,
    output [3:0] alu_ctrl,
    output md_type,
    output [2:0] md_operation,
    output ecall,
    output ebreak,
    output mret,
    output [11:0] csr_addr,
    output [1:0] csr_op,
    output csr_we,
    output wire wfi_req,
    output fence_op,        // P2c - `fence` xa store buffer cua D-cache
    output illegal_instr,   // V5 - ma lenh khong ton tai -> illegal-instruction
    output fpu_en,
    output f_reg_write,
    output f_mem_to_reg,
    output f_mem_write,
    output f_to_x,
    output x_to_f,
    output [4:0] fpu_operation,
    // ---- RV32F -------------------------------------------------------------
    // fs3 la toan hang thu BA cua nhom FMA. No nam o instr[31:27], tuc CHONG
    // LEN truong funct7 - khong the tai su dung rs2 hay funct7 duoc.
    output [4:0] fs3,
    output uses_fs1,
    output uses_fs2,
    output uses_fs3,
    input  fs_off,          // mstatus.FS == Off -> moi lenh F la illegal
    input  [2:0] frm_i      // fcsr.frm, de bat rm = DYN voi frm khong hop le
);

    assign fs3 = if_id_instr[31:27];

    reg [19:0] u_imm;
    reg [11:0] i_imm;
    reg [11:0] s_imm;
    reg [11:0] b_imm;
    reg [19:0] j_imm;
    
    always @(*) begin 
        opcode = if_id_instr[6:0];
        funct3 = if_id_instr[14:12];
        funct7 = if_id_instr[31:25];
        rs1 = if_id_instr[19:15];
        rs2 = if_id_instr[24:20];
        rd = if_id_instr[11:7];
        u_imm = if_id_instr[31:12];
        i_imm = if_id_instr[31:20];
        s_imm = {if_id_instr[31:25], if_id_instr[11:7]};
        b_imm = {if_id_instr[31], if_id_instr[7], if_id_instr[30:25], if_id_instr[11:8]};
        j_imm = {if_id_instr[31], if_id_instr[19:12], if_id_instr[20], if_id_instr[30:21]};
    end
    
    wire [31:0] u_imm_ext = {u_imm, 12'b0};
    wire [31:0] i_imm_ext = {{20{i_imm[11]}}, i_imm};
    wire [31:0] s_imm_ext = {{20{s_imm[11]}}, s_imm};
    wire [31:0] b_imm_ext = {{19{b_imm[11]}}, b_imm, 1'b0};
    wire [31:0] j_imm_ext = {{11{j_imm[19]}}, j_imm, 1'b0};
    
    // 0000111 = FLW va 0100111 = FSW dung DUNG dinh dang I / S cua lw / sw.
    // Truoc 2026-09-18 ca hai roi vao nhanh cuoi `32'b0`, nen MOI flw / fsw deu
    // tinh dia chi voi offset = 0 - tuc `flw ft0, 8(a0)` doc dung dia chi a0.
    // Loi nay khong the thay duoc trong mo phong vi decoder chua bao gio cho
    // lenh F chay (illegal_instr luon = 1), nen no nam yen suot.
    assign ext_imm = (opcode == 7'b0110111 || opcode == 7'b0010111) ? u_imm_ext :
                     (opcode == 7'b0000011 || opcode == 7'b0010011 ||
                      opcode == 7'b1100111 || opcode == 7'b0000111) ? i_imm_ext :
                     (opcode == 7'b0100011 || opcode == 7'b0100111) ? s_imm_ext :
                     (opcode == 7'b1100011) ? b_imm_ext :
                     (opcode == 7'b1101111) ? j_imm_ext :
                     32'b0;

    assign md_type = (opcode == 7'b0110011 && funct7 == 7'b0000001);

    assign jal_target = if_id_pc_in + j_imm_ext;
    
    assign branch_target = if_id_pc_in + b_imm_ext;
    
    wire is_system = (opcode == 7'b1110011);
    assign ecall = (if_id_instr == 32'h00000073);
    assign ebreak = (if_id_instr == 32'h00100073);
    assign mret = (if_id_instr == 32'h30200073);
    assign wfi_req = (if_id_instr == 32'h10500073);
    
    assign csr_addr = if_id_instr[31:20];
    // -------------------------------------------------------------------------
    // Quy tac "lenh nay co THUC SU ghi CSR khong"
    //
    // Truoc day: csr_op = funct3[1:0] cho moi lenh SYSTEM co funct3 != 0. Sai voi
    // csrrs/csrrc (va hai bien the ...i) khi nguon bang 0:
    //
    //     csrr t0, mcycle     ==     csrrs t0, mcycle, x0
    //
    // Theo dac ta, csrrs/csrrc voi rs1 = x0 (hoac uimm = 0) KHONG duoc ghi CSR.
    // Loi cu van ghi lai chinh gia tri vua doc. Voi mcycle hau qua nhin thay
    // ngay: khoi `if (count_en) mcycle <= mcycle + 1` va nhanh ghi CSR cung nam
    // trong mot always, nhanh ghi dung sau nen thang - moi lan DOC mcycle lam
    // MAT mot nhip dem.
    //
    // Phai sua truoc csr_illegal_write, vi tin hieu do dua vao csr_op de phat
    // hien "ghi vao CSR chi doc". Neu khong sua thi mot lenh `csrr t0, cycle`
    // hoan toan hop le se bi bao illegal-instruction.
    //
    // Van giu csr_we = "day la mot lenh CSR" (tang EX dung no de chon
    // alu_result = csr_read_data, va rd van phai nhan gia tri cu). Chi co csr_op
    // bi ep ve 2'b00 khi khong ghi - do la tin hieu tep CSR dung lam write enable.
    // -------------------------------------------------------------------------
    wire csr_src_is_zero = (rs1 == 5'd0);            // rs1 hoac uimm[4:0]: cung truong bit
    wire csr_set_or_clr  = (funct3[1:0] != 2'b01);   // 10 = set, 11 = clear
    wire csr_does_write  = is_system && (funct3 != 3'b000) &&
                           !(csr_set_or_clr && csr_src_is_zero);

    assign csr_we = is_system && (funct3 != 3'b000);
    assign csr_op = csr_does_write ? funct3[1:0] : 2'b00;

    // -------------------------------------------------------------------------
    // KHOAN NO H - bon lenh dac quyen la ngoai le duy nhat khong nam trong bang
    // hop le cua main_control_unit.
    //
    // opcode = 0x73 voi funct3 = 000 khong phan biet duoc bang {opcode, funct3,
    // funct7}: ecall / ebreak / mret / wfi chi khac nhau o instr[31:20], ma
    // main_control_unit khong nhan du 32 bit. Vi vay no de nguyen
    // illegal_instr = 1 cho ca nhom, va o day - noi bon hang so 32 bit VON DA
    // ton tai - ta ha bit do xuong.
    //
    // KHONG chep bon hang so sang control_unit.v: chung se thanh hai ban sao va
    // hai noi de lech nhau.
    //
    // Truoc ban sua nay, MOI ma lenh 0x73 funct3 = 000 khac bon cai tren -
    // `sret` (0x10200073), `dret`, hay bat ky imm12 nao - deu chay im lang nhu
    // NOP thay vi raise illegal-instruction.
    //
    // Phep AND-NOT chinh xac vi sys_priv_ok KEO THEO (opcode = 0x73 && funct3 =
    // 000): no khong the ha nham illegal_instr cua mot opcode khac.
    // -------------------------------------------------------------------------
    wire cu_illegal;
    wire sys_priv_ok = ecall | ebreak | mret | wfi_req;
    assign illegal_instr = cu_illegal & ~sys_priv_ok;

    main_control_unit #(
        .ENABLE_F_EXTENSION(ENABLE_F_EXTENSION)
    ) MCU (
        .opcode(opcode),
        .funct7(funct7),
        .funct3(funct3),
        .rs2(rs2),
        .reg_write(reg_write),
        .alu_src(alu_src),
        .mem_write(mem_write),
        .mem_read(mem_read),
        .mem_to_reg(mem_to_reg),
        .branch(branch),
        .jal(jal),
        .jalr(jalr),
        .lui(lui),
        .auipc(auipc),
        .mem_unsigned(mem_unsigned),
        .alu_op(alu_op),
        .mem_size(mem_size),
        .md_operation(md_operation),
        .fpu_en(fpu_en),
        .f_reg_write(f_reg_write),
        .f_mem_to_reg(f_mem_to_reg),
        .f_mem_write(f_mem_write),
        .f_to_x(f_to_x),
        .x_to_f(x_to_f),
        .fpu_operation(fpu_operation),
        .uses_fs1(uses_fs1),
        .uses_fs2(uses_fs2),
        .uses_fs3(uses_fs3),
        .fs_off(fs_off),
        .frm_i(frm_i),
        .fence_op(fence_op),
        .illegal_instr(cu_illegal)
    );

    alu_control_unit ACU (
        .alu_op(alu_op),
        .funct3(funct3),
        .funct7(funct7),
        .opcode(opcode),
        .alu_ctrl(alu_ctrl)
    );
    
endmodule


module execute #(
    parameter ENABLE_MULDIV = 1,
    parameter ENABLE_FPU    = 1,
    parameter ENABLE_CSR    = 1,
    parameter ENABLE_BRANCH = 1
)(
    input clk,
    input reset_n,
    input stall_id_ex,
    input [31:0] alu_in1,
    input [31:0] alu_in2,
    input [3:0] id_ex_alu_ctrl,
    input [2:0] id_ex_funct3,
    input id_ex_branch,
    input [31:0] id_ex_instr,
    input id_ex_lui,
    input id_ex_auipc,
    input id_ex_md_type,
    input [2:0] id_ex_md_operation,
    input [31:0] id_ex_pc_in,
    input [31:0] id_ex_ext_imm,
    input [1:0] id_ex_csr_op,
    input id_ex_csr_we,
    input [31:0] csr_read_data,
    input [4:0] id_ex_rs1,
    input id_ex_fpu_en,
    input [4:0] id_ex_fpu_operation,
    input [31:0] id_ex_read_f_data1,
    input [31:0] id_ex_read_f_data2,
    input [31:0] id_ex_read_f_data3,   // f[rs3] - chi nhom FMA dung
    input id_ex_f_to_x,
    input id_ex_x_to_f,
    input [2:0]  frm_i,                // fcsr.frm, cho che do lam tron DYN
    output reg [31:0] alu_result,
    output reg branch_taken,
    output reg [31:0] csr_write_data,
    output mf_alu_stall,
    output [31:0] fpu_result_out,
    output [4:0]  fpu_fflags,          // co ngoai le, chot cung luc voi ket qua
    // R2 - dia chi dich cua JALR, tinh o EX. Xem ghi chu ngay duoi.
    output [31:0] jalr_target
);  

    // -------------------------------------------------------------------------
    // R2 - phep cong JALR chuyen tu tang IF sang tang EX va di qua MOT THANH GHI.
    //
    // Truoc: `instruction_fetch` tinh (alu_in1 + id_ex_ext_imm) & 32'hFFFFFFFE
    // NGAY TRONG chuoi uu tien next-PC, roi ket qua chay thang vao pc_reg. Duong
    // do la critical path #1 cua ban tong hop 2026-09-09:
    //
    //   EX_MEM_ex_mem_csr_addr_reg[9] -> 14 tang logic forward/CSR (719 ps)
    //     -> bo cong 32 bit (1326 ps, ripple MAJ/FA)
    //     -> mux uu tien next-PC + AND5 (315 ps)  -> pc_reg   = 2360 / 2361 ps
    //
    // T1 (2026-09-08) da keo phep cong ra mot `assign` rieng, giup datapath
    // extractor giu duoc no la mot toan tu, nhung KHONG du: no van nam trong
    // cung mot chu ky voi ca mux next-PC.
    //
    // Bay gio: tinh o EX va chot vao EX/MEM. Duong moi la
    //   forward mux (719 ps) -> bo cong (1326 ps) -> EX/MEM flop = ~2045 ps,
    // tuc BO duoc 315 ps cua mux next-PC ra khoi duong toi han, va lan doi huong
    // o chu ky sau chi con flop -> mux -> pc_reg (rat ngan).
    //
    // Gia phai tra: JALR bay gio phan giai o EX/MEM giong het nhanh dieu kien,
    // nen no flush HAI lenh thay vi mot -> them 1 chu ky moi lan JALR. JALR chiem
    // khoang 2-3 % lenh (chu yeu la `ret`), doi lay ~315 ps tren duong toi han.
    //
    // `{sum[31:1], 1'b0}` thay cho `sum & 32'hFFFFFFFE`: cung ngu nghia (spec
    // RISC-V noi tinh xong dia chi roi dat bit 0 ve 0) nhung la DAY NOI thuan,
    // khong ton 32 cong AND ngay sau bo cong.
    // -------------------------------------------------------------------------
    wire [31:0] jalr_sum = alu_in1 + id_ex_ext_imm;
    assign jalr_target = {jalr_sum[31:1], 1'b0};

    wire [31:0] mul_result;
    wire [31:0] div_result;
    wire mul_alu_done;
    wire div_alu_done;
    wire mul_alu_stall;
    wire div_alu_stall;

    wire fpu_stall;
    wire fpu_done;
    wire [31:0] fpu_result;
    wire [4:0]  fpu_fflags_w;

    // FCVT.S.W / FCVT.S.WU / FMV.W.X doc thanh ghi SO NGUYEN x[rs1] chu khong
    // phai f[rs1], nen toan hang thu nhat cua chung phai lay tu duong ALU (da
    // qua forwarding cua x) chu khong tu duong f.
    wire [31:0] fpu_operand_a = id_ex_x_to_f ? alu_in1 : id_ex_read_f_data1;
    wire [31:0] fpu_operand_b = id_ex_read_f_data2;

    generate
        if (ENABLE_MULDIV) begin : gen_muldiv
            multiplier MUL (
                .clk(clk),
                .reset_n(reset_n),
                .stall_id_ex(stall_id_ex),
                .md_type(id_ex_md_type),
                .alu_in1(alu_in1),
                .alu_in2(alu_in2),
                .md_operation(id_ex_md_operation),
                .md_result(mul_result),
                .md_alu_stall(mul_alu_stall),
                .md_alu_done(mul_alu_done)
            );

            divider DIV (
                .clk(clk),
                .reset_n(reset_n),
                .stall_id_ex(stall_id_ex),
                .md_type(id_ex_md_type),
                .alu_in1(alu_in1),
                .alu_in2(alu_in2),
                .md_operation(id_ex_md_operation),
                .md_result(div_result),
                .md_alu_stall(div_alu_stall),
                .md_alu_done(div_alu_done)
            );
        end else begin : no_muldiv
            assign mul_result = 32'd0;
            assign div_result = 32'd0;
            assign mul_alu_stall = 1'b0;
            assign div_alu_stall = 1'b0;
            assign mul_alu_done = 1'b0;
            assign div_alu_done = 1'b0;
        end

        if (ENABLE_FPU) begin : gen_fpu
            fpu_unit FPU (
                .clk(clk),
                .reset_n(reset_n),
                .stall_id_ex(stall_id_ex),
                .fpu_start(id_ex_fpu_en),
                .fpu_op(id_ex_fpu_operation),
                // id_ex_funct3 CHINH LA instr[14:12], tuc truong rm. Dung thang
                // no thay vi them mot truong rieng vao ID/EX: hai cai se la hai
                // ban sao cua cung mot day bit va co the lech nhau.
                .fpu_rm(id_ex_funct3),
                .frm_i(frm_i),
                .operand_a(fpu_operand_a),
                .operand_b(fpu_operand_b),
                .operand_c(id_ex_read_f_data3),
                .result(fpu_result),
                .fflags(fpu_fflags_w),
                .fpu_stall(fpu_stall),
                .fpu_done(fpu_done)
            );
        end else begin : no_fpu
            assign fpu_result = 32'd0;
            assign fpu_fflags_w = 5'd0;
            assign fpu_stall = 1'b0;
            assign fpu_done = 1'b0;
        end
    endgenerate

    assign fpu_result_out = fpu_result;
    assign fpu_fflags     = fpu_fflags_w;
    assign mf_alu_stall = mul_alu_stall || div_alu_stall || fpu_stall;

    wire [31:0] csr_rs1_val = id_ex_funct3[2] ? {27'b0, id_ex_rs1} : alu_in1;

    always @(*) begin
        branch_taken = 1'b0;
        csr_write_data = 32'b0;
        
        if (ENABLE_CSR && id_ex_csr_we) begin
            alu_result = csr_read_data;
            case (id_ex_csr_op)
                2'b01: csr_write_data = csr_rs1_val;
                2'b10: csr_write_data = csr_read_data | csr_rs1_val;
                2'b11: csr_write_data = csr_read_data & ~csr_rs1_val;
                default: csr_write_data = csr_rs1_val;
            endcase
        end else if (ENABLE_FPU && id_ex_f_to_x) begin
            alu_result = fpu_result;
        end else if (id_ex_lui) begin
            alu_result = id_ex_ext_imm;
        end else if (id_ex_auipc) begin
            alu_result = id_ex_pc_in + id_ex_ext_imm;
        end else if (ENABLE_MULDIV && id_ex_md_type) begin
            if (mul_alu_done) begin
                alu_result = mul_result;
            end else if (div_alu_done) begin
                alu_result = div_result;
            end else begin
                alu_result = 32'd0;
            end
        end else begin 
            case (id_ex_alu_ctrl)
                4'b0000: alu_result = alu_in1 & alu_in2;  
                4'b0001: alu_result = alu_in1 | alu_in2;  
                4'b0010: alu_result = alu_in1 + alu_in2;  
                4'b0110: begin 
                    alu_result = alu_in1 - alu_in2;  
                    if (ENABLE_BRANCH && id_ex_branch) begin
                        case (id_ex_funct3)
                            3'b000: branch_taken = (alu_result == 32'd0); 
                            3'b001: branch_taken = (alu_result != 32'd0); 
                            3'b100: branch_taken = ($signed(alu_in1) < $signed(alu_in2)); 
                            3'b101: branch_taken = ($signed(alu_in1) >= $signed(alu_in2)); 
                            3'b110: branch_taken = (alu_in1 < alu_in2); 
                            3'b111: branch_taken = (alu_in1 >= alu_in2); 
                            default: branch_taken = 1'b0;
                        endcase
                    end
                end
                4'b0100: alu_result = alu_in1 ^ alu_in2;  
                4'b0111: begin
                    if ($signed(alu_in1) < $signed(alu_in2)) begin
                        alu_result = 32'd1;
                    end else begin
                        alu_result = 32'd0;
                    end
                end  
                4'b1010: begin
                    if (alu_in1 < alu_in2) begin
                        alu_result = 32'd1;
                    end else begin
                        alu_result = 32'd0;
                    end
                end  
                4'b1000: alu_result = alu_in1 << alu_in2[4:0];  
                4'b1001: alu_result = alu_in1 >> alu_in2[4:0];  
                4'b1011: alu_result = $signed(alu_in1) >>> alu_in2[4:0];  
                default: alu_result = alu_in1 + alu_in2;
            endcase
        end
    end
    
endmodule


module memory_access #(
    // Phai khop voi main_control_unit / register_file. Khi = 0, decoder coi AMO
    // la illegal nhung Genus khong tu suy ra `mem_read && mem_write` chi di cung
    // AMO, nen van giu ca bo ALU AMO (run 2026-09-14: 32/100 path toi han).
    parameter ENABLE_A_EXTENSION = 0
) (
    input wire clk,
    input wire reset_n,
    input [31:0] ex_mem_alu_result,
    input [31:0] ex_mem_mem_write_data,
    input [31:0] ex_mem_instr,
    input ex_mem_mem_write,
    input ex_mem_mem_read,
    // P2c - `fence` da toi tang MEM.  Khong doc, khong ghi: no chi bao D-cache
    // giu core lai cho toi khi store buffer xa het.
    input ex_mem_fence_op,
    // -------------------------------------------------------------------------
    // KHOAN NO C - huy commit TO HOP trong chinh chu ky nhan trap.
    //
    // flush_ex_mem la xoa DONG BO: no chi co hieu luc o suon xung KE TIEP. Ngay
    // trong chu ky trap_enter = 1, lenh dang o MEM van lai to hop
    // dcache_write_req, nen mot `sw` GHI THAT vao bo nho trong khi reg_write cua
    // chinh no bi flush_mem_wb giet. Lenh commit MOT NUA roi chay lai sau mret
    // -> ghi hai lan.
    //
    // Doi chieu: csr_write_en KHONG dinh loi nay vi trong register_file.v no nam
    // trong chuoi `if (trap_enter) ... else if (csr_write_en)`. Ba duong ghi
    // cung o tang MEM, hai duong thieu la chan; day la mot trong hai.
    //
    // Doc KHONG bi chan: doc lai la vo hai voi RAM/cache, va chan no chi keo dai
    // duong to hop ma khong duoc gi.
    // -------------------------------------------------------------------------
    input commit_kill,
    // 2026-12-02: D-cache dang giu lenh o MEM (dcache_stall). Xem reservation.
    input mem_stall,
    output [31:0] mem_read_data,
    output dcache_read_req,
    output dcache_write_req,
    output dcache_fence,
    output [31:0] dcache_addr,
    output [31:0] dcache_write_data,
    input [31:0] dcache_read_data,

    // -------------------------------------------------------------------------
    // R1b - bat tay hai chu ky cho lenh nguyen tu.
    //
    // `dcache_amo_req`     : lenh o MEM la mot AMO that (doc-sua-ghi). D-cache
    //                        dung tin hieu nay de giu them DUNG mot chu ky.
    // `dcache_amo_capture` : xung mot chu ky tu D-cache, danh dau chu ky ma
    //                        `dcache_read_data` dang mang GIA TRI CU. MEM chot
    //                        no vao `amo_read_q` va tinh AMO o chu ky sau.
    // -------------------------------------------------------------------------
    output dcache_amo_req,
    input  dcache_amo_capture
);

    wire        ex_mem_atomic = (ENABLE_A_EXTENSION != 0) &&
                                (ex_mem_instr[6:0] == 7'b0101111);
    wire [4:0]  amo_op = ex_mem_instr[31:27];
    wire        amo_lr = ex_mem_atomic && (amo_op == 5'b00010);
    wire        amo_sc = ex_mem_atomic && (amo_op == 5'b00011);

    // LR/SC Reservation Set (single-hart, word-granularity)
    reg        reservation_valid;
    reg [31:0] reservation_addr;
    wire sc_success = amo_sc && reservation_valid &&
                      (reservation_addr == ex_mem_alu_result);

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            reservation_valid <= 1'b0;
            reservation_addr  <= 32'd0;
        end else begin
            if (commit_kill) begin
                // Giu nguyen reservation. Mot `sc.w` bi huy ma van xoa reservation
                // thi lan chay lai sau mret se that bai gia - dac ta cho phep SC
                // that bai ngau nhien nen khong sai, nhung vong lap LR/SC se song
                // vo ich.
                reservation_valid <= reservation_valid;
            end else if (amo_lr && ex_mem_mem_read) begin
                reservation_valid <= 1'b1;
                reservation_addr  <= ex_mem_alu_result;
            end else if (amo_sc && !mem_stall) begin
                // 2026-12-02 (tb_riscv_pipeline sec_amo; tb_amo_core da quan sat
                // tu 2026-09-13): truoc day xoa ngay chu ky DAU sc.w o MEM, trong
                // luc D-cache con stall -> chu ky hoan tat sc_success = 0, sc.w
                // LUON that bai va khong ghi. Chi xoa khi sc.w thuc su xong.
                reservation_valid <= 1'b0;
            end else if (ex_mem_mem_write && !ex_mem_atomic) begin
                reservation_valid <= 1'b0;
            end
        end
    end
    // -------------------------------------------------------------------------
    // R1b - AMO ALU an du lieu tu MOT THANH GHI, khong an thang tu cache.
    //
    // Truoc: `amo_write_data` an truc tiep `dcache_read_data`, ma tin hieu do la
    // ket qua to hop cua ca chuoi trong D-cache (state -> so tag 2-way -> mux
    // way -> read_data_with_size). Cong voi mot bo cong 32 bit va bon bo so sanh
    // 32 bit ngay sau do, roi ket qua lai chay NGUOC ve D-cache. Toan bo chuoi
    // ba module nam trong MOT chu ky CPU - chinh la ho 99/100 duong toi han cua
    // ban tong hop 2026-09-09 (khoi `SUB_TC_OP_1_Y_SUB_TC_OP20_Y_ADD_TC_OP`
    // chiem 463 ps).
    //
    // Bay gio D-cache giu lenh AMO them dung mot chu ky:
    //   chu ky 1 (`dcache_amo_capture` = 1): tra ve gia tri cu -> chot amo_read_q
    //   chu ky 2                           : ALU chay tu FLOP, ket qua ve cache
    // Nho vay ca hai nua deu bat dau hoac ket thuc o mot thanh ghi.
    //
    // Chi lenh AMO that moi ton them chu ky. LR.W (chi doc) va SC.W (chi ghi)
    // khong dat `dcache_amo_req` nen khong bi anh huong.
    // -------------------------------------------------------------------------
    wire amo_rmw = ex_mem_atomic && ex_mem_mem_read && ex_mem_mem_write &&
                   !amo_lr && !amo_sc;
    assign dcache_amo_req = amo_rmw && !commit_kill;

    reg [31:0] amo_read_q;
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n)
            amo_read_q <= 32'd0;
        else if (dcache_amo_capture)
            amo_read_q <= dcache_read_data;
    end

    reg [31:0]  amo_write_data;

    always @(*) begin
        case (amo_op)
            5'b00000: amo_write_data = amo_read_q + ex_mem_mem_write_data; // AMOADD.W
            5'b00001: amo_write_data = ex_mem_mem_write_data;              // AMOSWAP.W
            5'b00100: amo_write_data = amo_read_q ^ ex_mem_mem_write_data; // AMOXOR.W
            5'b01100: amo_write_data = amo_read_q & ex_mem_mem_write_data; // AMOAND.W
            5'b01000: amo_write_data = amo_read_q | ex_mem_mem_write_data; // AMOOR.W
            5'b10000: amo_write_data = ($signed(amo_read_q) < $signed(ex_mem_mem_write_data)) ?
                                       amo_read_q : ex_mem_mem_write_data;  // AMOMIN.W
            5'b10100: amo_write_data = ($signed(amo_read_q) > $signed(ex_mem_mem_write_data)) ?
                                       amo_read_q : ex_mem_mem_write_data;  // AMOMAX.W
            5'b11000: amo_write_data = (amo_read_q < ex_mem_mem_write_data) ?
                                       amo_read_q : ex_mem_mem_write_data;  // AMOMINU.W
            5'b11100: amo_write_data = (amo_read_q > ex_mem_mem_write_data) ?
                                       amo_read_q : ex_mem_mem_write_data;  // AMOMAXU.W
            default:  amo_write_data = ex_mem_mem_write_data;              // SC.W write data
        endcase
    end

    // -------------------------------------------------------------------------
    // 2026-09-13 - KET QUA AMO CUNG VAO MOT THANH GHI (bat tay 3 chu ky).
    //
    // Sau R1b, nua thu hai van la: ex_mem_instr (chon phep) -> bo cong/tru dung
    // chung cua bon phep so sanh va AMOADD -> mux -> D-cache lane-align -> chan
    // `wd` cua SRAM.  Run Genus 2026-09-12 15:21: 51/100 duong toi han nhat la ho
    // nay (slack 0 ps o SS, bo cong ~1.9 ns van map ripple).  Va ho do ton tai
    // ca khi ENABLE_A_EXTENSION = 0: mux cu chon theo `ex_mem_atomic`, tin hieu
    // chi phu thuoc bit opcode, nen Genus phai toi uu no nhu mot duong that.
    //
    // Bay gio D-cache giu AMO them mot chu ky nua (dcache.v, amo_cnt):
    //   chu ky 1 (capture) : chot amo_read_q
    //   chu ky 2           : ALU tu flop -> chot amo_wdata_q
    //   chu ky 3           : amo_wdata_q (flop) -> store buffer / SRAM
    // Enable = amo_rmw: ex_mem_* dong bang suot thoi gian stall nen dau vao ALU
    // o chu ky 2 va 3 bang nhau, chot lai o chu ky 3 cung khong doi gia tri.
    //
    // Mux chon theo `amo_rmw` thay vi `ex_mem_atomic`: SC.W van ghi rs2 (nhanh
    // default o tren tra dung ex_mem_mem_write_data), LR.W khong ghi.
    // -------------------------------------------------------------------------
    reg [31:0] amo_wdata_q;
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n)
            amo_wdata_q <= 32'd0;
        else if (amo_rmw)
            amo_wdata_q <= amo_write_data;
    end

    // -------------------------------------------------------------------------
    // B1 - DOC cung phai bi commit_kill chan.
    //
    // Comment cu noi "doc lai la vo hai voi RAM/cache, va chan no chi keo dai
    // duong to hop ma khong duoc gi". Dieu do dung khi trap chi den tu
    // ecall/ebreak/ngat. No KHONG con dung khi chinh dia chi la thu gay trap:
    //
    //   lw a0, 1(s0)   <- misaligned, hoac tro vao vung khong map
    //   -> neu van phat cpu_read_req thi cache keo dcache_stall len ca chuc chu
    //      ky, `mem_freeze = dcache_stall` chan flush_trap, va trap bi HOAN lai
    //      cho toi khi giao dich rac chay xong. Voi dia chi khong map thi phai
    //      doi ca timeout cua interconnect.
    //
    // Khong tao vong to hop: trap_enter chi phu thuoc thanh ghi ex_mem_* va cac
    // chan ngat, khong phu thuoc dcache_stall.
    //
    // An toan voi FSM cua cache: o LOOKUP, `cpu_read_req` ha lam FSM roi vao
    // nhanh else -> next_state = IDLE, khong treo. O AR_REQ/R_WAIT/DONE, FSM
    // khong nhin cpu_read_req de tien state nen giao dich dang bay van ket thuc
    // binh thuong.
    // -------------------------------------------------------------------------
    assign dcache_read_req = ex_mem_mem_read & ~commit_kill;
    // SC.W: only write if reservation matches
    assign dcache_write_req = commit_kill ? 1'b0 :
                              amo_sc      ? sc_success : ex_mem_mem_write;
    // P2c - chan bang commit_kill dung nhu dcache_write_req, va vi mot ly do
    // KHAC: fence keo dcache_stall len cao cho toi khi buffer xa xong.  Neu
    // khong ha no trong chinh chu ky nhan trap thi mot fence DA BI HUY van giu
    // ca pipeline lai them may chuc chu ky truoc khi vao mtvec - do tre trap
    // ma khong ai giai thich duoc.  flush_ex_mem la xoa DONG BO, no chi co
    // hieu luc o suon xung ke tiep, nen mot minh no khong du.
    assign dcache_fence     = commit_kill ? 1'b0 : ex_mem_fence_op;
    assign dcache_addr = ex_mem_alu_result;
    assign dcache_write_data = amo_rmw ? amo_wdata_q : ex_mem_mem_write_data;
    // SC.W result: 0 = success, 1 = failure (per RISC-V spec)
    //
    // R1b - voi AMO that, gia tri tra ve rd la gia tri CU, ma o chu ky thu hai
    // `dcache_read_data` khong con giu no nua -> phai lay tu `amo_read_q`.
    // LR.W khong phai amo_rmw nen van doc thang tu cache nhu cu.
    assign mem_read_data = amo_sc  ? (sc_success ? 32'd0 : 32'd1) :
                           amo_rmw ? amo_read_q :
                                     dcache_read_data;
    
endmodule


module write_back (
    input [31:0] mem_wb_mem_read_data,
    input [31:0] mem_wb_alu_result,
    input [31:0] mem_wb_pc_plus_4,
    input mem_wb_mem_to_reg,
    input mem_wb_jal,
    output [31:0] mem_wb_write_data
);

    assign mem_wb_write_data = (mem_wb_jal) ? mem_wb_pc_plus_4 :
                                mem_wb_mem_to_reg ? mem_wb_mem_read_data : mem_wb_alu_result;
                                
endmodule
