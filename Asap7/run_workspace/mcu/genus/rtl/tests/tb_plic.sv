`timescale 1ns / 1ps
// =============================================================================
// tb_plic.sv - test chuc nang block-level cho PLIC (apb_plic)
//     interrupt/plic/plic.v, plic_core.v, plic_reg_bus.v
//     ./run_block_sim.sh plic          (COV=1 de lay code coverage)
//
// SoC hien dung CLIC, PLIC khong duoc noi - test o muc block. Ba DUT chung bus
// APB va nguon ngat, moi cai mot ALGORITHM (SEQUENTIAL / MATRIX / BINARY_TREE),
// so voi nhau va voi mo hinh tham chieu trong tb.
//
// Ban do (offset 22 bit): priority[i] 0x000+4i (3 bit, i=1..31), pending 0x1000,
// enable 0x2000, threshold 0x200000, claim/complete 0x200004.
//
//   T1 reset   T2 thanh ghi   T3 pending/claim   T4 gateway claim->complete
//   T5 phan xu ngau nhien (3 thuat toan + mo hinh) va goc
// =============================================================================
module tb_plic;
    localparam real T = 10.0;
    localparam N = 32;
    localparam [31:0] A_PEND = 32'h1000, A_IE = 32'h2000, A_THR = 32'h20_0000, A_CLM = 32'h20_0004;

    reg         clk = 0, rst_n = 0;
    reg  [31:0] paddr = 0, pwdata = 0;
    reg         psel = 0, penable = 0, pwrite = 0;
    reg  [N-1:0] src = 0;
    wire [31:0] prdata_s, prdata_m, prdata_t;
    wire        pready_s, pready_m, pready_t, pslverr_s, pslverr_m, pslverr_t;
    wire        irq_s, irq_m, irq_t;

    apb_plic #(.ALGORITHM("SEQUENTIAL")) dut_s (
        .clk_i(clk), .rst_ni(rst_n), .paddr(paddr), .psel(psel), .penable(penable), .pwrite(pwrite),
        .pwdata(pwdata), .pready(pready_s), .prdata(prdata_s), .pslverr(pslverr_s), .irq_src_i(src), .irq_o(irq_s));
    apb_plic #(.ALGORITHM("MATRIX")) dut_m (
        .clk_i(clk), .rst_ni(rst_n), .paddr(paddr), .psel(psel), .penable(penable), .pwrite(pwrite),
        .pwdata(pwdata), .pready(pready_m), .prdata(prdata_m), .pslverr(pslverr_m), .irq_src_i(src), .irq_o(irq_m));
    apb_plic #(.ALGORITHM("BINARY_TREE")) dut_t (
        .clk_i(clk), .rst_ni(rst_n), .paddr(paddr), .psel(psel), .penable(penable), .pwrite(pwrite),
        .pwdata(pwdata), .pready(pready_t), .prdata(prdata_t), .pslverr(pslverr_t), .irq_src_i(src), .irq_o(irq_t));

    always #(T / 2) clk = ~clk;

    integer n_pass = 0, n_fail = 0;
    task automatic check(input bit ok, input string what);
        if (ok) n_pass++;
        else begin
            n_fail++;
            $display("[TB][FAIL] t=%0t %s", $time, what);
        end
    endtask

    // ---- Mo hinh tham chieu --------------------------------------------------
    reg [2:0]   m_prio [0:N-1];
    reg [N-1:0] m_ie = 0, m_ip = 0, m_busy = 0;   // m_busy: da claim, chua complete
    reg [N-1:0] m_lvl = 0;                         // nguon dang giu muc 1
    reg [2:0]   m_thr = 0;

    function automatic [5:0] m_best();             // id thang; 0 = khong co
        reg [2:0] mp; m_best = 0; mp = 0;
        for (int j = N - 1; j > 0; j--)
            if (m_ip[j] && m_ie[j] && m_prio[j] >= mp) begin mp = m_prio[j]; m_best = j; end
    endfunction
    function automatic bit m_irq();
        reg [5:0] b; b = m_best();
        m_irq = (b != 0) && (m_prio[b] > m_thr);
    endfunction

    // ---- APB master ---------------------------------------------------------
    task automatic apb(input bit wr, input [31:0] addr, input [31:0] wd, output [31:0] rdv);
        @(posedge clk); #1;
        psel = 1; penable = 0; pwrite = wr; paddr = addr; pwdata = wd;
        @(posedge clk); #1;
        penable = 1;
        @(negedge clk);
        rdv = prdata_s;
        check(pready_s && pready_m && pready_t && !pslverr_s && !pslverr_m && !pslverr_t,
              $sformatf("pready=1 / pslverr=0 (0x%h)", addr));
        if (!wr) check(prdata_m === prdata_s && prdata_t === prdata_s,
              $sformatf("3 DUT doc 0x%h khac nhau: %h %h %h", addr, prdata_s, prdata_m, prdata_t));
        @(posedge clk); #1;
        psel = 0; penable = 0; pwrite = 0;
        paddr = $urandom; pwdata = $urandom;       // bus nghi: dia chi rac khong duoc tac dung
    endtask

    task automatic wr(input [31:0] addr, input [31:0] d);
        reg [31:0] x;
        apb(1, addr, d, x);
    endtask
    task automatic rd(input [31:0] addr, output [31:0] d);
        apb(0, addr, 0, d);
    endtask
    task automatic expect_rd(input [31:0] addr, input [31:0] e, input string what);
        reg [31:0] d;
        rd(addr, d);
        check(d === e, $sformatf("%s: doc 0x%h = %h, mong %h", what, addr, d, e));
    endtask

    task automatic cycles(input integer k);
        repeat (k) @(posedge clk);
        #1;
    endtask

    // Mo hinh: nguon muc dang giu va chua bi khoa -> pending
    task automatic settle();
        cycles(3);
        m_ip = m_ip | (m_lvl & ~m_busy);
        m_ip[0] = 0;
    endtask

    // So DUT voi mo hinh: pending, claim id, irq (ca 3 thuat toan)
    task automatic cmp_model(input string what);
        reg [31:0] d;
        settle();
        rd(A_PEND, d);
        check(d === m_ip, $sformatf("%s: pending %h, mong %h", what, d, m_ip));
        check(dut_s.claim_id === m_best() && dut_m.claim_id === m_best() && dut_t.claim_id === m_best(),
              $sformatf("%s: claim_id S/M/T = %0d/%0d/%0d, mong %0d", what,
                        dut_s.claim_id, dut_m.claim_id, dut_t.claim_id, m_best()));
        check(irq_s === m_irq() && irq_m === m_irq() && irq_t === m_irq(),
              $sformatf("%s: irq S/M/T = %b%b%b, mong %b", what, irq_s, irq_m, irq_t, m_irq()));
    endtask

    task automatic pulse(input [N-1:0] v);
        @(posedge clk); #1; src = src | v;
        @(posedge clk); #1; src = src & ~v;
        for (int j = 1; j < N; j++) if (v[j] && !m_busy[j]) m_ip[j] = 1;
    endtask

    task automatic do_claim(output [31:0] id);
        reg [5:0] e;
        settle();
        e = m_best();
        rd(A_CLM, id);
        check(id === e, $sformatf("claim = %0d, mong %0d", id, e));
        if (e != 0) begin m_ip[e] = 0; m_busy[e] = 1; end
    endtask

    task automatic do_complete(input [31:0] id);
        wr(A_CLM, id);
        if (id < N) m_busy[id] = 0;
    endtask

    task automatic set_prio(input integer j, input [2:0] p);
        wr(4 * j, p);
        if (j != 0) m_prio[j] = p;
    endtask

    // =========================================================================
    reg [31:0] d, id;
    reg [31:0] pat [0:3];
    initial begin
        pat[0] = 32'hFFFF_FFFF; pat[1] = 0; pat[2] = 32'hAAAA_AAAA; pat[3] = 32'h5555_5555;
        for (int j = 0; j < N; j++) m_prio[j] = 0;
        $display("=== tb_plic ===");
        cycles(3); rst_n = 1; cycles(2);

        // ---------------- T1 reset ------------------------------------------
        $display("--- T1 reset");
        for (int j = 0; j < N; j++) expect_rd(4 * j, 0, "T1 priority");
        expect_rd(A_PEND, 0, "T1 pending");
        expect_rd(A_IE, 0, "T1 enable");
        expect_rd(A_THR, 0, "T1 threshold");
        expect_rd(A_CLM, 0, "T1 claim rong");
        check(!irq_s && !irq_m && !irq_t, "T1 irq = 0");

        // ---------------- T2 thanh ghi --------------------------------------
        $display("--- T2 thanh ghi");
        for (int j = 0; j < N; j++) begin
            for (int p = 0; p < 4; p++) begin
                wr(4 * j, pat[p]);
                expect_rd(4 * j, j == 0 ? 0 : pat[p] & 7, $sformatf("T2 priority[%0d] mau %0d", j, p));
            end
            wr(4 * j, j); expect_rd(4 * j, j == 0 ? 0 : j & 7, $sformatf("T2 priority[%0d] = %0d", j, j));
            wr(4 * j, 0);
        end
        for (int p = 0; p < 4; p++) begin
            wr(A_IE, pat[p]);  expect_rd(A_IE, pat[p], "T2 enable");
            wr(A_THR, pat[p]); expect_rd(A_THR, pat[p] & 7, "T2 threshold");
        end
        for (int t = 0; t < 8; t++) begin wr(A_THR, t); expect_rd(A_THR, t, "T2 threshold 0..7"); end
        // bit dia chi cao bi bo qua (cua so 4 MB lap lai)
        wr(32'hFFC0_0000 | A_THR, 5); expect_rd(32'h5540_0000 | A_THR, 5, "T2 paddr[31:22] bo qua");
        wr(32'hAA80_0000 | A_THR, 4); expect_rd(32'hFFC0_0000 | A_THR, 4, "T2 paddr[31:22] bo qua (2)");
        wr(32'h0000_0006 | A_THR, 3); expect_rd(32'h0000_0001 | A_THR, 3, "T2 paddr[1:0] bo qua");
        // dia chi khong ton tai: doc 0, ghi khong tac dung, pslverr = 0
        wr(A_IE, 32'h1234_5678); wr(A_THR, 2);
        foreach (pat[p]) begin
            wr(32'h080, pat[p]); wr(32'h0FFC, pat[p]); wr(32'h1004, pat[p]); wr(32'h2004, pat[p]);
            wr(32'h20_0008, pat[p]); wr(32'h3F_FFFC, pat[p]); wr(A_PEND, pat[p]);
        end
        expect_rd(32'h080, 0, "T2 doc 0x080");
        expect_rd(32'h0FFC, 0, "T2 doc 0xFFC");
        expect_rd(32'h1004, 0, "T2 doc 0x1004");
        expect_rd(32'h2004, 0, "T2 doc 0x2004");
        expect_rd(32'h20_0008, 0, "T2 doc 0x200008");
        expect_rd(32'h3F_FFFC, 0, "T2 doc 0x3FFFFC");
        expect_rd(A_IE, 32'h1234_5678, "T2 enable khong doi");
        expect_rd(A_THR, 2, "T2 threshold khong doi");
        expect_rd(A_PEND, 0, "T2 pending khong ghi duoc");
        for (int j = 0; j < N; j++) expect_rd(4 * j, 0, "T2 priority khong doi");
        wr(A_IE, 0); wr(A_THR, 0);

        // ---------------- T3 pending / claim --------------------------------
        $display("--- T3 pending + claim");
        set_prio(5, 3); m_ie = 32'hFFFF_FFFE; wr(A_IE, m_ie);
        pulse(32'h1 << 5);
        cmp_model("T3 nguon xung 5");
        check(irq_s === 1, "T3 irq len");
        do_claim(id); check(id === 5, "T3 claim = 5");
        cmp_model("T3 sau claim");
        do_complete(5);
        do_claim(id); check(id === 0, "T3 claim rong = 0");
        // nguon 0 khong ton tai
        pulse(32'h1);
        cmp_model("T3 nguon 0 bi bo qua");
        // tat ca nguon, prio = 0 (tru 5) -> pending
        set_prio(5, 0);
        pulse(32'hFFFF_FFFF);
        cmp_model("T3 moi nguon pending, prio 0");
        check(irq_s === 0, "T3 prio 0 -> khong irq");
        // claim het (prio bang nhau -> ID nho truoc)
        for (int j = 1; j < N; j++) begin
            do_claim(id); check(id === j, $sformatf("T3 claim thu tu ID: %0d", id));
            do_complete(id);
        end
        cmp_model("T3 sau khi claim het");

        // ---------------- T4 gateway claim -> complete ----------------------
        $display("--- T4 gateway (nguon muc giu trong ISR)");
        set_prio(9, 4); set_prio(12, 2);
        @(posedge clk); #1; src[9] = 1; m_lvl[9] = 1;
        cmp_model("T4 nguon 9 muc 1");
        do_claim(id); check(id === 9, "T4 claim 9");
        cycles(10);                                   // ISR dang chay, nguon van giu
        cmp_model("T4 trong ISR: 9 khong pending lai");
        check(irq_s === 0, "T4 trong ISR: khong ngat lap");
        // complete id sai / id 0 khong mo khoa
        do_complete(12); do_complete(0);
        cmp_model("T4 complete id khac -> van khoa");
        // ha nguon roi complete -> khong pending lai
        @(posedge clk); #1; src[9] = 0; m_lvl[9] = 0;
        do_complete(9);
        cmp_model("T4 ha nguon + complete -> sach");
        check(irq_s === 0, "T4 khong ngat thua sau complete");
        // lan 2: KHONG ha nguon -> complete xong pending lai
        @(posedge clk); #1; src[9] = 1; m_lvl[9] = 1;
        cmp_model("T4 lan 2");
        do_claim(id); check(id === 9, "T4 claim 9 lan 2");
        cmp_model("T4 lan 2 trong ISR");
        do_complete(9);
        cmp_model("T4 complete khi nguon con giu -> pending lai");
        check(irq_s === 1, "T4 ngat lai sau complete");
        do_claim(id);
        @(posedge clk); #1; src[9] = 0; m_lvl[9] = 0;
        do_complete(9);
        cmp_model("T4 ket thuc");
        // xung trong luc dang phuc vu: bi gateway chan
        pulse(32'h1 << 12);
        do_claim(id); check(id === 12, "T4 claim 12");
        pulse(32'h1 << 12);
        cmp_model("T4 xung moi khi 12 dang phuc vu bi chan");
        do_complete(12);
        cmp_model("T4 sau complete 12");

        // ---------------- T5 phan xu ngau nhien -----------------------------
        $display("--- T5 phan xu ngau nhien (3 thuat toan)");
        for (int it = 0; it < 200; it++) begin
            for (int j = 1; j < N; j++) if ($urandom_range(0, 3) == 0) set_prio(j, $urandom);
            m_ie = $urandom;
            if (it % 7 == 0) m_ie = 32'hFFFF_FFFF;
            wr(A_IE, m_ie);
            m_thr = $urandom_range(0, 7);
            if (it % 5 == 0) m_thr = 0;
            wr(A_THR, m_thr);
            pulse($urandom & $urandom);
            cmp_model($sformatf("T5 it %0d", it));
            for (int c = 0; c < 3; c++) begin
                do_claim(id);
                cmp_model($sformatf("T5 it %0d sau claim %0d", it, id));
                if (id != 0) do_complete(id);
            end
        end
        // don sach: enable het roi claim het
        m_ie = 32'hFFFF_FFFE; wr(A_IE, m_ie);
        settle();
        while (m_best() != 0) begin do_claim(id); do_complete(id); end
        for (int j = 1; j < N; j++) set_prio(j, 0);
        // goc: dung threshold, hoa uu tien, enable che
        set_prio(20, 6); set_prio(21, 6); set_prio(3, 5);
        pulse((32'h1 << 20) | (32'h1 << 21) | (32'h1 << 3));
        m_thr = 6; wr(A_THR, 6);
        cmp_model("T5 max_prio = threshold"); check(irq_s === 0, "T5 bang threshold -> khong irq");
        m_thr = 5; wr(A_THR, 5);
        cmp_model("T5 max_prio > threshold"); check(irq_s === 1, "T5 lon hon threshold -> irq");
        check(dut_s.claim_id === 20, "T5 hoa prio 6: ID 20 thang 21");
        m_ie[20] = 0; wr(A_IE, m_ie);
        cmp_model("T5 tat enable 20 -> 21"); check(dut_s.claim_id === 21, "T5 enable che 20");
        m_ie[21] = 0; wr(A_IE, m_ie);
        cmp_model("T5 chi con 3 (prio 5 = thr)"); check(irq_s === 0, "T5 3 khong qua threshold");
        m_thr = 0; wr(A_THR, 0);
        m_ie = 32'hFFFF_FFFE; wr(A_IE, m_ie);
        while (m_best() != 0) begin do_claim(id); do_complete(id); end
        cmp_model("T5 ket thuc");

        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        $display("RESULT: %s", n_fail == 0 ? "PASS" : "FAIL");
        $finish;
    end

    initial begin
        #50_000_000;
        $display("[TB][FAIL] het gio");
        $display("RESULT: FAIL");
        $finish;
    end
endmodule
