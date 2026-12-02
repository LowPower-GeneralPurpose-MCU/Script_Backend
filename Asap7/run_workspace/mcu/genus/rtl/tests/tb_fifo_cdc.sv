`timescale 1ns / 1ps
// =============================================================================
// tb_fifo_cdc.sv - test chuc nang block-level cho cac primitive FIFO / CDC:
//     utils/fifo_sync.v        sync_fifo, sync_ff (OUTREG 0/1)
//     utils/fifo_async.v       async_fifo (ASFIFO_TYPE 0 / 1)
//     utils/bin_gray_convert.v bin2gray_converter, gray2bin_converter
//     utils/cdc_bridge.v       reset_sync, cdc_sync_bit, cdc_sync_vector,
//                              cdc_pulse, cdc_handshake
//     ./run_block_sim.sh fifo_cdc          (COV=1 de lay code coverage)
//
// Tu kiem tra bang mo hinh hang doi (scoreboard):
//   T1  sync_fifo DEPTH 4 / DEPTH 2 x 72 bit: reset, lap day, xa het, co
//       almost/counter moi chu ky, 1000 chu ky ngau nhien
//   T2  sync_ff OUTREG=1 (DEPTH 4, nguong 1) va OUTREG=0 (mac dinh DEPTH 8)
//   T3  async_fifo TYPE 0: wclk 7 / rclk 11 ns (NUM_SYNC_FF 2) va
//       wclk 13 / rclk 5 ns (NUM_SYNC_FF 3): day, rong, luong ngau nhien, reset
//   T4  async_fifo TYPE 1 (full-registered): nhu T3
//   T5  bin2gray / gray2bin: quet het ma 6 bit
//   T6  reset_sync, cdc_sync_bit (2/3 tang), cdc_sync_vector
//   T7  cdc_pulse nhanh -> cham va cham -> nhanh
//   T8  cdc_handshake: 10 goi, ack tre ngau nhien
// =============================================================================

// -----------------------------------------------------------------------------
// Don vi test FIFO dong bo. KIND 0 = sync_fifo, 1 = sync_ff OUTREG=1,
// 2 = sync_ff OUTREG=0.
// -----------------------------------------------------------------------------
module fc_sync_unit #(
    parameter KIND  = 0,
    parameter DW    = 8,
    parameter DEPTH = 4,
    parameter AW    = 2,
    parameter AFT   = 2,
    parameter AET   = 2,
    parameter NCYC  = 1000
)(
    input  wire clk,
    output reg  done = 0,
    output integer np = 0,
    output integer nf = 0
);
    reg           rst_n = 0;
    reg           wv = 0, rv = 0;
    reg  [DW-1:0] din = 0;
    wire [DW-1:0] dout;
    wire          e, f, ae, af, wrdy, rrdy;
    wire [AW:0]   cnt;

    generate
        if (KIND == 0) begin : g_sf
            sync_fifo #(.DATA_WIDTH(DW), .FIFO_DEPTH(DEPTH)) dut (
                .clk(clk), .rst_n(rst_n), .data_i(din), .data_o(dout),
                .wr_valid_i(wv), .rd_valid_i(rv), .empty_o(e), .full_o(f),
                .wr_ready_o(wrdy), .rd_ready_o(rrdy), .almost_empty_o(ae),
                .almost_full_o(af), .counter(cnt));
        end else begin : g_sff
            sync_ff #(.DATA_W(DW), .DEPTH(DEPTH), .AFULL_TH(AFT), .AEMPTY_TH(AET),
                      .OUTREG(KIND == 1 ? 1 : 0), .PTR_W(AW)) dut (
                .clk(clk), .rst_n(rst_n), .wr_en(wv), .wr_data(din), .rd_en(rv),
                .rd_data(dout), .full(f), .empty(e), .almost_full(af),
                .almost_empty(ae), .count(cnt));
            assign wrdy = ~f;
            assign rrdy = ~e;
        end
    endgenerate

    reg [DW-1:0] q[$];
    reg [DW-1:0] last_pop = 0;

    task automatic chk(input bit ok, input string what);
        if (ok) np++;
        else begin
            nf++;
            $display("[TB][FAIL] t=%0t sync KIND%0d D%0d: %s", $time, KIND, DEPTH, what);
        end
    endtask

    // Mo hinh: cap nhat o canh len bang gia tri TRUOC canh
    // (RTL: wr_en = wr_valid & ~full, rd_en = rd_valid & ~empty, tinh tu so muc cu)
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            q.delete();
            last_pop <= 0;
        end else begin
            integer c0;
            c0 = q.size();
            if (rv && c0 > 0)      last_pop <= q.pop_front();
            if (wv && c0 != DEPTH) q.push_back(din);
        end
    end

    // So sanh co / du lieu sau khi on dinh
    always @(negedge clk) if (rst_n) begin
        integer c;
        bit ok;
        c = q.size();
        ok = (e == (c == 0)) && (f == (c == DEPTH)) && (cnt == c) &&
             (wrdy == (c != DEPTH)) && (rrdy == (c != 0));
        if (KIND == 0) ok = ok && (ae == (c == 1)) && (af == (c == DEPTH - 1));
        else           ok = ok && (ae == (c <= AET)) && (af == (c >= DEPTH - AFT));
        if (KIND == 1)      ok = ok && (dout == last_pop);
        else if (c > 0)     ok = ok && (dout == q[0]);
        chk(ok, $sformatf("count=%0d e=%b f=%b ae=%b af=%b cnt=%0d dout=%h", c, e, f, ae, af, cnt, dout));
    end

    function automatic [DW-1:0] rnd();
        reg [DW-1:0] v;
        integer k;
        v = 0;
        for (k = 0; k < DW; k += 32) v = (v << 32) | $urandom;
        return v;
    endfunction

    initial begin
        integer i, pw, pr;
        repeat (3) @(posedge clk);
        #1 rst_n = 1;
        // reset: co mac dinh
        @(negedge clk);
        chk(e && !f && cnt == 0 && wrdy && !rrdy && !(KIND == 0 && ae), "reset defaults");
        // lap day + ghi khi day
        for (i = 0; i < DEPTH + 3; i++) begin
            @(posedge clk); #1 wv = 1; rv = 0; din = rnd();
        end
        // xa het + doc khi rong
        for (i = 0; i < DEPTH + 3; i++) begin
            @(posedge clk); #1 wv = 0; rv = 1;
        end
        // ngau nhien: 4 pha xac suat (ghi nhieu / doc nhieu / can bang / day dac)
        for (i = 0; i < NCYC; i++) begin
            case ((i * 4) / NCYC)
                0: begin pw = 80; pr = 30; end
                1: begin pw = 30; pr = 80; end
                2: begin pw = 60; pr = 60; end
                default: begin pw = 95; pr = 95; end
            endcase
            @(posedge clk); #1;
            wv  = ($urandom_range(99) < pw);
            rv  = ($urandom_range(99) < pr);
            din = rnd();
        end
        // mau 0/1 du moi bit du lieu
        @(posedge clk); #1 wv = 1; rv = 1; din = {DW{1'b1}};
        @(posedge clk); #1 din = {DW{1'b0}};
        @(posedge clk); #1 wv = 0;
        repeat (DEPTH + 2) @(posedge clk);
        #1 rv = 0;
        // reset giua chung khi FIFO dang co du lieu
        wv = 1; din = rnd();
        repeat (2) @(posedge clk);
        #1 wv = 0; rst_n = 0;
        #2 rst_n = 1;
        @(negedge clk);
        chk(e && cnt == 0, "reset giua chung -> rong");
        repeat (2) @(posedge clk);
        done = 1;
    end
endmodule

// -----------------------------------------------------------------------------
// Don vi test FIFO bat dong bo (async_fifo).
// -----------------------------------------------------------------------------
module fc_async_unit #(
    parameter      TYPE  = 0,
    parameter      DEPTH = 8,
    parameter      NSYNC = 2,
    parameter real WP    = 7.0,
    parameter real RP    = 11.0,
    parameter      DW    = 8,
    parameter      NITEM = 600
)(
    output reg     done = 0,
    output integer np = 0,
    output integer nf = 0
);
    reg           wclk = 0, rclk = 0;
    reg           wrst_n = 0, rrst_n = 0;
    reg           wv = 0, rv = 0;
    reg  [DW-1:0] din = 0;
    wire [DW-1:0] dout;
    wire          e, f, wrdy, rrdy, ae, af;

    always #(WP / 2.0) wclk = ~wclk;
    always #(RP / 2.0) rclk = ~rclk;

    async_fifo #(.ASFIFO_TYPE(TYPE), .DATA_WIDTH(DW), .FIFO_DEPTH(DEPTH), .NUM_SYNC_FF(NSYNC)) dut (
        .clk_wr_domain(wclk), .clk_rd_domain(rclk), .data_i(din), .data_o(dout),
        .wr_valid_i(wv), .rd_valid_i(rv), .empty_o(e), .full_o(f),
        .wr_ready_o(wrdy), .rd_ready_o(rrdy), .almost_empty_o(ae), .almost_full_o(af),
        .wrst_n(wrst_n), .rrst_n(rrst_n));

    reg [DW-1:0] q[$];
    integer nread = 0;
    bit seen_af = 0, seen_ae = 0, seen_full = 0;

    task automatic chk(input bit ok, input string what);
        if (ok) np++;
        else begin
            nf++;
            $display("[TB][FAIL] t=%0t async TYPE%0d D%0d S%0d: %s", $time, TYPE, DEPTH, NSYNC, what);
        end
    endtask

    // scoreboard
    // full_o tinh tu con tro doc DA DONG BO (tre) nen co the bao day som
    // (bi quan) - hop le. Dieu cam: nhan ghi khi da co DEPTH muc (tran).
    always @(posedge wclk) if (wrst_n && wv && wrdy) begin
        if (q.size() >= DEPTH) chk(0, "ghi tran: nhan ghi khi da co DEPTH muc");
        q.push_back(din);
    end
    always @(posedge rclk) if (rrst_n && rv && rrdy) begin
        if (q.size() == 0) chk(0, "doc khi mo hinh rong");
        else chk(dout == q.pop_front(), $sformatf("du lieu doc %h sai thu tu", dout));
        nread++;
    end
    // bat bien: ready va co day/rong bu nhau; theo doi co almost
    always @(negedge wclk) if (wrst_n) begin
        if (wrdy == f) chk(0, "wr_ready_o == full_o");
        if (af) seen_af = 1;
        if (f)  seen_full = 1;
    end
    always @(negedge rclk) if (rrst_n) begin
        if (rrdy == e) chk(0, "rd_ready_o == empty_o");
        if (ae) seen_ae = 1;
        if (rrdy && q.size() == 0) chk(0, "rd_ready_o khi khong co du lieu");
    end

    task automatic do_reset();
        wv = 0; rv = 0;
        wrst_n = 0; rrst_n = 0;
        q.delete();
        #(3 * (WP > RP ? WP : RP));
        wrst_n = 1; rrst_n = 1;
        repeat (NSYNC + 4) @(posedge rclk);
        @(negedge rclk);
        chk(e && !rrdy, "sau reset: empty_o=1 rd_ready_o=0");
        @(negedge wclk);
        chk(!f && wrdy, "sau reset: full_o=0 wr_ready_o=1");
    endtask

    task automatic wr_items(input integer n, input integer idle_max);
        integer k;
        for (k = 0; k < n; k++) begin
            @(posedge wclk); #0.5;
            wv = 1; din = $urandom;
            do @(posedge wclk); while (!wrdy);
            #0.5 wv = 0;
            repeat ($urandom_range(idle_max)) @(posedge wclk);
        end
    endtask

    initial begin
        integer n0, stall, t;
        do_reset();
        // Lap day: khong doc
        n0 = 0; stall = 0;
        while (stall < 8 && n0 < 4 * DEPTH) begin
            @(posedge wclk); #0.5;
            wv = 1; din = $urandom;
            @(posedge wclk);
            if (wrdy) n0++; else stall++;
            #0.5 wv = 0;
        end
        chk(q.size() >= DEPTH - 1 && q.size() <= DEPTH, $sformatf("so muc khi day = %0d", q.size()));
        @(negedge wclk);
        chk(f && !wrdy, "day: full_o=1 wr_ready_o=0");
        chk(seen_af, "almost_full_o da len");
        // Xa het
        @(posedge rclk); #0.5 rv = 1;
        t = 0;
        while ((q.size() > 0 || !e) && t < 20 * DEPTH) begin @(posedge rclk); t++; end
        repeat (4) @(posedge rclk);
        #0.5 rv = 0;
        @(negedge rclk);
        chk(e && !rrdy && q.size() == 0, "rong sau khi xa het");
        chk(seen_ae, "almost_empty_o da len");
        // Luong ngau nhien: nua dau doc cham (hay day), nua sau doc nhanh
        nread = 0;
        fork
            begin
                wr_items(NITEM / 2, 1);
                wr_items(NITEM / 2, 4);
            end
            begin
                while (nread < NITEM) begin
                    @(posedge rclk); #0.5;
                    rv = (nread < NITEM / 2) ? ($urandom_range(99) < 25) : ($urandom_range(99) < 90);
                end
                #0.5 rv = 0;
            end
        join
        chk(q.size() == 0 && nread == NITEM, $sformatf("luong ngau nhien: doc %0d / %0d", nread, NITEM));
        chk(seen_full, "da gap full_o trong luong ngau nhien");
        // Reset giua chung khi con du lieu
        wr_items(3, 0);
        #(4 * RP);
        do_reset();
        nread = 0;
        fork
            wr_items(5, 2);
            begin
                @(posedge rclk); #0.5 rv = 1;
                while (nread < 5) @(posedge rclk);
                #0.5 rv = 0;
            end
        join
        chk(q.size() == 0, "luong sau reset giua chung");
        repeat (4) @(posedge rclk);
        done = 1;
    end
endmodule

// -----------------------------------------------------------------------------
module tb_fifo_cdc;
    localparam real TA = 10.0, TS = 7.0, TD = 11.0;
    reg clk_a = 0, clk_s = 0, clk_d = 0;
    always #(TA / 2) clk_a = ~clk_a;
    always #(TS / 2) clk_s = ~clk_s;
    always #(TD / 2) clk_d = ~clk_d;

    integer n_pass = 0, n_fail = 0;
    task automatic check(input bit ok, input string what);
        if (ok) n_pass++;
        else begin
            n_fail++;
            $display("[TB][FAIL] t=%0t %s", $time, what);
        end
    endtask

    // ---- T1/T2: FIFO dong bo ----------------------------------------------
    wire [6:0] u_done;
    integer    u_np [0:6];
    integer    u_nf [0:6];
    fc_sync_unit #(.KIND(0), .DW(8),  .DEPTH(4), .AW(2))                     u_sf4  (clk_a, u_done[0], u_np[0], u_nf[0]);
    fc_sync_unit #(.KIND(0), .DW(72), .DEPTH(2), .AW(1))                     u_sf2  (clk_a, u_done[1], u_np[1], u_nf[1]);
    fc_sync_unit #(.KIND(1), .DW(16), .DEPTH(4), .AW(2), .AFT(1), .AET(1))   u_sff_r(clk_a, u_done[2], u_np[2], u_nf[2]);
    fc_sync_unit #(.KIND(2), .DW(32), .DEPTH(8), .AW(3), .AFT(2), .AET(2))   u_sff_c(clk_a, u_done[3], u_np[3], u_nf[3]);
    // ---- T3/T4: FIFO bat dong bo ------------------------------------------
    fc_async_unit #(.TYPE(0), .DEPTH(8), .NSYNC(2), .WP(7.0),  .RP(11.0)) u_af0 (u_done[4], u_np[4], u_nf[4]);
    fc_async_unit #(.TYPE(0), .DEPTH(4), .NSYNC(3), .WP(13.0), .RP(5.0))  u_af0b(u_done[5], u_np[5], u_nf[5]);
    fc_async_unit #(.TYPE(1), .DEPTH(8), .NSYNC(2), .WP(7.0),  .RP(11.0)) u_af1 (u_done[6], u_np[6], u_nf[6]);

    // ---- T5: bin <-> gray ---------------------------------------------------
    reg  [5:0] gb = 0;
    wire [5:0] gg, gbb;
    bin2gray_converter #(.DATA_WIDTH(6)) u_b2g (.bin_i(gb), .gray_o(gg));
    gray2bin_converter #(.DATA_WIDTH(6)) u_g2b (.gray_i(gg), .bin_o(gbb));

    // ---- T6: reset_sync / sync_bit / sync_vector ----------------------------
    reg        rs_in = 0;
    wire       rs_out;
    reset_sync u_rs (.clk(clk_a), .rst_in_n(rs_in), .rst_out_n(rs_out));

    reg        sb_rst = 0, sb_d = 0;
    wire       sb_q2, sb_q3;
    reg  [7:0] sv_d = 0;
    wire [7:0] sv_q;
    cdc_sync_bit #(.STAGES(2))              u_sb2 (.clk_dst(clk_a), .rst_dst_n(sb_rst), .d_in(sb_d), .q_out(sb_q2));
    cdc_sync_bit #(.STAGES(3))              u_sb3 (.clk_dst(clk_a), .rst_dst_n(sb_rst), .d_in(sb_d), .q_out(sb_q3));
    cdc_sync_vector #(.WIDTH(8), .STAGES(2)) u_sv  (.clk_dst(clk_a), .rst_dst_n(sb_rst), .d_in(sv_d), .q_out(sv_q));

    // ---- T7: cdc_pulse ------------------------------------------------------
    reg  cp_rst = 0, p_sd = 0, p_ds = 0;
    wire p_sd_o, p_ds_o;
    cdc_pulse u_p_sd (.clk_src(clk_s), .rst_src_n(cp_rst), .pulse_src(p_sd),
                      .clk_dst(clk_d), .rst_dst_n(cp_rst), .pulse_dst(p_sd_o));
    cdc_pulse u_p_ds (.clk_src(clk_d), .rst_src_n(cp_rst), .pulse_src(p_ds),
                      .clk_dst(clk_s), .rst_dst_n(cp_rst), .pulse_dst(p_ds_o));
    integer cnt_sd = 0, cnt_ds = 0;
    reg     p_sd_o_d = 0, p_ds_o_d = 0;
    always @(posedge clk_d) begin
        if (p_sd_o) cnt_sd++;
        if (p_sd_o && p_sd_o_d) check(0, "cdc_pulse s->d: xung dst rong > 1 chu ky");
        p_sd_o_d <= p_sd_o;
    end
    always @(posedge clk_s) begin
        if (p_ds_o) cnt_ds++;
        if (p_ds_o && p_ds_o_d) check(0, "cdc_pulse d->s: xung dst rong > 1 chu ky");
        p_ds_o_d <= p_ds_o;
    end

    // ---- T8: cdc_handshake --------------------------------------------------
    reg  [31:0] hs_dsrc = 0;
    reg         hs_req = 0, hs_ack_dst = 0;
    wire        hs_ack_src, hs_valid;
    wire [31:0] hs_ddst;
    reg  [31:0] hs_sent [0:9];
    cdc_handshake #(.DATA_WIDTH(32)) u_hs (
        .clk_src(clk_s), .rst_src_n(cp_rst), .data_src(hs_dsrc), .req_src(hs_req), .ack_src(hs_ack_src),
        .clk_dst(clk_d), .rst_dst_n(cp_rst), .data_dst(hs_ddst), .valid_dst(hs_valid), .ack_dst(hs_ack_dst));

    // ---- chuoi test ---------------------------------------------------------
    initial begin
        integer i, k, w;
        reg [5:0] g_prev;

        // T5
        g_prev = 0;
        for (i = 0; i < 64; i++) begin
            gb = i[5:0]; #1;
            check(gg == (gb ^ (gb >> 1)), $sformatf("bin2gray(%0d)=%b", i, gg));
            check(gbb == gb, $sformatf("gray2bin(bin2gray(%0d))=%0d", i, gbb));
            if (i > 0) check($countones(gg ^ g_prev) == 1, $sformatf("gray %0d -> %0d khac > 1 bit", i - 1, i));
            g_prev = gg;
        end
        gb = 6'h3F; #1; gb = 6'h00; #1;

        // T6: reset_sync - nha dong bo sau 2 canh, assert bat dong bo giua chu ky
        @(posedge clk_a); #3;
        rs_in = 1;
        @(posedge clk_a); #1;
        check(rs_out == 0, "reset_sync: van 0 sau 1 canh");
        @(posedge clk_a); #1;
        check(rs_out == 1, "reset_sync: len 1 sau 2 canh");
        #2 rs_in = 0; #0.1;
        check(rs_out == 0, "reset_sync: xuong 0 ngay (bat dong bo)");
        @(negedge clk_a) rs_in = 1;
        @(posedge clk_a); @(posedge clk_a); #1;
        check(rs_out == 1, "reset_sync: 1 lai sau 2 canh");

        // T6: cdc_sync_bit 2/3 tang, cdc_sync_vector
        @(negedge clk_a) sb_rst = 1;
        for (i = 0; i < 6; i++) begin
            @(negedge clk_a);
            sb_d = ~sb_d;
            sv_d = (i == 0) ? 8'hFF : (i == 1) ? 8'h00 : (i == 2) ? 8'hA5 : $urandom;
            @(posedge clk_a); #1;
            check(sb_q2 != sb_d && sb_q3 != sb_d, "sync_bit: chua doi sau 1 canh");
            @(posedge clk_a); #1;
            check(sb_q2 == sb_d && sb_q3 != sb_d, "sync_bit: STAGES2 doi sau 2 canh, STAGES3 chua");
            check(sv_q == sv_d, $sformatf("sync_vector: q=%h d=%h", sv_q, sv_d));
            @(posedge clk_a); #1;
            check(sb_q3 == sb_d, "sync_bit: STAGES3 doi sau 3 canh");
        end
        sb_rst = 0; #1;
        check(sb_q2 == 0 && sb_q3 == 0 && sv_q == 0, "sync: reset bat dong bo");

        // T7: cdc_pulse
        cp_rst = 0; #20 cp_rst = 1;
        fork
            for (k = 0; k < 20; k++) begin
                @(posedge clk_s); #0.5 p_sd = 1;
                @(posedge clk_s); #0.5 p_sd = 0;
                repeat (8) @(posedge clk_s);
            end
            begin : pds
                integer kk;
                for (kk = 0; kk < 20; kk++) begin
                    @(posedge clk_d); #0.5 p_ds = 1;
                    @(posedge clk_d); #0.5 p_ds = 0;
                    repeat (4) @(posedge clk_d);
                end
            end
        join
        repeat (6) @(posedge clk_d);
        check(cnt_sd == 20, $sformatf("cdc_pulse s->d: %0d xung (can 20)", cnt_sd));
        check(cnt_ds == 20, $sformatf("cdc_pulse d->s: %0d xung (can 20)", cnt_ds));

        // T8: cdc_handshake
        for (k = 0; k < 10; k++) hs_sent[k] = (k == 0) ? 32'hFFFF_FFFF : (k == 1) ? 32'h0 : $urandom;
        fork
            begin : hs_src
                integer ks;
                for (ks = 0; ks < 10; ks++) begin
                    @(posedge clk_s); #0.5;
                    hs_dsrc = hs_sent[ks]; hs_req = 1;
                    @(posedge clk_s); #0.5 hs_dsrc = ~hs_sent[ks];   // da chot: doi de chung minh
                    do @(posedge clk_s); while (!hs_ack_src);
                    repeat (ks % 3) @(posedge clk_s);              // giu req qua ack (nhanh !ack_src)
                    #0.5 hs_req = 0;
                    do @(posedge clk_s); while (hs_ack_src);
                end
            end
            begin : hs_dst
                for (w = 0; w < 10; w++) begin
                    do @(posedge clk_d); while (!hs_valid);
                    check(hs_ddst == hs_sent[w], $sformatf("handshake goi %0d data=%h (can %h)", w, hs_ddst, hs_sent[w]));
                    repeat ($urandom_range(3)) @(posedge clk_d);
                    #0.5 hs_ack_dst = 1;
                    @(posedge clk_d); #0.5 hs_ack_dst = 0;
                    @(posedge clk_d); #1;
                    check(!hs_valid, "handshake: valid_dst ha sau ack");
                end
                // ack khi khong co req: khong lam gi
                #0.5 hs_ack_dst = 1;
                repeat (3) @(posedge clk_d);
                #0.5 hs_ack_dst = 0;
            end
        join
        repeat (8) @(posedge clk_d);
        check(!hs_valid && !hs_ack_src, "handshake: ve nghi");

        // cho cac don vi FIFO
        wait (&u_done);
        for (i = 0; i < 7; i++) begin
            n_pass += u_np[i];
            n_fail += u_nf[i];
        end
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        $display("RESULT: %s", (n_fail == 0 && n_pass > 0) ? "PASS" : "FAIL");
        $finish;
    end

    initial begin
        #5_000_000;
        $display("[TB][FAIL] timeout");
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail + 1);
        $display("RESULT: FAIL");
        $finish;
    end
endmodule
