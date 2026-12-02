`timescale 1ns / 1ps
// =============================================================================
// tb_floating_point_unit.sv - test block-level cho core/block_unit/floating_point_unit.v
// (module fpu_unit).     COV=1 ./run_block_sim.sh floating_point_unit
// (tb_fpu_unit.sv cu dung cho run_soc_sim.sh fpuv - giu nguyen.)
//
// Mo hinh tham chieu: so huu ti chinh xac (fractions.Fraction) trong
// gen_fpu_vectors.py / gen_fpu_blk_vectors.py, ket qua nam san trong file vector:
//   ../../../fpu_vectors.mem      op rm a b c res fl          (14.7k, rm 0..4)
//   ../../../fpu_blk_vectors.mem  op rm frm a b c res fl      (bo sung: moi lenh,
//                                   DYN, rm cam, corner NaN/inf/0/subnormal/OF/UF/
//                                   FMA dau/FCVT bao hoa ...)
// Duong dan tuong doi tu thu muc chay sim_work/blocks/floating_point_unit/.
//
// Ngoai so ket qua + fflags tung bit, tb kiem GIAO THUC:
//   P1 fpu_stall = 1 ngay chu ky start (IDLE) va suot luc ban; 0 o DONE
//   P2 toan hang/op/rm/frm bi xao tron ngay sau chu ky start -> DUT phai da chot
//   P3 stall_id_ex = 1 giu DONE: fpu_done, result, fflags khong doi
//   P4 start giu 1 lien tuc (back-to-back): DONE -> IDLE -> lenh moi
//   P5 reset giua chung mot phep toan dai (FSQRT/FDIV) -> ve IDLE sach
//   P6 fpu_start = 0 o IDLE: khong lam gi
// =============================================================================
module tb_floating_point_unit;
    localparam integer MAX_PRINT = 40;

    reg         clk = 0;
    reg         reset_n = 0;
    reg         stall = 0;
    reg         start = 0;
    reg  [4:0]  op = 0;
    reg  [2:0]  rm = 0, frm = 0;
    reg  [31:0] a = 0, b = 0, c = 0;
    wire [31:0] result;
    wire [4:0]  fflags;
    wire        fpu_stall, fpu_done;

    always #2.0 clk = ~clk;

    fpu_unit dut (
        .clk(clk), .reset_n(reset_n), .stall_id_ex(stall),
        .fpu_start(start), .fpu_op(op), .fpu_rm(rm), .frm_i(frm),
        .operand_a(a), .operand_b(b), .operand_c(c),
        .result(result), .fflags(fflags), .fpu_stall(fpu_stall), .fpu_done(fpu_done));

    initial begin
        #200_000_000;
        $display("[TB][FAIL] watchdog timeout");
        $display("RESULT: FAIL");
        $finish;
    end

    integer n_pass = 0, n_fail = 0, printed = 0, max_cyc = 0;
    task automatic check(input bit ok, input string what);
        if (ok) n_pass++;
        else begin
            n_fail++;
            if (printed < MAX_PRINT) begin printed++; $display("[TB][FAIL] t=%0t %s", $time, what); end
        end
    endtask

    integer run_by_op [0:31];
    integer fail_by_op[0:31];
    integer nvec = 0;

    // Chay mot vector. Goi tai negedge, DUT o IDLE (hoac DONE neu chain=1: khi do
    // start van dang 1 tu lenh truoc).
    //   chain : de start = 1 khi ket thuc (lenh ke tiep vao ngay)
    //   hold  : so chu ky giu stall_id_ex = 1 o DONE
    task automatic run_vec(input [4:0] o, input [2:0] r, input [2:0] f,
                           input [31:0] va, input [31:0] vb, input [31:0] vc,
                           input [31:0] eres, input [4:0] efl,
                           input bit chain, input integer hold);
        integer cyc;
        reg [31:0] gr;
        reg [4:0]  gf;
        bit ok;
        op = o; rm = r; frm = f; a = va; b = vb; c = vc; start = 1;
        if (fpu_done) begin
            // back-to-back: DUT dang o DONE -> qua 1 canh ve IDLE
            check(!fpu_stall, "P4 fpu_stall o DONE");
            @(negedge clk);
        end
        #0.1;
        check(fpu_stall === 1'b1 && !fpu_done, $sformatf("P1 fpu_stall khi start o IDLE (stall=%b done=%b)", fpu_stall, fpu_done));
        @(negedge clk);
        // P2: xao tron dau vao sau khi da chot
        op = $urandom; rm = $urandom; frm = $urandom; a = $urandom; b = $urandom; c = $urandom;
        start = $urandom % 2;
        cyc = 0;
        while (!fpu_done && cyc < 400) begin
            check(fpu_stall === 1'b1, "P1 fpu_stall khi ban");
            @(negedge clk); cyc++;
        end
        if (cyc > max_cyc) max_cyc = cyc;
        check(fpu_stall === 1'b0, "P1 fpu_stall o DONE");
        gr = result; gf = fflags;
        ok = (gr === eres) && (gf === efl);
        run_by_op[o]++;
        if (!ok) fail_by_op[o]++;
        check(ok, $sformatf("op=%0d rm=%0d frm=%0d a=%08h b=%08h c=%08h -> %08h/%02h mong %08h/%02h",
                            o, r, f, va, vb, vc, gr, gf, eres, efl));
        if (hold > 0) begin
            stall = 1;
            repeat (hold) begin
                @(negedge clk);
                check(fpu_done && result === gr && fflags === gf && !fpu_stall, "P3 stall_id_ex giu DONE");
            end
            stall = 0;
        end
        if (chain) begin
            start = 1;          // lenh ke tiep se dat op/toan hang roi vao
        end else begin
            start = 0;
            @(negedge clk);     // DONE -> IDLE
            check(!fpu_done && !fpu_stall, "P6 ve IDLE");
        end
        nvec++;
    endtask

    // ---- doc file vector ----------------------------------------------------------
    integer fd, code, i, nf;
    reg [1023:0] line;
    integer v_op, v_rm, v_frm, v_a, v_b, v_c, v_res, v_fl;
    bit cur_chain;

    task automatic run_file(input string path, input bit has_frm);
        bit next_chain;
        fd = $fopen(path, "r");
        if (fd == 0) begin
            check(0, {"khong mo duoc ", path});
            return;
        end
        nf = 0;
        while (!$feof(fd)) begin
            code = $fgets(line, fd);
            if (code == 0) continue;
            if (has_frm)
                code = $sscanf(line, "%h %h %h %h %h %h %h %h",
                               v_op, v_rm, v_frm, v_a, v_b, v_c, v_res, v_fl);
            else begin
                code = $sscanf(line, "%h %h %h %h %h %h %h",
                               v_op, v_rm, v_a, v_b, v_c, v_res, v_fl);
                v_frm = $urandom % 8;     // rm != 7 -> frm phai bi bo qua
                if (code == 7) code = 8;
            end
            if (code != 8) continue;
            next_chain = ($urandom % 8 == 0);
            run_vec(v_op[4:0], v_rm[2:0], v_frm[2:0], v_a, v_b, v_c, v_res, v_fl[4:0],
                    next_chain, ($urandom % 16 == 0) ? 1 + $urandom % 3 : 0);
            nf++;
        end
        $fclose(fd);
        // ket thuc chuoi neu dang chain
        if (fpu_done) begin start = 0; @(negedge clk); end
        $display("[TB][INFO] %s: %0d vector", path, nf);
        check(nf > 1000, $sformatf("%s: qua it vector (%0d)", path, nf));
    endtask

    integer q;
    initial begin
        $display("=== tb_floating_point_unit ===");
        for (i = 0; i < 32; i++) begin run_by_op[i] = 0; fail_by_op[i] = 0; end
        reset_n = 0;
        repeat (5) @(negedge clk);
        check(result === 0 && fflags === 0 && !fpu_done && !fpu_stall, "reset: dau ra = 0");
        reset_n = 1;
        repeat (2) @(negedge clk);

        // P6: start = 0 -> giu IDLE, du dau vao thay doi
        for (q = 0; q < 20; q++) begin
            op = $urandom; a = $urandom; b = $urandom; rm = $urandom;
            @(negedge clk);
            check(!fpu_stall && !fpu_done && result === 0, "P6 IDLE khong start");
        end

        // P5: reset giua chung FSQRT va FDIV
        for (q = 0; q < 2; q++) begin
            op = q ? 5'd7 : 5'd8; rm = 0; a = 32'h4049_0FDB; b = 32'h402D_F854; start = 1;
            @(negedge clk); start = 0;
            repeat (6) @(negedge clk);
            check(fpu_stall && !fpu_done, "P5 dang ban truoc reset");
            reset_n = 0; #0.5;
            check(!fpu_stall && !fpu_done && result === 0 && fflags === 0, "P5 reset giua phep toan");
            @(negedge clk); reset_n = 1; @(negedge clk);
            check(!fpu_stall && !fpu_done, "P5 IDLE sau reset");
        end
        // sau reset van chay dung
        run_vec(5'd8, 3'd0, 3'd0, 32'h4080_0000, 0, 0, 32'h4000_0000, 5'd0, 0, 0);
        run_vec(5'd7, 3'd7, 3'd1, 32'h3F80_0000, 32'h4040_0000, 0, 32'h3EAA_AAAA, 5'd1, 0, 2);

        // P7: ma op 24..31 (decoder khong sinh) -> mac dinh an toan: canonical
        // qNaN, khong co co, xong sau 1 chu ky UNPACK
        for (q = 24; q < 32; q++)
            run_vec(q[4:0], $urandom, $urandom, 32'h3F80_0000, 32'h4000_0000, $urandom,
                    32'h7FC0_0000, 5'd0, q[0], 0);
        if (fpu_done) begin start = 0; @(negedge clk); end

        run_file("../../../fpu_blk_vectors.mem", 1);
        run_file("../../../fpu_vectors.mem", 0);

        if (n_fail != 0) begin
            $display("[TB] --- phan bo loi theo phep toan ---");
            for (i = 0; i < 32; i++)
                if (fail_by_op[i] != 0)
                    $display("[TB]   op %0d: %0d / %0d sai", i, fail_by_op[i], run_by_op[i]);
        end
        $display("[TB][INFO] %0d vector, chu ky dai nhat %0d", nvec, max_cyc);
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        if (n_fail == 0) $display("RESULT: PASS"); else $display("RESULT: FAIL");
        $finish;
    end
endmodule
