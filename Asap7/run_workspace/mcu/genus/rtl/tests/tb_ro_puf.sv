`timescale 1ns / 1ps
// =============================================================================
// tb_ro_puf.sv - test chuc nang block-level cho apb_ascon/ro_puf.v
//     bash run_block_sim.sh ro_puf          (COV=1 de lay code coverage)
//
// RO o day la MO HINH HANH VI: tre moi tang = PUF_T_STAGE * (1 + 1.5% N(0,1))
// co dinh theo SEED (sai lech che tao GIA LAP), khong jitter.  Hai instance
// CHIP_SEED = 0 / 1 dong vai hai con chip.  Chi kiem duoc FSM, cua so do, bo
// dem va thong ke don gian; do tin cay theo nhiet/ap phai do tren FPGA.
//
//   T1  reset: cong ra mac dinh, moi RO tat
//   T2  do 1 cap (scan=0): thoi gian busy, en_vec one-hot, cnt ~ tan so RO,
//       last_bit/resp[chal], chal[7] bo qua, done giu, start khi ban bo qua,
//       q = 0 o S_CLR, q dung yen trong S_STOP
//   T3  quet 128 cap: nhat quan voi do le, can bang, duy nhat (chip 0 vs 1),
//       on dinh (quet lai cung chip)
//   T4  cua so: win_log2 0/1/2/3/4/8/20/21/25/31 -> win_last; win 2,4 chay het;
//       win 20 chay het (2^20 chu ky); reset giua lan do
//   T5  fault inject: st = 5 -> default ve S_IDLE
//   Kiem tra lien tuc: en_vec toi da 1 bit
// =============================================================================
module tb_ro_puf;
    localparam real T = 10.0;
    localparam NP = 128, CW = 24;

    reg          clk = 0, rst_n = 0;
    reg          start0 = 0, start1 = 0, scan = 0;
    reg  [7:0]   chal = 0;
    reg  [4:0]   win_log2 = 0;
    wire         busy0, done0, lb0, busy1, done1, lb1;
    wire [CW-1:0] cnt_a0, cnt_b0, cnt_a1, cnt_b1;
    wire [NP-1:0] resp0, resp1;

    ro_puf #(.N_PAIRS(NP), .N_STAGES(7), .CNT_W(CW), .CHIP_SEED(0)) dut (
        .clk(clk), .rst_n(rst_n), .start(start0), .scan(scan), .chal(chal), .win_log2(win_log2),
        .busy(busy0), .done(done0), .last_bit(lb0), .cnt_a(cnt_a0), .cnt_b(cnt_b0), .resp(resp0));
    ro_puf #(.N_PAIRS(NP), .N_STAGES(7), .CNT_W(CW), .CHIP_SEED(1)) dut1 (
        .clk(clk), .rst_n(rst_n), .start(start1), .scan(scan), .chal(chal), .win_log2(win_log2),
        .busy(busy1), .done(done1), .last_bit(lb1), .cnt_a(cnt_a1), .cnt_b(cnt_b1), .resp(resp1));

    always #(T / 2) clk = ~clk;

    integer n_pass = 0, n_fail = 0;
    task automatic check(input bit ok, input string what);
        if (ok) n_pass++;
        else begin
            n_fail++;
            $display("[TB][FAIL] t=%0t %s", $time, what);
        end
    endtask

    bit inj = 0;
    always @(negedge clk) if (rst_n && !inj) begin
        if ($countones(dut.en_vec) > 1 || $countones(dut1.en_vec) > 1)
            check(0, "en_vec bat hon 1 cap");
    end

    task automatic cycles(input integer k);
        repeat (k) @(negedge clk);
    endtask

    // Xung start cho chip 0 (va chip 1 neu both), dem so chu ky busy
    task automatic measure(input bit s, input [7:0] c, input [4:0] w, input bit both, output integer nbusy);
        @(negedge clk);
        scan = s; chal = c; win_log2 = w;
        start0 = 1; start1 = both;
        @(negedge clk);
        start0 = 0; start1 = 0;
        nbusy = 1;
        while (busy0 && nbusy < 2_000_000) begin @(negedge clk); nbusy++; end
        nbusy--;
        if (both) while (busy1) @(negedge clk);
    endtask

    function automatic integer popc(input [NP-1:0] x);
        popc = 0;
        for (int i = 0; i < NP; i++) popc += x[i];
    endfunction

    // =========================================================================
    integer nb, lo, hi, q0, q1;
    reg [CW-1:0] ca [0:3], cb [0:3];
    reg          lbit [0:3];
    reg [7:0]    clist [0:3];
    reg [NP-1:0] r0, r0b, r1;
    int          wl [0:9], we [0:9];
    initial begin
        $display("=== tb_ro_puf ===");
        clist[0] = 0; clist[1] = 5; clist[2] = 77; clist[3] = 127;

        // ---------------- T1 reset --------------------------------------------
        $display("--- T1 reset");
        cycles(3);
        check(busy0 === 0 && done0 === 0 && lb0 === 0 && cnt_a0 === 0 && cnt_b0 === 0 && resp0 === 0,
              "T1 cong ra sau reset");
        check(dut.en_vec === 0 && dut.ro_a_clk === 1'b1 && dut.ro_b_clk === 1'b1 && dut.cnt_clr === 1'b1,
              "T1 moi RO tat (dau ra 1), bo dem bi xoa");
        rst_n = 1;
        cycles(3);

        // ---------------- T2 do 1 cap ----------------------------------------
        $display("--- T2 do 1 cap (win 8)");
        // cua so 2^8 x 10 ns, chu ky RO ~ 2 x 7 x 0.3 ns -> ~609 canh
        lo = 2560 * 92 / 420; hi = 2560 * 108 / 420;
        for (int k = 0; k < 4; k++) begin
            fork
                measure(0, clist[k], 5'd8, 1, nb);
                begin
                    // S_CLR: bo dem = 0; S_RUN: dung 1 cap bat
                    wait (dut.st == 3'd1); @(negedge clk);
                    check(dut.q_a === 0 && dut.q_b === 0, $sformatf("T2 cap %0d: q = 0 o S_CLR", clist[k]));
                    wait (dut.st == 3'd2); @(negedge clk);
                    check(dut.en_vec === ({{(NP-1){1'b0}}, 1'b1} << clist[k]),
                          $sformatf("T2 cap %0d: en_vec one-hot dung cap", clist[k]));
                    check($countones(~dut.ro_a_out) <= 1 && $countones(~dut.ro_b_out) <= 1,
                          $sformatf("T2 cap %0d: chi RO cua cap chay", clist[k]));
                    wait (dut.st == 3'd3); cycles(2); q0 = dut.q_a;
                    wait (dut.st == 3'd4); q1 = dut.q_a;
                    check(q0 == q1, $sformatf("T2 cap %0d: bo dem dung yen trong S_STOP (%0d/%0d)", clist[k], q0, q1));
                end
            join
            check(nb == 4 + 256 + 16 + 1, $sformatf("T2 cap %0d: busy %0d chu ky (mong 277)", clist[k], nb));
            check(done0 === 1'b1, $sformatf("T2 cap %0d: done", clist[k]));
            ca[k] = cnt_a0; cb[k] = cnt_b0; lbit[k] = lb0;
            check(cnt_a0 >= lo && cnt_a0 <= hi && cnt_b0 >= lo && cnt_b0 <= hi,
                  $sformatf("T2 cap %0d: cnt_a=%0d cnt_b=%0d trong [%0d,%0d]", clist[k], cnt_a0, cnt_b0, lo, hi));
            check(lb0 === (cnt_a0 > cnt_b0) && resp0[clist[k]] === lb0,
                  $sformatf("T2 cap %0d: last_bit/resp = (cnt_a > cnt_b)", clist[k]));
        end
        $display("    cap 0/5/77/127: cnt_a/cnt_b = %0d/%0d %0d/%0d %0d/%0d %0d/%0d",
                 ca[0], cb[0], ca[1], cb[1], ca[2], cb[2], ca[3], cb[3]);
        // chal[7] bi bo qua: 0x85 -> cap 5
        measure(0, 8'h85, 5'd8, 1, nb);
        check(cnt_a0 === ca[1] && cnt_b0 === cb[1], "T2 chal = 0x85 do cap 5 (chal[7] bo qua)");
        // done giu 1, ve 0 o canh start moi
        cycles(100);
        check(done0 === 1'b1 && busy0 === 1'b0, "T2 done giu 1 khi ranh");
        @(negedge clk); scan = 0; chal = 9; win_log2 = 8; start0 = 1;
        @(negedge clk); start0 = 0;
        check(done0 === 1'b0 && busy0 === 1'b1, "T2 start moi: done ve 0");
        // start khi dang ban: bo qua
        cycles(100);
        start0 = 1; @(negedge clk); start0 = 0;
        nb = 102;
        while (busy0) begin @(negedge clk); nb++; end
        check(nb == 277 + 1, $sformatf("T2 start khi ban bi bo qua: busy %0d chu ky", nb - 1));

        // ---------------- T3 quet 128 cap ------------------------------------
        $display("--- T3 quet 128 cap (2 chip)");
        measure(1, 8'h00, 5'd8, 1, nb);
        check(nb == 128 * 277, $sformatf("T3 quet: busy %0d chu ky (mong %0d)", nb, 128 * 277));
        check(done0 === 1'b1 && done1 === 1'b1, "T3 quet: done");
        r0 = resp0; r1 = resp1;
        for (int k = 0; k < 4; k++)
            check(r0[clist[k]] === lbit[k], $sformatf("T3 resp[%0d] quet = do le", clist[k]));
        $display("    resp chip0 = %h (%0d bit 1)", r0, popc(r0));
        $display("    resp chip1 = %h (%0d bit 1), HD = %0d", r1, popc(r1), popc(r0 ^ r1));
        check(popc(r0) >= 40 && popc(r0) <= 88, $sformatf("T3 can bang chip0: %0d/128", popc(r0)));
        check(popc(r1) >= 40 && popc(r1) <= 88, $sformatf("T3 can bang chip1: %0d/128", popc(r1)));
        check(popc(r0 ^ r1) >= 40 && popc(r0 ^ r1) <= 88, $sformatf("T3 duy nhat: HD chip0/chip1 = %0d", popc(r0 ^ r1)));
        measure(1, 8'h00, 5'd8, 0, nb);
        r0b = resp0;
        check(popc(r0 ^ r0b) == 0, $sformatf("T3 on dinh: HD quet lai = %0d (mo hinh khong jitter)", popc(r0 ^ r0b)));

        // ---------------- T4 cua so ------------------------------------------
        $display("--- T4 cua so win_log2");
        wl = '{0, 1, 2, 3, 4, 8, 20, 21, 25, 31};
        we = '{16, 4, 4, 4, 4, 8, 20, 20, 20, 20};
        for (int k = 0; k < 10; k++) begin
            @(negedge clk); scan = 0; chal = 3; win_log2 = wl[k]; start0 = 1; start1 = 1;
            @(negedge clk); start0 = 0; start1 = 0;
            check(dut.win_last === (21'd1 << we[k]) - 21'd1 && dut1.win_last === dut.win_last,
                  $sformatf("T4 win_log2=%0d -> win_last = %h (mong 2^%0d-1)", wl[k], dut.win_last, we[k]));
            // reset giua lan do (dang S_CLR/S_RUN)
            cycles(6);
            check(busy0 === 1'b1, "T4 dang do");
            #2 rst_n = 0;
            #1 check(busy0 === 0 && done0 === 0 && dut.en_vec === 0 && resp0 === 0,
                     $sformatf("T4 reset giua lan do (win %0d)", wl[k]));
            cycles(2); rst_n = 1;
        end
        measure(0, 8'd3, 5'd2, 1, nb);
        check(nb == 4 + 16 + 16 + 1, $sformatf("T4 win 2 -> 4: busy %0d (mong 37)", nb));
        measure(0, 8'd3, 5'd4, 0, nb);
        check(nb == 37 && cnt_a0 > 30 && cnt_a0 < 46, $sformatf("T4 win 4: busy %0d, cnt_a %0d", nb, cnt_a0));
        $display("    win 20 (2^20 chu ky) ...");
        measure(0, 8'd64, 5'd20, 0, nb);
        check(nb == 4 + (1 << 20) + 16 + 1, $sformatf("T4 win 20: busy %0d", nb));
        lo = (1 << 20) * 10 * 92 / 420; hi = (1 << 20) * 10 * 108 / 420;
        check(cnt_a0 >= lo && cnt_a0 <= hi && cnt_b0 >= lo && cnt_b0 <= hi,
              $sformatf("T4 win 20: cnt_a=%0d cnt_b=%0d trong [%0d,%0d]", cnt_a0, cnt_b0, lo, hi));

        // ---------------- T5 fault inject: trang thai la -----------------------
        $display("--- T5 st = 5");
        inj = 1;
        @(negedge clk); force dut.st = 3'd5; force dut1.st = 3'd6;
        @(negedge clk); release dut.st; release dut1.st;
        check(busy0 === 1'b1, "T5 st=5: busy");
        @(negedge clk);
        check(dut.st === 3'd0 && busy0 === 1'b0 && dut1.st === 3'd0 && busy1 === 1'b0, "T5 st=5/6 -> default ve S_IDLE");
        inj = 0;
        measure(0, clist[1], 5'd8, 0, nb);
        check(nb == 277 && cnt_a0 === ca[1] && cnt_b0 === cb[1], "T5 sau phuc hoi: do lai cap 5 dung");

        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        $display("RESULT: %s", n_fail == 0 ? "PASS" : "FAIL");
        $finish;
    end

    initial begin
        #60_000_000;
        $display("[TB][FAIL] het gio");
        $display("RESULT: FAIL");
        $finish;
    end
endmodule
