`timescale 1ns / 1ps
// =============================================================================
// tb_multiplier_divider_unit.sv - test block-level cho
//     core/block_unit/multiplier_divider_unit.v (module multiplier + divider)
//     COV=1 ./run_block_sim.sh multiplier_divider_unit
//
// Hai unit duoc noi chung dau vao nhu pipeline_stage.v (gen_muldiv).
//   T1  reset, md_type=0 -> ca hai dung yen
//   T2  MUL* corner (tich cheo), giao thuc start/busy/done, latency 9
//   T3  back-to-back MUL<->DIV, giu DONE
//   T4  huy lenh: multiplier flush giua BUSY, divider khong huy, reset giua chung
//   T5  DIV* corner: chia 0, overflow, dau, latency 18
//   T6  ngau nhien co rang buoc 3000 phep / loai
// =============================================================================
module tb_multiplier_divider_unit;
    reg         clk = 1'b0, rst_n = 1'b0, stall = 1'b0, mdt = 1'b0;
    reg  [31:0] opa = 32'd0, opb = 32'd0;
    reg  [2:0]  mop = 3'd0;
    wire [31:0] mres, dres;
    wire        mstall, mdone, dstall, ddone;

    multiplier MUL (.clk(clk), .reset_n(rst_n), .stall_id_ex(stall), .md_type(mdt),
        .alu_in1(opa), .alu_in2(opb), .md_operation(mop),
        .md_result(mres), .md_alu_stall(mstall), .md_alu_done(mdone));
    divider DIV (.clk(clk), .reset_n(rst_n), .stall_id_ex(stall), .md_type(mdt),
        .alu_in1(opa), .alu_in2(opb), .md_operation(mop),
        .md_result(dres), .md_alu_stall(dstall), .md_alu_done(ddone));

    always #5 clk = ~clk;

    localparam integer LAT_MUL = 9;
    localparam integer LAT_DIV = 18;

    integer n_pass = 0, n_fail = 0;
    task automatic check(input bit ok, input string what);
        if (ok) n_pass++;
        else begin n_fail++; if (n_fail < 40) $display("[TB][FAIL] t=%0t %s", $time, what); end
    endtask

    // ---- mo hinh tham chieu RV32M ----------------------------------------------
    function automatic [31:0] ref_md(input [2:0] o, input [31:0] x, input [31:0] y);
        longint          sx, sy, p, yz;
        longint unsigned ux, uy, q;
        sx = {{32{x[31]}}, x}; sy = {{32{y[31]}}, y}; yz = {32'd0, y};
        ux = {32'd0, x}; uy = {32'd0, y};
        case (o)
            3'd0: begin q = ux * uy; return q[31:0]; end
            3'd1: begin p = sx * sy; return p[63:32]; end
            3'd2: begin p = sx * yz; return p[63:32]; end
            3'd3: begin q = ux * uy; return q[63:32]; end
            3'd4: begin
                if (y == 0) return 32'hFFFF_FFFF;
                if (x == 32'h8000_0000 && y == 32'hFFFF_FFFF) return 32'h8000_0000;
                p = sx / sy; return p[31:0];
            end
            3'd5: begin
                if (y == 0) return 32'hFFFF_FFFF;
                q = ux / uy; return q[31:0];
            end
            3'd6: begin
                if (y == 0) return x;
                if (x == 32'h8000_0000 && y == 32'hFFFF_FFFF) return 32'd0;
                p = sx % sy; return p[31:0];
            end
            default: begin
                if (y == 0) return x;
                q = ux % uy; return q[31:0];
            end
        endcase
    endfunction

    function automatic string opname(input [2:0] o);
        case (o)
            0: return "MUL";  1: return "MULH"; 2: return "MULHSU"; 3: return "MULHU";
            4: return "DIV";  5: return "DIVU"; 6: return "REM";    default: return "REMU";
        endcase
    endfunction

    integer op_cnt [0:7];
    // Theo doi bit cua md_result (XSim khong dem toggle cho md_result_reg/state
    // vi chung bi gop voi cong ra qua assign) -> tb tu kiem moi bit len 0 va 1.
    reg [31:0] m_s0 = 0, m_s1 = 0, d_s0 = 0, d_s1 = 0;
    always @(posedge clk) if (rst_n) begin
        m_s0 <= m_s0 | ~mres; m_s1 <= m_s1 | mres;
        d_s0 <= d_s0 | ~dres; d_s1 <= d_s1 | dres;
    end
    integer max_cyc = 0;

    // Phat mot lenh tai thoi diem sau canh len (truoc canh xuong), cho done,
    // giu DONE them `hold` chu ky (stall_id_ex=1), roi tha. Ket thuc ngay sau
    // canh DONE->IDLE voi md_type=0 (lenh ke tiep co the vao ngay -> back-to-back).
    task automatic do_op(input [2:0] o, input [31:0] x, input [31:0] y, input integer hold);
        reg [31:0] expv, prev, got;
        integer    cyc;
        bit        isd;
        string     tag;
        isd  = o[2];
        expv = ref_md(o, x, y);
        tag  = $sformatf("%s(%h,%h)", opname(o), x, y);
        prev = isd ? dres : mres;
        mdt = 1'b1; mop = o; opa = x; opb = y; stall = 1'b1;
        #1;
        check(isd ? (dstall && !mstall) : (mstall && !dstall), {tag, " stall to hop luc phat lenh"});
        check(!mdone && !ddone, {tag, " done=0 luc phat lenh"});
        cyc = 0;
        forever begin
            @(posedge clk); cyc++;
            #1;
            if (isd ? ddone : mdone) break;
            check(isd ? (dstall && !mstall && !mdone) : (mstall && !dstall && !ddone),
                  $sformatf("%s BUSY chu ky %0d stall/done sai", tag, cyc));
            check((isd ? dres : mres) === prev, $sformatf("%s BUSY ket qua cu bi doi", tag));
            if (cyc > 40) begin check(0, {tag, " TIMEOUT cho done"}); break; end
        end
        if (cyc > max_cyc) max_cyc = cyc;
        got = isd ? dres : mres;
        check(cyc == (isd ? LAT_DIV : LAT_MUL), $sformatf("%s latency %0d", tag, cyc));
        check(got === expv, $sformatf("%s = %h mong %h", tag, got, expv));
        check(!(isd ? dstall : mstall), {tag, " stall=0 o DONE"});
        op_cnt[o]++;
        repeat (hold) begin
            @(posedge clk); #1;
            check((isd ? ddone : mdone) && !(isd ? dstall : mstall), {tag, " giu DONE khi stall_id_ex=1"});
            check((isd ? dres : mres) === expv, {tag, " ket qua on dinh o DONE"});
        end
        stall = 1'b0;
        @(posedge clk); #1;
        mdt = 1'b0;
        #1;
        check(!mdone && !ddone && !mstall && !dstall, {tag, " ve IDLE sau khi tha stall_id_ex"});
        check((isd ? dres : mres) === expv, {tag, " ket qua giu sau DONE"});
    endtask

    task automatic idle_cycles(input integer n);
        mdt = 1'b0; stall = 1'b0;
        repeat (n) begin
            @(posedge clk); #1;
            check(!mdone && !ddone && !mstall && !dstall, "IDLE: unit phai dung yen");
        end
    endtask

    // ---- tap corner ------------------------------------------------------------
    reg [31:0] corner [0:15];
    initial begin
        corner[0]  = 32'h0000_0000; corner[1]  = 32'h0000_0001; corner[2]  = 32'hFFFF_FFFF;
        corner[3]  = 32'h0000_0002; corner[4]  = 32'h7FFF_FFFF; corner[5]  = 32'h8000_0000;
        corner[6]  = 32'h8000_0001; corner[7]  = 32'hFFFF_FFFE; corner[8]  = 32'h5555_5555;
        corner[9]  = 32'hAAAA_AAAA; corner[10] = 32'h0001_0000; corner[11] = 32'h0000_0007;
        corner[12] = 32'hFFFF_FFF9; corner[13] = 32'h4000_0000; corner[14] = 32'hC000_0000;
        corner[15] = 32'h1234_5678;
    end

    function automatic [31:0] rnd_operand();
        integer r, k;
        r = $urandom_range(99);
        k = $urandom_range(31);
        if (r < 25) return corner[$urandom_range(15)];
        if (r < 40) begin
            case ($urandom_range(3))
                0: return 32'd1 << k;
                1: return (32'd1 << k) - 1;
                2: return -(32'd1 << k);
                default: return (32'd1 << k) + 1;
            endcase
        end
        if (r < 55) return $urandom_range(2) ? $urandom_range(255) : -$urandom_range(255);
        return $urandom;
    endfunction

    integer i, j, k, o;
    reg [31:0] x, y, keep_m, keep_d;

    initial begin : watchdog
        #100_000_000;
        $display("[TB][FAIL] watchdog timeout");
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail + 1);
        $display("RESULT: FAIL");
        $finish;
    end

    initial begin
        $display("=== tb_multiplier_divider_unit ===");
        for (i = 0; i < 8; i++) op_cnt[i] = 0;
        // ---------------- T1 reset / md_type=0 ---------------------------------
        #1;
        check(mres === 0 && dres === 0 && !mstall && !dstall && !mdone && !ddone, "T1 gia tri reset");
        repeat (3) @(posedge clk);
        #1 rst_n = 1'b1;
        for (o = 0; o < 8; o++) begin
            mop = o; opa = 32'h1234_5678; opb = 32'h9; mdt = 1'b0; stall = 1'b1;
            idle_cycles(2);
        end
        // ---------------- T2 MUL corner ----------------------------------------
        for (o = 0; o < 4; o++)
            for (i = 0; i < 16; i++)
                for (j = 0; j < 16; j++)
                    do_op(o, corner[i], corner[j], 0);
        for (o = 0; o < 4; o++)
            for (k = 0; k < 32; k++) begin
                do_op(o, 32'd1 << k, 32'hFFFF_FFFF, 0);
                do_op(o, 32'h8000_0000, 32'd1 << k, 0);
            end
        // ---------------- T3 back-to-back + giu DONE ---------------------------
        for (i = 0; i < 64; i++) begin
            o = i % 8;
            do_op(o, rnd_operand(), rnd_operand(), i % 4);
            do_op((o + 3) % 8, rnd_operand(), rnd_operand(), 0);
        end
        // ---------------- T4 huy lenh ------------------------------------------
        for (k = 1; k <= 7; k++) begin
            keep_m = mres;
            mdt = 1'b1; mop = 3'd1; opa = 32'hDEAD_BEEF; opb = 32'h8765_4321; stall = 1'b1;
            repeat (k) @(posedge clk);
            #1;
            check(mstall && !mdone, $sformatf("T4 MUL dang BUSY truoc flush k=%0d", k));
            mdt = 1'b0;              // flush: lenh rut khoi ID/EX
            @(posedge clk); #1;
            check(!mstall && !mdone, $sformatf("T4 MUL flush k=%0d -> IDLE", k));
            check(mres === keep_m, $sformatf("T4 MUL flush k=%0d md_result khong doi", k));
            stall = 1'b0;
            idle_cycles(1);
            do_op(3'd0, 32'h0001_0003, 32'h0000_0005, 0);   // lenh sau phai sach
            do_op(3'd3, 32'hFFFF_FFFF, 32'hFFFF_FFFF, 0);
        end
        // divider: ha md_type giua chung -> van chay het (khong co duong huy)
        mdt = 1'b1; mop = 3'd4; opa = 32'hFFFF_FF9C; opb = 32'h0000_0007; stall = 1'b1;
        for (k = 1; k < LAT_DIV; k++) begin
            @(posedge clk); #1;
            if (k == 5) mdt = 1'b0;
            check(dstall && !ddone, $sformatf("T4 DIV khong huy: chu ky %0d van BUSY", k));
        end
        @(posedge clk); #1;
        check(ddone && dres === ref_md(3'd4, 32'hFFFF_FF9C, 32'h7),
              $sformatf("T4 DIV khong huy: ket qua %h", dres));
        stall = 1'b0;
        idle_cycles(2);
        // reset giua chung
        mdt = 1'b1; mop = 3'd0; opa = 32'hFFFF_FFFF; opb = 32'hFFFF_FFFF; stall = 1'b1;
        repeat (4) @(posedge clk);
        #1 rst_n = 1'b0; #1;
        // state ve IDLE; lenh van con o dau vao nen stall to hop = start_mul = 1
        check(mres === 0 && mstall && !mdone, "T4 reset giua MUL -> IDLE, md_result=0");
        #3 rst_n = 1'b1;
        mop = 3'd7; opa = 32'hFFFF_FFFF; opb = 32'h3;
        repeat (6) @(posedge clk);
        #1 rst_n = 1'b0; #1;
        check(dres === 0 && dstall && !ddone && !mstall, "T4 reset giua DIV -> IDLE, md_result=0");
        #3 rst_n = 1'b1;
        mdt = 1'b0; stall = 1'b0;
        idle_cycles(2);
        do_op(3'd6, 32'hFFFF_FFF9, 32'h0000_0002, 0);
        do_op(3'd2, 32'hFFFF_FFFF, 32'hFFFF_FFFF, 1);
        // ---------------- T5 DIV corner ----------------------------------------
        for (o = 4; o < 8; o++)
            for (i = 0; i < 16; i++)
                for (j = 0; j < 16; j++)
                    do_op(o, corner[i], corner[j], 0);
        for (o = 4; o < 8; o++)
            for (k = 0; k < 32; k++) begin
                do_op(o, 32'hFFFF_FFFF, 32'd1 << k, 0);
                do_op(o, 32'h8000_0000, 32'd1 << k, 0);
                do_op(o, $urandom, 32'd0, 0);
            end
        do_op(3'd4, 32'h8000_0000, 32'hFFFF_FFFF, 0);
        do_op(3'd6, 32'h8000_0000, 32'hFFFF_FFFF, 0);
        // ---------------- T6 ngau nhien ----------------------------------------
        for (i = 0; i < 24000; i++) begin
            o = i % 8;
            x = rnd_operand(); y = rnd_operand();
            do_op(o, x, y, ($urandom_range(9) == 0) ? $urandom_range(1, 2) : 0);
            if ($urandom_range(4) == 0) idle_cycles($urandom_range(1, 2));
        end

        check(&m_s0 && &m_s1, $sformatf("toggle md_result multiplier s0=%h s1=%h", m_s0, m_s1));
        check(&d_s0 && &d_s1, $sformatf("toggle md_result divider s0=%h s1=%h", d_s0, d_s1));
        $display("So chu ky toi da cho done = %0d", max_cyc);
        $display("So phep: MUL %0d MULH %0d MULHSU %0d MULHU %0d DIV %0d DIVU %0d REM %0d REMU %0d",
                 op_cnt[0], op_cnt[1], op_cnt[2], op_cnt[3], op_cnt[4], op_cnt[5], op_cnt[6], op_cnt[7]);
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        $display("RESULT: %s", (n_fail == 0) ? "PASS" : "FAIL");
        $finish;
    end
endmodule
