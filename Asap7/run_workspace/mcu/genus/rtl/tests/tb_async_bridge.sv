`timescale 1ns / 1ps
// =============================================================================
// tb_async_bridge.sv - test chuc nang block-level cho hai cau CDC:
//     bus/apb_interconnect/apb_async_bridge.v
//     bus/axi_interconnect/axi_async_bridge.v
//     ./run_block_sim.sh async_bridge        (COV=1 de lay code coverage)
//
// Hai cau goi `cdc_async_fifo_wrapper` - module nay da bi GO khoi
// utils/cdc_bridge.v ngay 2026-09-11 (SoC chi con mot clock, hai cau khong con
// duoc instance). De test duoc, tb cung cap mot wrapper MO HINH boc async_fifo
// TYPE 0 (FWFT: rdata hop le khi !rempty), depth = 2^DEPTH_LOG2.
//
//   T1/T2  apb_async_bridge s_clk 10 / m_clk 7 ns: reset, ghi, doc lai, pslverr,
//          wait state ngau nhien phia m, 100 lenh ngau nhien, dem so giao dich
//          phia m == phia s, khong pready gia
//   T3     apb_async_bridge s_clk 7 / m_clk 13 ns: nhu tren
//   T4     axi_async_bridge s 5 / m 7 ns, DEPTH_LOG2 2: 5 kenh AW/W/B/AR/R moi
//          kenh 300 muc ngau nhien, ben nhan dung ready lau (FIFO day),
//          scoreboard tung bit, valid/payload on dinh khi !ready
//   T5     axi_async_bridge s 9 / m 4 ns, DEPTH_LOG2 mac dinh 4: nhu tren
// =============================================================================

// ---- Mo hinh thay cho module da bi go khoi RTL ------------------------------
module cdc_async_fifo_wrapper #(
    parameter DATA_WIDTH = 8,
    parameter DEPTH_LOG2 = 4
)(
    input  wire                  wclk,
    input  wire                  wrst_n,
    input  wire                  wen,
    input  wire [DATA_WIDTH-1:0] wdata,
    output wire                  wfull,
    input  wire                  rclk,
    input  wire                  rrst_n,
    input  wire                  ren,
    output wire [DATA_WIDTH-1:0] rdata,
    output wire                  rempty
);
    async_fifo #(.ASFIFO_TYPE(0), .DATA_WIDTH(DATA_WIDTH), .FIFO_DEPTH(1 << DEPTH_LOG2)) u_fifo (
        .clk_wr_domain(wclk), .clk_rd_domain(rclk), .data_i(wdata), .data_o(rdata),
        .wr_valid_i(wen), .rd_valid_i(ren), .empty_o(rempty), .full_o(wfull),
        .wr_ready_o(), .rd_ready_o(), .almost_empty_o(), .almost_full_o(),
        .wrst_n(wrst_n), .rrst_n(rrst_n));
endmodule

// -----------------------------------------------------------------------------
// Don vi test apb_async_bridge
// -----------------------------------------------------------------------------
module ab_apb_unit #(
    parameter real SP = 10.0,
    parameter real MP = 7.0,
    parameter      NRAND = 100
)(
    output reg     done = 0,
    output integer np = 0,
    output integer nf = 0
);
    reg s_clk = 0, m_clk = 0, s_rst_n = 0, m_rst_n = 0;
    always #(SP / 2.0) s_clk = ~s_clk;
    always #(MP / 2.0) m_clk = ~m_clk;

    reg         s_psel = 0, s_penable = 0, s_pwrite = 0;
    reg  [31:0] s_paddr = 0, s_pwdata = 0;
    wire [31:0] s_prdata;
    wire        s_pslverr, s_pready;
    wire        m_psel, m_penable, m_pwrite;
    wire [31:0] m_paddr, m_pwdata;
    reg  [31:0] m_prdata = 0;
    reg         m_pslverr = 0, m_pready = 0;

    apb_async_bridge dut (
        .s_clk(s_clk), .s_rst_n(s_rst_n), .s_apb_psel(s_psel), .s_apb_penable(s_penable),
        .s_apb_pwrite(s_pwrite), .s_apb_paddr(s_paddr), .s_apb_pwdata(s_pwdata),
        .s_apb_prdata(s_prdata), .s_apb_pslverr(s_pslverr), .s_apb_pready(s_pready),
        .m_clk(m_clk), .m_rst_n(m_rst_n), .m_apb_psel(m_psel), .m_apb_penable(m_penable),
        .m_apb_pwrite(m_pwrite), .m_apb_paddr(m_paddr), .m_apb_pwdata(m_pwdata),
        .m_apb_prdata(m_prdata), .m_apb_pslverr(m_pslverr), .m_apb_pready(m_pready));

    task automatic chk(input bit ok, input string what);
        if (ok) np++;
        else begin
            nf++;
            $display("[TB][FAIL] t=%0t apb_async S%0.0f/M%0.0f: %s", $time, SP, MP, what);
        end
    endtask

    // ---- Slave APB phia m: 64 thanh ghi, paddr[11:8]=F bao loi, cho 0..4 ----
    reg [31:0] mem [0:63];
    reg [31:0] ref_mem [0:63];
    integer n_m = 0, n_s = 0, wcnt = 0;
    reg [31:0] setup_addr;
    initial for (int i = 0; i < 64; i++) begin mem[i] = 0; ref_mem[i] = 0; end
    always @(posedge m_clk) begin
        if (m_pready) m_pready <= 0;
        else if (m_psel && m_penable) begin
            if (wcnt == 0) begin
                m_pready  <= 1;
                n_m++;
                m_pslverr <= (m_paddr[11:8] == 4'hF);
                if (m_paddr[11:8] != 4'hF) begin
                    if (m_pwrite) mem[m_paddr[7:2]] <= m_pwdata;
                    else          m_prdata <= mem[m_paddr[7:2]];
                end else m_prdata <= $urandom;
                wcnt = $urandom_range(4);
            end else wcnt--;
        end
    end
    // giao thuc APB phia m
    reg m_psel_q = 0;
    always @(posedge m_clk) if (m_rst_n) begin
        if (m_penable && !m_psel) chk(0, "m: penable khi psel=0");
        if (m_psel && !m_psel_q) setup_addr = m_paddr;
        if (m_psel && m_penable && m_paddr !== setup_addr) chk(0, "m: paddr doi trong giao dich");
        if (m_psel && !m_psel_q && m_penable) chk(0, "m: penable o pha setup");
        m_psel_q <= m_psel;
    end
    // khong co pready gia o phia s
    always @(posedge s_clk) if (s_rst_n && s_pready && !(s_psel && s_penable))
        chk(0, "s: pready khi khong co giao dich");

    // ---- Master APB phia s ----------------------------------------------------
    task automatic apb(input bit wr, input [31:0] addr, input [31:0] wd,
                       output [31:0] rd, output bit err);
        @(posedge s_clk); #0.5;
        s_psel = 1; s_penable = 0; s_pwrite = wr; s_paddr = addr; s_pwdata = wd;
        @(posedge s_clk); #0.5;
        s_penable = 1;
        do @(posedge s_clk); while (!s_pready);
        rd = s_prdata; err = s_pslverr;
        n_s++;
        #0.5 s_psel = 0; s_penable = 0;
        s_pwdata = ~s_pwdata;  // doi bus nhan roi
    endtask

    initial begin
        reg [31:0] rd, a, d;
        bit e;
        integer i, idx;
        #(3 * SP) s_rst_n = 1; m_rst_n = 1;
        @(negedge s_clk);
        chk(!s_pready && !s_pslverr && s_prdata == 0, "reset phia s");
        chk(!m_psel && !m_penable, "reset phia m");
        // ghi 16 thanh ghi roi doc lai
        for (i = 0; i < 16; i++) begin
            d = (i == 0) ? 32'hFFFF_FFFF : (i == 1) ? 32'h0 : $urandom;
            ref_mem[i] = d;
            apb(1, i * 4, d, rd, e);
            chk(!e, $sformatf("ghi %0d: pslverr", i));
        end
        for (i = 0; i < 16; i++) begin
            apb(0, i * 4, 0, rd, e);
            chk(!e && rd == ref_mem[i], $sformatf("doc %0d: %h can %h", i, rd, ref_mem[i]));
        end
        // loi
        apb(1, 32'h0000_0F04, 32'h1234_5678, rd, e);
        chk(e, "ghi 0xF04: can pslverr");
        apb(0, 32'hFFFF_FF00, 0, rd, e);
        chk(e, "doc 0xFFFFFF00: can pslverr");
        apb(0, 32'h4, 0, rd, e);
        chk(!e && rd == ref_mem[1], "doc sau loi: pslverr ve 0");
        // ngau nhien
        for (i = 0; i < NRAND; i++) begin
            idx = $urandom_range(63);
            a = {$urandom, idx[5:0], 2'b00} | ($urandom & 32'h3);   // ca bit [1:0] cung lat
            a[11:8] = ($urandom_range(9) == 0) ? 4'hF : $urandom_range(14);
            if ($urandom_range(1)) begin
                d = $urandom;
                apb(1, a, d, rd, e);
                if (a[11:8] != 4'hF) ref_mem[idx] = d;
            end else begin
                apb(0, a, 0, rd, e);
                if (a[11:8] != 4'hF) chk(rd == ref_mem[idx], $sformatf("doc ngau nhien %h: %h can %h", a, rd, ref_mem[idx]));
            end
            chk(e == (a[11:8] == 4'hF), $sformatf("pslverr %b o dia chi %h", e, a));
            repeat ($urandom_range(2)) @(posedge s_clk);
        end
        repeat (30) @(posedge m_clk);
        chk(n_m == n_s, $sformatf("so giao dich phia m %0d != phia s %0d (lap lenh)", n_m, n_s));
        done = 1;
    end
endmodule

// -----------------------------------------------------------------------------
// Mot kenh luong valid/ready: phat N muc ngau nhien o phia nguon, nhan va so
// sanh o phia dich. Phia dich dung ready lau luc dau de FIFO day.
// -----------------------------------------------------------------------------
module ab_stream #(
    parameter W  = 8,
    parameter N  = 300,
    parameter ID = 0
)(
    input  wire         sclk,
    input  wire         dclk,
    input  wire         go,
    output reg          sv = 0,
    output reg  [W-1:0] sd = 0,
    input  wire         sr,
    input  wire         dv,
    input  wire [W-1:0] dd,
    output reg          dr = 0,
    output reg          done = 0,
    output integer      np = 0,
    output integer      nf = 0
);
    reg [W-1:0] q[$];
    integer nrx = 0;

    task automatic chk(input bit ok, input string what);
        if (ok) np++;
        else begin
            nf++;
            $display("[TB][FAIL] t=%0t kenh %0d: %s", $time, ID, what);
        end
    endtask

    function automatic [W-1:0] rnd();
        reg [W-1:0] v;
        v = 0;
        for (int k = 0; k < W; k += 32) v = (v << 32) | $urandom;
        return v;
    endfunction

    always @(posedge sclk) if (go && sv && sr) q.push_back(sd);

    reg         dv_q = 0, dr_q = 0;
    reg [W-1:0] dd_q;
    always @(posedge dclk) if (go) begin
        if (dv && dr) begin
            if (q.size() == 0) chk(0, "nhan khi mo hinh rong");
            else chk(dd == q.pop_front(), $sformatf("du lieu %h sai", dd));
            nrx++;
        end
        if (dv_q && !dr_q && !(dv && dd == dd_q)) chk(0, "valid/payload doi khi !ready");
        dv_q <= dv; dr_q <= dr; dd_q <= dd;
    end

    initial begin
        integer i;
        wait (go);
        fork
            for (i = 0; i < N; i++) begin
                @(posedge sclk); #0.3;
                sv = 1;
                sd = (i == 0) ? {W{1'b1}} : (i == 1) ? {W{1'b0}} : rnd();
                do @(posedge sclk); while (!sr);
                #0.3 sv = 0;
                repeat ($urandom_range(i < N / 2 ? 0 : 2)) @(posedge sclk);
            end
            begin
                repeat (40) @(posedge dclk);        // dung lau: FIFO day
                while (nrx < N) begin
                    @(posedge dclk); #0.3;
                    dr = (nrx < N / 3) ? ($urandom_range(99) < 20) : ($urandom_range(99) < 90);
                end
                #0.3 dr = 0;
            end
        join
        chk(nrx == N && q.size() == 0, $sformatf("nhan %0d / %0d muc", nrx, N));
        done = 1;
    end
endmodule

// -----------------------------------------------------------------------------
// Don vi test axi_async_bridge: 5 kenh doc lap
// -----------------------------------------------------------------------------
module ab_axi_unit #(
    parameter real SP = 5.0,
    parameter real MP = 7.0,
    parameter      DL = 2
)(
    output wire    done,
    output integer np,
    output integer nf
);
    reg s_clk = 0, m_clk = 0, s_rst_n = 0, m_rst_n = 0, go = 0;
    always #(SP / 2.0) s_clk = ~s_clk;
    always #(MP / 2.0) m_clk = ~m_clk;

    // phia s (nguon AW/W/AR, dich B/R)
    wire [52:0] aw_s, ar_s;  wire aw_sv, ar_sv, aw_sr, ar_sr;
    wire [36:0] w_s;         wire w_sv, w_sr;
    wire [6:0]  b_s;         wire b_sv, b_sr;
    wire [39:0] r_s;         wire r_sv, r_sr;
    // phia m (dich AW/W/AR, nguon B/R)
    wire [52:0] aw_m, ar_m;  wire aw_mv, ar_mv, aw_mr, ar_mr;
    wire [36:0] w_m;         wire w_mv, w_mr;
    wire [6:0]  b_m;         wire b_mv, b_mr;
    wire [39:0] r_m;         wire r_mv, r_mr;

    axi_async_bridge #(.AW_DEPTH_LOG2(DL), .W_DEPTH_LOG2(DL), .B_DEPTH_LOG2(DL),
                       .AR_DEPTH_LOG2(DL), .R_DEPTH_LOG2(DL)) dut (
        .s_clk(s_clk), .s_rst_n(s_rst_n),
        .s_axi_awid(aw_s[52:48]), .s_axi_awaddr(aw_s[47:16]), .s_axi_awlen(aw_s[15:8]),
        .s_axi_awsize(aw_s[7:5]), .s_axi_awburst(aw_s[4:3]), .s_axi_awprot(aw_s[2:0]),
        .s_axi_awvalid(aw_sv), .s_axi_awready(aw_sr),
        .s_axi_wdata(w_s[36:5]), .s_axi_wstrb(w_s[4:1]), .s_axi_wlast(w_s[0]),
        .s_axi_wvalid(w_sv), .s_axi_wready(w_sr),
        .s_axi_bid(b_s[6:2]), .s_axi_bresp(b_s[1:0]), .s_axi_bvalid(b_sv), .s_axi_bready(b_sr),
        .s_axi_arid(ar_s[52:48]), .s_axi_araddr(ar_s[47:16]), .s_axi_arlen(ar_s[15:8]),
        .s_axi_arsize(ar_s[7:5]), .s_axi_arburst(ar_s[4:3]), .s_axi_arprot(ar_s[2:0]),
        .s_axi_arvalid(ar_sv), .s_axi_arready(ar_sr),
        .s_axi_rid(r_s[39:35]), .s_axi_rdata(r_s[34:3]), .s_axi_rresp(r_s[2:1]), .s_axi_rlast(r_s[0]),
        .s_axi_rvalid(r_sv), .s_axi_rready(r_sr),
        .m_clk(m_clk), .m_rst_n(m_rst_n),
        .m_axi_awid(aw_m[52:48]), .m_axi_awaddr(aw_m[47:16]), .m_axi_awlen(aw_m[15:8]),
        .m_axi_awsize(aw_m[7:5]), .m_axi_awburst(aw_m[4:3]), .m_axi_awprot(aw_m[2:0]),
        .m_axi_awvalid(aw_mv), .m_axi_awready(aw_mr),
        .m_axi_wdata(w_m[36:5]), .m_axi_wstrb(w_m[4:1]), .m_axi_wlast(w_m[0]),
        .m_axi_wvalid(w_mv), .m_axi_wready(w_mr),
        .m_axi_bid(b_m[6:2]), .m_axi_bresp(b_m[1:0]), .m_axi_bvalid(b_mv), .m_axi_bready(b_mr),
        .m_axi_arid(ar_m[52:48]), .m_axi_araddr(ar_m[47:16]), .m_axi_arlen(ar_m[15:8]),
        .m_axi_arsize(ar_m[7:5]), .m_axi_arburst(ar_m[4:3]), .m_axi_arprot(ar_m[2:0]),
        .m_axi_arvalid(ar_mv), .m_axi_arready(ar_mr),
        .m_axi_rid(r_m[39:35]), .m_axi_rdata(r_m[34:3]), .m_axi_rresp(r_m[2:1]), .m_axi_rlast(r_m[0]),
        .m_axi_rvalid(r_mv), .m_axi_rready(r_mr));

    wire [4:0] d;
    integer    p [0:4];
    integer    f [0:4];
    ab_stream #(.W(53), .ID(0)) u_aw (s_clk, m_clk, go, aw_sv, aw_s, aw_sr, aw_mv, aw_m, aw_mr, d[0], p[0], f[0]);
    ab_stream #(.W(37), .ID(1)) u_w  (s_clk, m_clk, go, w_sv,  w_s,  w_sr,  w_mv,  w_m,  w_mr,  d[1], p[1], f[1]);
    ab_stream #(.W(7),  .ID(2)) u_b  (m_clk, s_clk, go, b_mv,  b_m,  b_mr,  b_sv,  b_s,  b_sr,  d[2], p[2], f[2]);
    ab_stream #(.W(53), .ID(3)) u_ar (s_clk, m_clk, go, ar_sv, ar_s, ar_sr, ar_mv, ar_m, ar_mr, d[3], p[3], f[3]);
    ab_stream #(.W(40), .ID(4)) u_r  (m_clk, s_clk, go, r_mv,  r_m,  r_mr,  r_sv,  r_s,  r_sr,  d[4], p[4], f[4]);

    integer np0 = 0, nf0 = 0;
    assign done = &d;
    always @* begin
        np = np0 + p[0] + p[1] + p[2] + p[3] + p[4];
        nf = nf0 + f[0] + f[1] + f[2] + f[3] + f[4];
    end

    initial begin
        #(4 * (SP > MP ? SP : MP)) s_rst_n = 1; m_rst_n = 1;
        repeat (6) @(posedge s_clk);
        // sau reset: moi FIFO rong -> valid ra = 0, ready vao = 1
        if (!aw_mv && !w_mv && !ar_mv && !b_sv && !r_sv && aw_sr && w_sr && ar_sr && b_mr && r_mr) np0++;
        else begin nf0++; $display("[TB][FAIL] axi_async S%0.0f/M%0.0f: trang thai sau reset", SP, MP); end
        go = 1;
    end
endmodule

// -----------------------------------------------------------------------------
module tb_async_bridge;
    wire [3:0] u_done;
    integer    u_np [0:3];
    integer    u_nf [0:3];

    ab_apb_unit #(.SP(10.0), .MP(7.0))           u_apb0 (u_done[0], u_np[0], u_nf[0]);
    ab_apb_unit #(.SP(7.0),  .MP(13.0))          u_apb1 (u_done[1], u_np[1], u_nf[1]);
    ab_axi_unit #(.SP(5.0),  .MP(7.0), .DL(2))   u_axi0 (u_done[2], u_np[2], u_nf[2]);
    ab_axi_unit #(.SP(9.0),  .MP(4.0), .DL(4))   u_axi1 (u_done[3], u_np[3], u_nf[3]);

    initial begin
        integer n_pass, n_fail;
        wait (&u_done);
        #100;
        n_pass = 0; n_fail = 0;
        for (int i = 0; i < 4; i++) begin n_pass += u_np[i]; n_fail += u_nf[i]; end
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        $display("RESULT: %s", (n_fail == 0 && n_pass > 0) ? "PASS" : "FAIL");
        $finish;
    end

    initial begin
        #2_000_000;
        $display("[TB][FAIL] timeout (done=%b)", u_done);
        $display("PASS COUNT = 0  FAIL COUNT = 1");
        $display("RESULT: FAIL");
        $finish;
    end
endmodule
