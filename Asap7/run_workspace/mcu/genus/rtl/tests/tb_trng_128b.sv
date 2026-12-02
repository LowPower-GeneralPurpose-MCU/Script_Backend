`timescale 1ns / 1ps
// =============================================================================
// tb_trng_128b.sv - test chuc nang block-level cho apb_ascon/trng_128b.v
//     bash run_block_sim.sh trng_128b          (COV=1 de lay code coverage)
//
// RO o day la MO HINH HANH VI (assign #0.05 moi tang, khong jitter): song
// vuong tat dinh, chu ky 1.1 ns.  Testbench chi kiem duoc giao thuc, cau truc
// Ring Generator va tinh chat thong ke DON GIAN cua mau; entropy that phai do
// tren silicon/FPGA (xem vplan trng_128b muc 16-17).
//
// Moi lan doi reset/enable deu lech pha (offset ps khong chia het 50 ps) so voi
// canh clock -> canh RO khong bao gio trung canh clock (khong race mo phong).
//
//   T1  reset / enable: 4 to hop; RO chi dao khi enable & ~reset; tap khi tat;
//       chu ky RO = 1.1 ns
//   T2  valid dung 2048 chu ky; rand_out = trang thai RG luc chot; giu on dinh
//   T3  lay mau lai (reset / tat-bat enable); 16 mau lech pha: monobit, runs,
//       khac nhau tung doi, Hamming trung binh; cung pha -> cung mau
//   T4  fault inject: ep tap RO = 0 -> RG giu 0 -> mau = 0
//   Scoreboard lien tuc: RG(t+1) == mo hinh G128(RG(t), tap(t)) moi chu ky
// =============================================================================
module tb_trng_128b;
    localparam real T = 10.0;

    reg          clock = 0, reset = 1, enable = 0;
    wire         valid;
    wire [127:0] rand_out;

    trng_128b dut (.clock(clock), .reset(reset), .enable(enable), .valid(valid), .rand_out(rand_out));

    always #(T / 2) clock = ~clock;

    integer n_pass = 0, n_fail = 0;
    task automatic check(input bit ok, input string what);
        if (ok) n_pass++;
        else begin
            n_fail++;
            $display("[TB][FAIL] t=%0t %s", $time, what);
        end
    endtask

    // ---- scoreboard Ring Generator G128 ---------------------------------------
    function automatic [127:0] rg_next(input [127:0] s, input [6:0] inj);
        reg [127:0] n;
        n = {s[126:0], s[127]};
        n[15] ^= s[113]; n[33] ^= s[94]; n[48] ^= s[80];
        n[69] ^= inj[0]; n[78] ^= inj[1]; n[87] ^= inj[2]; n[96] ^= inj[3];
        n[105] ^= inj[4]; n[114] ^= inj[5]; n[123] ^= inj[6];
        return n;
    endfunction

    reg  [127:0] sb_exp, rg_prev;
    bit          sb_on = 0;
    integer      sb_cyc = 0, sb_err = 0;
    always @(posedge clock) begin
        // doc gia tri TRUOC canh (NBA cua DUT chua cap nhat)
        rg_prev = dut.rg.stateReg;
        sb_exp  = (reset | ~enable) ? 128'h0 : rg_next(dut.rg.stateReg, dut.ro_taps);
    end
    always @(negedge clock) if (sb_on) begin
        sb_cyc++;
        if (dut.rg.stateReg !== sb_exp) begin
            sb_err++;
            if (sb_err <= 5)
                check(0, $sformatf("RG khac mo hinh G128: %h / mong %h", dut.rg.stateReg, sb_exp));
        end
    end

    task automatic cycles(input integer k);
        repeat (k) @(negedge clock);
    endtask

    // Doi reset/enable lech canh am mot khoang off_ps (ps)
    task automatic set_ctl(input bit r, input bit e, input integer off_ps);
        @(negedge clock);
        #(off_ps * 0.001);
        reset = r; enable = e;
    endtask

    // dem canh len cua nut RO trong khoang ns
    task automatic count_ro(input real ns, output integer edges);
        edges = 0;
        fork
            begin : cnt
                forever @(posedge dut.ro.ro_w[0]) edges++;
            end
            #(ns) disable cnt;
        join
    endtask

    // Bat TRNG tu trang thai xoa, cho valid; tra so chu ky va mau
    task automatic sample(input integer off_ps, output integer ncyc, output [127:0] smp);
        set_ctl(1, 0, off_ps);
        cycles(3);
        set_ctl(0, 1, off_ps);
        ncyc = 0;
        while (!valid && ncyc < 3000) begin @(negedge clock); ncyc++; end
        smp = rand_out;
    endtask

    function automatic integer popc(input [127:0] x);
        popc = 0;
        for (int i = 0; i < 128; i++) popc += x[i];
    endfunction

    // =========================================================================
    integer edges, nc, ones, runs, hd_sum, npair, nmin, nmax;
    reg [127:0] s0, s1, smp [0:15];
    realtime t0, t1;
    reg prevb;
    initial begin
        $display("=== tb_trng_128b ===");

        // ---------------- T1 reset / enable / RO gating -----------------------
        $display("--- T1 reset / enable / RO");
        cycles(3);
        check(valid === 1'b0 && rand_out === 128'h0 && dut.rg.stateReg === 128'h0 && dut.wait_cnt === 12'd0,
              "T1 reset=1: valid=0 rand_out=0 RG=0");
        sb_on = 1;
        for (int c = 0; c < 4; c++) begin
            bit r, e;
            r = c[1]; e = c[0];
            set_ctl(r, e, 13);
            cycles(1);
            count_ro(20.0, edges);
            if (!r && e) check(edges >= 17 && edges <= 19, $sformatf("T1 reset=0 enable=1: RO dao (%0d canh/20ns)", edges));
            else begin
                check(edges == 0, $sformatf("T1 reset=%0b enable=%0b: RO dung (%0d canh)", r, e, edges));
                check(dut.ro_taps === 7'b1100011, $sformatf("T1 RO tat: tap = %b (nut NAND = 1)", dut.ro_taps));
                check(valid === 1'b0 && dut.wait_cnt === 0 && dut.rg.stateReg === 0,
                      $sformatf("T1 reset=%0b enable=%0b: TRNG giu xoa", r, e));
            end
        end
        // chu ky RO
        set_ctl(0, 1, 17);
        cycles(2);
        @(posedge dut.ro.ro_w[0]); t0 = $realtime;
        @(posedge dut.ro.ro_w[0]); t1 = $realtime;
        check((t1 - t0) > 1.099 && (t1 - t0) < 1.101, $sformatf("T1 chu ky RO = %0.4f ns (mong 1.1)", t1 - t0));

        // ---------------- T2 valid / chot / on dinh ---------------------------
        $display("--- T2 valid");
        sample(7, nc, s0);
        check(nc == 2048, $sformatf("T2 valid sau %0d chu ky (mong 2048)", nc));
        check(s0 === rg_prev, $sformatf("T2 rand_out = RG luc chot: %h / %h", s0, rg_prev));
        check(s0 !== 128'h0, "T2 mau khac 0");
        s1 = dut.rg.stateReg;
        cycles(500);
        check(valid === 1'b1 && rand_out === s0, "T2 valid + rand_out giu on dinh 500 chu ky");
        check(dut.rg.stateReg !== s1, "T2 RG van chay sau khi chot");

        // ---------------- T3 lay mau lai + thong ke ---------------------------
        $display("--- T3 lay mau lai + thong ke");
        // reset 1 chu ky trong khi enable = 1
        set_ctl(1, 1, 23);
        @(negedge clock);
        check(valid === 1'b0 && rand_out === 128'h0, "T3 reset khi enable=1: valid/rand_out xoa");
        set_ctl(0, 1, 23);
        nc = 0;
        while (!valid && nc < 3000) begin @(negedge clock); nc++; end
        check(nc == 2048, $sformatf("T3 sau reset: valid lai sau %0d chu ky", nc));
        // tat/bat enable
        set_ctl(0, 0, 29);
        @(negedge clock);
        check(valid === 1'b0, "T3 enable=0 -> valid=0");
        set_ctl(0, 1, 29);
        nc = 0;
        while (!valid && nc < 3000) begin @(negedge clock); nc++; end
        check(nc == 2048, $sformatf("T3 sau enable 0->1: valid lai sau %0d chu ky", nc));

        // 16 mau, pha nha enable lech nhau 50 ps x k (+7 ps) trong chu ky RO
        ones = 0; runs = 0; nmin = 128; nmax = 0;
        for (int k = 0; k < 16; k++) begin
            sample(7 + 50 * k, nc, smp[k]);
            check(nc == 2048, $sformatf("T3 mau %0d: valid sau %0d chu ky", k, nc));
            ones += popc(smp[k]);
            if (popc(smp[k]) < nmin) nmin = popc(smp[k]);
            if (popc(smp[k]) > nmax) nmax = popc(smp[k]);
        end
        for (int k = 0; k < 16; k++)
            for (int i = 0; i < 128; i++) begin
                if ((k == 0 && i == 0) || smp[k][i] !== prevb) runs++;
                prevb = smp[k][i];
            end
        hd_sum = 0; npair = 0;
        for (int a = 0; a < 16; a++)
            for (int b = a + 1; b < 16; b++) begin
                check(smp[a] !== smp[b], $sformatf("T3 mau %0d != mau %0d", a, b));
                hd_sum += popc(smp[a] ^ smp[b]);
                npair++;
            end
        $display("    thong ke 16 mau: bit 1 = %0d/2048, popcount %0d..%0d, runs = %0d, HD tb = %0d",
                 ones, nmin, nmax, runs, hd_sum / npair);
        check(ones >= 922 && ones <= 1126, $sformatf("T3 monobit: %0d/2048 bit 1 (0.45..0.55)", ones));
        check(nmin >= 40 && nmax <= 88, $sformatf("T3 popcount moi mau %0d..%0d trong [40,88]", nmin, nmax));
        check(runs >= 924 && runs <= 1124, $sformatf("T3 runs = %0d trong [924,1124]", runs));
        check(hd_sum / npair >= 48 && hd_sum / npair <= 80, $sformatf("T3 Hamming trung binh %0d", hd_sum / npair));
        // cung pha -> cung mau (mo hinh tat dinh)
        sample(7, nc, s1);
        check(s1 === s0, "T3 cung pha nha -> cung mau (RO hanh vi tat dinh - gioi han mo phong)");

        // ---------------- T4 fault inject: khong co nhieu RO -------------------
        $display("--- T4 tap RO = 0");
        force dut.rg.io_i_inject = 7'h00;
        sample(31, nc, s1);
        check(nc == 2048 && s1 === 128'h0, $sformatf("T4 khong tiem: RG giu 0, mau = %h", s1));
        release dut.rg.io_i_inject;
        sample(37, nc, s1);
        check(s1 !== 128'h0, "T4 nha tap: mau lai khac 0");

        set_ctl(1, 1, 41);
        cycles(2);
        $display("    scoreboard RG: %0d chu ky, %0d loi", sb_cyc, sb_err);
        check(sb_err == 0 && sb_cyc > 40000, $sformatf("scoreboard G128 %0d chu ky, %0d loi", sb_cyc, sb_err));

        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        $display("RESULT: %s", n_fail == 0 ? "PASS" : "FAIL");
        $finish;
    end

    initial begin
        #5_000_000;
        $display("[TB][FAIL] het gio");
        $display("RESULT: FAIL");
        $finish;
    end
endmodule
