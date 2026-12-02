`timescale 1ns / 1ps
// =============================================================================
// tb_control_unit.sv - test block-level cho core/block_unit/control_unit.v
//     (main_control_unit + alu_control_unit)
//     COV=1 ./run_block_sim.sh control_unit
//
//   4 instance main_control_unit (ENABLE_A, ENABLE_F) = 00 / 01 / 10 / 11,
//   moi instance so voi mo hinh tham chieu viet theo dac ta RV32IMAF + Zicsr.
//   Lenh HOP LE: so sanh TOAN BO output. Lenh ILLEGAL: illegal_instr = 1 va
//   khong co tac dung phu bo nho / fence (gia tri cac output khac la don't care
//   vi pipeline doi lenh illegal thanh trap).
//
//   T1  quet co huong opcode x funct3 x funct7 x rs2 (x frm x fs_off voi F)
//   T2  ma 32 bit day du: ecall/ebreak/mret/wfi, csr*, fence, fence.i, ...
//   T3  ngau nhien 32 bit
//   T4  alu_control_unit doc lap: alu_op x opcode x funct3 x funct7
// =============================================================================
`include "core/fpu_defines.vh"

module tb_control_unit;
    typedef struct packed {
        logic       reg_write, alu_src, mem_write, mem_read, mem_to_reg;
        logic       branch, jal, jalr, lui, auipc, mem_unsigned;
        logic [1:0] alu_op, mem_size;
        logic [2:0] md_operation;
        logic       fpu_en, f_reg_write, f_mem_to_reg, f_mem_write, f_to_x, x_to_f;
        logic [4:0] fpu_operation;
        logic       uses_fs1, uses_fs2, uses_fs3, fence_op, illegal;
    } dec_t;

    reg  [6:0] opc, f7;
    reg  [2:0] f3;
    reg  [4:0] rs2f;
    reg        fs_off;
    reg  [2:0] frm;
    wire [33:0] dut_o [0:3];   // = dec_t dang phang (tranh mang struct o cong)

    // ---- 4 instance (A,F) = {g[1], g[0]} -------------------------------------
    genvar g;
    generate for (g = 0; g < 4; g = g + 1) begin : G
        wire reg_write, alu_src, mem_write, mem_read, mem_to_reg, branch, jal, jalr, lui, auipc, mem_unsigned;
        wire [1:0] alu_op, mem_size; wire [2:0] md_operation;
        wire fpu_en, f_reg_write, f_mem_to_reg, f_mem_write, f_to_x, x_to_f;
        wire [4:0] fpu_operation; wire uses_fs1, uses_fs2, uses_fs3, fence_op, illegal;
        main_control_unit #(.ENABLE_A_EXTENSION(g / 2), .ENABLE_F_EXTENSION(g % 2)) u (
            .opcode(opc), .funct7(f7), .funct3(f3), .rs2(rs2f), .fs_off(fs_off), .frm_i(frm),
            .reg_write(reg_write), .alu_src(alu_src), .mem_write(mem_write), .mem_read(mem_read),
            .mem_to_reg(mem_to_reg), .branch(branch), .jal(jal), .jalr(jalr), .lui(lui), .auipc(auipc),
            .mem_unsigned(mem_unsigned), .alu_op(alu_op), .mem_size(mem_size), .md_operation(md_operation),
            .fpu_en(fpu_en), .f_reg_write(f_reg_write), .f_mem_to_reg(f_mem_to_reg), .f_mem_write(f_mem_write),
            .f_to_x(f_to_x), .x_to_f(x_to_f), .fpu_operation(fpu_operation),
            .uses_fs1(uses_fs1), .uses_fs2(uses_fs2), .uses_fs3(uses_fs3),
            .fence_op(fence_op), .illegal_instr(illegal));
        assign dut_o[g] = {reg_write, alu_src, mem_write, mem_read, mem_to_reg, branch, jal, jalr, lui, auipc,
                           mem_unsigned, alu_op, mem_size, md_operation, fpu_en, f_reg_write, f_mem_to_reg,
                           f_mem_write, f_to_x, x_to_f, fpu_operation, uses_fs1, uses_fs2, uses_fs3, fence_op, illegal};
    end endgenerate

    // alu_control noi voi instance A=F=1 (tich hop) va mot instance doc lap (T4)
    wire [3:0] alu_ctrl_int;
    alu_control_unit u_aci (.alu_op(G[3].alu_op), .funct3(f3), .funct7(f7), .opcode(opc),
                            .alu_ctrl(alu_ctrl_int));
    reg  [1:0] a_op;  reg [2:0] a_f3;  reg [6:0] a_f7, a_opc;
    wire [3:0] alu_ctrl;
    alu_control_unit u_acu (.alu_op(a_op), .funct3(a_f3), .funct7(a_f7), .opcode(a_opc), .alu_ctrl(alu_ctrl));

    integer n_pass = 0, n_fail = 0;
    integer n_legal = 0, n_illegal = 0;
    task automatic check(input bit ok, input string what);
        if (ok) n_pass++;
        else begin n_fail++; if (n_fail < 40) $display("[TB][FAIL] t=%0t %s", $time, what); end
    endtask

    // ---- mo hinh ALU control theo dac ta -------------------------------------
    localparam [3:0] A_AND = 4'b0000, A_OR = 4'b0001, A_ADD = 4'b0010, A_XOR = 4'b0100,
                     A_SUB = 4'b0110, A_SLT = 4'b0111, A_SLL = 4'b1000, A_SRL = 4'b1001,
                     A_SLTU = 4'b1010, A_SRA = 4'b1011;
    function automatic [3:0] m_alu(input [1:0] aop, input [2:0] fn3, input [6:0] fn7, input [6:0] op);
        if (aop == 2'b01) return A_SUB;
        if (aop != 2'b10) return A_ADD;          // 00 (dia chi) va 11 (khong dung) -> ADD
        case (fn3)
            3'b000: return (op != 7'b0010011 && fn7[5]) ? A_SUB : A_ADD;   // addi khong co subi
            3'b001: return A_SLL;
            3'b010: return A_SLT;
            3'b011: return A_SLTU;
            3'b100: return A_XOR;
            3'b101: return fn7[5] ? A_SRA : A_SRL;
            3'b110: return A_OR;
            default: return A_AND;
        endcase
    endfunction

    // ---- mo hinh tham chieu main_control theo dac ta -------------------------
    function automatic dec_t m_dec(input [6:0] op, input [6:0] fn7, input [2:0] fn3, input [4:0] r2,
                                   input fsoff, input [2:0] frm_v, input bit en_a, input bit en_f);
        dec_t d;
        bit fp_ok, rmbad;
        d = '0; d.illegal = 1'b1;
        fp_ok = en_f && !fsoff && (op == 7'b0000111 || op == 7'b0100111 || fn7[1:0] == 2'b00);
        rmbad = (fn3 == 3'b101) || (fn3 == 3'b110) || (fn3 == 3'b111 && frm_v >= 3'b101);
        case (op)
            7'b0110011: begin                                  // OP / M
                d.reg_write = 1; d.alu_op = 2'b10; d.md_operation = fn3;
                d.illegal = !(fn7 == 7'h00 || fn7 == 7'h01 ||
                              (fn7 == 7'h20 && (fn3 == 3'b000 || fn3 == 3'b101)));
            end
            7'b0010011: begin                                  // OP-IMM
                d.reg_write = 1; d.alu_src = 1; d.alu_op = 2'b10;
                d.illegal = (fn3 == 3'b001 && fn7 != 0) ||
                            (fn3 == 3'b101 && fn7 != 7'h00 && fn7 != 7'h20);
            end
            7'b0000011: begin                                  // LOAD
                d.alu_src = 1; d.mem_read = 1; d.mem_to_reg = 1; d.reg_write = 1;
                d.mem_size = fn3[1:0]; d.mem_unsigned = fn3[2];
                d.illegal = !(fn3 inside {3'b000, 3'b001, 3'b010, 3'b100, 3'b101});
            end
            7'b0100011: begin                                  // STORE
                d.alu_src = 1; d.mem_write = 1; d.mem_size = fn3[1:0];
                d.illegal = (fn3 > 3'b010);
            end
            7'b0101111: begin                                  // AMO
                if (en_a && fn3 == 3'b010 &&
                    fn7[6:2] inside {5'b00010, 5'b00011, 5'b00000, 5'b00001, 5'b00100,
                                     5'b01000, 5'b01100, 5'b10000, 5'b10100, 5'b11000, 5'b11100}) begin
                    d.alu_src = 1; d.mem_size = 2'b10; d.reg_write = 1; d.mem_to_reg = 1;
                    d.mem_read  = (fn7[6:2] != 5'b00011);      // SC.W khong doc
                    d.mem_write = (fn7[6:2] != 5'b00010);      // LR.W khong ghi
                    d.illegal = 0;
                end
            end
            7'b1100011: begin d.branch = 1; d.alu_op = 2'b01; d.illegal = (fn3 == 3'b010 || fn3 == 3'b011); end
            7'b0110111: begin d.lui = 1;   d.reg_write = 1; d.illegal = 0; end
            7'b0010111: begin d.auipc = 1; d.reg_write = 1; d.illegal = 0; end
            7'b1101111: begin d.jal = 1;   d.reg_write = 1; d.illegal = 0; end
            7'b1100111: begin d.jalr = 1;  d.reg_write = 1; d.alu_src = 1; d.illegal = (fn3 != 0); end
            7'b0001111: begin d.fence_op = (fn3 == 0); d.illegal = (fn3 != 0); end   // fence.i chua co
            7'b1110011: begin                                  // SYSTEM
                // funct3=000 (ecall/ebreak/mret/wfi): hop dong cua block nay la giu
                // illegal=1, reg_write=0; instruction_decode ha illegal bang ma 32 bit.
                if (fn3 != 0) begin d.reg_write = 1; d.illegal = (fn3 == 3'b100); end
            end
            7'b0000111: if (fp_ok && fn3 == 3'b010) begin       // FLW
                d.alu_src = 1; d.mem_read = 1; d.f_mem_to_reg = 1; d.f_reg_write = 1;
                d.mem_size = 2'b10; d.illegal = 0;
            end
            7'b0100111: if (fp_ok && fn3 == 3'b010) begin       // FSW
                d.alu_src = 1; d.mem_write = 1; d.f_mem_write = 1; d.uses_fs2 = 1;
                d.mem_size = 2'b10; d.illegal = 0;
            end
            7'b1000011, 7'b1000111, 7'b1001011, 7'b1001111: if (fp_ok && !rmbad) begin
                d.fpu_en = 1; d.f_reg_write = 1; d.uses_fs1 = 1; d.uses_fs2 = 1; d.uses_fs3 = 1;
                case (op)
                    7'b1000011: d.fpu_operation = `FPOP_MADD;
                    7'b1000111: d.fpu_operation = `FPOP_MSUB;
                    7'b1001011: d.fpu_operation = `FPOP_NMSUB;
                    default:    d.fpu_operation = `FPOP_NMADD;
                endcase
                d.illegal = 0;
            end
            7'b1010011: if (fp_ok) begin                       // OP-FP
                case (fn7[6:2])
                    5'b00000, 5'b00001, 5'b00010, 5'b00011: if (!rmbad) begin
                        d.fpu_en = 1; d.f_reg_write = 1; d.uses_fs1 = 1; d.uses_fs2 = 1;
                        d.fpu_operation = (fn7[6:2] == 5'b00000) ? `FPOP_ADD :
                                          (fn7[6:2] == 5'b00001) ? `FPOP_SUB :
                                          (fn7[6:2] == 5'b00010) ? `FPOP_MUL : `FPOP_DIV;
                        d.illegal = 0;
                    end
                    5'b01011: if (!rmbad && r2 == 0) begin
                        d.fpu_en = 1; d.f_reg_write = 1; d.uses_fs1 = 1; d.fpu_operation = `FPOP_SQRT; d.illegal = 0;
                    end
                    5'b00100: if (fn3 <= 3'b010) begin
                        d.fpu_en = 1; d.f_reg_write = 1; d.uses_fs1 = 1; d.uses_fs2 = 1;
                        d.fpu_operation = `FPOP_SGNJ + fn3; d.illegal = 0;
                    end
                    5'b00101: if (fn3 <= 3'b001) begin
                        d.fpu_en = 1; d.f_reg_write = 1; d.uses_fs1 = 1; d.uses_fs2 = 1;
                        d.fpu_operation = fn3[0] ? `FPOP_MAX : `FPOP_MIN; d.illegal = 0;
                    end
                    5'b10100: if (fn3 <= 3'b010) begin
                        d.fpu_en = 1; d.f_to_x = 1; d.reg_write = 1; d.uses_fs1 = 1; d.uses_fs2 = 1;
                        d.fpu_operation = (fn3 == 3'b010) ? `FPOP_EQ : (fn3 == 3'b001) ? `FPOP_LT : `FPOP_LE;
                        d.illegal = 0;
                    end
                    5'b11000: if (!rmbad && r2[4:1] == 0) begin
                        d.fpu_en = 1; d.f_to_x = 1; d.reg_write = 1; d.uses_fs1 = 1;
                        d.fpu_operation = r2[0] ? `FPOP_CVT_WU_S : `FPOP_CVT_W_S; d.illegal = 0;
                    end
                    5'b11010: if (!rmbad && r2[4:1] == 0) begin
                        d.fpu_en = 1; d.x_to_f = 1; d.f_reg_write = 1;
                        d.fpu_operation = r2[0] ? `FPOP_CVT_S_WU : `FPOP_CVT_S_W; d.illegal = 0;
                    end
                    5'b11100: if (fn3 <= 3'b001 && r2 == 0) begin
                        d.fpu_en = 1; d.f_to_x = 1; d.reg_write = 1; d.uses_fs1 = 1;
                        d.fpu_operation = fn3[0] ? `FPOP_CLASS : `FPOP_MV_X_W; d.illegal = 0;
                    end
                    5'b11110: if (fn3 == 0 && r2 == 0) begin
                        d.fpu_en = 1; d.x_to_f = 1; d.f_reg_write = 1; d.fpu_operation = `FPOP_MV_W_X; d.illegal = 0;
                    end
                    default: ;
                endcase
            end
            default: ;
        endcase
        return d;
    endfunction

    // ---- so sanh 4 instance voi mo hinh --------------------------------------
    task automatic cmp(input string tag);
        dec_t e, o;
        #1;
        for (int k = 0; k < 4; k++) begin
            e = m_dec(opc, f7, f3, rs2f, fs_off, frm, k / 2, k % 2);
            o = dec_t'(dut_o[k]);
            check(o.illegal === e.illegal,
                  $sformatf("%s [A%0dF%0d] op=%b f3=%b f7=%b rs2=%0d fsoff=%b frm=%0d illegal=%b mong %b",
                            tag, k / 2, k % 2, opc, f3, f7, rs2f, fs_off, frm, o.illegal, e.illegal));
            if (!e.illegal) begin
                if (k == 3) n_legal++;
                check(o === e, $sformatf("%s [A%0dF%0d] op=%b f3=%b f7=%b rs2=%0d out=%h mong %h",
                                         tag, k / 2, k % 2, opc, f3, f7, rs2f, o, e));
                if (k == 3 && (opc inside {7'b0110011, 7'b0010011, 7'b0000011, 7'b0100011, 7'b1100011}))
                    check(alu_ctrl_int === m_alu(o.alu_op, f3, f7, opc),
                          $sformatf("%s alu_ctrl tich hop=%b mong %b", tag, alu_ctrl_int, m_alu(o.alu_op, f3, f7, opc)));
            end else begin
                if (k == 3) n_illegal++;
                check(!o.mem_read && !o.mem_write && !o.f_mem_write && !o.fence_op,
                      $sformatf("%s [A%0dF%0d] op=%b f3=%b f7=%b illegal nhung co tac dung phu bo nho/fence (%h)",
                                tag, k / 2, k % 2, opc, f3, f7, o));
                if (opc == 7'b1110011 && f3 == 3'b000)
                    check(!o.reg_write, $sformatf("%s SYSTEM funct3=000 reg_write=1", tag));
            end
        end
    endtask

    task automatic apply_instr(input [31:0] ins, input string tag);
        opc = ins[6:0]; f3 = ins[14:12]; rs2f = ins[24:20]; f7 = ins[31:25];
        cmp(tag);
    endtask

    localparam [6:0] KNOWN [0:21] = '{7'b0110011, 7'b0010011, 7'b0000011, 7'b0100011, 7'b0101111,
        7'b1100011, 7'b0110111, 7'b0010111, 7'b1101111, 7'b1100111, 7'b0001111, 7'b1110011,
        7'b0000111, 7'b0100111, 7'b1010011, 7'b1000011, 7'b1000111, 7'b1001011, 7'b1001111,
        7'b0110011, 7'b0010011, 7'b1010011};
    localparam [4:0] RS2V [0:4] = '{5'd0, 5'd1, 5'd2, 5'd16, 5'd31};
    localparam [2:0] FRMV [0:3] = '{3'd0, 3'd4, 3'd5, 3'd7};

    initial begin
        $display("=== tb_control_unit ===");
        fs_off = 0; frm = 0; a_op = 0; a_f3 = 0; a_f7 = 0; a_opc = 0;

        // ---------------- T1a: opcode da biet x funct3 x funct7 x rs2 --------
        for (int oi = 0; oi < 19; oi++)
            for (int i3 = 0; i3 < 8; i3++)
                for (int i7 = 0; i7 < 128; i7++)
                    for (int ir = 0; ir < 5; ir++) begin
                        opc = KNOWN[oi]; f3 = i3; f7 = i7; rs2f = RS2V[ir];
                        fs_off = 0; frm = (i7 + ir) % 8;
                        cmp("T1a");
                    end
        // ---------------- T1b: nhom F x frm x fs_off ------------------------
        for (int oi = 12; oi < 19; oi++)
            for (int i3 = 0; i3 < 8; i3++)
                for (int i7 = 0; i7 < 128; i7++)
                    for (int ir = 0; ir < 3; ir++)
                        for (int fm = 0; fm < 4; fm++)
                            for (int fo = 0; fo < 2; fo++) begin
                                opc = KNOWN[oi]; f3 = i3; f7 = i7; rs2f = RS2V[ir];
                                frm = FRMV[fm]; fs_off = fo;
                                cmp("T1b");
                            end
        // ---------------- T1c: moi opcode (128) x funct3 x vai funct7 --------
        for (int io = 0; io < 128; io++)
            for (int i3 = 0; i3 < 8; i3++)
                foreach (RS2V[ir]) begin
                    opc = io; f3 = i3; rs2f = RS2V[ir]; fs_off = ir[0]; frm = ir;
                    f7 = (ir == 0) ? 7'h00 : (ir == 1) ? 7'h01 : (ir == 2) ? 7'h20 : (ir == 3) ? 7'h7F : 7'h55;
                    cmp("T1c");
                end

        // ---------------- T2: ma 32 bit day du --------------------------------
        fs_off = 0; frm = 0;
        apply_instr(32'h0000_0073, "T2 ecall");
        apply_instr(32'h0010_0073, "T2 ebreak");
        apply_instr(32'h3020_0073, "T2 mret");
        apply_instr(32'h1050_0073, "T2 wfi");
        apply_instr(32'h3410_9073, "T2 csrrw");
        apply_instr(32'h3000_2573, "T2 csrrs");
        apply_instr(32'h3004_3073, "T2 csrrc");
        apply_instr(32'h3004_5073, "T2 csrrwi");
        apply_instr(32'h3004_6073, "T2 csrrsi");
        apply_instr(32'h3004_7073, "T2 csrrci");
        apply_instr(32'h3004_4073, "T2 SYSTEM funct3=100");
        apply_instr(32'h0ff0_000f, "T2 fence");
        apply_instr(32'h8330_000f, "T2 fence.tso");
        apply_instr(32'h0000_100f, "T2 fence.i");
        apply_instr(32'h1005_2faf, "T2 lr.w");
        apply_instr(32'h18b5_2faf, "T2 sc.w");
        apply_instr(32'h08b5_2faf, "T2 amoswap.w");
        apply_instr(32'h00b5_3faf, "T2 amoadd.d (RV64)");
        apply_instr(32'h0020_7053, "T2 fadd.s rm=111");
        apply_instr(32'h0220_0053, "T2 fadd.d");
        apply_instr(32'h5800_0053, "T2 fsqrt.s");
        apply_instr(32'he000_0553, "T2 fmv.x.w");
        apply_instr(32'hf000_0053, "T2 fmv.w.x");
        apply_instr(32'h1820_0043, "T2 fmadd.s");
        apply_instr(32'h0000_0000, "T2 toan 0");
        apply_instr(32'hFFFF_FFFF, "T2 toan 1");

        // ---------------- T3: ngau nhien 32 bit -----------------------------
        for (int i = 0; i < 200000; i++) begin
            reg [31:0] ins;
            ins = $urandom;
            if ($urandom_range(1)) ins[6:0] = KNOWN[$urandom_range(21)];   // 50% opcode co nghia
            fs_off = ($urandom_range(7) == 0); frm = $urandom;
            apply_instr(ins, $sformatf("T3 #%0d ins=%h", i, ins));
        end

        // ---------------- T4: alu_control_unit doc lap ------------------------
        for (int ia = 0; ia < 4; ia++)
            for (int io = 0; io < 3; io++)
                for (int i3 = 0; i3 < 8; i3++)
                    for (int i7 = 0; i7 < 4; i7++) begin
                        a_op = ia; a_f3 = i3;
                        a_opc = (io == 0) ? 7'b0110011 : (io == 1) ? 7'b0010011 : 7'b1100011;
                        a_f7 = (i7 == 0) ? 7'h00 : (i7 == 1) ? 7'h20 : (i7 == 2) ? 7'h7F : 7'h01;
                        #1;
                        check(alu_ctrl === m_alu(a_op, a_f3, a_f7, a_opc),
                              $sformatf("T4 alu_op=%b opc=%b f3=%b f7=%h alu_ctrl=%b mong %b",
                                        a_op, a_opc, a_f3, a_f7, alu_ctrl, m_alu(a_op, a_f3, a_f7, a_opc)));
                    end
        for (int i = 0; i < 2000; i++) begin
            {a_op, a_f3, a_f7, a_opc} = $urandom;
            #1;
            check(alu_ctrl === m_alu(a_op, a_f3, a_f7, a_opc), $sformatf("T4r alu_ctrl=%b", alu_ctrl));
        end

        $display("[TB] vector hop le (A1F1) = %0d  illegal = %0d", n_legal, n_illegal);
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        $display("RESULT: %s", n_fail == 0 ? "PASS" : "FAIL");
        $finish;
    end

    initial begin
        #50_000_000;
        $display("[TB][FAIL] watchdog timeout");
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail + 1);
        $display("RESULT: FAIL");
        $finish;
    end
endmodule
