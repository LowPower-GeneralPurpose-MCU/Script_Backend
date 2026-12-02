`timescale 1ns / 1ps
// =============================================================================
// tb_dtm_axi_master.sv - test block-level cho debug/dtm_axi_master.v (tham so
// mac dinh = top_soc.u_dtm_axi: 32/32, ID 5 bit, MASTER_ID 2).
//     COV=1 ./run_block_sim.sh dtm_axi_master
//
// Phia i_* dong vai rv_debug_module_sba (giu i_req toi o_ack, ha sau 0..8 chu
// ky).  Phia AXI la tb_dbg_axi_slave: bo nho + SLVERR/DECERR + backpressure +
// kiem tra giao thuc.
//
//   T1  reset, i_op 0/3 khong lam gi
//   T2  ghi/doc word, byte lane 0..3, half lane 0..3, size 3, ACK giu lau
//   T3  tach AW/W (AW truoc, W truoc, cung luc), tre B/AR/R co dinh
//   T4  backpressure ngau nhien
//   T5  SLVERR / DECERR ghi + doc
//   T6  500 giao dich ngau nhien so voi mo hinh
//   T7  reset giua giao dich
//   T8  tiem loi: state 6/7 (khong dung) tu ve IDLE
// =============================================================================
module tb_dtm_axi_master;
    localparam real T = 4.0;   // clk_dbg 250 MHz

    reg clk = 0, rst_n = 0;
    always #(T / 2) clk = ~clk;

    reg         i_req = 0;
    reg  [1:0]  i_op = 0, i_size = 2;
    reg  [31:0] i_addr = 0, i_wdata = 0;
    wire        o_ack;
    wire [1:0]  o_resp;
    wire [31:0] o_rdata;

    wire [4:0]  awid, arid, bid, rid;
    wire [31:0] awaddr, wdata, araddr, rdata;
    wire [7:0]  awlen, arlen;
    wire [2:0]  awsize, arsize, awprot, arprot;
    wire [1:0]  awburst, arburst, bresp, rresp;
    wire        awlock, arlock, awvalid, awready, wlast, wvalid, wready, bvalid, bready;
    wire        arvalid, arready, rlast, rvalid, rready;
    wire [3:0]  awcache, arcache, awqos, arqos, awregion, arregion, wstrb;

    dtm_axi_master dut (
        .clk_sys(clk), .rst_sys_n(rst_n),
        .i_req(i_req), .i_op(i_op), .i_size(i_size), .i_addr(i_addr), .i_wdata(i_wdata),
        .o_ack(o_ack), .o_resp(o_resp), .o_rdata(o_rdata),
        .m_axi_awid(awid), .m_axi_awaddr(awaddr), .m_axi_awlen(awlen), .m_axi_awsize(awsize),
        .m_axi_awburst(awburst), .m_axi_awlock(awlock), .m_axi_awcache(awcache), .m_axi_awprot(awprot),
        .m_axi_awqos(awqos), .m_axi_awregion(awregion), .m_axi_awvalid(awvalid), .m_axi_awready(awready),
        .m_axi_wdata(wdata), .m_axi_wstrb(wstrb), .m_axi_wlast(wlast), .m_axi_wvalid(wvalid), .m_axi_wready(wready),
        .m_axi_bid(bid), .m_axi_bresp(bresp), .m_axi_bvalid(bvalid), .m_axi_bready(bready),
        .m_axi_arid(arid), .m_axi_araddr(araddr), .m_axi_arlen(arlen), .m_axi_arsize(arsize),
        .m_axi_arburst(arburst), .m_axi_arlock(arlock), .m_axi_arcache(arcache), .m_axi_arprot(arprot),
        .m_axi_arqos(arqos), .m_axi_arregion(arregion), .m_axi_arvalid(arvalid), .m_axi_arready(arready),
        .m_axi_rid(rid), .m_axi_rdata(rdata), .m_axi_rresp(rresp), .m_axi_rlast(rlast), .m_axi_rvalid(rvalid),
        .m_axi_rready(rready)
    );

    reg slv_rst_n = 0;   // reset rieng: T7 reset DUT ma slave van giu tre
    tb_dbg_axi_slave slv (
        .clk(clk), .rst_n(slv_rst_n),
        .awid(awid), .awaddr(awaddr), .awlen(awlen), .awsize(awsize), .awburst(awburst), .awlock(awlock),
        .awcache(awcache), .awprot(awprot), .awqos(awqos), .awregion(awregion), .awvalid(awvalid), .awready(awready),
        .wdata(wdata), .wstrb(wstrb), .wlast(wlast), .wvalid(wvalid), .wready(wready),
        .bid(bid), .bresp(bresp), .bvalid(bvalid), .bready(bready),
        .arid(arid), .araddr(araddr), .arlen(arlen), .arsize(arsize), .arburst(arburst), .arlock(arlock),
        .arcache(arcache), .arprot(arprot), .arqos(arqos), .arregion(arregion), .arvalid(arvalid), .arready(arready),
        .rid(rid), .rdata(rdata), .rresp(rresp), .rlast(rlast), .rvalid(rvalid), .rready(rready)
    );

    integer n_pass = 0, n_fail = 0;
    task automatic check(input bit ok, input string what);
        if (ok) n_pass++;
        else begin
            n_fail++;
            $display("[TB][FAIL] t=%0t %s", $time, what);
        end
    endtask

    // o_ack chi len sau handshake B/R va chi 1 lan moi giao dich
    integer n_ack_rise = 0;
    reg ack_q = 0;
    always @(posedge clk) begin
        if (o_ack && !ack_q) n_ack_rise++;
        ack_q <= o_ack;
    end

    // Mot giao dich kieu DM: dat i_*, cho o_ack, giu i_req them hold chu ky
    integer last_wstrb;
    reg [31:0] last_wdata;
    always @(posedge clk) if (wvalid && wready) begin last_wstrb = wstrb; last_wdata = wdata; end

    task automatic xact(input [1:0] op, input [1:0] size, input [31:0] addr, input [31:0] wd,
                        output [31:0] rd, output [1:0] resp, input integer hold = 0);
        integer k = 0;
        @(posedge clk); #0.5;
        i_op = op; i_size = size; i_addr = addr; i_wdata = wd; i_req = 1;
        while (!o_ack && k < 500) begin @(posedge clk); #0.5; k++; end
        check(k < 500, $sformatf("het gio cho o_ack op %0d addr %h", op, addr));
        rd = o_rdata; resp = o_resp;
        repeat (hold) begin @(posedge clk); #0.5; check(o_ack === 1'b1, "o_ack giu toi khi i_req ha"); end
        i_req = 0; i_op = 0; i_wdata = $urandom; i_addr = $urandom;
        @(posedge clk); #0.5;
        @(posedge clk); #0.5;
        check(o_ack === 1'b0 && dut.state === 3'd0, "ve IDLE sau khi i_req ha");
    endtask

    function automatic [31:0] lane_rd(input [31:0] w, input [1:0] size, input [1:0] lsb);
        lane_rd = (size[1] == 1'b0) ? (w >> (8 * lsb)) : w;
    endfunction
    function automatic [3:0] strb_of(input [1:0] size, input [1:0] lsb);
        case (size)
            2'd0: strb_of = 4'b0001 << lsb;
            2'd1: strb_of = 4'b0011 << lsb;
            default: strb_of = 4'b1111;
        endcase
    endfunction
    function automatic [31:0] rep_of(input [31:0] d, input [1:0] size);
        case (size)
            2'd0: rep_of = {4{d[7:0]}};
            2'd1: rep_of = {2{d[15:0]}};
            default: rep_of = d;
        endcase
    endfunction

    // Ghi roi kiem: wstrb, wdata lane, bo nho chi doi byte cua lane
    task automatic chk_write(input [1:0] size, input [31:0] addr, input [31:0] wd, input integer hold = 0);
        reg [31:0] mem_old, exp_m, rd; reg [1:0] resp; reg [3:0] s;
        mem_old = slv.peek(addr);
        s = strb_of(size, addr[1:0]);
        xact(2'd2, size, addr, wd, rd, resp, hold);
        exp_m = mem_old;
        for (int b = 0; b < 4; b++) if (s[b]) exp_m[8*b +: 8] = rep_of(wd, size) >> (8 * b);
        check(resp === slv.err_of(addr), $sformatf("ghi %h size %0d: resp %0d", addr, size, resp));
        check(last_wstrb === s && last_wdata === rep_of(wd, size),
              $sformatf("ghi %h size %0d: wstrb %b wdata %h, mong %b %h", addr, size, last_wstrb, last_wdata, s, rep_of(wd, size)));
        if (slv.err_of(addr) == 0)
            check(slv.peek(addr) === exp_m, $sformatf("ghi %h size %0d: mem %h mong %h", addr, size, slv.peek(addr), exp_m));
        else
            check(slv.peek(addr) === mem_old, "ghi vung loi khong doi bo nho");
    endtask
    task automatic chk_read(input [1:0] size, input [31:0] addr, input integer hold = 0);
        reg [31:0] rd, w; reg [1:0] resp;
        w = slv.err_of(addr) ? 32'hDEAD_BEEF : slv.peek(addr);
        xact(2'd1, size, addr, 32'h0, rd, resp, hold);
        check(resp === slv.err_of(addr) && rd === lane_rd(w, size, addr[1:0]),
              $sformatf("doc %h size %0d: %h resp %0d, mong %h resp %0d", addr, size, rd, resp,
                        lane_rd(w, size, addr[1:0]), slv.err_of(addr)));
    endtask

    reg [31:0] rd; reg [1:0] resp;
    integer n0;
    reg [2:0] bad_st;
    initial begin
        $display("=== tb_dtm_axi_master ===");
        // ---------------- T1 reset ------------------------------------------------
        $display("--- T1 reset");
        #(T * 3);
        check(o_ack === 0 && o_resp === 0 && o_rdata === 0 && awvalid === 0 && wvalid === 0 &&
              bready === 0 && arvalid === 0 && rready === 0, "T1 gia tri reset");
        rst_n = 1; slv_rst_n = 1;
        // i_op 0 / 3: khong lam gi
        for (int op = 0; op < 4; op += 3) begin
            @(posedge clk); #0.5; i_req = 1; i_op = op; i_addr = 32'h100;
            repeat (10) @(posedge clk); #0.5;
            check(awvalid === 0 && arvalid === 0 && o_ack === 0 && dut.state === 0,
                  $sformatf("T1 i_op %0d khong phat giao dich", op));
            i_req = 0;
        end
        @(posedge clk); #0.5; i_op = 2; repeat (3) @(posedge clk);
        check(awvalid === 0, "T1 i_req = 0 khong phat giao dich");

        // ---------------- T2 kich thuoc / lane ------------------------------------
        $display("--- T2 lane");
        chk_write(2'd2, 32'h2000_0000, 32'h1122_3344, 3);
        chk_read (2'd2, 32'h2000_0000, 5);
        for (int l = 0; l < 4; l++) begin
            chk_write(2'd0, 32'h2000_0010 + l, 32'hFFFF_FF00 | (8'hA0 + l));
            chk_read (2'd0, 32'h2000_0010 + l);
            chk_write(2'd1, 32'h2000_0020 + l, 32'hFFFF_0000 | (16'hB000 + l));
            chk_read (2'd1, 32'h2000_0020 + l);
            chk_write(2'd3, 32'h2000_0030 + l, 32'hC0C0_0000 | l);
            chk_read (2'd3, 32'h2000_0030 + l);
            chk_read (2'd2, 32'h2000_0040 + l, l);
        end
        // byte lane 2 doc dung byte (truoc khi sua RTL: ra nguyen word)
        chk_write(2'd2, 32'h2000_0050, 32'h4433_2211);
        xact(2'd1, 2'd0, 32'h2000_0052, 0, rd, resp);
        check(rd[7:0] === 8'h33, $sformatf("T2 doc byte lane 2 = %h, mong 33", rd[7:0]));
        xact(2'd1, 2'd1, 32'h2000_0052, 0, rd, resp);
        check(rd[15:0] === 16'h4433, $sformatf("T2 doc half lane 2 = %h, mong 4433", rd[15:0]));

        // ---------------- T3 tach kenh / tre co dinh -------------------------------
        $display("--- T3 tre co dinh");
        begin
            integer cfg [0:5][0:4];
            //            aw w  b  ar r
            cfg[0] = '{0, 0, 0, 0, 0};
            cfg[1] = '{3, 0, 2, 3, 1};   // AW sau W
            cfg[2] = '{0, 4, 5, 0, 6};   // W sau AW
            cfg[3] = '{2, 2, 0, 5, 0};   // cung luc
            cfg[4] = '{7, 1, 9, 9, 9};
            cfg[5] = '{1, 6, 1, 1, 3};
            for (int c = 0; c < 6; c++) begin
                // lan dau sau khi doi dung tre moi cua slave
                slv.aw_dly = cfg[c][0]; slv.w_dly = cfg[c][1]; slv.b_dly = cfg[c][2];
                slv.ar_dly = cfg[c][3]; slv.r_dly = cfg[c][4];
                repeat (2) begin
                    chk_write(2'd2, 32'h3000_0000 + 16 * c, 32'h5A5A_0000 + c);
                    chk_read (2'd2, 32'h3000_0000 + 16 * c);
                end
            end
        end

        // ---------------- T4 backpressure ngau nhien --------------------------------
        $display("--- T4 backpressure");
        slv.aw_dly = -1; slv.w_dly = -1; slv.b_dly = -1; slv.ar_dly = -1; slv.r_dly = -1; slv.rnd_max = 8;
        for (int i = 0; i < 60; i++) begin
            chk_write(2'd2, 32'h3100_0000 + 4 * i, $urandom, $urandom_range(0, 3));
            chk_read (2'd2, 32'h3100_0000 + 4 * i, $urandom_range(0, 3));
        end

        // ---------------- T5 loi ----------------------------------------------------------
        $display("--- T5 SLVERR / DECERR");
        chk_write(2'd2, 32'hE000_0100, 32'h1111_1111);
        chk_read (2'd2, 32'hE000_0100);
        chk_write(2'd2, 32'hF000_0200, 32'h2222_2222);
        chk_read (2'd2, 32'hF000_0200);
        chk_write(2'd0, 32'hE000_0103, 32'h33);
        chk_read (2'd1, 32'hF000_0202);
        chk_read (2'd2, 32'h2000_0000);           // OKAY lai sau loi

        // ---------------- T6 ngau nhien --------------------------------------------------
        $display("--- T6 ngau nhien");
        n0 = n_ack_rise;
        for (int i = 0; i < 500; i++) begin
            reg [31:0] a;
            a = $urandom;
            if ($urandom_range(0, 3) != 0) a[31:28] = $urandom_range(0, 13);
            if ($urandom_range(0, 1)) a[27:8] = 0;   // trung dia chi de doc lai du lieu da ghi
            if ($urandom_range(0, 1)) chk_write($urandom_range(0, 3), a, $urandom, $urandom_range(0, 8));
            else                      chk_read ($urandom_range(0, 3), a, $urandom_range(0, 8));
        end
        check(n_ack_rise - n0 == 500, $sformatf("T6 so xung o_ack = %0d", n_ack_rise - n0));

        // ---------------- T7 reset giua giao dich -----------------------------------------
        $display("--- T7 reset giua giao dich");
        slv.aw_dly = 20; slv.w_dly = 20; slv.ar_dly = 20; slv.rnd_max = 0;
        slv.chk_en = 0;
        chk_write(2'd2, 32'h4000_0000, 32'h7);         // nap tre moi vao slave
        chk_read (2'd2, 32'h4000_0000);
        @(posedge clk); #0.5; i_req = 1; i_op = 2; i_size = 2; i_addr = 32'h4000_0004; i_wdata = 32'h9;
        repeat (5) @(posedge clk); #0.5;
        check(awvalid === 1 && wvalid === 1, "T7 dang ghi");
        rst_n = 0; i_req = 0; #1;
        check(awvalid === 0 && wvalid === 0 && bready === 0 && o_ack === 0 && dut.state === 0, "T7 reset giua ghi");
        #(T * 2); rst_n = 1;
        @(posedge clk); #0.5; i_req = 1; i_op = 1; i_addr = 32'h4000_0000;
        repeat (5) @(posedge clk); #0.5;
        check(arvalid === 1 && rready === 1, "T7 dang doc");
        rst_n = 0; i_req = 0; #1;
        check(arvalid === 0 && rready === 0 && dut.state === 0, "T7 reset giua doc");
        #(T * 2); rst_n = 1;
        repeat (3) @(posedge clk); slv.chk_en = 1;
        slv.aw_dly = 0; slv.ar_dly = 0; slv.w_dly = 0; slv.b_dly = 0; slv.r_dly = 0;
        chk_write(2'd2, 32'h4000_0008, 32'hABCD_0008);
        chk_read (2'd2, 32'h4000_0008);

        // ---------------- T8 trang thai khong hop le (tiem loi) -------------------------
        $display("--- T8 state 6/7 tu ve IDLE");
        for (int st = 6; st < 8; st++) begin
            @(posedge clk); #0.5;
            bad_st = st;
            force dut.state = bad_st;
            @(posedge clk); #0.5;
            release dut.state;
            @(posedge clk); #0.5;
            check(dut.state === 3'd0, $sformatf("T8 state %0d -> IDLE (%0d)", st, dut.state));
        end
        chk_read(2'd2, 32'h4000_0008);

        check(slv.proto_err == 0, $sformatf("loi giao thuc AXI = %0d", slv.proto_err));
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        $display("RESULT: %s", n_fail == 0 ? "PASS" : "FAIL");
        $finish;
    end

    initial begin
        #20_000_000;
        $display("[TB][FAIL] het gio");
        $display("RESULT: FAIL");
        $finish;
    end
endmodule
