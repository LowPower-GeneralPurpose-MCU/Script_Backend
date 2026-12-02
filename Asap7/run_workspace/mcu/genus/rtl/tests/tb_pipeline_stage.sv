`timescale 1ns / 1ps
// =============================================================================
// tb_pipeline_stage.sv - test block-level cho core/pipeline_stage/pipeline_stage.v
//     python gen_riscv_pipeline_mem.py && python gen_rvc_table.py
//     COV=1 ./run_block_sim.sh pipeline_stage
//
// Cac tang (instruction_fetch / decode / execute / memory_access / write_back)
// chi co nghia khi noi voi nhau, nen phan chinh chay lai chuong trinh cua
// tb_riscv_pipeline (harness tests/rvp_core_tb.svh, 2 pha).  Them cac test DON VI:
//   U1  riscv_c_decompressor: quet DU 49152 ma 16 bit so voi rvc_expand.mem
//       (bang viet doc lap tu dac ta, gen_rvc_table.py)
//   U2  execute #(MULDIV=0, FPU=0, CSR=0, BRANCH=0): nhanh generate "no_*"
//       + ALU ngau nhien so mo hinh
//   U3  execute #(CSR=1, BRANCH=1, FPU=0): ALU / nhanh / CSR / lui / auipc /
//       jalr_target ngau nhien so mo hinh
//   U4  memory_access #(ENABLE_A_EXTENSION=0): AMO coi nhu lenh thuong,
//       commit_kill chan doc/ghi/fence
// =============================================================================
module tb_pipeline_stage;
    `include "tests/rvp_core_tb.svh"

    // ---------------------------------------------------------------- U1
    reg  [15:0] c16;
    wire [31:0] c32;
    riscv_c_decompressor u_cdec (.instr16(c16), .instr32(c32));
    reg  [31:0] rvc_tab [0:65535];

    // ---------------------------------------------------------------- U2 / U3
    reg  [31:0] x_in1, x_in2, x_pc, x_imm, x_csr, x_instr;
    reg  [3:0]  x_ctrl;
    reg  [2:0]  x_f3, x_mdop;
    reg  [1:0]  x_csrop;
    reg  [4:0]  x_rs1, x_fop;
    reg         x_branch, x_lui, x_auipc, x_md, x_csrwe, x_fen, x_f2x, x_x2f;
    wire [31:0] e0_res, e0_csrw, e0_fpu, e0_jt, e1_res, e1_csrw, e1_fpu, e1_jt;
    wire        e0_bt, e0_st, e1_bt, e1_st;
    wire [4:0]  e0_ff, e1_ff;

    execute #(.ENABLE_MULDIV(0), .ENABLE_FPU(0), .ENABLE_CSR(0), .ENABLE_BRANCH(0)) u_ex0 (
        .clk(clk), .reset_n(reset_n), .stall_id_ex(1'b0), .alu_in1(x_in1), .alu_in2(x_in2),
        .id_ex_alu_ctrl(x_ctrl), .id_ex_funct3(x_f3), .id_ex_branch(x_branch), .id_ex_instr(x_instr),
        .id_ex_lui(x_lui), .id_ex_auipc(x_auipc), .id_ex_md_type(x_md), .id_ex_md_operation(x_mdop),
        .id_ex_pc_in(x_pc), .id_ex_ext_imm(x_imm), .id_ex_csr_op(x_csrop), .id_ex_csr_we(x_csrwe),
        .csr_read_data(x_csr), .id_ex_rs1(x_rs1), .id_ex_fpu_en(x_fen), .id_ex_fpu_operation(x_fop),
        .id_ex_read_f_data1(x_in1), .id_ex_read_f_data2(x_in2), .id_ex_read_f_data3(x_imm),
        .id_ex_f_to_x(x_f2x), .id_ex_x_to_f(x_x2f), .frm_i(3'd0),
        .alu_result(e0_res), .branch_taken(e0_bt), .csr_write_data(e0_csrw), .mf_alu_stall(e0_st),
        .fpu_result_out(e0_fpu), .fpu_fflags(e0_ff), .jalr_target(e0_jt));

    execute #(.ENABLE_MULDIV(1), .ENABLE_FPU(0), .ENABLE_CSR(1), .ENABLE_BRANCH(1)) u_ex1 (
        .clk(clk), .reset_n(reset_n), .stall_id_ex(1'b0), .alu_in1(x_in1), .alu_in2(x_in2),
        .id_ex_alu_ctrl(x_ctrl), .id_ex_funct3(x_f3), .id_ex_branch(x_branch), .id_ex_instr(x_instr),
        .id_ex_lui(x_lui), .id_ex_auipc(x_auipc), .id_ex_md_type(1'b0), .id_ex_md_operation(x_mdop),
        .id_ex_pc_in(x_pc), .id_ex_ext_imm(x_imm), .id_ex_csr_op(x_csrop), .id_ex_csr_we(x_csrwe),
        .csr_read_data(x_csr), .id_ex_rs1(x_rs1), .id_ex_fpu_en(1'b0), .id_ex_fpu_operation(x_fop),
        .id_ex_read_f_data1(x_in1), .id_ex_read_f_data2(x_in2), .id_ex_read_f_data3(x_imm),
        .id_ex_f_to_x(x_f2x), .id_ex_x_to_f(x_x2f), .frm_i(3'd0),
        .alu_result(e1_res), .branch_taken(e1_bt), .csr_write_data(e1_csrw), .mf_alu_stall(e1_st),
        .fpu_result_out(e1_fpu), .fpu_fflags(e1_ff), .jalr_target(e1_jt));

    function automatic [31:0] m_alu(input [3:0] c, input [31:0] a, input [31:0] b);
        case (c)
            4'b0000: return a & b;
            4'b0001: return a | b;
            4'b0010: return a + b;
            4'b0110: return a - b;
            4'b0100: return a ^ b;
            4'b0111: return ($signed(a) < $signed(b)) ? 1 : 0;
            4'b1010: return (a < b) ? 1 : 0;
            4'b1000: return a << b[4:0];
            4'b1001: return a >> b[4:0];
            4'b1011: return $signed(a) >>> b[4:0];
            default: return a + b;
        endcase
    endfunction
    function automatic bit m_br(input [2:0] f3, input [31:0] a, input [31:0] b);
        case (f3)
            3'b000: return a == b;
            3'b001: return a != b;
            3'b100: return $signed(a) < $signed(b);
            3'b101: return $signed(a) >= $signed(b);
            3'b110: return a < b;
            3'b111: return a >= b;
            default: return 0;
        endcase
    endfunction

    // ---------------------------------------------------------------- U4
    reg  [31:0] m_addr, m_wd, m_instr, m_rd;
    reg         m_we, m_re, m_fence, m_kill, m_cap;
    wire [31:0] m_out, m_daddr, m_dwd;
    wire        m_drd, m_dwr, m_dfence, m_damo;
    memory_access #(.ENABLE_A_EXTENSION(0)) u_mem0 (
        .clk(clk), .reset_n(reset_n), .ex_mem_alu_result(m_addr), .ex_mem_mem_write_data(m_wd),
        .ex_mem_instr(m_instr), .ex_mem_mem_write(m_we), .ex_mem_mem_read(m_re),
        .ex_mem_fence_op(m_fence), .commit_kill(m_kill), .mem_stall(1'b0), .mem_read_data(m_out),
        .dcache_read_req(m_drd), .dcache_write_req(m_dwr), .dcache_fence(m_dfence),
        .dcache_addr(m_daddr), .dcache_write_data(m_dwd), .dcache_read_data(m_rd),
        .dcache_amo_req(m_damo), .dcache_amo_capture(m_cap));

    reg [31:0] ue, usv;
    task automatic unit_tests();
        // ---------------- U1
        $readmemh("../../../rvc_expand.mem", rvc_tab);
        for (int k = 0; k < 65536; k++) begin
            if (k[1:0] == 2'b11) continue;
            c16 = k; #1;
            check(c32 === rvc_tab[k], $sformatf("U1 giai nen %04h -> %08h, mong %08h", k[15:0], c32, rvc_tab[k]));
        end
        // ---------------- U2 / U3
        x_csrop = 0; x_csrwe = 0; x_md = 0; x_fen = 0; x_f2x = 0; x_x2f = 0; x_lui = 0; x_auipc = 0;
        x_branch = 0; x_mdop = 0; x_fop = 0; x_instr = 32'h13;
        for (int k = 0; k < 6000; k++) begin
            x_in1 = $urandom; x_in2 = (k % 3 == 0) ? x_in1 : $urandom;
            if (k % 7 == 0) x_in2 = $urandom_range(31);
            x_imm = $urandom; x_pc = $urandom; x_csr = $urandom; x_rs1 = $urandom;
            x_ctrl = $urandom; x_f3 = $urandom; x_csrop = $urandom;
            {x_branch, x_lui, x_auipc, x_csrwe, x_md, x_f2x, x_fen, x_x2f} = $urandom;
            #1;
            // U2: khong CSR / FPU / MULDIV / BRANCH
            ue = x_lui ? x_imm : x_auipc ? x_pc + x_imm : m_alu(x_ctrl, x_in1, x_in2);
            check(e0_res === ue, $sformatf("U2 #%0d alu_result %h mong %h", k, e0_res, ue));
            check(e0_bt === 1'b0 && e0_st === 1'b0 && e0_fpu === 0 && e0_ff === 0 && e0_csrw === 0,
                  $sformatf("U2 #%0d nhanh/stall/fpu/csr = 0", k));
            check(e0_jt === ((x_in1 + x_imm) & ~32'h1), "U2 jalr_target");
            // U3: CSR uu tien, roi lui/auipc, roi ALU (+nhanh khi ctrl = sub)
            if (x_csrwe) begin
                usv = x_f3[2] ? {27'b0, x_rs1} : x_in1;
                ue = x_csrop == 2'b10 ? (x_csr | usv) : x_csrop == 2'b11 ? (x_csr & ~usv) : usv;
                check(e1_res === x_csr && e1_csrw === ue, $sformatf("U3 #%0d CSR op %0d", k, x_csrop));
                check(e1_bt === 1'b0, "U3 CSR khong nhanh");
            end else begin
                ue = x_lui ? x_imm : x_auipc ? x_pc + x_imm : m_alu(x_ctrl, x_in1, x_in2);
                check(e1_res === ue, $sformatf("U3 #%0d alu_result %h mong %h", k, e1_res, ue));
                check(e1_bt === (!x_lui && !x_auipc && x_ctrl == 4'b0110 && x_branch && m_br(x_f3, x_in1, x_in2)),
                      $sformatf("U3 #%0d branch_taken f3=%0d", k, x_f3));
                check(e1_csrw === 0, "U3 csr_write_data = 0 khi khong CSR");
            end
        end
        // ---------------- U4
        m_cap = 0; m_fence = 0;
        for (int k = 0; k < 400; k++) begin
            m_addr = $urandom; m_wd = $urandom; m_rd = $urandom;
            m_instr = (k % 2) ? {5'b00011, 20'h0, 7'b0101111} : ($urandom | 32'h0000002F); // sc.w / AMO
            {m_we, m_re, m_fence, m_kill} = $urandom;
            @(posedge clk); #1;
            check(m_drd === (m_re & !m_kill) && m_dwr === (m_we & !m_kill) && m_dfence === (m_fence & !m_kill),
                  $sformatf("U4 #%0d req (A tat, kill=%b)", k, m_kill));
            check(m_damo === 1'b0 && m_out === m_rd && m_dwd === m_wd && m_daddr === m_addr,
                  $sformatf("U4 #%0d A tat: AMO = lenh thuong", k));
        end
    endtask

    initial begin
        $display("=== tb_pipeline_stage ===");
        run_core_suite();
        unit_tests();
        report();
    end
endmodule
