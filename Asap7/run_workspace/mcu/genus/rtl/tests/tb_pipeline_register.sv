`timescale 1ns / 1ps
// =============================================================================
// tb_pipeline_register.sv - test block-level cho core/pipeline_register/pipeline_register.v
//     COV=1 ./run_block_sim.sh pipeline_register
//
// Bon tang (if_id / id_ex / ex_mem / mem_wb) chay song song, moi tang co
// stall / flush / riscv_start / riscv_done rieng (ngau nhien doc lap).
//
// Mo hinh tham chieu: moi truong output la mot thanh ghi E[ten] trong tb, mo ta
// bang MOT dong fld(ten, out, in, width, co_reset, gia_tri_reset, flush_xoa,
// gia_tri_flush).  Cung mot danh sach dong duoc goi o 5 che do:
//   RST  (reset_n = 0)                  -> E = gia tri reset; truong khong reset GIU (X luc dau)
//   FL   (active && flush)              -> truong flush_xoa = gia tri flush, con lai giu
//   HOLD (stall, hoac !active)          -> giu
//   LD   (active && !flush && !stall)   -> E = in
//   CHK                                 -> so output === E
//   T1 reset   T2 co huong (stall/flush/uu tien/gate/rd=0)   R ngau nhien 20000 chu ky
// =============================================================================
module tb_pipeline_register;
    reg clk = 1'b0;
    always #5 clk = ~clk;
    reg reset_n;

    integer n_pass = 0, n_fail = 0;
    task automatic check(input bit ok, input string what);
        if (ok) n_pass++;
        else begin n_fail++; if (n_fail < 40) $display("[TB][FAIL] t=%0t %s", $time, what); end
    endtask

    initial begin
        #5_000_000;
        $display("[TB][FAIL] watchdog timeout");
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail + 1);
        $display("RESULT: FAIL");
        $finish;
    end

    // ---- dieu khien rieng tung tang: 0 if_id 1 id_ex 2 ex_mem 3 mem_wb -------
    reg [3:0] st, fl, go, dn;

    // =========================================================================
    // if_id
    // =========================================================================
    reg  [31:0] a_instr, a_pc4, a_pc;
    reg         a_pt, a_btb, a_fault;
    wire [31:0] A_instr, A_pc4, A_pc;
    wire        A_pt, A_btb, A_valid, A_fault;
    if_id_register u_ifid (
        .clk(clk), .reset_n(reset_n), .stall(st[0]), .flush(fl[0]),
        .riscv_start(go[0]), .riscv_done(dn[0]),
        .instr(a_instr), .pc_plus_4(a_pc4), .pc_in(a_pc), .predict_taken(a_pt), .btb_hit(a_btb),
        .instr_fault(a_fault),
        .if_id_instr(A_instr), .if_id_pc_plus_4(A_pc4), .if_id_pc_in(A_pc),
        .if_id_predict_taken(A_pt), .if_id_btb_hit(A_btb), .if_id_valid(A_valid), .if_id_fault(A_fault));

    // =========================================================================
    // id_ex
    // =========================================================================
    reg  [5:0]  b_robtag;
    reg         b_robv, b_valid, b_ill, b_fault;
    reg  [31:0] b_pc4, b_pc;
    reg  [2:0]  b_f3;
    reg  [31:0] b_rd1, b_rd2, b_imm;
    reg  [4:0]  b_rs1, b_rs2, b_rd;
    reg         b_rw, b_asrc, b_mw, b_mr, b_m2r, b_br, b_jal, b_jalr, b_lui, b_auipc, b_mun;
    reg  [1:0]  b_msz;
    reg  [3:0]  b_alu;
    reg  [31:0] b_bt, b_jt;
    reg         b_pt, b_btb, b_ecall, b_ebreak, b_mret, b_fence;
    reg  [11:0] b_csra;
    reg  [1:0]  b_csrop;
    reg         b_csrwe, b_mdt;
    reg  [2:0]  b_mdop;
    reg  [31:0] b_instr;
    reg         b_fpu, b_frw, b_fm2r, b_fmw, b_f2x, b_x2f;
    reg  [4:0]  b_fop;
    reg  [31:0] b_fd1, b_fd2, b_fd3;
    reg  [4:0]  b_fs3;

    wire [31:0] B_pc4, B_pc;
    wire [2:0]  B_f3;
    wire [31:0] B_rd1, B_rd2, B_imm;
    wire [4:0]  B_rs1, B_rs2, B_rd;
    wire        B_rw, B_asrc, B_mw, B_mr, B_m2r, B_br, B_jal, B_jalr, B_lui, B_auipc, B_mun;
    wire [1:0]  B_msz;
    wire [3:0]  B_alu;
    wire [31:0] B_bt, B_jt;
    wire        B_pt, B_btb, B_ecall, B_ebreak, B_mret, B_fence;
    wire [11:0] B_csra;
    wire [1:0]  B_csrop;
    wire        B_csrwe, B_mdt;
    wire [2:0]  B_mdop;
    wire [31:0] B_instr;
    wire        B_fpu, B_frw, B_fm2r, B_fmw, B_f2x, B_x2f;
    wire [4:0]  B_fop;
    wire [31:0] B_fd1, B_fd2, B_fd3;
    wire [4:0]  B_fs3;
    wire [5:0]  B_robtag;
    wire        B_robv, B_valid, B_ill, B_fault;

    id_ex_register u_idex (
        .clk(clk), .reset_n(reset_n), .stall(st[1]), .flush(fl[1]),
        .riscv_start(go[1]), .riscv_done(dn[1]),
        .rob_tag(b_robtag), .rob_valid(b_robv), .if_id_valid(b_valid), .illegal_instr(b_ill),
        .if_id_fault(b_fault), .if_id_pc_plus_4(b_pc4), .if_id_pc_in(b_pc), .funct3(b_f3),
        .read_data1(b_rd1), .read_data2(b_rd2), .ext_imm(b_imm), .rs1(b_rs1), .rs2(b_rs2), .rd(b_rd),
        .reg_write(b_rw), .alu_src(b_asrc), .mem_write(b_mw), .mem_read(b_mr), .mem_to_reg(b_m2r),
        .branch(b_br), .jal(b_jal), .jalr(b_jalr), .lui(b_lui), .auipc(b_auipc), .mem_unsigned(b_mun),
        .mem_size(b_msz), .alu_ctrl(b_alu), .branch_target(b_bt), .jal_target(b_jt),
        .if_id_predict_taken(b_pt), .if_id_btb_hit(b_btb), .ecall(b_ecall), .ebreak(b_ebreak),
        .mret(b_mret), .fence_op(b_fence), .csr_addr(b_csra), .csr_op(b_csrop), .csr_we(b_csrwe),
        .md_type(b_mdt), .md_operation(b_mdop), .if_id_instr(b_instr),
        .fpu_en(b_fpu), .f_reg_write(b_frw), .f_mem_to_reg(b_fm2r), .f_mem_write(b_fmw),
        .f_to_x(b_f2x), .x_to_f(b_x2f), .fpu_operation(b_fop),
        .read_f_data1(b_fd1), .read_f_data2(b_fd2), .fs3(b_fs3), .read_f_data3(b_fd3),
        .id_ex_pc_plus_4(B_pc4), .id_ex_pc_in(B_pc), .id_ex_funct3(B_f3),
        .id_ex_read_data1(B_rd1), .id_ex_read_data2(B_rd2), .id_ex_ext_imm(B_imm),
        .id_ex_rs1(B_rs1), .id_ex_rs2(B_rs2), .id_ex_rd(B_rd),
        .id_ex_reg_write(B_rw), .id_ex_alu_src(B_asrc), .id_ex_mem_write(B_mw), .id_ex_mem_read(B_mr),
        .id_ex_mem_to_reg(B_m2r), .id_ex_branch(B_br), .id_ex_jal(B_jal), .id_ex_jalr(B_jalr),
        .id_ex_lui(B_lui), .id_ex_auipc(B_auipc), .id_ex_mem_unsigned(B_mun),
        .id_ex_mem_size(B_msz), .id_ex_alu_ctrl(B_alu), .id_ex_branch_target(B_bt), .id_ex_jal_target(B_jt),
        .id_ex_predict_taken(B_pt), .id_ex_btb_hit(B_btb), .id_ex_ecall(B_ecall), .id_ex_ebreak(B_ebreak),
        .id_ex_mret(B_mret), .id_ex_fence_op(B_fence), .id_ex_csr_addr(B_csra), .id_ex_csr_op(B_csrop),
        .id_ex_csr_we(B_csrwe), .id_ex_md_type(B_mdt), .id_ex_md_operation(B_mdop), .id_ex_instr(B_instr),
        .id_ex_fpu_en(B_fpu), .id_ex_f_reg_write(B_frw), .id_ex_f_mem_to_reg(B_fm2r),
        .id_ex_f_mem_write(B_fmw), .id_ex_f_to_x(B_f2x), .id_ex_x_to_f(B_x2f),
        .id_ex_fpu_operation(B_fop), .id_ex_read_f_data1(B_fd1), .id_ex_read_f_data2(B_fd2),
        .id_ex_read_f_data3(B_fd3), .id_ex_fs3(B_fs3), .id_ex_rob_tag(B_robtag),
        .id_ex_rob_valid(B_robv), .id_ex_valid(B_valid), .id_ex_illegal(B_ill), .id_ex_fault(B_fault));

    // =========================================================================
    // ex_mem
    // =========================================================================
    reg  [5:0]  c_robtag;
    reg         c_robv, c_valid, c_ill, c_fault;
    reg  [31:0] c_alu, c_imm;
    reg  [4:0]  c_rd;
    reg  [31:0] c_pc4, c_pc, c_bt;
    reg         c_mw, c_mr, c_m2r, c_rw, c_br, c_btk, c_jal, c_mun, c_jalr;
    reg  [31:0] c_jt;
    reg  [1:0]  c_msz;
    reg  [31:0] c_rd2, c_mwd;
    reg         c_pt, c_btb, c_ecall, c_ebreak, c_mret, c_fence;
    reg  [11:0] c_csra;
    reg  [1:0]  c_csrop;
    reg         c_csrwe;
    reg  [31:0] c_csrwd, c_instr, c_fres, c_fd2;
    reg         c_frw, c_fm2r, c_fmw;
    reg  [4:0]  c_ffl;
    reg         c_fpu;

    wire [31:0] C_alu, C_bt, C_pc4, C_pc;
    wire [4:0]  C_rd;
    wire        C_mw, C_mr, C_m2r, C_rw, C_br, C_btk, C_jal, C_mun, C_jalr;
    wire [31:0] C_jt;
    wire [1:0]  C_msz;
    wire [31:0] C_mwd;
    wire        C_pt, C_btb, C_ecall, C_ebreak, C_mret, C_fence;
    wire [11:0] C_csra;
    wire [1:0]  C_csrop;
    wire        C_csrwe;
    wire [31:0] C_csrwd, C_instr, C_fres, C_fsd;
    wire        C_frw, C_fm2r, C_fmw;
    wire [4:0]  C_ffl;
    wire        C_fpa;
    wire [5:0]  C_robtag;
    wire        C_robv, C_valid, C_ill, C_fault;

    ex_mem_register u_exmem (
        .clk(clk), .reset_n(reset_n), .stall(st[2]), .flush(fl[2]),
        .riscv_start(go[2]), .riscv_done(dn[2]),
        .id_ex_rob_tag(c_robtag), .id_ex_rob_valid(c_robv), .id_ex_valid(c_valid),
        .id_ex_illegal(c_ill), .id_ex_fault(c_fault), .alu_result(c_alu), .id_ex_ext_imm(c_imm),
        .id_ex_rd(c_rd), .id_ex_pc_plus_4(c_pc4), .id_ex_pc_in(c_pc), .id_ex_branch_target(c_bt),
        .id_ex_mem_write(c_mw), .id_ex_mem_read(c_mr), .id_ex_mem_to_reg(c_m2r), .id_ex_reg_write(c_rw),
        .id_ex_branch(c_br), .branch_taken(c_btk), .id_ex_jal(c_jal), .id_ex_mem_unsigned(c_mun),
        .id_ex_jalr(c_jalr), .jalr_target(c_jt), .id_ex_mem_size(c_msz),
        .id_ex_read_data2(c_rd2), .mem_write_data(c_mwd),
        .id_ex_predict_taken(c_pt), .id_ex_btb_hit(c_btb), .id_ex_ecall(c_ecall),
        .id_ex_ebreak(c_ebreak), .id_ex_mret(c_mret), .id_ex_fence_op(c_fence),
        .id_ex_csr_addr(c_csra), .id_ex_csr_op(c_csrop), .id_ex_csr_we(c_csrwe),
        .csr_write_data_in(c_csrwd), .id_ex_instr(c_instr), .fpu_result(c_fres), .id_ex_read_f_data2(c_fd2),
        .id_ex_f_reg_write(c_frw), .id_ex_f_mem_to_reg(c_fm2r), .id_ex_f_mem_write(c_fmw),
        .fpu_fflags(c_ffl), .id_ex_fpu_en(c_fpu),
        .ex_mem_alu_result(C_alu), .ex_mem_branch_target(C_bt), .ex_mem_pc_plus_4(C_pc4), .ex_mem_pc_in(C_pc),
        .ex_mem_rd(C_rd), .ex_mem_mem_write(C_mw), .ex_mem_mem_read(C_mr), .ex_mem_mem_to_reg(C_m2r),
        .ex_mem_reg_write(C_rw), .ex_mem_branch(C_br), .ex_mem_branch_taken(C_btk), .ex_mem_jal(C_jal),
        .ex_mem_mem_unsigned(C_mun), .ex_mem_jalr(C_jalr), .ex_mem_jalr_target(C_jt),
        .ex_mem_mem_size(C_msz), .ex_mem_mem_write_data(C_mwd),
        .ex_mem_predict_taken(C_pt), .ex_mem_btb_hit(C_btb), .ex_mem_ecall(C_ecall),
        .ex_mem_ebreak(C_ebreak), .ex_mem_mret(C_mret), .ex_mem_fence_op(C_fence),
        .ex_mem_csr_addr(C_csra), .ex_mem_csr_op(C_csrop), .ex_mem_csr_we(C_csrwe),
        .ex_mem_csr_write_data(C_csrwd), .ex_mem_instr(C_instr), .ex_mem_fpu_result(C_fres),
        .ex_mem_f_store_data(C_fsd), .ex_mem_f_reg_write(C_frw), .ex_mem_f_mem_to_reg(C_fm2r),
        .ex_mem_f_mem_write(C_fmw), .ex_mem_fflags(C_ffl), .ex_mem_fp_active(C_fpa),
        .ex_mem_rob_tag(C_robtag), .ex_mem_rob_valid(C_robv), .ex_mem_valid(C_valid),
        .ex_mem_illegal(C_ill), .ex_mem_fault(C_fault));

    // =========================================================================
    // mem_wb
    // =========================================================================
    reg  [5:0]  d_robtag;
    reg         d_robv;
    reg  [31:0] d_mrd, d_pc4;
    reg         d_m2r, d_rw, d_jal;
    reg  [31:0] d_alu;
    reg  [4:0]  d_rd;
    reg         d_ecall;
    reg  [31:0] d_fres;
    reg         d_frw, d_fm2r;

    wire [31:0] D_mrd, D_pc4, D_alu, D_fres;
    wire        D_m2r, D_rw, D_jal, D_ecall, D_frw, D_fm2r;
    wire [4:0]  D_rd;
    wire [5:0]  D_robtag;
    wire        D_robv;

    mem_wb_register u_memwb (
        .clk(clk), .reset_n(reset_n), .stall(st[3]), .flush(fl[3]),
        .riscv_start(go[3]), .riscv_done(dn[3]),
        .ex_mem_rob_tag(d_robtag), .ex_mem_rob_valid(d_robv),
        .mem_read_data(d_mrd), .ex_mem_pc_plus_4(d_pc4),
        .ex_mem_mem_to_reg(d_m2r), .ex_mem_reg_write(d_rw), .ex_mem_jal(d_jal),
        .ex_mem_alu_result(d_alu), .ex_mem_rd(d_rd), .ex_mem_ecall(d_ecall),
        .ex_mem_fpu_result(d_fres), .ex_mem_f_reg_write(d_frw), .ex_mem_f_mem_to_reg(d_fm2r),
        .mem_wb_mem_read_data(D_mrd), .mem_wb_pc_plus_4(D_pc4), .mem_wb_alu_result(D_alu),
        .mem_wb_fpu_result(D_fres), .mem_wb_mem_to_reg(D_m2r), .mem_wb_reg_write(D_rw),
        .mem_wb_jal(D_jal), .mem_wb_ecall(D_ecall), .mem_wb_f_reg_write(D_frw),
        .mem_wb_f_mem_to_reg(D_fm2r), .mem_wb_rd(D_rd), .mem_wb_rob_tag(D_robtag),
        .mem_wb_rob_valid(D_robv));

    // =========================================================================
    // Mo hinh tham chieu
    // =========================================================================
    typedef enum {RST, FL, HOLD, LD, CHK} md_t;
    md_t md;
    logic [31:0] E [string];
    string tag = "";

    task automatic fld(input string n, input logic [31:0] o, input logic [31:0] iv, input integer w,
                       input bit hr, input logic [31:0] rv, input bit fc, input logic [31:0] fv);
        logic [31:0] m;
        m = (w >= 32) ? 32'hFFFF_FFFF : ((32'd1 << w) - 1);
        case (md)
            RST:  if (hr) E[n] = rv & m;
                  else if (!E.exists(n)) E[n] = 32'hxxxx_xxxx & m;   // truong khong reset: giu gia tri cu
            FL:   if (fc) E[n] = fv & m;
            LD:   E[n] = iv & m;
            HOLD: ;
            CHK:  check((o & m) === E[n], $sformatf("%s %s = %h mong %h", tag, n, o & m, E[n]));
        endcase
    endtask

    // ten, out, in, w, co_reset, reset, flush_xoa, flush
    task automatic walk_ifid();
        fld("if_id_instr",    A_instr, a_instr, 32, 1, 32'h13, 1, 32'h13);
        fld("if_id_pc_plus_4", A_pc4,  a_pc4,   32, 1, 0, 0, 0);
        fld("if_id_pc_in",    A_pc,    a_pc,    32, 1, 0, 0, 0);
        fld("if_id_predict_taken", A_pt, a_pt,  1, 1, 0, 1, 0);
        fld("if_id_btb_hit",  A_btb,   a_btb,   1, 1, 0, 1, 0);
        fld("if_id_valid",    A_valid, 1,       1, 1, 0, 1, 0);
        fld("if_id_fault",    A_fault, a_fault, 1, 1, 0, 1, 0);
    endtask

    task automatic walk_idex();
        fld("id_ex_pc_plus_4", B_pc4, b_pc4, 32, 0, 0, 0, 0);
        fld("id_ex_pc_in",     B_pc,  b_pc,  32, 0, 0, 0, 0);
        fld("id_ex_funct3",    B_f3,  b_f3,   3, 0, 0, 0, 0);
        fld("id_ex_read_data1", B_rd1, b_rd1, 32, 0, 0, 0, 0);
        fld("id_ex_read_data2", B_rd2, b_rd2, 32, 0, 0, 0, 0);
        fld("id_ex_ext_imm",   B_imm, b_imm, 32, 0, 0, 0, 0);
        fld("id_ex_rs1",       B_rs1, b_rs1,  5, 0, 0, 0, 0);
        fld("id_ex_rs2",       B_rs2, b_rs2,  5, 0, 0, 0, 0);
        fld("id_ex_rd",        B_rd,  b_rd,   5, 0, 0, 0, 0);
        fld("id_ex_reg_write", B_rw,  b_rw && (b_rd != 0), 1, 1, 0, 1, 0);
        fld("id_ex_alu_src",   B_asrc, b_asrc, 1, 1, 0, 1, 0);
        fld("id_ex_mem_write", B_mw,  b_mw,   1, 1, 0, 1, 0);
        fld("id_ex_mem_read",  B_mr,  b_mr,   1, 1, 0, 1, 0);
        fld("id_ex_mem_to_reg", B_m2r, b_m2r, 1, 1, 0, 1, 0);
        fld("id_ex_branch",    B_br,  b_br,   1, 1, 0, 1, 0);
        fld("id_ex_jal",       B_jal, b_jal,  1, 1, 0, 1, 0);
        fld("id_ex_jalr",      B_jalr, b_jalr, 1, 1, 0, 1, 0);
        fld("id_ex_lui",       B_lui, b_lui,  1, 1, 0, 1, 0);
        fld("id_ex_auipc",     B_auipc, b_auipc, 1, 1, 0, 1, 0);
        fld("id_ex_mem_unsigned", B_mun, b_mun, 1, 1, 0, 1, 0);
        fld("id_ex_mem_size",  B_msz, b_msz,  2, 1, 0, 1, 0);
        fld("id_ex_alu_ctrl",  B_alu, b_alu,  4, 1, 4'b0010, 1, 4'b0010);
        fld("id_ex_branch_target", B_bt, b_bt, 32, 0, 0, 0, 0);
        fld("id_ex_jal_target", B_jt, b_jt,  32, 0, 0, 0, 0);
        fld("id_ex_predict_taken", B_pt, b_pt, 1, 1, 0, 1, 0);
        fld("id_ex_btb_hit",   B_btb, b_btb,  1, 1, 0, 1, 0);
        fld("id_ex_ecall",     B_ecall, b_ecall, 1, 1, 0, 1, 0);
        fld("id_ex_ebreak",    B_ebreak, b_ebreak, 1, 1, 0, 1, 0);
        fld("id_ex_mret",      B_mret, b_mret, 1, 1, 0, 1, 0);
        fld("id_ex_fence_op",  B_fence, b_fence, 1, 1, 0, 1, 0);
        fld("id_ex_csr_addr",  B_csra, b_csra, 12, 0, 0, 0, 0);
        fld("id_ex_csr_op",    B_csrop, b_csrop, 2, 1, 0, 1, 0);
        fld("id_ex_csr_we",    B_csrwe, b_csrwe, 1, 1, 0, 1, 0);
        fld("id_ex_md_type",   B_mdt, b_mdt,  1, 1, 0, 1, 0);
        fld("id_ex_md_operation", B_mdop, b_mdop, 3, 1, 0, 1, 0);
        fld("id_ex_instr",     B_instr, b_instr, 32, 1, 32'h13, 1, 32'h13);
        fld("id_ex_fpu_en",    B_fpu, b_fpu,  1, 1, 0, 1, 0);
        fld("id_ex_f_reg_write", B_frw, b_frw, 1, 1, 0, 1, 0);
        fld("id_ex_f_mem_to_reg", B_fm2r, b_fm2r, 1, 1, 0, 1, 0);
        fld("id_ex_f_mem_write", B_fmw, b_fmw, 1, 1, 0, 1, 0);
        fld("id_ex_f_to_x",    B_f2x, b_f2x,  1, 1, 0, 1, 0);
        fld("id_ex_x_to_f",    B_x2f, b_x2f,  1, 1, 0, 1, 0);
        fld("id_ex_fpu_operation", B_fop, b_fop, 5, 1, 0, 0, 0);
        fld("id_ex_read_f_data1", B_fd1, b_fd1, 32, 0, 0, 0, 0);
        fld("id_ex_read_f_data2", B_fd2, b_fd2, 32, 0, 0, 0, 0);
        fld("id_ex_read_f_data3", B_fd3, b_fd3, 32, 0, 0, 0, 0);
        fld("id_ex_fs3",       B_fs3, b_fs3,  5, 0, 0, 0, 0);
        fld("id_ex_rob_tag",   B_robtag, b_robtag, 6, 1, 0, 0, 0);
        fld("id_ex_rob_valid", B_robv, b_robv, 1, 1, 0, 1, 0);
        fld("id_ex_valid",     B_valid, b_valid, 1, 1, 0, 1, 0);
        fld("id_ex_illegal",   B_ill, b_ill,  1, 1, 0, 1, 0);
        fld("id_ex_fault",     B_fault, b_fault, 1, 1, 0, 1, 0);
    endtask

    task automatic walk_exmem();
        fld("ex_mem_alu_result", C_alu, c_alu, 32, 0, 0, 0, 0);
        fld("ex_mem_branch_target", C_bt, c_bt, 32, 0, 0, 0, 0);
        fld("ex_mem_pc_plus_4", C_pc4, c_pc4, 32, 0, 0, 0, 0);
        fld("ex_mem_pc_in",    C_pc,  c_pc,  32, 0, 0, 0, 0);
        fld("ex_mem_rd",       C_rd,  c_rd,   5, 0, 0, 0, 0);
        fld("ex_mem_mem_write", C_mw, c_mw,   1, 1, 0, 1, 0);
        fld("ex_mem_mem_read", C_mr,  c_mr,   1, 1, 0, 1, 0);
        fld("ex_mem_mem_to_reg", C_m2r, c_m2r, 1, 1, 0, 1, 0);
        fld("ex_mem_reg_write", C_rw, c_rw,   1, 1, 0, 1, 0);
        fld("ex_mem_branch",   C_br,  c_br,   1, 1, 0, 1, 0);
        fld("ex_mem_branch_taken", C_btk, c_btk, 1, 1, 0, 1, 0);
        fld("ex_mem_jal",      C_jal, c_jal,  1, 1, 0, 1, 0);
        fld("ex_mem_mem_unsigned", C_mun, c_mun, 1, 1, 0, 0, 0);
        fld("ex_mem_jalr",     C_jalr, c_jalr, 1, 1, 0, 1, 0);
        fld("ex_mem_jalr_target", C_jt, c_jt, 32, 0, 0, 0, 0);
        fld("ex_mem_mem_size", C_msz, c_msz,  2, 1, 0, 0, 0);
        fld("ex_mem_mem_write_data", C_mwd, c_mwd, 32, 0, 0, 0, 0);
        fld("ex_mem_predict_taken", C_pt, c_pt, 1, 1, 0, 1, 0);
        fld("ex_mem_btb_hit",  C_btb, c_btb,  1, 1, 0, 1, 0);
        fld("ex_mem_ecall",    C_ecall, c_ecall, 1, 1, 0, 1, 0);
        fld("ex_mem_ebreak",   C_ebreak, c_ebreak, 1, 1, 0, 1, 0);
        fld("ex_mem_mret",     C_mret, c_mret, 1, 1, 0, 1, 0);
        fld("ex_mem_fence_op", C_fence, c_fence, 1, 1, 0, 1, 0);
        fld("ex_mem_csr_addr", C_csra, c_csra, 12, 0, 0, 0, 0);
        fld("ex_mem_csr_op",   C_csrop, c_csrop, 2, 1, 0, 0, 0);
        fld("ex_mem_csr_we",   C_csrwe, c_csrwe, 1, 1, 0, 1, 0);
        fld("ex_mem_csr_write_data", C_csrwd, c_csrwd, 32, 0, 0, 0, 0);
        fld("ex_mem_instr",    C_instr, c_instr, 32, 1, 32'h13, 1, 32'h13);
        fld("ex_mem_fpu_result", C_fres, c_fres, 32, 0, 0, 0, 0);
        fld("ex_mem_f_store_data", C_fsd, c_fd2, 32, 0, 0, 0, 0);
        fld("ex_mem_f_reg_write", C_frw, c_frw, 1, 1, 0, 1, 0);
        fld("ex_mem_f_mem_to_reg", C_fm2r, c_fm2r, 1, 1, 0, 0, 0);
        fld("ex_mem_f_mem_write", C_fmw, c_fmw, 1, 1, 0, 1, 0);
        fld("ex_mem_fflags",   C_ffl, c_ffl,  5, 1, 0, 0, 0);
        fld("ex_mem_fp_active", C_fpa, c_fpu, 1, 1, 0, 1, 0);
        fld("ex_mem_rob_tag",  C_robtag, c_robtag, 6, 1, 0, 0, 0);
        fld("ex_mem_rob_valid", C_robv, c_robv, 1, 1, 0, 1, 0);
        fld("ex_mem_valid",    C_valid, c_valid, 1, 1, 0, 1, 0);
        fld("ex_mem_illegal",  C_ill, c_ill,  1, 1, 0, 1, 0);
        fld("ex_mem_fault",    C_fault, c_fault, 1, 1, 0, 1, 0);
    endtask

    task automatic walk_memwb();
        fld("mem_wb_mem_read_data", D_mrd, d_mrd, 32, 0, 0, 0, 0);
        fld("mem_wb_pc_plus_4", D_pc4, d_pc4, 32, 0, 0, 0, 0);
        fld("mem_wb_alu_result", D_alu, d_alu, 32, 0, 0, 0, 0);
        fld("mem_wb_fpu_result", D_fres, d_fres, 32, 0, 0, 0, 0);
        fld("mem_wb_mem_to_reg", D_m2r, d_m2r, 1, 1, 0, 0, 0);
        fld("mem_wb_reg_write", D_rw, d_rw,   1, 1, 0, 1, 0);
        fld("mem_wb_jal",      D_jal, d_jal,  1, 1, 0, 0, 0);
        fld("mem_wb_ecall",    D_ecall, d_ecall, 1, 1, 0, 1, 0);
        fld("mem_wb_f_reg_write", D_frw, d_frw, 1, 1, 0, 1, 0);
        fld("mem_wb_f_mem_to_reg", D_fm2r, d_fm2r, 1, 1, 0, 0, 0);
        fld("mem_wb_rd",       D_rd,  d_rd,   5, 0, 0, 0, 0);
        fld("mem_wb_rob_tag",  D_robtag, d_robtag, 6, 1, 0, 0, 0);
        fld("mem_wb_rob_valid", D_robv, d_robv, 1, 1, 0, 1, 0);
    endtask

    task automatic walk(input integer s);
        case (s)
            0: walk_ifid();
            1: walk_idex();
            2: walk_exmem();
            3: walk_memwb();
        endcase
    endtask

    function automatic md_t stage_mode(input integer s);
        if (!reset_n) return RST;
        if (!(go[s] && !dn[s])) return HOLD;
        if (fl[s]) return FL;
        if (st[s]) return HOLD;
        return LD;
    endfunction

    task automatic check_all();
        integer s;
        md = CHK;
        for (s = 0; s < 4; s++) walk(s);
    endtask

    // input da dat (sau negedge): so output, cap nhat mo hinh, sang negedge sau
    task automatic step();
        integer s;
        #1;
        check_all();
        for (s = 0; s < 4; s++) begin md = stage_mode(s); walk(s); end
        @(negedge clk);
    endtask

    task automatic randomize_data();
        a_instr = $urandom; a_pc4 = $urandom; a_pc = $urandom; {a_pt, a_btb, a_fault} = $urandom;
        b_robtag = $urandom; {b_robv, b_valid, b_ill, b_fault} = $urandom;
        b_pc4 = $urandom; b_pc = $urandom; b_f3 = $urandom;
        b_rd1 = $urandom; b_rd2 = $urandom; b_imm = $urandom;
        b_rs1 = $urandom; b_rs2 = $urandom; b_rd = ($urandom_range(7) == 0) ? 5'd0 : 5'($urandom);
        {b_rw, b_asrc, b_mw, b_mr, b_m2r, b_br, b_jal, b_jalr, b_lui, b_auipc, b_mun} = $urandom;
        b_msz = $urandom; b_alu = $urandom; b_bt = $urandom; b_jt = $urandom;
        {b_pt, b_btb, b_ecall, b_ebreak, b_mret, b_fence} = $urandom;
        b_csra = $urandom; b_csrop = $urandom; {b_csrwe, b_mdt} = $urandom; b_mdop = $urandom;
        b_instr = $urandom; {b_fpu, b_frw, b_fm2r, b_fmw, b_f2x, b_x2f} = $urandom;
        b_fop = $urandom; b_fd1 = $urandom; b_fd2 = $urandom; b_fd3 = $urandom; b_fs3 = $urandom;
        c_robtag = $urandom; {c_robv, c_valid, c_ill, c_fault} = $urandom;
        c_alu = $urandom; c_imm = $urandom; c_rd = $urandom;
        c_pc4 = $urandom; c_pc = $urandom; c_bt = $urandom;
        {c_mw, c_mr, c_m2r, c_rw, c_br, c_btk, c_jal, c_mun, c_jalr} = $urandom;
        c_jt = $urandom; c_msz = $urandom; c_rd2 = $urandom; c_mwd = $urandom;
        {c_pt, c_btb, c_ecall, c_ebreak, c_mret, c_fence} = $urandom;
        c_csra = $urandom; c_csrop = $urandom; c_csrwe = $urandom;
        c_csrwd = $urandom; c_instr = $urandom; c_fres = $urandom; c_fd2 = $urandom;
        {c_frw, c_fm2r, c_fmw} = $urandom; c_ffl = $urandom; c_fpu = $urandom;
        d_robtag = $urandom; d_robv = $urandom; d_mrd = $urandom; d_pc4 = $urandom;
        {d_m2r, d_rw, d_jal} = $urandom; d_alu = $urandom; d_rd = $urandom;
        d_ecall = $urandom; d_fres = $urandom; {d_frw, d_fm2r} = $urandom;
    endtask

    // dat moi input dieu khien 1 bit = v (de kiem flush xoa / reset that su)
    task automatic set_ctrl(input bit v);
        {a_pt, a_btb, a_fault} = {3{v}};
        {b_robv, b_valid, b_ill, b_fault} = {4{v}};
        {b_rw, b_asrc, b_mw, b_mr, b_m2r, b_br, b_jal, b_jalr, b_lui, b_auipc, b_mun} = {11{v}};
        {b_pt, b_btb, b_ecall, b_ebreak, b_mret, b_fence, b_csrwe, b_mdt} = {8{v}};
        {b_fpu, b_frw, b_fm2r, b_fmw, b_f2x, b_x2f} = {6{v}};
        b_msz = {2{v}}; b_alu = {4{v}}; b_csrop = {2{v}}; b_mdop = {3{v}}; b_fop = {5{v}};
        {c_robv, c_valid, c_ill, c_fault} = {4{v}};
        {c_mw, c_mr, c_m2r, c_rw, c_br, c_btk, c_jal, c_mun, c_jalr} = {9{v}};
        {c_pt, c_btb, c_ecall, c_ebreak, c_mret, c_fence, c_csrwe} = {7{v}};
        {c_frw, c_fm2r, c_fmw, c_fpu} = {4{v}}; c_ffl = {5{v}}; c_msz = {2{v}}; c_csrop = {2{v}};
        {d_robv, d_m2r, d_rw, d_jal, d_ecall, d_frw, d_fm2r} = {7{v}};
        if (b_rd == 0) b_rd = 5'd1;
    endtask

    task automatic ctl(input [3:0] s_st, input [3:0] s_fl, input [3:0] s_go, input [3:0] s_dn);
        st = s_st; fl = s_fl; go = s_go; dn = s_dn;
    endtask

    integer cyc;

    initial begin
        $display("=== tb_pipeline_register ===");
        ctl(4'h0, 4'h0, 4'hF, 4'h0);
        randomize_data();
        // ---------------- T1 reset -----------------------------------------
        tag = "T1";
        reset_n = 1'b0;
        md = RST; for (int s = 0; s < 4; s++) walk(s);
        #1 check_all();
        @(negedge clk); step();
        reset_n = 1'b1;
        // nap toan 1 roi reset bat dong bo giua chu ky
        set_ctrl(1); step(); step();
        tag = "T1 async";
        #2 reset_n = 1'b0;
        md = RST; for (int s = 0; s < 4; s++) walk(s);
        #0.5 check_all();
        @(negedge clk); step();
        reset_n = 1'b1;

        // ---------------- T2 co huong ----------------------------------------
        tag = "T2 nap";
        set_ctrl(1); randomize_data(); set_ctrl(1); step();
        tag = "T2 stall";
        ctl(4'hF, 4'h0, 4'hF, 4'h0); randomize_data(); step(); step();
        tag = "T2 flush";
        set_ctrl(1); ctl(4'h0, 4'h0, 4'hF, 4'h0); step();         // nap toan 1
        ctl(4'h0, 4'hF, 4'hF, 4'h0); randomize_data(); step();     // flush: xoa / giu
        #1;
        check(A_instr === 32'h13 && !A_valid && !A_pt && !A_btb && !A_fault, "T2 if_id bong bong");
        check(B_alu === 4'b0010 && B_instr === 32'h13 && !B_rw && !B_valid && B_fop === 5'h1F,
              "T2 id_ex bong bong (alu_ctrl=0010, fpu_operation giu)");
        check(C_instr === 32'h13 && !C_valid && !C_fpa && C_mun && C_msz === 2'b11 && C_csrop === 2'b11 && C_fm2r && C_ffl === 5'h1F,
              "T2 ex_mem bong bong (mem_unsigned/mem_size/csr_op/f_mem_to_reg/fflags giu)");
        check(!D_rw && !D_robv && !D_frw && !D_ecall && D_m2r && D_jal && D_fm2r,
              "T2 mem_wb bong bong (mem_to_reg/jal/f_mem_to_reg giu)");
        tag = "T2 flush+stall";
        set_ctrl(1); ctl(4'h0, 4'h0, 4'hF, 4'h0); step();
        ctl(4'hF, 4'hF, 4'hF, 4'h0); step();                       // flush thang stall
        tag = "T2 gate";
        set_ctrl(1); ctl(4'h0, 4'h0, 4'hF, 4'h0); step();
        ctl(4'h0, 4'hF, 4'h0, 4'h0); randomize_data(); step();     // start=0: bo qua flush
        ctl(4'h0, 4'hF, 4'hF, 4'hF); randomize_data(); step();     // done=1: bo qua flush
        ctl(4'h0, 4'h0, 4'h0, 4'hF); randomize_data(); step();     // start=0 & done=1
        tag = "T2 rd0";
        ctl(4'h0, 4'h0, 4'hF, 4'h0); b_rw = 1; b_rd = 0; step();
        #1 check(B_rw === 0, "T2 reg_write voi rd=0 -> 0");
        b_rw = 1; b_rd = 5'd7; step();
        #1 check(B_rw === 1, "T2 reg_write voi rd=7 -> 1");
        b_rw = 0; step();

        // ---------------- R ngau nhien ------------------------------------
        for (cyc = 0; cyc < 20000; cyc++) begin
            tag = $sformatf("R#%0d", cyc);
            randomize_data();
            for (int s = 0; s < 4; s++) begin
                st[s] = ($urandom_range(3) == 0);
                fl[s] = ($urandom_range(6) == 0);
                go[s] = ($urandom_range(9) != 0);
                dn[s] = ($urandom_range(19) == 0);
            end
            if (cyc % 4999 == 4998) begin
                reset_n = 1'b0;
                md = RST; for (int s = 0; s < 4; s++) walk(s);
                step();
                reset_n = 1'b1;
            end else step();
        end

        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        $display("RESULT: %s", n_fail == 0 ? "PASS" : "FAIL");
        $finish;
    end
endmodule
