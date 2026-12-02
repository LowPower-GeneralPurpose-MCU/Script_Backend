`timescale 1ns / 1ps
// =============================================================================
// tb_forwarding_unit.sv - test block-level cho core/block_unit/forwarding_unit.v
//     COV=1 ./run_block_sim.sh forwarding_unit
//
//   T1  duong x: 00/01/10, uu tien EX/MEM, x0 khong forward, alu_src
//   T2  duong f: EX/MEM, MEM/WB, f0 forward duoc, flw o EX/MEM khong forward
//   T3  ngau nhien co rang buoc so voi mo hinh tham chieu
// =============================================================================
module tb_forwarding_unit;
    reg  [31:0] rd1, rd2, imm, exr, wbd, fd1, fd2, fd3, fexr, fwbd;
    reg  [4:0]  rs1, rs2, fs3, exrd, wbrd;
    reg         exw, wbw, asrc, fexw, fexm, fwbw;
    wire [31:0] ain1, ain2, mwd, fin1, fin2, fin3;

    forwarding_unit dut (
        .id_ex_read_data1(rd1), .id_ex_read_data2(rd2), .id_ex_ext_imm(imm),
        .id_ex_rs1(rs1), .id_ex_rs2(rs2), .ex_mem_reg_write(exw), .mem_wb_reg_write(wbw),
        .id_ex_alu_src(asrc), .ex_mem_rd(exrd), .mem_wb_rd(wbrd),
        .ex_mem_alu_result(exr), .mem_wb_write_data(wbd),
        .id_ex_fs3(fs3), .id_ex_read_f_data1(fd1), .id_ex_read_f_data2(fd2), .id_ex_read_f_data3(fd3),
        .ex_mem_f_reg_write(fexw), .ex_mem_f_mem_to_reg(fexm), .mem_wb_f_reg_write(fwbw),
        .ex_mem_fpu_result(fexr), .mem_wb_f_write_data(fwbd),
        .alu_in1(ain1), .alu_in2(ain2), .mem_write_data(mwd),
        .fpu_in1(fin1), .fpu_in2(fin2), .fpu_in3(fin3));

    integer n_pass = 0, n_fail = 0;
    task automatic check(input bit ok, input string what);
        if (ok) n_pass++;
        else begin n_fail++; if (n_fail < 30) $display("[TB][FAIL] t=%0t %s", $time, what); end
    endtask

    // ---- mo hinh tham chieu ----------------------------------------------------
    function automatic [31:0] m_x(input [4:0] rs, input [31:0] rf);
        if (exw && exrd != 0 && exrd == rs) return exr;
        if (wbw && wbrd != 0 && wbrd == rs) return wbd;
        return rf;
    endfunction
    function automatic [31:0] m_f(input [4:0] rs, input [31:0] rf);
        if (fexw && !fexm && exrd == rs) return fexr;
        if (fwbw && wbrd == rs) return fwbd;
        return rf;
    endfunction

    task automatic cmp(input string tag);
        reg [31:0] e1, e2, em, f1, f2, f3;
        #1;
        e1 = m_x(rs1, rd1); em = m_x(rs2, rd2); e2 = asrc ? imm : em;
        f1 = m_f(rs1, fd1); f2 = m_f(rs2, fd2); f3 = m_f(fs3, fd3);
        check(ain1 === e1, $sformatf("%s alu_in1=%h mong %h", tag, ain1, e1));
        check(ain2 === e2, $sformatf("%s alu_in2=%h mong %h", tag, ain2, e2));
        check(mwd  === em, $sformatf("%s mem_write_data=%h mong %h", tag, mwd, em));
        check(fin1 === f1, $sformatf("%s fpu_in1=%h mong %h", tag, fin1, f1));
        check(fin2 === f2, $sformatf("%s fpu_in2=%h mong %h", tag, fin2, f2));
        check(fin3 === f3, $sformatf("%s fpu_in3=%h mong %h", tag, fin3, f3));
    endtask

    task automatic base();
        rd1 = 32'h1111_1111; rd2 = 32'h2222_2222; imm = 32'h3333_3333;
        exr = 32'hEEEE_0001; wbd = 32'hBBBB_0002;
        fd1 = 32'hF1F1_F1F1; fd2 = 32'hF2F2_F2F2; fd3 = 32'hF3F3_F3F3;
        fexr = 32'hFE00_0003; fwbd = 32'hFB00_0004;
        rs1 = 5; rs2 = 6; fs3 = 7; exrd = 9; wbrd = 10;
        exw = 0; wbw = 0; asrc = 0; fexw = 0; fexm = 0; fwbw = 0;
    endtask

    initial begin
        $display("=== tb_forwarding_unit ===");
        // ---------------- T1 duong x -----------------------------------------
        base(); cmp("T1 khong forward");
        check(ain1 === rd1 && mwd === rd2 && ain2 === rd2, "T1 nguon RF");
        exw = 1; exrd = 5; cmp("T1 EX/MEM->rs1"); check(ain1 === exr, "T1 a=10");
        exrd = 6; cmp("T1 EX/MEM->rs2"); check(mwd === exr && ain1 === rd1, "T1 b=10");
        exw = 0; wbw = 1; wbrd = 5; cmp("T1 MEM/WB->rs1"); check(ain1 === wbd, "T1 a=01");
        wbrd = 6; cmp("T1 MEM/WB->rs2"); check(mwd === wbd, "T1 b=01");
        exw = 1; exrd = 6; cmp("T1 uu tien rs2"); check(mwd === exr, "T1 EX/MEM che MEM/WB rs2");
        exrd = 5; wbrd = 5; cmp("T1 uu tien rs1"); check(ain1 === exr, "T1 EX/MEM che MEM/WB rs1");
        // EX/MEM khop rs nhung reg_write=0 -> lay MEM/WB
        exw = 0; cmp("T1 ex reg_write=0"); check(ain1 === wbd, "T1 ex w=0 -> MEM/WB");
        // x0
        rs1 = 0; rs2 = 0; exrd = 0; wbrd = 0; exw = 1; wbw = 1; cmp("T1 x0");
        check(ain1 === rd1 && mwd === rd2, "T1 x0 khong forward");
        exrd = 0; wbrd = 5; rs1 = 5; cmp("T1 ex rd=0 wb khop"); check(ain1 === wbd, "T1 rd0 o EX, WB khop");
        asrc = 1; cmp("T1 alu_src"); check(ain2 === imm, "T1 alu_in2 = imm");

        // ---------------- T2 duong f -----------------------------------------
        base();
        fexw = 1; exrd = 5; cmp("T2 EX->fs1"); check(fin1 === fexr, "T2 fs1 EX/MEM");
        exrd = 6; cmp("T2 EX->fs2"); check(fin2 === fexr, "T2 fs2 EX/MEM");
        exrd = 7; cmp("T2 EX->fs3"); check(fin3 === fexr, "T2 fs3 EX/MEM");
        fexw = 0; fwbw = 1;
        wbrd = 5; cmp("T2 WB->fs1"); check(fin1 === fwbd, "T2 fs1 MEM/WB");
        wbrd = 6; cmp("T2 WB->fs2"); check(fin2 === fwbd, "T2 fs2 MEM/WB");
        wbrd = 7; cmp("T2 WB->fs3"); check(fin3 === fwbd, "T2 fs3 MEM/WB");
        fexw = 1; exrd = 7; cmp("T2 uu tien fs3"); check(fin3 === fexr, "T2 EX che WB");
        fexm = 1; cmp("T2 flw o EX/MEM"); check(fin3 === fwbd, "T2 flw khong forward tu EX/MEM");
        fwbw = 0; cmp("T2 flw, WB khong"); check(fin3 === fd3, "T2 flw -> RF");
        fexm = 0; rs1 = 0; rs2 = 0; fs3 = 0; exrd = 0; cmp("T2 f0");
        check(fin1 === fexr && fin2 === fexr && fin3 === fexr, "T2 f0 duoc forward");

        // ---------------- T3 ngau nhien --------------------------------------
        for (int i = 0; i < 20000; i++) begin
            rd1 = $urandom; rd2 = $urandom; imm = $urandom; exr = $urandom; wbd = $urandom;
            fd1 = $urandom; fd2 = $urandom; fd3 = $urandom; fexr = $urandom; fwbd = $urandom;
            if ($urandom_range(3) != 0) begin
                rs1 = $urandom_range(3); rs2 = $urandom_range(3); fs3 = $urandom_range(3);
                exrd = $urandom_range(3); wbrd = $urandom_range(3);
            end else begin
                rs1 = $urandom; rs2 = $urandom; fs3 = $urandom; exrd = $urandom; wbrd = $urandom;
            end
            {exw, wbw, asrc, fexw, fexm, fwbw} = $urandom;
            cmp($sformatf("T3 #%0d", i));
        end

        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        $display("RESULT: %s", n_fail == 0 ? "PASS" : "FAIL");
        $finish;
    end
endmodule
