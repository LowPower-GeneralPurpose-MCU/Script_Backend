`timescale 1ns / 1ps
// =============================================================================
// tb_branch_prediction_unit.sv - test block-level cho
//     core/block_unit/branch_prediction_unit.v (BTB 16 entry + BHT 2 bit)
//     COV=1 ./run_block_sim.sh branch_prediction_unit
//
//   Mo hinh tham chieu BTB/BHT theo chu ky trong tb; moi chu ky so sanh
//   btb_hit / predict_target / predict_taken / actual_taken / bpu_correct.
//   T1  reset: BTB rong, predict_target = pc+4, BHT = 10
//   T2  update_btb 01 (miss+taken, hit+not-predicted+taken), 10 (hit, khong phai branch), 00
//   T3  stall chan moi cap nhat
//   T4  tag mismatch / aliasing index; bao hoa bo dem 00 va 11
//   T5  ngau nhien co rang buoc + reset giua chung
// =============================================================================
module tb_branch_prediction_unit;
    reg         clk = 0, reset_n = 0, stall = 0;
    reg  [31:0] pc_in = 0, ex_pc = 0, ex_tgt = 0;
    reg         ex_br = 0, ex_tk = 0, ex_pt = 0, ex_hit = 0;
    wire        bpu_correct, predict_taken, btb_hit, actual_taken;
    wire [31:0] predict_target;

    branch_prediction_unit dut (
        .clk(clk), .reset_n(reset_n), .stall(stall), .pc_in(pc_in), .ex_mem_pc_in(ex_pc),
        .ex_mem_branch(ex_br), .ex_mem_branch_taken(ex_tk), .ex_mem_predict_taken(ex_pt),
        .ex_mem_btb_hit(ex_hit), .ex_mem_branch_target(ex_tgt),
        .bpu_correct(bpu_correct), .predict_taken(predict_taken), .btb_hit(btb_hit),
        .actual_taken(actual_taken), .predict_target(predict_target));

    always #5 clk = ~clk;

    integer n_pass = 0, n_fail = 0;
    integer n_upd01 = 0, n_upd10 = 0, n_sat3 = 0, n_sat0 = 0, n_alias = 0;
    task automatic check(input bit ok, input string what);
        if (ok) n_pass++;
        else begin n_fail++; if (n_fail < 30) $display("[TB][FAIL] t=%0t %s", $time, what); end
    endtask

    // ---- mo hinh tham chieu -----------------------------------------------------
    bit         m_v   [0:15];
    bit  [26:0] m_tag [0:15];        // {pc[31:6], pc[1]} - tag co pc[1] tu 2026-12-02 (RVC)
    bit  [29:0] m_tgt [0:15];
    bit  [1:0]  m_bht [0:15];

    function automatic bit m_hit(input [31:0] pc);
        return m_v[pc[5:2]] && (m_tag[pc[5:2]] == {pc[31:6], pc[1]});
    endfunction

    task automatic m_reset();
        for (int i = 0; i < 16; i++) begin m_v[i] = 0; m_bht[i] = 2'b10; end
    endtask

    // update tai canh len theo dac ta
    task automatic m_clock();
        bit at;
        int ix;
        at = ex_br && ex_tk;
        ix = ex_pc[5:2];
        if (!stall) begin
            if (ex_br && at && (!ex_hit || !ex_pt)) begin            // 01: ghi / cap nhat entry
                m_v[ix] = 1; m_tag[ix] = {ex_pc[31:6], ex_pc[1]}; m_tgt[ix] = ex_tgt[31:2]; n_upd01++;
            end else if (ex_hit && !ex_br) begin                     // 10: xoa entry
                m_v[ix] = 0; n_upd10++;
            end
            if (ex_br) begin
                if (at) begin if (m_bht[ix] == 2'b11) n_sat3++; else m_bht[ix]++; end
                else    begin if (m_bht[ix] == 2'b00) n_sat0++; else m_bht[ix]--; end
            end
        end
    endtask

    task automatic cmp(input string tag);
        bit h, at;
        h  = m_hit(pc_in);
        at = ex_br && ex_tk;
        check(btb_hit === h, $sformatf("%s btb_hit=%b mong %b pc=%h", tag, btb_hit, h, pc_in));
        check(predict_target === (h ? {m_tgt[pc_in[5:2]], 2'b00} : pc_in + 32'd4),
              $sformatf("%s predict_target=%h pc=%h hit=%b", tag, predict_target, pc_in, h));
        check(predict_taken === (h && m_bht[pc_in[5:2]][1]),
              $sformatf("%s predict_taken=%b mong %b (bht=%b)", tag, predict_taken, h && m_bht[pc_in[5:2]][1], m_bht[pc_in[5:2]]));
        check(actual_taken === at, $sformatf("%s actual_taken=%b", tag, actual_taken));
        check(bpu_correct === (!ex_br || (ex_pt == at)), $sformatf("%s bpu_correct=%b", tag, bpu_correct));
    endtask

    // dat input tai negedge, so sanh to hop, roi qua canh len va cap nhat mo hinh
    task automatic step(input string tag);
        #1 cmp(tag);
        @(posedge clk); m_clock(); @(negedge clk);
    endtask

    task automatic idle();
        stall = 0; ex_br = 0; ex_tk = 0; ex_pt = 0; ex_hit = 0;
    endtask

    // lenh branch o EX/MEM tai pc, lay thong tin du doan nhu IF da thay
    task automatic resolve(input [31:0] pc, input bit taken, input [31:0] tgt, input string tag);
        pc_in = pc; #1;
        ex_hit = btb_hit; ex_pt = predict_taken;
        ex_pc = pc; ex_br = 1; ex_tk = taken; ex_tgt = tgt;
        step(tag);
        idle();
    endtask

    task automatic do_reset();
        stall = 1; reset_n = 0; m_reset(); #3; reset_n = 1; @(negedge clk); stall = 0;
    endtask

    initial begin
        $display("=== tb_branch_prediction_unit ===");
        m_reset();
        @(negedge clk); @(negedge clk); reset_n = 1;
        // ---------------- T1 reset ---------------------------------------------
        for (int i = 0; i < 16; i++) begin pc_in = 32'h100 + 4 * i; step("T1 rong"); end
        check(predict_target === pc_in + 4 && !btb_hit && !predict_taken, "T1 miss -> pc+4, khong taken");

        // ---------------- T2 update_btb 01 / 10 / 00 ---------------------------
        resolve(32'h0000_1040, 1, 32'h0000_2000, "T2 miss+taken -> 01");
        pc_in = 32'h0000_1040; step("T2 hit sau 01");
        check(btb_hit && predict_target == 32'h2000 && predict_taken, "T2 hit, target, taken (BHT 10->11)");
        // hit + du doan khong taken + thuc te taken -> 01 (cap nhat target)
        resolve(32'h0000_1040, 0, 32'h0, "T2 not taken 11->10");
        resolve(32'h0000_1040, 0, 32'h0, "T2 not taken 10->01");
        pc_in = 32'h0000_1040; step("T2 BHT 01"); check(btb_hit && !predict_taken, "T2 hit nhung du doan khong taken");
        resolve(32'h0000_1040, 1, 32'h0000_3000, "T2 hit+!pt+taken -> 01 target moi");
        pc_in = 32'h0000_1040; step("T2 target moi"); check(predict_target == 32'h3000, "T2 target cap nhat");
        // hit + du doan taken + taken -> 00 (khong ghi lai)
        resolve(32'h0000_1040, 1, 32'h0000_3000, "T2 hit+pt+taken -> 00");
        // not branch nhung hit (ma tu sua / alias) -> 10 xoa entry
        ex_pc = 32'h0000_1040; ex_hit = 1; ex_br = 0; pc_in = 32'h0; step("T2 hit + khong phai branch -> 10"); idle();
        pc_in = 32'h0000_1040; step("T2 sau xoa"); check(!btb_hit && predict_target == 32'h1044, "T2 entry da xoa");
        // miss + not taken -> 00
        resolve(32'h0000_1040, 0, 32'h0000_5000, "T2 miss+not taken -> 00");
        pc_in = 32'h0000_1040; step("T2 van miss"); check(!btb_hit, "T2 not taken khong ghi BTB");

        // ---------------- T3 stall ----------------------------------------------
        resolve(32'h0000_2080, 1, 32'h0000_4000, "T3 ghi entry");
        pc_in = 32'h0000_2080; #1; ex_hit = 1; ex_pt = predict_taken;
        ex_pc = 32'h0000_2080; ex_br = 0; stall = 1; step("T3 stall chan 10"); idle();
        pc_in = 32'h0000_2080; step("T3 van hit"); check(btb_hit, "T3 stall chan xoa");
        stall = 1; ex_pc = 32'h0000_30C0; ex_br = 1; ex_tk = 1; ex_hit = 0; ex_tgt = 32'h7000;
        step("T3 stall chan 01 va BHT"); idle();
        pc_in = 32'h0000_30C0; step("T3 khong ghi"); check(!btb_hit, "T3 stall chan ghi");

        // ---------------- T4 tag mismatch / alias / bao hoa ---------------------
        resolve(32'h0000_0010, 1, 32'h0000_0800, "T4 ghi index 4");
        pc_in = 32'h0000_0050; step("T4 cung index khac tag"); check(!btb_hit && predict_target == 32'h54, "T4 tag mismatch");
        pc_in = 32'hFFFF_FFD0; step("T4 tag cao"); check(!btb_hit, "T4 tag bit cao");
        resolve(32'h0000_0050, 1, 32'h0000_0900, "T4 alias ghi de index 4"); n_alias++;
        pc_in = 32'h0000_0010; step("T4 entry cu bi ghi de"); check(!btb_hit, "T4 alias mat entry cu");
        pc_in = 32'h0000_0050; step("T4 entry moi"); check(btb_hit && predict_target == 32'h900, "T4 entry moi");
        for (int i = 0; i < 4; i++) resolve(32'h0000_0050, 1, 32'h0000_0900, "T4 bao hoa 11");
        for (int i = 0; i < 5; i++) resolve(32'h0000_0050, 0, 32'h0000_0900, "T4 bao hoa 00");
        // BHT dung chung index: branch khac tag van cap nhat cung bo dem
        resolve(32'hABCD_0010, 1, 32'hFFFF_FFFC, "T4 alias BHT");
        do_reset(); pc_in = 32'h0000_0050; step("T4 sau reset"); check(!btb_hit, "T4 reset xoa valid");

        // ---------------- T4b RVC: hai lenh chung mot word (loi BTB 2026-12-02) ----
        // nhanh o 0x..2 (bne sau c.addi): lenh nen o 0x..0 KHONG duoc hit
        resolve(32'h0001_1DE2, 1, 32'h0001_1DE0, "T4b ghi nhanh pc[1]=1");
        pc_in = 32'h0001_1DE0; step("T4b c.addi cung word"); check(!btb_hit && !predict_taken, "T4b lenh nen chung word khong hit");
        pc_in = 32'h0001_1DE2; step("T4b chinh nhanh"); check(btb_hit && predict_target == 32'h0001_1DE0, "T4b nhanh pc[1]=1 hit");
        resolve(32'h0001_1DE0, 1, 32'h0001_2000, "T4b c.beqz o 0x..0 ghi de index");
        pc_in = 32'h0001_1DE2; step("T4b pc[1]=1 sau ghi de"); check(!btb_hit, "T4b pc[1] khac -> miss");
        pc_in = 32'h0001_1DE0; step("T4b pc[1]=0"); check(btb_hit && predict_target == 32'h0001_2000, "T4b nhanh pc[1]=0 hit");
        do_reset();

        // ---------------- T6 lat moi bit tag/target cua tung entry (toggle mang) ---
        for (int r = 0; r < 3; r++)
            for (int ix = 0; ix < 16; ix++) begin
                bit [31:0] pcv;
                pcv = (r == 1) ? (32'hFFFF_FFC0 | (ix << 2)) : (ix << 2);
                resolve(pcv, 1, (r == 1) ? 32'hFFFF_FFFC : 32'h0, "T6 ghi");
                pc_in = pcv; step("T6 doc lai");
                check(btb_hit && predict_target == ((r == 1) ? 32'hFFFF_FFFC : 32'h0), "T6 entry");
                ex_pc = pcv; ex_hit = 1; ex_br = 0; step("T6 xoa"); idle();
            end

        // ---------------- T5 ngau nhien -----------------------------------------
        for (int i = 0; i < 60000; i++) begin
            bit [31:0] pool [0:5];
            pool = '{32'h0000_1000, 32'h0000_1044, 32'h0000_2004, 32'h8000_1000, 32'h0000_103C, 32'hFFFF_FFFC};
            pc_in = ($urandom_range(3) == 0) ? $urandom : pool[$urandom_range(5)] ^ ($urandom_range(1) << $urandom_range(31, 2));
            ex_pc = ($urandom_range(3) == 0) ? $urandom : pool[$urandom_range(5)];
            ex_tgt = $urandom;
            {ex_br, ex_tk} = $urandom;
            stall = ($urandom_range(7) == 0);
            if ($urandom_range(1)) begin                  // hit/pt nhat quan voi mo hinh
                ex_hit = m_hit(ex_pc); ex_pt = ex_hit && m_bht[ex_pc[5:2]][1];
            end else {ex_hit, ex_pt} = $urandom;
            if (i % 9973 == 9972) begin do_reset(); end
            step($sformatf("T5 #%0d", i));
        end

        $display("[TB] upd01=%0d upd10=%0d bao_hoa_11=%0d bao_hoa_00=%0d", n_upd01, n_upd10, n_sat3, n_sat0);
        check(n_upd01 > 0 && n_upd10 > 0 && n_sat3 > 0 && n_sat0 > 0, "cover cac su kien");
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        $display("RESULT: %s", n_fail == 0 ? "PASS" : "FAIL");
        $finish;
    end

    initial begin
        #20_000_000;
        $display("[TB][FAIL] watchdog timeout");
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail + 1);
        $display("RESULT: FAIL");
        $finish;
    end
endmodule
