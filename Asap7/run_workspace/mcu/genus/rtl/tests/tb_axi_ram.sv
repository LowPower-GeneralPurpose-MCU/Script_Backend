`timescale 1ns / 1ps
// =============================================================================
// tb_axi_ram.sv - test block-level cho memory/axi_ram.v
//     ./run_block_sim.sh axi_ram              (COV=1 de lay code coverage)
//     ./run_axi_ram_verilator.sh              (van chay duoc: in AXI_SRAM_TEST_PASS)
//
// Cau hinh nhu top_soc: ID_WIDTH 7, MEM_DEPTH 32768, ADDR_MASK 0x1FFFF.
// TB la master AXI4 (dat tin hieu o canh xuong, bat tay o canh len), scoreboard
// la bo nho tham chieu theo word (dia chi da mask).
//
//   T1  reset
//   T2  single beat: full word, moi WSTRB (RMW), doc len 0
//   T3  burst INCR len 1..15 + 255, FIXED ghi/doc
//   T4  loi: AWSIZE/ARSIZE, dia chi le, WRAP, burst 3, WLAST som/tre
//   T5  ngau nhien + backpressure W/R/B
//   T6  AW + AR cung chu ky (ghi uu tien), alias ADDR_MASK
//   T7  FSM: trang thai khong hop le -> S_IDLE (force, chi XSim)
// =============================================================================
module tb_axi_ram;
    localparam IDW = 7;
    localparam [1:0] FIXED = 2'b00, INCR = 2'b01, WRAP = 2'b10;

    reg clk = 1'b0;
    reg rst_n = 1'b0;
    always #5 clk = ~clk;

    reg  [IDW-1:0] awid = 0;
    reg  [31:0]    awaddr = 0;
    reg  [7:0]     awlen = 0;
    reg  [2:0]     awsize = 0;
    reg  [1:0]     awburst = 0;
    reg            awvalid = 0;
    wire           awready;
    reg  [31:0]    wdata = 0;
    reg  [3:0]     wstrb = 0;
    reg            wlast = 0;
    reg            wvalid = 0;
    wire           wready;
    wire [IDW-1:0] bid;
    wire [1:0]     bresp;
    wire           bvalid;
    reg            bready = 0;
    reg  [IDW-1:0] arid = 0;
    reg  [31:0]    araddr = 0;
    reg  [7:0]     arlen = 0;
    reg  [2:0]     arsize = 0;
    reg  [1:0]     arburst = 0;
    reg            arvalid = 0;
    wire           arready;
    wire [IDW-1:0] rid;
    wire [31:0]    rdata;
    wire [1:0]     rresp;
    wire           rlast;
    wire           rvalid;
    reg            rready = 0;

    axi_ram #(.ID_WIDTH(IDW), .ADDR_MASK(32'h0001_FFFF), .MEM_DEPTH(32768)) dut (
        .clk(clk), .rst_n(rst_n),
        .s_axi_awid(awid), .s_axi_awaddr(awaddr), .s_axi_awlen(awlen),
        .s_axi_awsize(awsize), .s_axi_awburst(awburst),
        .s_axi_awlock(1'b0), .s_axi_awcache(4'b0), .s_axi_awprot(3'b0),
        .s_axi_awqos(4'b0), .s_axi_awregion(4'b0),
        .s_axi_awvalid(awvalid), .s_axi_awready(awready),
        .s_axi_wdata(wdata), .s_axi_wstrb(wstrb), .s_axi_wlast(wlast),
        .s_axi_wvalid(wvalid), .s_axi_wready(wready),
        .s_axi_bid(bid), .s_axi_bresp(bresp), .s_axi_bvalid(bvalid), .s_axi_bready(bready),
        .s_axi_arid(arid), .s_axi_araddr(araddr), .s_axi_arlen(arlen),
        .s_axi_arsize(arsize), .s_axi_arburst(arburst),
        .s_axi_arlock(1'b0), .s_axi_arcache(4'b0), .s_axi_arprot(3'b0),
        .s_axi_arqos(4'b0), .s_axi_arregion(4'b0),
        .s_axi_arvalid(arvalid), .s_axi_arready(arready),
        .s_axi_rid(rid), .s_axi_rdata(rdata), .s_axi_rresp(rresp),
        .s_axi_rlast(rlast), .s_axi_rvalid(rvalid), .s_axi_rready(rready)
    );

    integer n_pass = 0, n_fail = 0;
    task automatic check(input bit ok, input string what);
        if (ok) n_pass++;
        else begin
            n_fail++;
            $display("[TB][FAIL] t=%0t %s", $time, what);
        end
    endtask

    // ---- bo nho tham chieu (word index = addr[16:2]) -------------------------
    reg [31:0] refm [0:32767];
    reg [3:0]  refv [0:32767];   // byte nao da duoc ghi (SRAM chua ghi = X)
    function automatic [14:0] widx(input [31:0] a);
        widx = a[16:2];
    endfunction

    // ---- bo dem cho burst -----------------------------------------------------
    reg [31:0] wbuf [0:255];
    reg [3:0]  sbuf [0:255];
    reg [31:0] rbuf [0:300];
    reg [1:0]  rrsp [0:300];
    reg        rlst [0:300];
    reg [IDW-1:0] ridb [0:300];
    bit        bp = 0;          // backpressure ngau nhien

    task automatic gap();
        if (bp) repeat ($urandom % 3) @(negedge clk);
    endtask

    // Ghi: gui `nbeats` beat W, WLAST o beat `last_at` (-1: khong bao gio)
    task automatic axi_wr(input [IDW-1:0] id, input [31:0] a, input [7:0] len, input [2:0] sz,
                          input [1:0] bt, input integer nbeats, input integer last_at,
                          output [1:0] resp, output [IDW-1:0] rbid);
        @(negedge clk);
        awid = id; awaddr = a; awlen = len; awsize = sz; awburst = bt; awvalid = 1;
        while (!awready) @(negedge clk);
        @(posedge clk); #1 awvalid = 0;
        for (int i = 0; i < nbeats; i++) begin
            @(negedge clk);
            gap();
            wdata = wbuf[i]; wstrb = sbuf[i]; wlast = (i == last_at); wvalid = 1;
            while (!wready) @(negedge clk);
            @(posedge clk); #1 wvalid = 0; wlast = 0;
        end
        @(negedge clk);
        gap();
        bready = 1;
        while (!bvalid) @(negedge clk);
        resp = bresp; rbid = bid;
        @(posedge clk); #1 bready = 0;
    endtask

    // Doc: tra ve so beat nhan duoc (dung o RLAST, toi da 300)
    task automatic axi_rd(input [IDW-1:0] id, input [31:0] a, input [7:0] len, input [2:0] sz,
                          input [1:0] bt, output integer nb);
        @(negedge clk);
        arid = id; araddr = a; arlen = len; arsize = sz; arburst = bt; arvalid = 1;
        while (!arready) @(negedge clk);
        @(posedge clk); #1 arvalid = 0;
        nb = 0;
        for (int guard = 0; guard < 5000; guard++) begin
            @(negedge clk);
            rready = bp ? ($urandom % 3 != 0) : 1'b1;
            if (rvalid && rready) begin
                rbuf[nb] = rdata; rrsp[nb] = rresp; rlst[nb] = rlast; ridb[nb] = rid;
                nb++;
                @(posedge clk); #1;
                if (rlst[nb - 1] || nb > 300) break;
            end
        end
        rready = 0;
    endtask

    // ---- ghi hop le + cap nhat tham chieu ------------------------------------
    task automatic wr_ok(input [IDW-1:0] id, input [31:0] a, input [7:0] len, input [1:0] bt, input string what);
        reg [1:0] r; reg [IDW-1:0] b; reg [31:0] ad;
        axi_wr(id, a, len, 3'd2, bt, len + 1, len, r, b);
        check(r === 2'b00 && b === id, $sformatf("%s: BRESP %b BID %h (mong OKAY %h)", what, r, b, id));
        ad = a;
        for (int i = 0; i <= len; i++) begin
            for (int l = 0; l < 4; l++)
                if (sbuf[i][l]) refm[widx(ad)][8*l +: 8] = wbuf[i][8*l +: 8];
            refv[widx(ad)] = refv[widx(ad)] | sbuf[i];
            if (bt == INCR) ad = ad + 4;
        end
    endtask

    // ---- doc hop le + so tham chieu ------------------------------------------
    task automatic rd_ok(input [IDW-1:0] id, input [31:0] a, input [7:0] len, input [1:0] bt, input string what);
        integer nb; reg [31:0] ad;
        axi_rd(id, a, len, 3'd2, bt, nb);
        check(nb == len + 1, $sformatf("%s: %0d beat, mong %0d", what, nb, len + 1));
        ad = a;
        for (int i = 0; i < nb && i <= len; i++) begin
            check(rrsp[i] === 2'b00 && ridb[i] === id && rlst[i] === (i == len),
                  $sformatf("%s beat %0d: RRESP %b RID %h RLAST %b", what, i, rrsp[i], ridb[i], rlst[i]));
            for (int l = 0; l < 4; l++)
                if (refv[widx(ad)][l])
                    check(rbuf[i][8*l +: 8] === refm[widx(ad)][8*l +: 8],
                          $sformatf("%s beat %0d @%h lane %0d: %h mong %h", what, i, ad, l, rbuf[i], refm[widx(ad)]));
            if (bt == INCR) ad = ad + 4;
        end
    endtask

    // ---- doc loi: moi beat SLVERR, data 0 ------------------------------------
    task automatic rd_err(input [31:0] a, input [7:0] len, input [2:0] sz, input [1:0] bt, input string what);
        integer nb;
        axi_rd(7'h2A, a, len, sz, bt, nb);
        check(nb == len + 1, $sformatf("%s: %0d beat, mong %0d", what, nb, len + 1));
        for (int i = 0; i < nb && i <= len; i++)
            check(rrsp[i] === 2'b10 && rbuf[i] === 32'h0 && rlst[i] === (i == len) && ridb[i] === 7'h2A,
                  $sformatf("%s beat %0d: RRESP %b RDATA %h RLAST %b", what, i, rrsp[i], rbuf[i], rlst[i]));
    endtask

    // ---- ghi loi (drop): SLVERR, SRAM khong doi -------------------------------
    task automatic wr_err(input [31:0] a, input [7:0] len, input [2:0] sz, input [1:0] bt,
                          input integer nbeats, input integer last_at, input string what);
        reg [1:0] r; reg [IDW-1:0] b;
        for (int i = 0; i < 256; i++) begin wbuf[i] = 32'hBAD0_0000 | i; sbuf[i] = 4'hF; end
        axi_wr(7'h55, a, len, sz, bt, nbeats, last_at, r, b);
        check(r === 2'b10 && b === 7'h55, $sformatf("%s: BRESP %b BID %h (mong SLVERR)", what, r, b));
    endtask

    task automatic fill(input integer n, input [31:0] seed);
        for (int i = 0; i < n; i++) begin wbuf[i] = seed ^ (i * 32'h9E37_79B9); sbuf[i] = 4'hF; end
    endtask

    integer nb, i, len;
    reg [1:0] r;
    reg [IDW-1:0] b;
    reg [31:0] a;
    reg [3:0]  fst;     // gia tri force (force khong nhan bien automatic)

    initial begin
        $display("=== tb_axi_ram ===");
        for (i = 0; i < 32768; i++) refv[i] = 0;

        // ---------------- T1 reset --------------------------------------------
        $display("--- T1 reset");
        repeat (3) @(posedge clk); #1;
        check(awready === 0 && arready === 0 && wready === 0 && bvalid === 0 && rvalid === 0,
              "T1 cong ra trong reset");
        // AW dang cho san luc thoat reset: awready = 0 o chu ky dau
        awvalid = 1; awaddr = 32'h2000_0000; awsize = 2; awburst = INCR; awlen = 0; awid = 1;
        @(negedge clk); rst_n = 1;
        @(negedge clk);
        check(awready === 1 && arready === 1, "T1 awready/arready = 1 sau reset");
        @(posedge clk); #1 awvalid = 0;
        // giao dich do da duoc nhan: hoan tat W/B
        @(negedge clk); wdata = 32'h0102_0304; wstrb = 4'hF; wlast = 1; wvalid = 1;
        while (!wready) @(negedge clk);
        @(posedge clk); #1 wvalid = 0; wlast = 0;
        @(negedge clk); bready = 1; while (!bvalid) @(negedge clk);
        check(bresp === 2'b00 && bid === 1, "T1 ghi ngay sau reset");
        @(posedge clk); #1 bready = 0;
        refm[0] = 32'h0102_0304; refv[0] = 4'hF;

        // ---------------- T2 single beat --------------------------------------
        $display("--- T2 single beat");
        rd_ok(7'h01, 32'h2000_0000, 0, INCR, "T2 doc word ghi sau reset");
        wbuf[0] = 32'h1122_3344; sbuf[0] = 4'hF;
        wr_ok(7'h03, 32'h2000_0100, 0, INCR, "T2 ghi full");
        rd_ok(7'h05, 32'h2000_0100, 0, INCR, "T2 doc full");
        begin
            reg [3:0] strbs [0:8];
            strbs[0] = 4'b0001; strbs[1] = 4'b0010; strbs[2] = 4'b0100; strbs[3] = 4'b1000;
            strbs[4] = 4'b0011; strbs[5] = 4'b1100; strbs[6] = 4'b0101; strbs[7] = 4'b1010; strbs[8] = 4'b0000;
            for (int s = 0; s < 9; s++) begin
                wbuf[0] = 32'hA0B0_C0D0 + s * 32'h0101_0101; sbuf[0] = strbs[s];
                wr_ok(7'h10 + s, 32'h2000_0100, 0, INCR, $sformatf("T2 RMW strb %b", strbs[s]));
                rd_ok(7'h20 + s, 32'h2000_0100, 0, INCR, $sformatf("T2 doc sau RMW strb %b", strbs[s]));
            end
        end
        // mau 0/1/AA/55 o dia chi cao / thap
        begin
            reg [31:0] pat [0:3];
            pat[0] = 32'hFFFF_FFFF; pat[1] = 32'h0; pat[2] = 32'hAAAA_AAAA; pat[3] = 32'h5555_5555;
            for (int k = 0; k < 4; k++) begin
                wbuf[0] = pat[k]; sbuf[0] = 4'hF;
                wr_ok(7'h7F, 32'h2001_FFFC, 0, INCR, "T2 mau cuoi");
                rd_ok(7'h7F, 32'h2001_FFFC, 0, INCR, "T2 doc mau cuoi");
                wr_ok(7'h00, 32'h2000_0004, 0, INCR, "T2 mau dau");
                rd_ok(7'h00, 32'h2000_0004, 0, INCR, "T2 doc mau dau");
            end
        end

        // ---------------- T3 burst --------------------------------------------
        $display("--- T3 burst");
        for (len = 1; len <= 15; len++) begin
            fill(len + 1, 32'h3000_0000 + len);
            wr_ok(len, 32'h2000_1000 + len * 64, len, INCR, $sformatf("T3 INCR ghi len %0d", len));
            rd_ok(len, 32'h2000_1000 + len * 64, len, INCR, $sformatf("T3 INCR doc len %0d", len));
        end
        fill(256, 32'h5A5A_0000);
        wr_ok(7'h33, 32'h2000_8000, 255, INCR, "T3 INCR ghi len 255");
        rd_ok(7'h44, 32'h2000_8000, 255, INCR, "T3 INCR doc len 255");
        fill(4, 32'hF1F1_0000);
        wr_ok(7'h0F, 32'h2000_2000, 3, FIXED, "T3 FIXED ghi len 3");
        rd_ok(7'h0F, 32'h2000_2000, 3, FIXED, "T3 FIXED doc len 3");
        rd_ok(7'h0F, 32'h2000_2004, 0, INCR, "T3 FIXED khong cham word ke");

        // ---------------- T4 loi ------------------------------------------------
        $display("--- T4 loi");
        a = 32'h2000_3000;
        fill(4, 32'h7777_0000);
        wr_ok(7'h01, a, 3, INCR, "T4 nen");
        wr_err(a, 0, 3'd1, INCR, 1, 0, "T4 ghi AWSIZE=1");
        wr_err(a, 0, 3'd3, INCR, 1, 0, "T4 ghi AWSIZE=3");
        wr_err(a + 2, 0, 3'd2, INCR, 1, 0, "T4 ghi addr le +2");
        wr_err(a + 1, 0, 3'd2, INCR, 1, 0, "T4 ghi addr le +1");
        wr_err(a, 0, 3'd2, WRAP, 1, 0, "T4 ghi WRAP");
        wr_err(a, 0, 3'd2, 2'b11, 1, 0, "T4 ghi burst 3");
        wr_err(a, 3, 3'd0, INCR, 4, 3, "T4 ghi drop INCR len 3");
        wr_err(a, 3, 3'd0, FIXED, 4, 3, "T4 ghi drop FIXED len 3");
        wr_err(a, 3, 3'd0, INCR, 2, 1, "T4 ghi drop WLAST som");
        rd_ok(7'h01, a, 3, INCR, "T4 SRAM khong doi sau ghi loi");
        // WLAST som tren duong hop le: ket thuc o beat 1, du lieu beat 0..1 da ghi
        fill(4, 32'hE0E0_0000);
        axi_wr(7'h61, a, 3, 3'd2, INCR, 2, 1, r, b);
        check(r === 2'b10, $sformatf("T4 WLAST som: BRESP %b mong SLVERR", r));
        refm[widx(a)] = wbuf[0]; refm[widx(a + 4)] = wbuf[1];
        rd_ok(7'h01, a, 3, INCR, "T4 doc sau WLAST som");
        // WLAST tre: khong bao gio WLAST, ket thuc o beat len
        fill(3, 32'hD0D0_0000);
        axi_wr(7'h62, a + 32, 2, 3'd2, INCR, 3, -1, r, b);
        check(r === 2'b10, $sformatf("T4 WLAST tre: BRESP %b mong SLVERR", r));
        for (i = 0; i < 3; i++) begin refm[widx(a + 32 + 4 * i)] = wbuf[i]; refv[widx(a + 32 + 4 * i)] = 4'hF; end
        rd_ok(7'h01, a + 32, 2, INCR, "T4 doc sau WLAST tre");
        // doc loi
        rd_err(a, 0, 3'd1, INCR, "T4 doc ARSIZE=1");
        rd_err(a, 0, 3'd3, INCR, "T4 doc ARSIZE=3");
        rd_err(a + 2, 0, 3'd2, INCR, "T4 doc addr le");
        rd_err(a + 1, 3, 3'd2, INCR, "T4 doc addr le len 3");
        rd_err(a, 3, 3'd2, WRAP, "T4 doc WRAP len 3");
        rd_err(a, 1, 3'd2, 2'b11, "T4 doc burst 3 len 1");
        bp = 1;
        rd_err(a, 7, 3'd0, INCR, "T4 doc loi len 7 + backpressure");
        bp = 0;

        // ---------------- T5 ngau nhien ---------------------------------------
        // quet 32 macro: 0 / 1 / AA / 55 o mot word moi bank (lat moi bit rdata moi bank)
        for (int bk = 0; bk < 32; bk++) begin
            reg [31:0] pv [0:3];
            pv[0] = 32'hFFFF_FFFF; pv[1] = 32'h0; pv[2] = 32'hAAAA_AAAA; pv[3] = 32'h5555_5555;
            for (int k = 0; k < 4; k++) begin
                wbuf[0] = pv[k]; sbuf[0] = 4'hF;
                wr_ok(7'h01, 32'h2000_0000 | (bk << 12) | 32'h0000_0FF0, 0, INCR, $sformatf("T5 bank %0d ghi", bk));
                rd_ok(7'h02, 32'h2000_0000 | (bk << 12) | 32'h0000_0FF0, 0, INCR, $sformatf("T5 bank %0d doc", bk));
            end
        end
        $display("--- T5 ngau nhien + backpressure");
        bp = 1;
        for (i = 0; i < 800; i++) begin
            reg [1:0] bt;
            reg [7:0] ln;
            a  = {$urandom} & 32'hFFFF_FFFC;
                        ln = ($urandom % 8 == 0) ? $urandom % 32 : $urandom % 4;
            bt = ($urandom % 4 == 0) ? FIXED : INCR;
            if ($urandom % 2) begin
                for (int j = 0; j <= ln; j++) begin wbuf[j] = $urandom; sbuf[j] = $urandom; end
                wr_ok($urandom, a, ln, bt, $sformatf("T5 ghi #%0d", i));
            end else
                rd_ok($urandom, a, ln, bt, $sformatf("T5 doc #%0d", i));
        end
        bp = 0;

        // ---------------- T6 trong tai + alias ---------------------------------
        $display("--- T6 AW+AR cung chu ky, alias");
        wbuf[0] = 32'hCAFE_0001; sbuf[0] = 4'hF;
        wr_ok(7'h01, 32'h2000_0040, 0, INCR, "T6 ghi nen");
        wbuf[0] = 32'hCAFE_0002;
        fork
            axi_wr(7'h11, 32'h2000_0040, 0, 3'd2, INCR, 1, 0, r, b);
            axi_rd(7'h22, 32'h2000_0040, 0, 3'd2, INCR, nb);
        join
        check(r === 2'b00, "T6 ghi thang trong tai");
        check(nb == 1 && rbuf[0] === 32'hCAFE_0002 && ridb[0] === 7'h22,
              $sformatf("T6 doc sau ghi (ghi uu tien): %h", rbuf[0]));
        refm[widx(32'h2000_0040)] = 32'hCAFE_0002;
        // AR loi bat tay cung chu ky voi AW: SLVERR sau B (nhanh r_pend + r_error)
        wbuf[0] = 32'hCAFE_0003;
        fork
            axi_wr(7'h12, 32'h2000_0040, 0, 3'd2, INCR, 1, 0, r, b);
            axi_rd(7'h23, 32'h2000_0040, 1, 3'd2, WRAP, nb);
        join
        check(r === 2'b00, "T6 ghi + AR loi");
        check(nb == 2 && rrsp[0] === 2'b10 && rrsp[1] === 2'b10 && rlst[1] === 1 && ridb[0] === 7'h23,
              $sformatf("T6 AR loi sau ghi: %0d beat RRESP %b", nb, rrsp[0]));
        refm[widx(32'h2000_0040)] = 32'hCAFE_0003;
        // burst ghi + burst doc cung chu ky, backpressure
        bp = 1;
        fill(4, 32'h6060_0000);
        fork
            axi_wr(7'h13, 32'h2000_0060, 3, 3'd2, INCR, 4, 3, r, b);
            axi_rd(7'h24, 32'h2000_0060, 3, 3'd2, INCR, nb);
        join
        bp = 0;
        check(r === 2'b00 && nb == 4, "T6 burst ghi + doc cung chu ky");
        for (i = 0; i < 4; i++) begin
            check(rbuf[i] === wbuf[i] && rlst[i] === (i == 3), $sformatf("T6 burst beat %0d: %h mong %h", i, rbuf[i], wbuf[i]));
            refm[widx(32'h2000_0060 + 4 * i)] = wbuf[i]; refv[widx(32'h2000_0060 + 4 * i)] = 4'hF;
        end
        rd_ok(7'h03, 32'h2002_0040, 0, INCR, "T6 alias 0x2002_0040");
        rd_ok(7'h04, 32'hFFFE_0040, 0, INCR, "T6 alias 0xFFFE_0040");
        wbuf[0] = 32'h5EED_5EED; sbuf[0] = 4'hF;
        wr_ok(7'h05, 32'hDFFE_0044, 0, INCR, "T6 ghi alias cao");
        rd_ok(7'h06, 32'h2000_0044, 0, INCR, "T6 doc alias thap");

`ifndef VERILATOR
        // ---------------- T7 FSM trang thai sai --------------------------------
        $display("--- T7 trang thai khong hop le");
        for (int st = 8; st < 16; st++) begin
            fst = st[3:0];
            @(negedge clk); force dut.state = fst;
            @(negedge clk); release dut.state;
            @(posedge clk); #1;
            check(dut.state === 4'd0, $sformatf("T7 state %0d -> S_IDLE", st));
        end
        wbuf[0] = 32'h0BAD_C0DE; sbuf[0] = 4'hF;
        wr_ok(7'h07, 32'h2000_0050, 0, INCR, "T7 ghi sau phuc hoi");
        rd_ok(7'h07, 32'h2000_0050, 0, INCR, "T7 doc sau phuc hoi");
`endif

        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        $display("RESULT: %s", n_fail == 0 ? "PASS" : "FAIL");
        if (n_fail == 0) $display("AXI_SRAM_TEST_PASS");
        $finish;
    end

    initial begin
        #20_000_000;
        $display("[TB][FAIL] het gio");
        $display("RESULT: FAIL");
        $finish;
    end
endmodule
