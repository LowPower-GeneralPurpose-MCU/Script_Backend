`timescale 1ns / 1ps
// =============================================================================
// tb_dma_v1.sv - test block-level cho DMA v1 (DMA GOC ma top_soc dang dung)
//     ./run_block_sim.sh dma_v1          (COV=1 de lay code coverage)
//
// DUT: axi_apb_dma (dma.v) -> dma_engine + 4 x dma_channel CU (dma_core.v)
//      -> axi4_master_rd / axi4_master_wr (dma_axi_master.v), primitive utils_dma.v
// Tham so giong het top_soc (dma.v co dinh: 4 kenh, FIFO 16, burst 64 B, TIMEOUT_W 12).
//
// Tu kiem tra:
//   * APB master theo nhip axi_to_apb_bridge (setup 1 chu ky, access toi pready).
//   * Slave AXI co bo nho (mang ket hop theo tu), tre ready/valid ngau nhien,
//     tuy chon dao thu tu R/B, vung tra loi SLVERR/DECERR, giu READY de gay timeout.
//   * Mo hinh tham chieu: tu (dia chi, LEN, bmax, incr) tinh chuoi burst AR/AW
//     mong doi (cat 4 KB, kep bmax) va anh bo nho dich -> so tung tu + tu canh.
//   * Kiem giao thuc: VALID giu toi READY va payload khong doi, AxSIZE=2,
//     AxBURST=INCR, WSTRB=F, WLAST dung beat, khong burst nao vuot 4 KB,
//     ID[3:2] = so kenh.
//
//   T1  reset            T2  doc/ghi thanh ghi     T3  truyen co ban
//   T4  bien LEN         T5  bmax                  T6  cau hinh sai (DECERR)
//   T7  bien 4 KB        T8  dia chi co dinh       T9  bao ve ghi khi chay
//   T10 ngoai vi         T11 4 kenh ngau nhien     T12 loi bus R/B
//   T13 timeout AR/AW/W  T14 soft reset            T15 INT_EN=0
//   T16 W1C trung done   T17 primitive utils_dma
// =============================================================================
module tb_dma_v1;
    localparam real T = 10.0;

    localparam [11:0] R_SRC = 12'h000, R_DST = 12'h004, R_LEN = 12'h008, R_CTRL = 12'h00C,
                      R_STAT = 12'h010, R_IEN = 12'h014, R_IST = 12'h018, R_GLB = 12'hF00;

    // Gioi han burst (byte) cua RTL = min(MAX_BURST, 16 beat AXI, FIFO_DEPTH/2 beat)
    // (FIFO_DEPTH/2: sua 2026-12-01 chong deadlock, xem vplan dma_v1 muc 31)
    localparam int CAP_LIM = 64;

    reg clk = 0, rst_n = 0;
    always #(T / 2) clk = ~clk;

    // ---------------- APB ----------------
    reg         psel = 0, penable = 0, pwrite = 0;
    reg  [13:0] paddr = 0;
    reg  [31:0] pwdata = 0;
    wire [31:0] prdata;
    wire        pslverr, pready;
    wire [3:0]  dma_irq;
    reg  [31:1] preq = 0;
    wire [31:1] pclr;

    // ---------------- AXI ----------------
    wire [31:0] araddr;  wire [3:0] arlen; wire [2:0] arsize; wire [1:0] arburst;
    wire [3:0]  arid;    wire arvalid;     reg arready_q = 0;
    reg  [31:0] rdata_q = 0; reg [3:0] rid_q = 0; reg [1:0] rresp_q = 0;
    reg         rlast_q = 0, rvalid_q = 0; wire rready;
    wire [31:0] awaddr;  wire [3:0] awlen; wire [2:0] awsize; wire [1:0] awburst;
    wire [3:0]  awid;    wire awvalid;     reg awready_q = 0;
    wire [31:0] wdata;   wire [3:0] wstrb; wire wlast, wvalid; reg wready_q = 0;
    reg  [3:0]  bid_q = 0; reg [1:0] bresp_q = 0; reg bvalid_q = 0; wire bready;

    axi_apb_dma dut (
        .clk_bus(clk), .rst_bus_n(rst_n),
        .s_apb_psel(psel), .s_apb_penable(penable), .s_apb_pwrite(pwrite), .s_apb_paddr(paddr),
        .s_apb_pwdata(pwdata), .s_apb_prdata(prdata), .s_apb_pslverr(pslverr), .s_apb_pready(pready),
        .dma_irq(dma_irq), .periph_dma_req(preq), .periph_dma_clr(pclr),
        .m_axi_araddr(araddr), .m_axi_arlen(arlen), .m_axi_arsize(arsize), .m_axi_arburst(arburst),
        .m_axi_arid(arid), .m_axi_arvalid(arvalid), .m_axi_arready(arready_q),
        .m_axi_rdata(rdata_q), .m_axi_rid(rid_q), .m_axi_rresp(rresp_q), .m_axi_rlast(rlast_q),
        .m_axi_rvalid(rvalid_q), .m_axi_rready(rready),
        .m_axi_awaddr(awaddr), .m_axi_awlen(awlen), .m_axi_awsize(awsize), .m_axi_awburst(awburst),
        .m_axi_awid(awid), .m_axi_awvalid(awvalid), .m_axi_awready(awready_q),
        .m_axi_wdata(wdata), .m_axi_wstrb(wstrb), .m_axi_wlast(wlast), .m_axi_wvalid(wvalid),
        .m_axi_wready(wready_q),
        .m_axi_bid(bid_q), .m_axi_bresp(bresp_q), .m_axi_bvalid(bvalid_q), .m_axi_bready(bready)
    );

    // ---------------- dem ket qua ----------------
    integer n_pass = 0, n_fail = 0;
    task automatic check(input bit ok, input string what);
        if (ok) n_pass++;
        else begin
            n_fail++;
            $display("[TB][FAIL] t=%0t %s", $time, what);
        end
    endtask

    // =========================================================================
    // Slave AXI + bo nho
    // =========================================================================
    typedef struct packed { bit [31:0] addr; bit [3:0] len; bit [3:0] id; } burst_t;
    typedef struct packed { bit [3:0] id; bit [1:0] resp; } bresp_t;

    logic [31:0] mem [bit [31:0]];          // key = dia chi tu (addr >> 2)
    burst_t arq[$], awq[$], ar_log[$], aw_log[$];
    bresp_t bq[$];
    burst_t rcur;
    bit     r_busy = 0;
    int     rbeat = 0, wbeat = 0;
    bit [1:0] wresp_acc = 0;

    // num: xac suat (%) ready/valid moi chu ky; hold: ep 0
    int ar_pct = 100, r_pct = 100, aw_pct = 100, w_pct = 100, b_pct = 100;
    bit ar_hold = 0, aw_hold = 0, w_hold = 0, r_hold = 0, b_hold = 0;
    int r_order = 0;                        // 0 dung thu tu, 1 dao giua kenh, 2 dao bat ky ID
    int b_order = 0;
    bit [31:0] rerr_lo = 32'hFFFF_FFFF, rerr_hi = 0; bit [1:0] rerr_code = 2'b10;
    bit [31:0] werr_lo = 32'hFFFF_FFFF, werr_hi = 0; bit [1:0] werr_code = 2'b10;
    bit chk_proto = 1;
    int n_wbeats = 0;

    function automatic [31:0] mrd(input [31:0] a);
        return mem.exists(a >> 2) ? mem[a >> 2] : (32'hC0DE_0000 ^ a);
    endfunction

    function automatic bit in_rng(input [31:0] a, input [31:0] lo, input [31:0] hi);
        return (a >= lo) && (a <= hi);
    endfunction

    // trang thai chu ky truoc de kiem on dinh
    reg        p_arv = 0, p_arr = 0, p_awv = 0, p_awr = 0, p_wv = 0, p_wr = 0;
    reg [31:0] p_araddr = 0, p_awaddr = 0, p_wdata = 0;
    reg [3:0]  p_arlen = 0, p_arid = 0, p_awlen = 0, p_awid = 0;
    reg        p_wlast = 0;

    task automatic slave_flush();
        arq.delete(); awq.delete(); bq.delete();
        r_busy = 0; rbeat = 0; wbeat = 0; wresp_acc = 0;
        rvalid_q <= 0; bvalid_q <= 0; rlast_q <= 0;
    endtask

    always @(posedge clk) begin : slave
        bit rv_n, bv_n, fnd;
        int idx, j;
        burst_t sb, sb2, sw;
        bit [31:0] a;
        if (!rst_n) begin
            slave_flush();
            arready_q <= 0; awready_q <= 0; wready_q <= 0;
        end else begin
            // ---- kiem on dinh VALID/payload ----
            if (chk_proto) begin
                if (p_arv && !p_arr)
                    if (arvalid && araddr == p_araddr && arlen == p_arlen && arid == p_arid) n_pass++; else check(0, "AXI: AR doi/ha truoc ARREADY");
                if (p_awv && !p_awr)
                    if (awvalid && awaddr == p_awaddr && awlen == p_awlen && awid == p_awid) n_pass++; else check(0, "AXI: AW doi/ha truoc AWREADY");
                if (p_wv && !p_wr)
                    if (wvalid && wdata == p_wdata && wlast == p_wlast) n_pass++; else check(0, "AXI: W doi/ha truoc WREADY");
            end
            // ---- AR ----
            if (arvalid && arready_q) begin
                if (arsize == 3'd2 && arburst == 2'b01 && araddr[1:0] == 2'b00) n_pass++; else check(0, $sformatf("AXI: AR size/burst/can sai addr=%h size=%0d burst=%0d", araddr, arsize, arburst));
                if (({20'h0, araddr[11:0]} + (arlen + 1) * 4) <= 4096) n_pass++; else check(0, $sformatf("AXI: AR vuot bien 4KB addr=%h len=%0d", araddr, arlen));
                arq.push_back('{araddr, arlen, arid});
                ar_log.push_back('{araddr, arlen, arid});
            end
            arready_q <= !ar_hold && ($urandom_range(99) < ar_pct);
            // ---- R ----
            rv_n = rvalid_q;
            if (rvalid_q && rready) begin
                rv_n = 0;
                if (rlast_q) r_busy = 0;
                else rbeat++;
            end
            if (!rv_n && !r_hold) begin
                if (!r_busy && arq.size() > 0) begin
                    idx = 0;
                    if (r_order != 0 && arq.size() > 1) begin
                        idx = $urandom_range(arq.size() - 1);
                        if (r_order == 1) begin     // giu thu tu trong cung kenh
                            sb = arq[idx]; fnd = 0;
                            for (j = 0; j < arq.size(); j++) begin
                                sb2 = arq[j];
                                if (!fnd && sb2.id[3:2] == sb.id[3:2]) begin idx = j; fnd = 1; end
                            end
                        end
                    end
                    rcur = arq[idx]; arq.delete(idx);
                    r_busy = 1; rbeat = 0;
                end
                if (r_busy && ($urandom_range(99) < r_pct)) begin
                    a = rcur.addr + 4 * rbeat;
                    rv_n = 1;
                    rdata_q <= mrd(a);
                    rid_q   <= rcur.id;
                    rlast_q <= (rbeat == rcur.len);
                    rresp_q <= in_rng(a, rerr_lo, rerr_hi) ? rerr_code : 2'b00;
                end
            end
            rvalid_q <= rv_n;
            // ---- AW ----
            if (awvalid && awready_q) begin
                if (awsize == 3'd2 && awburst == 2'b01 && awaddr[1:0] == 2'b00) n_pass++; else check(0, $sformatf("AXI: AW size/burst/can sai addr=%h", awaddr));
                if (({20'h0, awaddr[11:0]} + (awlen + 1) * 4) <= 4096) n_pass++; else check(0, $sformatf("AXI: AW vuot bien 4KB addr=%h len=%0d", awaddr, awlen));
                awq.push_back('{awaddr, awlen, awid});
                aw_log.push_back('{awaddr, awlen, awid});
            end
            awready_q <= !aw_hold && ($urandom_range(99) < aw_pct);
            // ---- W ----
            if (wvalid && wready_q) begin
                if (awq.size() == 0) if (0) n_pass++; else check(0, "AXI: W truoc AW");
                else begin
                    sw = awq[0];
                    a = sw.addr + 4 * wbeat;
                    if (wstrb == 4'hF) n_pass++; else check(0, "AXI: WSTRB != F");
                    if (wlast == (wbeat == sw.len)) n_pass++; else check(0, $sformatf("AXI: WLAST sai beat %0d/len %0d addr %h", wbeat, sw.len, sw.addr));
                    if (in_rng(a, werr_lo, werr_hi)) wresp_acc = werr_code;
                    else mem[a >> 2] = wdata;
                    n_wbeats++;
                    if (wbeat == sw.len) begin
                        bq.push_back('{sw.id, wresp_acc});
                        void'(awq.pop_front());
                        wbeat = 0; wresp_acc = 0;
                    end else wbeat++;
                end
            end
            wready_q <= !w_hold && ($urandom_range(99) < w_pct);
            // ---- B ----
            bv_n = bvalid_q;
            if (bvalid_q && bready) bv_n = 0;
            if (!bv_n && !b_hold && bq.size() > 0 && ($urandom_range(99) < b_pct)) begin
                idx = (b_order != 0 && bq.size() > 1) ? $urandom_range(bq.size() - 1) : 0;
                bid_q   <= bq[idx].id;
                bresp_q <= bq[idx].resp;
                bq.delete(idx);
                bv_n = 1;
            end
            bvalid_q <= bv_n;
        end
        p_arv = arvalid; p_arr = arready_q; p_araddr = araddr; p_arlen = arlen; p_arid = arid;
        p_awv = awvalid; p_awr = awready_q; p_awaddr = awaddr; p_awlen = awlen; p_awid = awid;
        p_wv = wvalid;   p_wr = wready_q;   p_wdata = wdata;   p_wlast = wlast;
    end

    // dem xung periph_clr theo bit
    int pclr_cnt [1:31];
    always @(posedge clk) if (rst_n)
        for (int k = 1; k < 32; k++) if (pclr[k]) pclr_cnt[k]++;

    // =========================================================================
    // APB master
    // =========================================================================
    task automatic apb(input bit wr, input [13:0] addr, input [31:0] wd, output [31:0] rdat);
        @(posedge clk); #1;
        psel = 1; penable = 0; pwrite = wr; paddr = addr; pwdata = wd;
        @(posedge clk); #1;
        penable = 1;
        do @(negedge clk); while (!pready);
        rdat = prdata;
        check(pslverr === 1'b0, $sformatf("APB pslverr=1 addr %h", addr));
        @(posedge clk); #1;
        psel = 0; penable = 0; pwrite = 0;
    endtask

    task automatic wr(input int ch, input [11:0] off, input [31:0] d);
        reg [31:0] dummy;
        apb(1, {ch[1:0], off}, d, dummy);
    endtask

    task automatic rd(input int ch, input [11:0] off, output [31:0] d);
        apb(0, {ch[1:0], off}, 32'h0, d);
    endtask

    task automatic expect_rd(input int ch, input [11:0] off, input [31:0] exp, input string what);
        reg [31:0] d;
        rd(ch, off, d);
        check(d === exp, $sformatf("%s: ch%0d doc 0x%03h = 0x%08h, mong 0x%08h", what, ch, off, d, exp));
    endtask

    task automatic cycles(input int k);
        repeat (k) @(posedge clk);
    endtask

    function automatic [31:0] ctrl_w(input bit st, input int bmax, input bit si, input bit di, input int pnum);
        return {17'h0, pnum[4:0], di, si, bmax[6:0], st};
    endfunction

    task automatic soft_reset();
        chk_proto = 0;
        wr(0, R_GLB, 32'h1);
        @(negedge clk);
        slave_flush();
        cycles(2);
        chk_proto = 1;
    endtask

    // Cho irq[ch]; ok = 1 neu co trong lim chu ky
    task automatic wait_irq(input int ch, input int lim, output bit ok);
        ok = 0;
        for (int i = 0; i < lim; i++) begin
            @(negedge clk);
            if (dma_irq[ch]) begin ok = 1; break; end
        end
    endtask

    // Cho STATUS.active = 0 (poll APB)
    task automatic wait_idle(input int ch, input int lim, output bit ok);
        reg [31:0] st;
        ok = 0;
        for (int i = 0; i < lim; i += 10) begin
            rd(ch, R_STAT, st);
            if (!st[0]) begin ok = 1; break; end
            cycles(4);
        end
    endtask

    // =========================================================================
    // Mo hinh tham chieu
    // =========================================================================
    function automatic int cap_of(input int bmax);
        int bm;
        bm = (bmax == 0) ? CAP_LIM : bmax;
        if (bm > CAP_LIM) bm = CAP_LIM;
        return bm & ~3;
    endfunction

    typedef burst_t bq_t[$];
    function automatic bq_t model(input [31:0] a0, input int len, input int cap, input bit incr);
        bq_t q;
        int rem, room, b;
        bit [31:0] a;
        rem = len; a = a0;
        if (cap <= 0 || (len % 4) != 0) return q;   // cau hinh sai: khong burst
        while (rem > 0) begin
            room = 4096 - (a & 32'hFFF);
            b = rem;
            if (cap < b) b = cap;
            if (room < b) b = room;
            q.push_back('{a, 4'(b / 4 - 1), 4'h0});
            rem -= b;
            if (incr) a += b;
        end
        return q;
    endfunction

    localparam [31:0] SENT = 32'h5E57_0000;

    // Mot lan truyen: ky vong (anh dich, chuoi burst) tinh truoc khi start
    class job_t;
        int ch; bit [31:0] src, dst; int len, bmax; bit si, di;
        logic [31:0] img [bit [31:0]];
        burst_t rq[$], wq[$];
    endclass

    task automatic prep(input job_t jb);
        logic [31:0] stream[$];
        int p;
        for (int i = 0; i < jb.len / 4; i++) mem[(jb.src >> 2) + i] = $urandom;
        for (int i = -1; i <= jb.len / 4; i++) mem[(jb.dst >> 2) + i] = SENT ^ i;
        jb.rq = model(jb.src, jb.len, cap_of(jb.bmax), jb.si);
        jb.wq = model(jb.dst, jb.len, cap_of(jb.bmax), jb.di);
        foreach (jb.rq[i]) for (int k = 0; k <= jb.rq[i].len; k++) stream.push_back(mrd(jb.rq[i].addr + 4 * k));
        jb.img.delete(); p = 0;
        foreach (jb.wq[i]) for (int k = 0; k <= jb.wq[i].len; k++) jb.img[(jb.wq[i].addr >> 2) + k] = stream[p++];
    endtask

    task automatic launch(input job_t jb);
        wr(jb.ch, R_SRC, jb.src); wr(jb.ch, R_DST, jb.dst); wr(jb.ch, R_LEN, jb.len);
        wr(jb.ch, R_CTRL, ctrl_w(1, jb.bmax, jb.si, jb.di, 0));
    endtask

    // So du lieu + chuoi burst cua kenh
    task automatic verify(input job_t jb, input string tag);
        int bad = 0, k, chn;
        burst_t ql[$];
        burst_t bt, be;
        bit [31:0] key;
        for (int i = -1; i <= jb.len / 4; i++) begin
            key = (jb.dst >> 2) + i;
            if (jb.img.exists(key)) begin
                if (mem[key] !== jb.img[key]) begin
                    if (bad < 4) $display("    %s: tu %h = %h, mong %h", tag, key << 2, mem[key], jb.img[key]);
                    bad++;
                end
            end else if (mem[key] !== (SENT ^ i)) begin
                if (bad < 4) $display("    %s: tu canh %h bi ghi de (%h)", tag, key << 2, mem[key]);
                bad++;
            end
        end
        check(bad == 0, $sformatf("%s: ch%0d du lieu sai %0d tu (src %h dst %h len %0d bmax %0d si %0d di %0d)",
                                  tag, jb.ch, bad, jb.src, jb.dst, jb.len, jb.bmax, jb.si, jb.di));
        chn = jb.ch;
        ql.delete();
        for (int i = 0; i < ar_log.size(); i++) begin
            bt = ar_log[i];
            if (bt.id[3:2] == chn[1:0]) ql.push_back(bt);
        end
        k = (ql.size() == jb.rq.size());
        for (int i = 0; k && i < ql.size(); i++) begin
            bt = ql[i]; be = jb.rq[i];
            if (bt.addr != be.addr || bt.len != be.len) k = 0;
        end
        check(k, $sformatf("%s: ch%0d chuoi AR khac mo hinh (%0d / %0d burst)", tag, jb.ch, ql.size(), jb.rq.size()));
        ql.delete();
        for (int i = 0; i < aw_log.size(); i++) begin
            bt = aw_log[i];
            if (bt.id[3:2] == chn[1:0]) ql.push_back(bt);
        end
        k = (ql.size() == jb.wq.size());
        for (int i = 0; k && i < ql.size(); i++) begin
            bt = ql[i]; be = jb.wq[i];
            if (bt.addr != be.addr || bt.len != be.len) k = 0;
        end
        check(k, $sformatf("%s: ch%0d chuoi AW khac mo hinh (%0d / %0d burst)", tag, jb.ch, ql.size(), jb.wq.size()));
    endtask

    // Truyen tron goi tren mot kenh, ky vong loi exp_err
    task automatic xfer(input int ch, input [31:0] src, input [31:0] dst, input int len, input int bmax,
                        input bit si, input bit di, input [1:0] exp_err, input string tag,
                        input int lim = 60000);
        job_t jb = new;
        bit ok;
        reg [31:0] st;
        jb.ch = ch; jb.src = src; jb.dst = dst; jb.len = len; jb.bmax = bmax; jb.si = si; jb.di = di;
        prep(jb);
        ar_log.delete(); aw_log.delete();
        launch(jb);
        wait_irq(ch, lim, ok);
        check(ok, $sformatf("%s: ch%0d TREO - khong co irq sau %0d chu ky", tag, ch, lim));
        if (!ok) begin
            soft_reset();
            return;
        end
        rd(ch, R_STAT, st);
        check(st == {28'h0, exp_err, 2'b10},
              $sformatf("%s: ch%0d STATUS = %h, mong err=%0d done=1 active=0", tag, ch, st, exp_err));
        expect_rd(ch, R_IST, (exp_err != 0) ? 32'h3 : 32'h1, {tag, " INT_STAT"});
        check(dma_irq == (4'b1 << ch), $sformatf("%s: irq = %b", tag, dma_irq));
        if (exp_err == 0) verify(jb, tag);
        wr(ch, R_IST, 32'h3);
        check(dma_irq[ch] == 1'b0, $sformatf("%s: irq khong xoa sau W1C", tag));
    endtask

    task automatic slave_speed(input int pct_ar, input int pct_r, input int pct_aw, input int pct_w, input int pct_b);
        ar_pct = pct_ar; r_pct = pct_r; aw_pct = pct_aw; w_pct = pct_w; b_pct = pct_b;
    endtask

    // =========================================================================
    // Primitive utils_dma.v (khong dung trong dma_engine nhung nam trong file DUT)
    // =========================================================================
    reg  [7:0]  sr_din = 0;
    wire [7:0]  sr1_q, sr3_q;
    shift_reg #(.DATA_W(8), .DELAY(1)) u_sr1 (.clk(clk), .rst_n(rst_n), .din(sr_din), .dout(sr1_q));
    shift_reg #(.DATA_W(8), .DELAY(3)) u_sr3 (.clk(clk), .rst_n(rst_n), .din(sr_din), .dout(sr3_q));

    reg  to_v = 0, to_ack = 0;
    wire to_q0, to_q1;
    timeout_cnt #(.CNT_W(3), .AUTO_HOLD(0)) u_to0 (.clk(clk), .rst_n(rst_n), .valid(to_v), .ack(to_ack), .timeout(to_q0));
    timeout_cnt #(.CNT_W(3), .AUTO_HOLD(1)) u_to1 (.clk(clk), .rst_n(rst_n), .valid(to_v), .ack(to_ack), .timeout(to_q1));

    reg  [31:0] om_din = 0;
    reg  [3:0]  om_sel = 0;
    wire [7:0]  om_q;
    onehot_mux #(.DATA_W(8), .N(4)) u_om (.din(om_din), .sel(om_sel), .dout(om_q));

    reg  [3:0] rr_req = 0;
    wire [3:0] rr_gnt;
    rr_arbiter #(.N(4)) u_rr4 (.clk(clk), .rst_n(rst_n), .req(rr_req), .grant(rr_gnt));
    reg  [2:0] rr3_req = 0;
    wire [2:0] rr3_gnt;
    rr_arbiter #(.N(3)) u_rr3 (.clk(clk), .rst_n(rst_n), .req(rr3_req), .grant(rr3_gnt));

    // =========================================================================
    initial begin
        #(80_000_000);
        $display("[TB][FAIL] watchdog toan cuc het gio");
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail + 1);
        $display("RESULT: FAIL");
        $finish;
    end

    reg [31:0] d, d2;
    bit ok;
    int hits, nar;
    job_t jobs [4];

    initial begin
        $display("=== tb_dma_v1 ===");
        for (int c = 0; c < 4; c++) jobs[c] = new;
        cycles(3);
        rst_n = 1;
        cycles(2);

        // ---------------- T1 reset ------------------------------------------
        $display("--- T1 reset");
        for (int c = 0; c < 4; c++) begin
            expect_rd(c, R_SRC,  32'h0,   "T1 SRC");
            expect_rd(c, R_DST,  32'h0,   "T1 DST");
            expect_rd(c, R_LEN,  32'h0,   "T1 LEN");
            expect_rd(c, R_CTRL, 32'h380, "T1 CTRL");
            expect_rd(c, R_STAT, 32'h0,   "T1 STATUS");
            expect_rd(c, R_IEN,  32'h1,   "T1 INT_EN");
            expect_rd(c, R_IST,  32'h0,   "T1 INT_STAT");
        end
        check(dma_irq === 4'h0 && pclr === 31'h0, "T1 irq/periph_clr sau reset");
        check(arvalid === 0 && awvalid === 0 && wvalid === 0 && rready === 1'b0, "T1 AXI valid sau reset");
        check(bready === 1 && arburst === 2'b01 && awburst === 2'b01 && wstrb === 4'hF, "T1 BREADY/AxBURST/WSTRB");

        // ---------------- T2 doc/ghi ----------------------------------------
        $display("--- T2 doc/ghi thanh ghi");
        begin
            reg [31:0] pat [4];
            pat[0] = 32'hFFFF_FFFF; pat[1] = 32'h0; pat[2] = 32'hAAAA_AAAA; pat[3] = 32'h5555_5555;
            for (int i = 0; i < 4; i++)
                for (int c = 0; c < 4; c++) begin
                    wr(c, R_SRC, pat[i] ^ c);  expect_rd(c, R_SRC, pat[i] ^ c, "T2 SRC");
                    wr(c, R_DST, ~pat[i] ^ c); expect_rd(c, R_DST, ~pat[i] ^ c, "T2 DST");
                    wr(c, R_LEN, pat[i]);      expect_rd(c, R_LEN, pat[i] & 32'hFFFF, "T2 LEN");
                    wr(c, R_CTRL, pat[i] & ~32'h1);
                    expect_rd(c, R_CTRL, pat[i] & 32'h7FFE, "T2 CTRL");
                    wr(c, R_IEN, pat[i]);      expect_rd(c, R_IEN, pat[i] & 32'h1, "T2 INT_EN");
                    expect_rd(c, R_STAT, 32'h0, "T2 STATUS RO");
                end
            // kenh doc lap: ch0 khong doi khi ghi ch3
            wr(0, R_SRC, 32'h1234_5678); wr(3, R_SRC, 32'h9ABC_DEF0);
            expect_rd(0, R_SRC, 32'h1234_5678, "T2 ch doc lap");
            // offset khong ton tai, global
            expect_rd(0, 12'h01C, 32'h0, "T2 offset 0x1C");
            expect_rd(1, 12'h0FC, 32'h0, "T2 offset 0xFC");
            expect_rd(0, R_GLB, 32'h0, "T2 global doc = 0");
            wr(2, 12'h01C, 32'hFFFF_FFFF);
            wr(0, R_GLB, 32'h0);                       // bit0 = 0: khong soft reset
            expect_rd(0, R_SRC, 32'h1234_5678, "T2 ghi global bit0=0 khong reset");
            // alias: reg_off = paddr[7:0]
            wr(1, 12'h104, 32'hCAFE_0104);
            expect_rd(1, R_DST, 32'hCAFE_0104, "T2 alias 0x104 -> DST");
            // INT_STAT ghi khi = 0 -> van 0
            wr(0, R_IST, 32'h3); expect_rd(0, R_IST, 32'h0, "T2 INT_STAT W1C rong");
            for (int c = 0; c < 4; c++) begin
                wr(c, R_IEN, 1);
                wr(c, R_CTRL, ctrl_w(0, 64, 1, 1, 0));
            end
        end

        // ---------------- T3 truyen co ban ----------------------------------
        $display("--- T3 truyen co ban");
        xfer(0, 32'h1000_0000, 32'h2000_0000, 64,  64, 1, 1, 0, "T3 64B");
        xfer(1, 32'h1000_1000, 32'h2000_1000, 256, 64, 1, 1, 0, "T3 256B");
        xfer(2, 32'h1000_2000, 32'h2000_2000, 512, 0,  1, 1, 0, "T3 512B bmax=0");
        xfer(3, 32'h1000_3000, 32'h2000_3000, 128, 16, 1, 1, 0, "T3 128B bmax=16");
        slave_speed(60, 50, 60, 50, 40);
        for (int c = 0; c < 4; c++)
            xfer(c, 32'h1100_0000 + c * 32'h1000, 32'h2100_0000 + c * 32'h1000, 320, 32, 1, 1, 0, "T3 cham");
        slave_speed(100, 100, 100, 100, 100);

        // ---------------- T4 LEN --------------------------------------------
        $display("--- T4 LEN");
        begin
            automatic int lens[] = '{4, 8, 12, 60, 64, 68, 132, 1020, 4096};
            foreach (lens[i]) xfer(i % 4, 32'h1200_0000, 32'h2200_0000, lens[i], 64, 1, 1, 0, $sformatf("T4 LEN=%0d", lens[i]));
            xfer(1, 32'h1210_0000, 32'h2210_0000, 32'hFFFC, 64, 1, 1, 0, "T4 LEN=0xFFFC", 400000);
            // LEN = 0: done ngay, khong giao dich
            ar_log.delete(); aw_log.delete();
            xfer(2, 32'h1220_0000, 32'h2220_0000, 0, 64, 1, 1, 0, "T4 LEN=0");
            check(ar_log.size() == 0 && aw_log.size() == 0, "T4 LEN=0 khong co AR/AW");
        end

        // ---------------- T5 bmax -------------------------------------------
        $display("--- T5 bmax");
        begin
            automatic int bm[] = '{0, 4, 5, 6, 7, 8, 12, 16, 20, 28, 32, 36, 60, 64, 65, 100, 127};
            foreach (bm[i]) xfer(i % 4, 32'h1300_0000 + i * 32'h400, 32'h2300_0000 + i * 32'h400, 200, bm[i], 1, 1, 0,
                                 $sformatf("T5 bmax=%0d", bm[i]));
        end

        // ---------------- T6 cau hinh sai -----------------------------------
        $display("--- T6 cau hinh sai -> DECERR");
        ar_log.delete(); aw_log.delete();
        xfer(0, 32'h1400_0001, 32'h2400_0000, 64, 64, 1, 1, 2, "T6 src le");
        xfer(1, 32'h1400_0000, 32'h2400_0002, 64, 64, 1, 1, 2, "T6 dst le");
        xfer(2, 32'h1400_0000, 32'h2400_0000, 63, 64, 1, 1, 2, "T6 len le");
        xfer(3, 32'h1400_0000, 32'h2400_0000, 64, 1,  1, 1, 2, "T6 bmax=1");
        xfer(0, 32'h1400_0000, 32'h2400_0000, 64, 2,  1, 1, 2, "T6 bmax=2");
        xfer(1, 32'h1400_0000, 32'h2400_0000, 64, 3,  1, 1, 2, "T6 bmax=3");
        xfer(2, 32'h1400_0003, 32'h2400_0003, 2,  3,  1, 1, 2, "T6 moi thu le");
        check(ar_log.size() == 0 && aw_log.size() == 0, "T6 khong co AR/AW khi cau hinh sai");
        // len = 0 + dia chi le: khong loi (cfg_bad chi khi len != 0)
        xfer(3, 32'h1400_0001, 32'h2400_0002, 0, 1, 1, 1, 0, "T6 len=0 dia chi le");
        // lan truyen sau loi cau hinh: err ve 0
        xfer(0, 32'h1400_0000, 32'h2400_0000, 64, 64, 1, 1, 0, "T6 sau loi");

        // ---------------- T7 bien 4KB ---------------------------------------
        $display("--- T7 bien 4 KB");
        xfer(0, 32'h1500_0FFC, 32'h2500_0000, 128, 64, 1, 1, 0, "T7 src 0xFFC");
        xfer(1, 32'h1500_1FF0, 32'h2500_1000, 256, 64, 1, 1, 0, "T7 src 0xFF0");
        xfer(2, 32'h1500_2000, 32'h2500_2FF0, 256, 64, 1, 1, 0, "T7 dst 0xFF0");
        xfer(3, 32'h1500_3FC4, 32'h2500_4FE8, 512, 64, 1, 1, 0, "T7 ca hai lech");
        xfer(0, 32'h1500_5FE0, 32'h2500_6FE0, 64,  64, 1, 1, 0, "T7 vua cham bien");
        xfer(1, 32'h1500_7F00, 32'h2500_8F80, 8192, 48, 1, 1, 0, "T7 8KB bmax=48", 200000);

        // ---------------- T8 dia chi co dinh --------------------------------
        $display("--- T8 src_incr / dst_incr = 0");
        xfer(0, 32'h1600_0000, 32'h2600_0000, 32, 4,  0, 1, 0, "T8 si=0 bmax=4");
        xfer(1, 32'h1600_1000, 32'h2600_1000, 32, 4,  1, 0, 0, "T8 di=0 bmax=4");
        xfer(2, 32'h1600_2000, 32'h2600_2000, 64, 16, 0, 1, 0, "T8 si=0 bmax=16");
        xfer(3, 32'h1600_3000, 32'h2600_3000, 64, 16, 1, 0, 0, "T8 di=0 bmax=16");
        xfer(0, 32'h1600_4FF8, 32'h2600_5000, 64, 64, 0, 1, 0, "T8 si=0 sat bien 4K");
        xfer(1, 32'h1600_6000, 32'h2600_7FF8, 64, 64, 1, 0, 0, "T8 di=0 sat bien 4K");

        // ---------------- T9 bao ve ghi khi chay ----------------------------
        $display("--- T9 ghi cau hinh khi kenh dang chay");
        begin
            job_t jb = new;
            jb.ch = 2; jb.src = 32'h1700_0000; jb.dst = 32'h2700_0000; jb.len = 512; jb.bmax = 32; jb.si = 1; jb.di = 1;
            prep(jb);
            ar_log.delete(); aw_log.delete();
            slave_speed(100, 5, 100, 100, 100);
            launch(jb);
            expect_rd(2, R_STAT, 32'h1, "T9 STATUS active");
            wr(2, R_SRC, 32'hDEAD_0000); wr(2, R_DST, 32'hDEAD_0004); wr(2, R_LEN, 32'h44);
            wr(2, R_CTRL, ctrl_w(1, 8, 0, 0, 3));
            expect_rd(2, R_SRC, jb.src, "T9 SRC khoa");
            expect_rd(2, R_DST, jb.dst, "T9 DST khoa");
            expect_rd(2, R_LEN, jb.len, "T9 LEN khoa");
            expect_rd(2, R_CTRL, ctrl_w(0, 32, 1, 1, 0), "T9 CTRL khoa");
            wr(2, R_IEN, 0); expect_rd(2, R_IEN, 0, "T9 INT_EN ghi duoc khi chay");
            wr(2, R_IEN, 1);
            slave_speed(100, 100, 100, 100, 100);
            wait_irq(2, 60000, ok);
            check(ok, "T9 hoan thanh");
            verify(jb, "T9");
            expect_rd(2, R_STAT, 32'h2, "T9 STATUS done");
            wr(2, R_IST, 3);
        end

        // ---------------- T10 ngoai vi --------------------------------------
        $display("--- T10 periph_req / periph_clr");
        begin
            job_t jb = new;
            automatic int pn[] = '{5, 1, 31, 17};
            foreach (pn[i]) begin
                jb.ch = i; jb.src = 32'h1800_0000 + i * 32'h1000; jb.dst = 32'h2800_0000 + i * 32'h1000;
                jb.len = 64; jb.bmax = 16; jb.si = 1; jb.di = 1;
                prep(jb);
                ar_log.delete(); aw_log.delete();
                for (int k = 1; k < 32; k++) pclr_cnt[k] = 0;
                preq = 0;
                wr(i, R_SRC, jb.src); wr(i, R_DST, jb.dst); wr(i, R_LEN, jb.len);
                wr(i, R_CTRL, ctrl_w(1, jb.bmax, 1, 1, pn[i]));
                cycles(40);
                check(ar_log.size() == 0, $sformatf("T10 pnum=%0d: khong AR khi req=0", pn[i]));
                preq = ~(31'h1 << (pn[i] - 1));          // moi req khac bat, req minh tat
                cycles(20);
                check(ar_log.size() == 0, $sformatf("T10 pnum=%0d: req khac khong kich", pn[i]));
                preq = 31'h1 << (pn[i] - 1);
                wait_irq(i, 5000, ok);
                check(ok, $sformatf("T10 pnum=%0d hoan thanh", pn[i]));
                preq = 0;
                verify(jb, $sformatf("T10 pnum=%0d", pn[i]));
                hits = 0;
                for (int k = 1; k < 32; k++) if (k != pn[i]) hits += pclr_cnt[k];
                check(pclr_cnt[pn[i]] == jb.rq.size() && hits == 0,
                      $sformatf("T10 pnum=%0d: periph_clr %0d xung (mong %0d), bit khac %0d", pn[i], pclr_cnt[pn[i]], jb.rq.size(), hits));
                wr(i, R_IST, 3);
                wr(i, R_CTRL, ctrl_w(0, 64, 1, 1, 0));
            end
        end

        // ---------------- T11 4 kenh ngau nhien -----------------------------
        $display("--- T11 4 kenh dong thoi, ngau nhien");
        begin
            automatic int bms[] = '{0, 4, 8, 12, 16, 24, 32, 48, 60, 64, 100};
            automatic int pcts[] = '{100, 80, 50, 25};
            bit [3:0] got;
            int iter;
            for (iter = 0; iter < 40; iter++) begin
                slave_speed(pcts[$urandom_range(3)], pcts[$urandom_range(3)], pcts[$urandom_range(3)],
                            pcts[$urandom_range(3)], pcts[$urandom_range(3)]);
                r_order = $urandom_range(1); b_order = $urandom_range(1);
                ar_log.delete(); aw_log.delete();
                for (int c = 0; c < 4; c++) begin
                    jobs[c].ch   = c;
                    jobs[c].src  = 32'h1000_0000 + (iter % 4) * 32'h0100_0000 + c * 32'h10_0000 + 4 * $urandom_range(0, 3000);
                    jobs[c].dst  = 32'h3000_0000 + (iter % 4) * 32'h0100_0000 + c * 32'h10_0000 + 4 * $urandom_range(0, 3000);
                    jobs[c].len  = 4 * $urandom_range(1, (iter % 5 == 0) ? 1200 : 200);
                    jobs[c].bmax = bms[$urandom_range(bms.size() - 1)];
                    jobs[c].si   = ($urandom_range(9) != 0);
                    jobs[c].di   = ($urandom_range(9) != 0);
                    prep(jobs[c]);
                end
                for (int c = 0; c < 4; c++) launch(jobs[c]);
                got = 0;
                for (int i = 0; i < 400000 && got != 4'hF; i++) begin
                    @(negedge clk);
                    got = got | dma_irq;
                end
                check(got == 4'hF, $sformatf("T11 vong %0d: TREO, irq = %b", iter, got));
                if (got != 4'hF) begin soft_reset(); continue; end
                for (int c = 0; c < 4; c++) begin
                    expect_rd(c, R_STAT, 32'h2, $sformatf("T11 vong %0d STATUS", iter));
                    verify(jobs[c], $sformatf("T11 vong %0d", iter));
                    wr(c, R_IST, 3);
                end
            end
            r_order = 0; b_order = 0;
            slave_speed(100, 100, 100, 100, 100);
            // nhieu AR dang bay -> day FIFO lenh rd master (CMD_DEPTH=4); B cham -> day bid FIFO
            r_hold = 1; b_pct = 3;
            ar_log.delete(); aw_log.delete();
            for (int c = 0; c < 4; c++) begin
                jobs[c].ch = c; jobs[c].src = 32'h1F00_0000 + c * 32'h1000; jobs[c].dst = 32'h3F00_0000 + c * 32'h1000;
                jobs[c].len = 64; jobs[c].bmax = 4; jobs[c].si = 1; jobs[c].di = 1;
                prep(jobs[c]);
                launch(jobs[c]);
            end
            cycles(30);
            r_hold = 0;
            got = 0;
            for (int i = 0; i < 100000 && got != 4'hF; i++) begin @(negedge clk); got = got | dma_irq; end
            check(got == 4'hF, "T11 FIFO lenh day: hoan thanh");
            for (int c = 0; c < 4; c++) begin verify(jobs[c], "T11 FIFO lenh day"); wr(c, R_IST, 3); end
            b_pct = 100;
        end

        // ---------------- T12 loi bus ---------------------------------------
        $display("--- T12 loi bus RRESP / BRESP");
        // doc loi toan bo, 1 burst
        rerr_lo = 32'h1900_0000; rerr_hi = 32'h1900_00FF; rerr_code = 2'b10;
        xfer(0, 32'h1900_0000, 32'h2900_0000, 64, 64, 1, 1, 1, "T12 R SLVERR 1 burst");
        rerr_code = 2'b11;
        xfer(1, 32'h1900_0000, 32'h2900_0000, 32, 64, 1, 1, 2, "T12 R DECERR 1 burst");
        // doc loi burst dau cua 8 burst
        rerr_lo = 32'h1900_1000; rerr_hi = 32'h1900_1003; rerr_code = 2'b10;
        xfer(2, 32'h1900_1000, 32'h2900_1000, 256, 32, 1, 1, 1, "T12 R SLVERR burst dau / 8", 20000);
        // doc loi chi o beat giua (khong phai beat cuoi)
        rerr_lo = 32'h1900_2008; rerr_hi = 32'h1900_200B; rerr_code = 2'b11;
        xfer(3, 32'h1900_2000, 32'h2900_2000, 32, 64, 1, 1, 2, "T12 R DECERR beat giua", 20000);
        rerr_lo = 32'hFFFF_FFFF; rerr_hi = 0;
        // ghi loi
        werr_lo = 32'h2900_3000; werr_hi = 32'h2900_303F; werr_code = 2'b10;
        xfer(0, 32'h1900_3000, 32'h2900_3000, 256, 32, 1, 1, 1, "T12 W SLVERR burst dau", 20000);
        werr_lo = 32'h2900_40E0; werr_hi = 32'h2900_40FF; werr_code = 2'b11;
        xfer(1, 32'h1900_4000, 32'h2900_4000, 256, 32, 1, 1, 2, "T12 W DECERR burst cuoi", 20000);
        werr_lo = 32'hFFFF_FFFF; werr_hi = 0;
        // ca hai: R SLVERR roi W DECERR (gia tri cuoi thang)
        rerr_lo = 32'h1900_5000; rerr_hi = 32'h1900_501F; rerr_code = 2'b10;
        werr_lo = 32'h2900_50E0; werr_hi = 32'h2900_50FF; werr_code = 2'b11;
        xfer(2, 32'h1900_5000, 32'h2900_5000, 256, 32, 1, 1, 2, "T12 R+W loi", 20000);
        rerr_lo = 32'hFFFF_FFFF; rerr_hi = 0; werr_lo = 32'hFFFF_FFFF; werr_hi = 0;
        // W1C tung bit
        rerr_lo = 32'h1900_6000; rerr_hi = 32'h1900_6FFF; rerr_code = 2'b10;
        begin
            job_t jb = new;
            jb.ch = 3; jb.src = 32'h1900_6000; jb.dst = 32'h2900_6000; jb.len = 16; jb.bmax = 64; jb.si = 1; jb.di = 1;
            prep(jb); launch(jb);
            wait_irq(3, 5000, ok);
            expect_rd(3, R_IST, 3, "T12 INT_STAT=3");
            wr(3, R_IST, 2); expect_rd(3, R_IST, 1, "T12 W1C bit1");
            check(dma_irq[3] == 1, "T12 irq van 1 khi con bit0");
            wr(3, R_IST, 1); expect_rd(3, R_IST, 0, "T12 W1C bit0");
            check(dma_irq[3] == 0, "T12 irq = 0");
            expect_rd(3, R_STAT, 32'h4, "T12 STATUS err=1 done=0 sau W1C");
        end
        rerr_lo = 32'hFFFF_FFFF; rerr_hi = 0;
        for (int c = 0; c < 4; c++)
            xfer(c, 32'h1900_7000 + c * 32'h400, 32'h2900_7000 + c * 32'h400, 256, 64, 1, 1, 0, "T12 sau loi");

        // ---------------- T13 timeout ---------------------------------------
        $display("--- T13 timeout AR / AW / W");
        ar_hold = 1;
        xfer(1, 32'h1A00_0000, 32'h2A00_0000, 64, 64, 1, 1, 3, "T13 AR timeout", 6000);
        soft_reset(); ar_hold = 0;
        xfer(1, 32'h1A00_0000, 32'h2A00_0000, 64, 64, 1, 1, 0, "T13 sau AR timeout");
        aw_hold = 1;
        xfer(2, 32'h1A00_1000, 32'h2A00_1000, 64, 64, 1, 1, 3, "T13 AW timeout", 6000);
        soft_reset(); aw_hold = 0;
        xfer(2, 32'h1A00_1000, 32'h2A00_1000, 64, 64, 1, 1, 0, "T13 sau AW timeout");
        w_hold = 1;
        xfer(3, 32'h1A00_2000, 32'h2A00_2000, 64, 64, 1, 1, 3, "T13 W timeout", 6000);
        soft_reset(); w_hold = 0;
        xfer(3, 32'h1A00_2000, 32'h2A00_2000, 64, 64, 1, 1, 0, "T13 sau W timeout");
        // W timeout vi thieu du lieu (din_valid=0): RVALID cham hon 4095 chu ky giua burst
        // -> khong tao duoc vi AW chi phat khi FIFO du du lieu: ghi nhan trong vplan.

        // ---------------- T14 soft reset ------------------------------------
        $display("--- T14 soft reset");
        begin
            job_t jb = new;
            jb.ch = 0; jb.src = 32'h1B00_0000; jb.dst = 32'h2B00_0000; jb.len = 2048; jb.bmax = 64; jb.si = 1; jb.di = 1;
            prep(jb);
            slave_speed(100, 20, 100, 100, 100);
            launch(jb);
            // ch1 co INT_STAT = 1 truoc soft reset
            xfer(1, 32'h1B00_8000, 32'h2B00_8000, 16, 64, 1, 1, 0, "T14 ch1 truoc");
            jb.ch = 1; jb.src = 32'h1B00_9000; jb.dst = 32'h2B00_9000; jb.len = 16;
            prep(jb); launch(jb);
            wait_irq(1, 5000, ok);
            cycles(50);
            expect_rd(0, R_STAT, 32'h1, "T14 ch0 dang chay");
            soft_reset();
            slave_speed(100, 100, 100, 100, 100);
            expect_rd(0, R_STAT, 32'h0, "T14 ch0 STATUS sau soft reset");
            expect_rd(1, R_IST, 32'h0, "T14 ch1 INT_STAT xoa");
            check(dma_irq == 0, "T14 irq = 0");
            expect_rd(0, R_SRC, 32'h1B00_0000, "T14 SRC giu");
            expect_rd(0, R_LEN, 2048, "T14 LEN giu");
            expect_rd(1, R_SRC, 32'h1B00_9000, "T14 ch1 SRC giu");
            expect_rd(0, R_CTRL, ctrl_w(0, 64, 1, 1, 0), "T14 CTRL giu");
            xfer(0, 32'h1B00_0000, 32'h2B00_0000, 2048, 64, 1, 1, 0, "T14 sau soft reset");
        end

        // ---------------- T15 INT_EN = 0 ------------------------------------
        $display("--- T15 INT_EN = 0");
        begin
            job_t jb = new;
            jb.ch = 1; jb.src = 32'h1C00_0000; jb.dst = 32'h2C00_0000; jb.len = 128; jb.bmax = 64; jb.si = 1; jb.di = 1;
            wr(1, R_IEN, 0);
            prep(jb); ar_log.delete(); aw_log.delete();
            launch(jb);
            wait_idle(1, 5000, ok);
            check(ok, "T15 kenh xong (poll STATUS)");
            cycles(5);
            verify(jb, "T15");
            expect_rd(1, R_IST, 0, "T15 INT_STAT = 0");
            expect_rd(1, R_STAT, 0, "T15 STATUS done=0 (done chot tu INT_STAT)");
            check(dma_irq == 0, "T15 irq = 0");
            // loi khi INT_EN = 0
            rerr_lo = 32'h1C00_1000; rerr_hi = 32'h1C00_1FFF;
            jb.src = 32'h1C00_1000; prep(jb); launch(jb);
            wait_idle(1, 5000, ok);
            expect_rd(1, R_IST, 0, "T15 INT_STAT = 0 khi loi");
            expect_rd(1, R_STAT, 32'h4, "T15 STATUS err=1");
            rerr_lo = 32'hFFFF_FFFF; rerr_hi = 0;
            wr(1, R_IEN, 1);
        end

        // ---------------- T16 W1C trung chu ky done -------------------------
        $display("--- T16 W1C INT_STAT trung chu ky done");
        begin
            job_t jb = new;
            reg [31:0] ist;
            for (int off = 0; off < 6; off++) begin
                jb.ch = 2; jb.src = 32'h1D00_0000; jb.dst = 32'h2D00_0000; jb.len = 4; jb.bmax = 64; jb.si = 1; jb.di = 1;
                prep(jb);
                b_hold = 1;
                launch(jb);
                cycles(30);                                 // R/AW/W xong, B dang giu
                @(posedge clk); #1;
                b_hold = 0;
                repeat (off) @(posedge clk);
                wr(2, R_IST, 32'h2);                        // chi xoa bit err
                wait_idle(2, 200, ok);
                rd(2, R_IST, ist);
                check(ist[0] == 1'b1, $sformatf("T16 lech %0d: co done bi mat (INT_STAT=%0d)", off, ist));
                wr(2, R_IST, 3);
            end
        end

        // ---------------- T17 primitive utils_dma ---------------------------
        $display("--- T17 primitive utils_dma");
        begin
            reg [7:0] hist [0:7];
            for (int i = 0; i < 12; i++) begin
                @(negedge clk);
                sr_din = 8'h11 * i + 8'h0F;
                hist[i % 8] = sr_din;
                @(posedge clk); #1;
                check(sr1_q == hist[i % 8], "T17 shift_reg tre 1");
                if (i >= 2) check(sr3_q == hist[(i - 2) % 8], "T17 shift_reg tre 3");
            end
            sr_din = 8'hFF; cycles(4); sr_din = 8'h00; cycles(4);
            // timeout_cnt: CNT_W=3 -> 7 chu ky cho
            @(negedge clk); to_v = 1;
            hits = 0;
            for (int i = 0; i < 10; i++) begin @(negedge clk); if (to_q1 && hits == 0) hits = i + 1; end
            check(hits == 7, $sformatf("T17 timeout_cnt AUTO_HOLD=1 sau %0d chu ky (mong 7)", hits));
            check(to_q0 == 1 && to_q1 == 1, "T17 timeout giu khi valid");
            to_v = 0; @(negedge clk);
            check(to_q0 == 0 && to_q1 == 1, "T17 AUTO_HOLD=0 ha khi valid=0; AUTO_HOLD=1 giu");
            to_ack = 1; @(negedge clk); to_ack = 0;
            check(to_q0 == 0 && to_q1 == 0, "T17 ack xoa timeout");
            to_v = 1; cycles(3); to_ack = 1; @(negedge clk); to_ack = 0; to_v = 0;
            check(to_q1 == 0, "T17 ack truoc khi het gio");
            // onehot_mux
            om_din = 32'h8040_2010;
            for (int s = 0; s < 16; s++) begin
                om_sel = s; #1;
                d = 0;
                for (int k = 0; k < 4; k++) if (s[k]) d[7:0] = d[7:0] | om_din[k * 8 +: 8];
                check(om_q == d[7:0], $sformatf("T17 onehot_mux sel=%b", om_sel));
            end
            // rr_arbiter N=4: xoay vong
            @(negedge clk); rr_req = 4'hF;
            d = 0;
            for (int i = 0; i < 8; i++) begin @(negedge clk); d[i * 4 +: 4] = rr_gnt; end
            check(d == 32'h8421_8421 || d == 32'h1842_1842 || d == 32'h2184_2184 || d == 32'h4218_4218,
                  $sformatf("T17 rr_arbiter xoay vong %h", d));
            rr_req = 4'b0000; @(negedge clk); check(rr_gnt == 0, "T17 rr_arbiter khong req");
            // req duy nhat giu lien tuc phai duoc cap MOI chu ky (ke ca khi last_grant = 3)
            for (int r = 0; r < 4; r++) begin
                rr_req = 4'b1 << r;
                hits = 0;
                for (int i = 0; i < 4; i++) begin @(negedge clk); if (rr_gnt == rr_req) hits++; end
                check(hits == 4, $sformatf("T17 rr_arbiter req[%0d] mot minh: cap %0d/4", r, hits));
            end
            rr_req = 4'b1010;
            for (int i = 0; i < 4; i++) begin @(negedge clk); check(rr_gnt == 4'b1000 || rr_gnt == 4'b0010, "T17 rr 1010"); end
            rr_req = 0;
            // N=3
            rr3_req = 3'b111; d = 0;
            for (int i = 0; i < 6; i++) begin @(negedge clk); d[i * 4 +: 4] = rr3_gnt; end
            check(d[23:0] == 24'h421421 || d[23:0] == 24'h142142 || d[23:0] == 24'h214214, $sformatf("T17 rr_arbiter N=3 %h", d));
            for (int r = 0; r < 3; r++) begin
                rr3_req = 3'b1 << r; hits = 0;
                for (int i = 0; i < 3; i++) begin @(negedge clk); if (rr3_gnt == rr3_req) hits++; end
                check(hits >= 2, $sformatf("T17 rr_arbiter N=3 req[%0d] mot minh", r));
            end
            rr3_req = 0;
        end

        // ---------------- reset giua chung ----------------------------------
        $display("--- reset cung khi dang chay");
        begin
            job_t jb = new;
            jb.ch = 3; jb.src = 32'h1E00_0000; jb.dst = 32'h2E00_0000; jb.len = 1024; jb.bmax = 64; jb.si = 1; jb.di = 1;
            prep(jb); launch(jb);
            cycles(20);
            chk_proto = 0; rst_n = 0; cycles(2); rst_n = 1; cycles(2); chk_proto = 1;
            expect_rd(3, R_STAT, 0, "reset cung: STATUS");
            expect_rd(3, R_SRC, 0, "reset cung: SRC ve 0");
            expect_rd(3, R_CTRL, 32'h380, "reset cung: CTRL mac dinh");
            xfer(3, 32'h1E00_0000, 32'h2E00_0000, 1024, 64, 1, 1, 0, "sau reset cung");
        end

        cycles(10);
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        $display("RESULT: %s", (n_fail == 0) ? "PASS" : "FAIL");
        $finish;
    end
endmodule
