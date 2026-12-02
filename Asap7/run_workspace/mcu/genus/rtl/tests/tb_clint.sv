`timescale 1ns / 1ps
// =============================================================================
// tb_clint.sv - test chuc nang block-level cho CLINT (axi_clint)
//     interrupt/CLINT/clint.v (axi_clint), clint_reg_bus.v (clint_axi4_slave,
//     clint_regfile), clint_core.v (clint_irq_gen, clint_timer)
//     ./run_block_sim.sh clint          (COV=1 de lay code coverage)
//
// Cau hinh giong top_soc.v: NUM_HARTS=1, AXI_ADDR_WIDTH=32 (top_soc dua vao
// offset 16 bit), AXI_ID_WIDTH=7 (MST_ID_WIDTH 5 + clog2(4)), PIPELINE_IRQ=1.
// Offset: msip 0x0000, mtimecmp 0x4000/0x4004, mtime 0xBFF8/0xBFFC.
//
// Quy uoc: tb lai tin hieu o posedge+#1, xem ready/valid o negedge (gia tri
// DUT se lay mau o posedge ke tiep).
//
//   T1  reset            T2  msip        T3  mtimecmp     T4  mtime/snapshot
//   T5  mtip             T6  loi SLVERR  T7  burst        T8  ID
//   T9  AW buffer / W som / B tre        T10 ghi+doc dong thoi
//   T11 hai AR lien tiep (RID)           T12 FSM trang thai sai
// =============================================================================
module tb_clint;
    localparam real T  = 10.0;
    localparam      IW = 7;

    localparam [31:0] A_MSIP = 32'h0000, A_CMPL = 32'h4000, A_CMPH = 32'h4004,
                      A_MTL  = 32'hBFF8, A_MTH  = 32'hBFFC;
    localparam [1:0]  FIXED = 2'b00, INCR = 2'b01, WRAP = 2'b10;
    localparam [1:0]  OKAY = 2'b00, SLVERR = 2'b10;

    reg clk = 0, rst_n = 0, rtc_tick = 0;

    reg  [IW-1:0] awid = 0;   reg [31:0] awaddr = 0; reg [7:0] awlen = 0;
    reg  [2:0]    awsize = 2; reg [1:0] awburst = INCR; reg awlock = 0;
    reg  [3:0]    awcache = 0; reg [2:0] awprot = 0; reg [3:0] awqos = 0, awregion = 0;
    reg           awvalid = 0; wire awready;
    reg  [31:0]   wdata = 0;  reg [3:0] wstrb = 4'hF; reg wlast = 0, wvalid = 0; wire wready;
    wire [IW-1:0] bid; wire [1:0] bresp; wire bvalid; reg bready = 0;
    reg  [IW-1:0] arid = 0;   reg [31:0] araddr = 0; reg [7:0] arlen = 0;
    reg  [2:0]    arsize = 2; reg [1:0] arburst = INCR; reg arlock = 0;
    reg  [3:0]    arcache = 0; reg [2:0] arprot = 0; reg [3:0] arqos = 0, arregion = 0;
    reg           arvalid = 0; wire arready;
    wire [IW-1:0] rid; wire [31:0] rdata; wire [1:0] rresp; wire rlast, rvalid; reg rready = 0;
    wire [0:0]    msip_o, mtip_o;

    axi_clint #(.NUM_HARTS(1), .HART_IDX_W(1), .AXI_ADDR_WIDTH(32),
                .AXI_ID_WIDTH(IW), .PIPELINE_IRQ(1)) dut (
        .clk_i(clk), .rst_ni(rst_n), .rtc_tick_i(rtc_tick),
        .s_axi_awid(awid), .s_axi_awaddr(awaddr), .s_axi_awlen(awlen), .s_axi_awsize(awsize),
        .s_axi_awburst(awburst), .s_axi_awlock(awlock), .s_axi_awcache(awcache),
        .s_axi_awprot(awprot), .s_axi_awqos(awqos), .s_axi_awregion(awregion),
        .s_axi_awvalid(awvalid), .s_axi_awready(awready),
        .s_axi_wdata(wdata), .s_axi_wstrb(wstrb), .s_axi_wlast(wlast),
        .s_axi_wvalid(wvalid), .s_axi_wready(wready),
        .s_axi_bid(bid), .s_axi_bresp(bresp), .s_axi_bvalid(bvalid), .s_axi_bready(bready),
        .s_axi_arid(arid), .s_axi_araddr(araddr), .s_axi_arlen(arlen), .s_axi_arsize(arsize),
        .s_axi_arburst(arburst), .s_axi_arlock(arlock), .s_axi_arcache(arcache),
        .s_axi_arprot(arprot), .s_axi_arqos(arqos), .s_axi_arregion(arregion),
        .s_axi_arvalid(arvalid), .s_axi_arready(arready),
        .s_axi_rid(rid), .s_axi_rdata(rdata), .s_axi_rresp(rresp), .s_axi_rlast(rlast),
        .s_axi_rvalid(rvalid), .s_axi_rready(rready),
        .msip_o(msip_o), .mtip_o(mtip_o)
    );

    always #(T / 2) clk = ~clk;

    integer n_pass = 0, n_fail = 0;
    task automatic check(input bit ok, input string what);
        if (ok) n_pass++;
        else begin
            n_fail++;
            $display("[TB][FAIL] t=%0t %s", $time, what);
        end
    endtask

    // ---- Mo hinh ngo ra ngat (formal assertion, kiem moi chu ky) ------------
    // PIPELINE_IRQ=1: msip_o / mtip_o = thanh ghi cua (msip, mtime >= mtimecmp)
    reg     exp_msip = 0, exp_mtip = 0;
    integer irq_mism = 0;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin exp_msip <= 0; exp_mtip <= 0; end
        else begin
            exp_msip <= dut.msip_q[0];
            exp_mtip <= ({dut.mtime_hi, dut.mtime_lo} >= dut.mtimecmp_flat[63:0]);
        end
    always @(negedge clk)
        if (rst_n && (msip_o !== exp_msip || mtip_o !== exp_mtip)) begin
            irq_mism++;
            if (irq_mism < 5) $display("[TB][FAIL] t=%0t msip_o/mtip_o = %b/%b, mong %b/%b",
                                        $time, msip_o, mtip_o, exp_msip, exp_mtip);
        end

    // ---- Kiem on dinh kenh khi valid & !ready (AXI) ------------------------
    reg [IW+31+2+1:0] r_hold, b_hold;
    reg               r_wait = 0, b_wait = 0;
    integer           stab_err = 0;
    always @(posedge clk) begin
        if (r_wait && rvalid && {rid, rdata, rresp, rlast} !== r_hold) begin
            stab_err++;
            $display("[TB][FAIL] t=%0t R doi khi rvalid & !rready: %h -> %h", $time, r_hold, {rid, rdata, rresp, rlast});
        end
        if (b_wait && bvalid && {bid, 32'h0, bresp, 1'b0} !== b_hold) begin
            stab_err++;
            $display("[TB][FAIL] t=%0t B doi khi bvalid & !bready", $time);
        end
        r_wait = rvalid && !rready; r_hold = {rid, rdata, rresp, rlast};
        b_wait = bvalid && !bready; b_hold = {bid, 32'h0, bresp, 1'b0};
    end

    // ---- AXI master ---------------------------------------------------------
    // Moi task vao/ra o posedge+#1.
    task automatic cycles(input integer k);
        repeat (k) @(posedge clk);
        #1;
    endtask

    function automatic [IW-1:0] rnd_id();
        rnd_id = $urandom;
    endfunction

    task automatic aw_send(input [IW-1:0] id, input [31:0] addr, input [7:0] len,
                           input [2:0] sz, input [1:0] bst);
        awid = id; awaddr = addr; awlen = len; awsize = sz; awburst = bst;
        {awlock, awcache, awprot, awqos, awregion} = $urandom;   // tin hieu khong dung
        awvalid = 1;
        do @(negedge clk); while (!awready);
        @(posedge clk); #1;
        awvalid = 0;
    endtask

    task automatic w_beat(input [31:0] d, input [3:0] s, input bit lst);
        wdata = d; wstrb = s; wlast = lst; wvalid = 1;
        do @(negedge clk); while (!wready);
        @(posedge clk); #1;
        wvalid = 0; wlast = 0;
    endtask

    // dly < 0: bready = 1 truoc khi co bvalid; dly >= 0: cho dly chu ky sau bvalid
    task automatic b_recv(input integer dly, output [IW-1:0] id, output [1:0] rsp);
        if (dly < 0) bready = 1;
        do @(negedge clk); while (!bvalid);
        id = bid; rsp = bresp;
        repeat (dly) @(negedge clk);
        bready = 1;
        @(posedge clk); #1;
        bready = 0;
    endtask

    task automatic ar_send(input [IW-1:0] id, input [31:0] addr, input [7:0] len,
                           input [2:0] sz, input [1:0] bst);
        arid = id; araddr = addr; arlen = len; arsize = sz; arburst = bst;
        {arlock, arcache, arprot, arqos, arregion} = $urandom;
        arvalid = 1;
        do @(negedge clk); while (!arready);
        @(posedge clk); #1;
        arvalid = 0;
    endtask

    reg [31:0] wbuf [0:255];
    reg [3:0]  sbuf [0:255];
    reg [31:0] rbuf [0:255];
    reg [1:0]  rrsp [0:255];

    // Giao dich ghi day du: AW, (len+1) beat W, B
    task automatic axw(input [IW-1:0] id, input [31:0] addr, input [7:0] len, input [2:0] sz,
                       input [1:0] bst, input integer bdly, output [1:0] rsp);
        reg [IW-1:0] gid;
        aw_send(id, addr, len, sz, bst);
        for (int b = 0; b <= len; b++) w_beat(wbuf[b], sbuf[b], b == len);
        b_recv(bdly, gid, rsp);
        check(gid === id, $sformatf("BID = %h, mong %h", gid, id));
    endtask

    // Nhan len+1 beat R: mode 0 = rready luon 1, mode 1 = rready tre ngau nhien
    task automatic r_burst(input [IW-1:0] id, input [7:0] len, input integer mode);
        int b;
        b = 0;
        while (b <= len) begin
            rready = (mode == 0);
            do @(negedge clk); while (!rvalid);
            if (mode != 0) begin
                repeat ($urandom_range(0, 2)) @(negedge clk);
                rready = 1;
            end
            rbuf[b] = rdata; rrsp[b] = rresp;
            check(rlast === (b == len), $sformatf("RLAST beat %0d/%0d = %b", b, len, rlast));
            check(rid === id, $sformatf("RID = %h, mong %h", rid, id));
            @(posedge clk); #1;
            rready = 0;
            b++;
        end
    endtask

    task automatic axr(input [IW-1:0] id, input [31:0] addr, input [7:0] len, input [2:0] sz,
                       input [1:0] bst, input integer mode);
        ar_send(id, addr, len, sz, bst);
        r_burst(id, len, mode);
    endtask

    task automatic wr_rsp(input [31:0] addr, input [31:0] d, input [3:0] s, output [1:0] rsp);
        wbuf[0] = d; sbuf[0] = s;
        axw(rnd_id(), addr, 0, 3'd2, INCR, $urandom_range(0, 3) - 1, rsp);
    endtask

    task automatic wr(input [31:0] addr, input [31:0] d, input [3:0] s = 4'hF);
        reg [1:0] rsp;
        wr_rsp(addr, d, s, rsp);
        check(rsp === OKAY, $sformatf("ghi 0x%04h: BRESP = %0d", addr, rsp));
    endtask

    task automatic rd(input [31:0] addr, output [31:0] d);
        axr(rnd_id(), addr, 0, 3'd2, INCR, $urandom_range(0, 1));
        d = rbuf[0];
        check(rrsp[0] === OKAY, $sformatf("doc 0x%04h: RRESP = %0d", addr, rrsp[0]));
    endtask

    task automatic expect_rd(input [31:0] addr, input [31:0] e, input string what);
        reg [31:0] d;
        rd(addr, d);
        check(d === e, $sformatf("%s: doc 0x%04h = 0x%08h, mong 0x%08h", what, addr, d, e));
    endtask

    task automatic expect_wr_err(input [31:0] addr, input [7:0] len, input [2:0] sz,
                                 input [1:0] bst, input string what);
        reg [1:0] rsp;
        axw(rnd_id(), addr, len, sz, bst, $urandom_range(0, 2) - 1, rsp);
        check(rsp === SLVERR, $sformatf("%s: ghi 0x%08h BRESP = %0d, mong SLVERR", what, addr, rsp));
    endtask

    // Loi do regfile (ngoai ban do / hart) -> rdata = 0. Loi do AR (lech, size,
    // WRAP) chi bao SLVERR, rdata khong xac dinh (AXI cho phep) -> zero = 0.
    task automatic expect_rd_err(input [31:0] addr, input [2:0] sz, input [1:0] bst, input string what,
                                 input bit zero = 1);
        axr(rnd_id(), addr, 0, sz, bst, 1);
        check(rrsp[0] === SLVERR && (!zero || rbuf[0] === 32'h0),
              $sformatf("%s: doc 0x%08h RRESP = %0d rdata = %h, mong SLVERR / 0", what, addr, rrsp[0], rbuf[0]));
    endtask

    task automatic tick_n(input integer k);
        repeat (k) begin
            rtc_tick = 1; @(posedge clk); #1;
            rtc_tick = 0; @(posedge clk); #1;
        end
    endtask

    task automatic set_mtime(input [63:0] v);
        wr(A_MTL, v[31:0]); wr(A_MTH, v[63:32]);
    endtask

    task automatic get_mtime(output [63:0] v);
        reg [31:0] lo, hi;
        rd(A_MTL, lo); rd(A_MTH, hi);
        v = {hi, lo};
    endtask

    task automatic set_cmp(input [63:0] v);
        wr(A_CMPH, 32'hFFFF_FFFF); wr(A_CMPL, v[31:0]); wr(A_CMPH, v[63:32]);
    endtask

    // =========================================================================
    reg [31:0] pat [0:3];
    reg [31:0] d, e;
    reg [63:0] q;
    reg [1:0]  rsp;
    reg [IW-1:0] gid, ida, idb;
    integer    k;
    initial begin
        pat[0] = 32'hFFFF_FFFF; pat[1] = 32'h0000_0000;
        pat[2] = 32'hAAAA_AAAA; pat[3] = 32'h5555_5555;
        $display("=== tb_clint ===");
        cycles(3);
        rst_n = 1;
        cycles(2);

        // ---------------- T1 reset ------------------------------------------
        $display("--- T1 reset");
        check(awready === 1 && arready === 1 && wready === 0 && bvalid === 0 && rvalid === 0,
              "T1 kenh AXI nghi sau reset");
        check(msip_o === 0 && mtip_o === 0, "T1 msip_o / mtip_o = 0");
        expect_rd(A_MSIP, 0, "T1 msip");
        expect_rd(A_CMPL, 32'hFFFF_FFFF, "T1 mtimecmp lo");
        expect_rd(A_CMPH, 32'hFFFF_FFFF, "T1 mtimecmp hi");
        expect_rd(A_MTL, 0, "T1 mtime lo");
        expect_rd(A_MTH, 0, "T1 mtime hi");

        // ---------------- T2 msip -------------------------------------------
        $display("--- T2 msip");
        wr(A_MSIP, 1);           expect_rd(A_MSIP, 1, "T2 msip = 1");
        check(msip_o === 1, "T2 msip_o = 1");
        wr(A_MSIP, 0);           expect_rd(A_MSIP, 0, "T2 msip = 0");
        check(msip_o === 0, "T2 msip_o = 0");
        wr(A_MSIP, 32'hFFFF_FFFF); expect_rd(A_MSIP, 1, "T2 msip bit[31:1] bo qua");
        wr(A_MSIP, 32'hFFFF_FFFE); expect_rd(A_MSIP, 0, "T2 msip ghi FFFF_FFFE");
        wr(A_MSIP, 1, 4'hE);     expect_rd(A_MSIP, 0, "T2 msip wstrb[0]=0 khong ghi");
        wr(A_MSIP, 1, 4'h1);     expect_rd(A_MSIP, 1, "T2 msip wstrb[0]=1");
        wr(A_MSIP, 0);

        // ---------------- T3 mtimecmp ---------------------------------------
        $display("--- T3 mtimecmp");
        for (int p = 0; p < 4; p++) begin
            wr(A_CMPL, pat[p]); wr(A_CMPH, ~pat[p]);
            expect_rd(A_CMPL, pat[p], "T3 cmp lo mau");
            expect_rd(A_CMPH, ~pat[p], "T3 cmp hi mau");
        end
        for (int h = 0; h < 2; h++) begin
            wr(h ? A_CMPH : A_CMPL, 0);
            e = 0;
            for (int b = 0; b < 4; b++) begin
                wr(h ? A_CMPH : A_CMPL, 32'hFFFF_FFFF, 4'h1 << b);
                e = e | (32'hFF << (8 * b));
                expect_rd(h ? A_CMPH : A_CMPL, e, $sformatf("T3 cmp %s wstrb byte %0d", h ? "hi" : "lo", b));
            end
        end
        set_cmp(64'hFFFF_FFFF_FFFF_FFFF);

        // ---------------- T4 mtime ------------------------------------------
        $display("--- T4 mtime + snapshot");
        for (int p = 0; p < 4; p++) begin
            set_mtime({pat[p], ~pat[p]});
            get_mtime(q);
            check(q === {pat[p], ~pat[p]}, $sformatf("T4 mtime mau %0d = %h", p, q));
        end
        for (int h = 0; h < 2; h++) begin
            set_mtime(0);
            e = 0;
            for (int b = 0; b < 4; b++) begin
                wr(h ? A_MTH : A_MTL, 32'hFFFF_FFFF, 4'h1 << b);
                e = e | (32'hFF << (8 * b));
                get_mtime(q);
                check((h ? q[63:32] : q[31:0]) === e && (h ? q[31:0] : q[63:32]) === 0,
                      $sformatf("T4 mtime %s wstrb byte %0d: %h", h ? "hi" : "lo", b, q));
            end
        end
        // tang theo tick
        set_mtime(64'h0);
        tick_n(5);
        get_mtime(q); check(q === 64'd5, $sformatf("T4 5 tick -> mtime = %h", q));
        cycles(30);
        get_mtime(q); check(q === 64'd5, $sformatf("T4 khong tick -> mtime giu = %h", q));
        // nho lo -> hi
        set_mtime(64'h0000_0005_FFFF_FFFE);
        tick_n(2);
        get_mtime(q); check(q === 64'h0000_0006_0000_0000, $sformatf("T4 nho lo->hi: %h", q));
        set_mtime(64'hFFFF_FFFF_FFFF_FFFF);
        tick_n(1);
        get_mtime(q); check(q === 64'h0, $sformatf("T4 tran 64 bit: %h", q));
        // snapshot: doc hi tra ve hi luc doc lo
        set_mtime(64'h0000_0007_FFFF_FFF0);
        rd(A_MTL, d); check(d === 32'hFFFF_FFF0, "T4 snapshot doc lo");
        tick_n(32);
        expect_rd(A_MTH, 32'h7, "T4 doc hi = ban chup (chua doc lo lai)");
        rd(A_MTL, d); check(d === 32'h10, $sformatf("T4 lo sau nho = %h", d));
        expect_rd(A_MTH, 32'h8, "T4 doc hi sau khi doc lo lai");
        // ghi trung tick: ghi thang, tick bi bo
        set_mtime(64'h0000_0001_0000_0100);
        aw_send(rnd_id(), A_MTL, 0, 3'd2, INCR);
        cycles(1);                       // AW da vao WR_BURST: tick chi trung chu ky W
        rtc_tick = 1;
        w_beat(32'h0000_0200, 4'hF, 1);
        rtc_tick = 0;
        b_recv(-1, gid, rsp);
        get_mtime(q); check(q === 64'h0000_0001_0000_0200, $sformatf("T4 ghi lo trung tick: %h", q));
        aw_send(rnd_id(), A_MTH, 0, 3'd2, INCR);
        cycles(1);                       // AW da vao WR_BURST: tick chi trung chu ky W
        rtc_tick = 1;
        w_beat(32'h0000_0003, 4'hF, 1);
        rtc_tick = 0;
        b_recv(-1, gid, rsp);
        get_mtime(q); check(q === 64'h0000_0003_0000_0200, $sformatf("T4 ghi hi trung tick: %h", q));

        // ---------------- T5 mtip -------------------------------------------
        $display("--- T5 mtip");
        set_mtime(64'h0000_0000_FFFF_FFFE);
        set_cmp(64'h0000_0001_0000_0000);
        cycles(2); check(mtip_o === 0, "T5 mtime < cmp -> mtip 0");
        tick_n(1); cycles(2); check(mtip_o === 0, "T5 mtime = cmp-1 -> mtip 0");
        // tick cuoi: mtime == cmp o posedge P, mtip_o len o P+1
        rtc_tick = 1; @(posedge clk); #1; rtc_tick = 0;
        check(mtip_o === 0, "T5 mtip chua len ngay chu ky mtime doi (pipeline)");
        @(posedge clk); #1;
        check(mtip_o === 1, "T5 mtip len 1 chu ky sau mtime == cmp");
        set_cmp(64'h0000_0002_0000_0000);
        cycles(2); check(mtip_o === 0, "T5 ghi cmp lon hon -> mtip ha");
        // so sanh hi word: lo mtime > lo cmp nhung hi nho hon
        set_mtime(64'h0000_0001_FFFF_FFFF);
        cycles(2); check(mtip_o === 0, "T5 hi mtime < hi cmp -> mtip 0");
        set_cmp(64'h0000_0001_0000_0005);
        cycles(2); check(mtip_o === 1, "T5 hi bang, lo lon hon -> mtip 1");
        set_cmp(64'h0000_0001_FFFF_FFFF);
        cycles(2); check(mtip_o === 1, "T5 mtime == cmp -> mtip 1");
        set_mtime(64'h0000_0001_FFFF_FFFE);
        cycles(2); check(mtip_o === 0, "T5 mtime = cmp - 1 -> mtip 0");
        set_cmp(64'hFFFF_FFFF_FFFF_FFFF);
        set_mtime(64'h0);
        cycles(2); check(mtip_o === 0, "T5 cmp max -> mtip 0");

        // ---------------- T6 loi --------------------------------------------
        $display("--- T6 SLVERR");
        wr(A_MSIP, 1); set_cmp(64'h1234_5678_9ABC_DEF0);
        wbuf[0] = 32'hFFFF_FFFF; sbuf[0] = 4'hF; wbuf[1] = 32'hFFFF_FFFF; sbuf[1] = 4'hF;
        // ngoai ban do
        expect_wr_err(32'h0000_C000, 0, 3'd2, INCR, "T6 ngoai ban do");
        expect_wr_err(32'hFFFF_FFFC, 0, 3'd2, INCR, "T6 dia chi cao");
        expect_wr_err(32'h0001_BFF8, 0, 3'd2, INCR, "T6 mtime + 64 KB");
        expect_rd_err(32'h0000_C000, 3'd2, INCR, "T6 doc ngoai ban do");
        expect_rd_err(32'hFFFF_FFFC, 3'd2, INCR, "T6 doc dia chi cao");
        // khong thang hang / size / WRAP
        for (int a = 1; a < 4; a++) begin
            expect_wr_err(A_CMPL + a, 0, 3'd2, INCR, $sformatf("T6 ghi lech %0d", a));
            expect_rd_err(A_CMPL + a, 3'd2, INCR, $sformatf("T6 doc lech %0d", a), 0);
        end
        for (int s = 0; s < 8; s++) if (s != 2) begin
            expect_wr_err(A_MSIP, 0, s, INCR, $sformatf("T6 ghi size %0d", s));
            expect_rd_err(A_MSIP, s, INCR, $sformatf("T6 doc size %0d", s), 0);
        end
        expect_wr_err(A_CMPL, 0, 3'd2, WRAP, "T6 ghi WRAP");
        expect_rd_err(A_CMPL, 3'd2, WRAP, "T6 doc WRAP", 0);
        // hart ngoai NUM_HARTS (ke ca dia chi co the bi ''alias'' ve hart 0)
        expect_wr_err(32'h0004, 0, 3'd2, INCR, "T6 msip hart 1");
        expect_wr_err(32'h0008, 0, 3'd2, INCR, "T6 msip hart 2");
        expect_wr_err(32'h3FFC, 0, 3'd2, INCR, "T6 msip hart 4095");
        expect_wr_err(32'h4008, 0, 3'd2, INCR, "T6 mtimecmp hart 1");
        expect_wr_err(32'h4010, 0, 3'd2, INCR, "T6 mtimecmp hart 2");
        expect_wr_err(32'hBFF0, 0, 3'd2, INCR, "T6 mtimecmp hart 4094");
        expect_rd_err(32'h0004, 3'd2, INCR, "T6 doc msip hart 1");
        expect_rd_err(32'h0010, 3'd2, INCR, "T6 doc msip hart 4");
        expect_rd_err(32'h400C, 3'd2, INCR, "T6 doc mtimecmp hart 1 hi");
        expect_rd_err(32'h4018, 3'd2, INCR, "T6 doc mtimecmp hart 3");
        expect_rd_err(32'hBFF4, 3'd2, INCR, "T6 doc mtimecmp hart 4094 hi");
        // loi trong burst: beat 0 sai (msip hart 4095), beat 1 0x4000 hop le
        expect_wr_err(32'h3FFC, 1, 3'd2, INCR, "T6 burst co beat loi");
        // giao dich sau loi phai OKAY, va khong thanh ghi nao bi ghi
        expect_rd(A_MSIP, 1, "T6 msip khong doi sau cac lenh ghi loi");
        expect_rd(A_CMPL, 32'h9ABC_DEF0, "T6 cmp lo khong doi");
        expect_rd(A_CMPH, 32'h1234_5678, "T6 cmp hi khong doi");
        get_mtime(q); check(q < 64'h1000, $sformatf("T6 mtime khong doi = %h", q));
        wr(A_MSIP, 0);

        // ---------------- T7 burst ------------------------------------------
        $display("--- T7 burst");
        wbuf[0] = 32'h1111_1111; wbuf[1] = 32'h2222_2222; sbuf[0] = 4'hF; sbuf[1] = 4'hF;
        axw(rnd_id(), A_CMPL, 1, 3'd2, INCR, 1, rsp);
        check(rsp === OKAY, "T7 ghi INCR len 1 OKAY");
        expect_rd(A_CMPL, 32'h1111_1111, "T7 INCR beat 0 -> lo");
        expect_rd(A_CMPH, 32'h2222_2222, "T7 INCR beat 1 -> hi");
        wbuf[0] = 32'hA; wbuf[1] = 32'hB; wbuf[2] = 32'hC; sbuf[2] = 4'hF;
        axw(rnd_id(), A_CMPL, 2, 3'd2, FIXED, 0, rsp);
        check(rsp === OKAY, "T7 ghi FIXED len 2 OKAY");
        expect_rd(A_CMPL, 32'hC, "T7 FIXED -> lo = beat cuoi");
        expect_rd(A_CMPH, 32'h2222_2222, "T7 FIXED -> hi khong doi");
        axr(rnd_id(), A_CMPL, 3, 3'd2, INCR, 1);
        check(rbuf[0] === 32'hC && rrsp[0] === OKAY, "T7 doc INCR beat 0");
        check(rbuf[1] === 32'h2222_2222 && rrsp[1] === OKAY, "T7 doc INCR beat 1");
        check(rbuf[2] === 0 && rrsp[2] === SLVERR && rbuf[3] === 0 && rrsp[3] === SLVERR,
              "T7 doc INCR beat 2/3 (hart 1) SLVERR");
        set_mtime(64'h0000_0042_0000_0099);
        axr(rnd_id(), A_MTL, 1, 3'd2, INCR, 0);
        check(rbuf[0] === 32'h99 && rbuf[1] === 32'h42, "T7 doc mtime lo+hi trong 1 burst");
        wr(A_MSIP, 1);
        for (int m = 0; m < 2; m++) begin
            axr(rnd_id(), A_MSIP, 255, 3'd2, FIXED, m);
            k = 0;
            for (int b = 0; b < 256; b++) if (rbuf[b] !== 1 || rrsp[b] !== OKAY) k++;
            check(k == 0, $sformatf("T7 doc FIXED len 255 (mode %0d): %0d beat sai", m, k));
        end
        axr(rnd_id(), A_MSIP, 255, 3'd2, INCR, 0);
        k = 0;
        for (int b = 1; b < 256; b++) if (rbuf[b] !== 0 || rrsp[b] !== SLVERR) k++;
        check(rbuf[0] === 1 && rrsp[0] === OKAY && k == 0, "T7 doc INCR len 255 qua vung msip");
        wr(A_MSIP, 0);

        // ---------------- T8 ID ---------------------------------------------
        $display("--- T8 ID");
        for (int p = 0; p < 4; p++) begin
            wbuf[0] = 32'h5 + p; sbuf[0] = 4'hF;
            axw(pat[p][IW-1:0], A_CMPL, 0, 3'd2, INCR, 0, rsp);
            axr(pat[p][IW-1:0], A_CMPL, 0, 3'd2, INCR, 0);
            check(rbuf[0] === 32'h5 + p, "T8 du lieu");
        end

        // ---------------- T9 AW buffer, W som, B tre ------------------------
        $display("--- T9 AW buffer / W som / B tre");
        ida = 7'h15; idb = 7'h6A;
        aw_send(ida, A_CMPL, 0, 3'd2, INCR);
        aw_send(idb, A_CMPH, 0, 3'd2, INCR);
        // giao dich A dang cho W, giao dich B nam trong buffer -> awready = 0
        k = 0;
        repeat (4) begin @(negedge clk); if (awready) k++; end
        @(posedge clk); #1;
        check(k == 0, "T9 buffer AW day -> awready = 0");
        w_beat(32'hAAAA_0001, 4'hF, 1);
        b_recv(3, gid, rsp);
        check(gid === ida && rsp === OKAY, $sformatf("T9 B giao dich A: id %h resp %0d", gid, rsp));
        w_beat(32'hBBBB_0002, 4'hF, 1);
        b_recv(0, gid, rsp);
        check(gid === idb && rsp === OKAY, $sformatf("T9 B giao dich B: id %h resp %0d", gid, rsp));
        expect_rd(A_CMPL, 32'hAAAA_0001, "T9 du lieu A");
        expect_rd(A_CMPH, 32'hBBBB_0002, "T9 du lieu B");
        // W den truoc AW
        wdata = 32'h0BAD_F00D; wstrb = 4'hF; wlast = 1; wvalid = 1;
        k = 0;
        repeat (3) begin @(negedge clk); if (wready) k++; end
        @(posedge clk); #1;
        check(k == 0, "T9 wready = 0 khi chua co AW");
        fork
            aw_send(ida, A_CMPL, 0, 3'd2, INCR);
            begin
                do @(negedge clk); while (!wready);
                @(posedge clk); #1;
                wvalid = 0; wlast = 0;
            end
        join
        b_recv(-1, gid, rsp);
        check(gid === ida && rsp === OKAY, "T9 W som: B OKAY");
        expect_rd(A_CMPL, 32'h0BAD_F00D, "T9 W som: du lieu");

        // ---------------- T10 ghi + doc dong thoi -------------------------
        $display("--- T10 ghi va doc dong thoi");
        wr(A_MSIP, 1);
        wr(A_CMPL, 32'hCAFE_0000);
        for (int dl = 0; dl < 5; dl++) begin
            for (int rb = 0; rb < 2; rb++) begin
                fork
                    begin
                        aw_send(ida, A_CMPH, 0, 3'd2, INCR);
                        w_beat(32'h0000_1000 + dl, 4'hF, 1);
                        b_recv(-1, gid, rsp);
                    end
                    begin
                        repeat (dl) @(posedge clk);
                        #1;
                        if (rb == 0) axr(idb, A_MSIP, 0, 3'd2, INCR, 0);
                        else         axr(idb, A_CMPL, 1, 3'd2, FIXED, 0);
                    end
                join
                if (rb == 0)
                    check(rbuf[0] === 1 && rrsp[0] === OKAY,
                          $sformatf("T10 tre %0d: doc msip = %h resp %0d (mong 1 OKAY)", dl, rbuf[0], rrsp[0]));
                else
                    check(rbuf[0] === 32'hCAFE_0000 && rbuf[1] === 32'hCAFE_0000 && rrsp[0] === OKAY && rrsp[1] === OKAY,
                          $sformatf("T10 tre %0d: doc burst cmp lo = %h %h (mong CAFE_0000)", dl, rbuf[0], rbuf[1]));
            end
        end
        expect_rd(A_CMPH, 32'h0000_1004, "T10 du lieu ghi cuoi");
        wr(A_MSIP, 0);

        // ---------------- T11 hai AR lien tiep ------------------------------
        $display("--- T11 hai AR lien tiep, R cu chua nhan");
        wr(A_MSIP, 1);
        wr(A_CMPL, 32'h7777_0000);
        rready = 0;
        ar_send(ida, A_MSIP, 0, 3'd2, INCR);
        do @(negedge clk); while (!rvalid);
        @(posedge clk); #1;
        ar_send(idb, A_CMPL, 0, 3'd2, INCR);
        cycles(3);
        check(rvalid === 1 && rid === ida && rdata === 1,
              $sformatf("T11 R0 giu nguyen: rid %h rdata %h (mong %h / 1)", rid, rdata, ida));
        r_burst(ida, 0, 0);
        check(rbuf[0] === 1, "T11 R0 du lieu");
        r_burst(idb, 0, 1);
        check(rbuf[0] === 32'h7777_0000, "T11 R1 du lieu");
        wr(A_MSIP, 0);

        // ---------------- T12 FSM trang thai sai ----------------------------
        $display("--- T12 FSM trang thai khong hop le");
        @(negedge clk);
        // ep trang thai 2'b11 trong mot canh clock roi tha ra (force/release)
        force dut.u_slave.wr_state = 2'b11;
        force dut.u_slave.rd_state = 2'b11;
        #1;
        release dut.u_slave.wr_state;
        release dut.u_slave.rd_state;
        @(posedge clk); #1;
        @(negedge clk);
        check(dut.u_slave.wr_state === 2'b00 && dut.u_slave.rd_state === 2'b00, "T12 FSM ve IDLE");
        @(posedge clk); #1;
        wr(A_CMPL, 32'h0102_0304);
        expect_rd(A_CMPL, 32'h0102_0304, "T12 giao dich sau hoi phuc");

        cycles(5);
        check(irq_mism == 0, $sformatf("mo hinh msip_o/mtip_o: %0d chu ky sai", irq_mism));
        check(stab_err == 0, $sformatf("on dinh kenh R/B: %0d loi", stab_err));
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        $display("RESULT: %s", n_fail == 0 ? "PASS" : "FAIL");
        $finish;
    end

    initial begin
        #5_000_000;
        $display("[TB][FAIL] het gio: aw %b/%b w %b/%b b %b/%b ar %b/%b r %b/%b wr_state %0d rd_state %0d",
                 awvalid, awready, wvalid, wready, bvalid, bready, arvalid, arready, rvalid, rready,
                 dut.u_slave.wr_state, dut.u_slave.rd_state);
        $display("RESULT: FAIL");
        $finish;
    end
endmodule
