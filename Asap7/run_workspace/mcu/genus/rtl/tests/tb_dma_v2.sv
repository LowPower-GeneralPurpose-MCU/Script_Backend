`timescale 1ns / 1ps
`ifndef DMA_DEFINES_VH
`include "dma_defines.vh"
`endif

// =============================================================================
// tb_dma_v2.sv - test chuc nang block-level cho DMA v2
//     COV=1 bash run_block_sim.sh dma_v2
//
// DUT: interrupt/dma/dma_align.v, dma_iopmp.v, dma_channel.v (ban v2).
// Mo rong tu tests/tb_dma.sv (khong sua file do).  KHONG dung dma_core.v
// (giu module dma_channel CU trung ten).
//
// Tu kiem tra: moi transfer cua dma_channel duoc so voi mo hinh vang
// (gold = anh bo nho mong doi, so TOAN BO 64 KB sau moi lan chay), cong
// monitor giao thuc tren moi lenh doc/ghi.
//
// Quy uoc thoi gian: testbench lai tin hieu o SUON XUONG; lenh duoc bat
// o suon xuong + 1 ns (sau khi moi tin hieu to hop da on dinh).
//
//   A  dma_align  : pass-through, moi to hop lan/cnt, push+pop dong thoi,
//                   ngau nhien so voi hang doi byte, kiem gia dinh, reset
//   B  dma_iopmp  : vung/kenh/quyen/bien/quay vong, 8 vung, ngau nhien
//   C  copy INCR  : can word, lech byte (16 to hop lan), bien 4 KB, BMAX
//   D  FIXED      : W8/W16/W32 nguon, dich, ca hai
//   E  loi        : SLVERR/DECERR doc/ghi o RUN va DRAIN, timeout x3,
//                   viol, abort o FETCH/RUN/DRAIN, LEN=0, start_pend
//   F  2D         : stride duong/am/le, NUM_LINES=0, TWO_D=0, FIXED + 2D
//   G  SG         : chuoi 3 descriptor, desc hong (NEXT/LEN/fail), ptr=0
//   H  reload     I half   J PROT/CACHE   K outstanding/token/rsp le
//   L  ngoai vi   M suspend  N circular   O start khi dang chay
//   P  ep nguoc   Q IOPMP tich hop   R toggle (dia chi cao, 1 MB)
//   S  ngau nhien  T quet cfg   Z  monitor giao thuc
// =============================================================================
module tb_dma_v2;

    localparam ADDR_W      = 32;
    localparam LEN_W       = 4;
    localparam ID_W        = 4;
    localparam N_CH_W      = 2;
    localparam BURST_W     = 7;
    localparam TOKEN_W     = 4;
    localparam OUT_W       = 4;
    localparam LEN_FIELD_W = 32;
    localparam MEM_BYTES   = 65536;
    localparam CH_NUM      = 2;          // CH_IDX cua kenh duoi test
    localparam CLK_P       = 4;

    localparam [2:0] ST_IDLE = 3'd0, ST_FETCH = 3'd1, ST_RUN = 3'd2,
                     ST_DRAIN = 3'd3, ST_DONE = 3'd4;

    integer n_pass = 0, n_fail = 0;
    task automatic chk(input string nm, input bit ok);
        if (ok) n_pass++;
        else begin
            n_fail++;
            $display("[TB][FAIL] t=%0t %s", $time, nm);
        end
    endtask

    reg clk = 1'b0;
    always #(CLK_P/2) clk = ~clk;
    reg rst_n = 1'b0;

    // =========================================================================
    // PHAN A - dma_align (instance rieng)
    // =========================================================================
    reg         a_flush = 0, a_push_valid = 0, a_pop_ready = 0;
    reg  [31:0] a_push_data = 0;
    reg  [1:0]  a_push_lane = 0, a_pop_lane = 0;
    reg  [2:0]  a_push_cnt = 4, a_pop_cnt = 4;
    wire        a_push_ready, a_pop_valid;
    wire [31:0] a_pop_data;
    wire [3:0]  a_pop_strb;
    wire [4:0]  a_level;

    dma_align #(.DEPTH_BYTES(8)) u_align (
        .clk(clk), .rst_n(rst_n), .flush(a_flush),
        .push_valid(a_push_valid), .push_ready(a_push_ready),
        .push_data(a_push_data), .push_lane(a_push_lane), .push_cnt(a_push_cnt),
        .pop_valid(a_pop_valid), .pop_ready(a_pop_ready),
        .pop_lane(a_pop_lane), .pop_cnt(a_pop_cnt),
        .pop_data(a_pop_data), .pop_strb(a_pop_strb), .level(a_level)
    );

    byte unsigned aq[$];                 // mo hinh hang doi byte

    task automatic al_push(input [31:0] d, input [1:0] lane, input [2:0] cnt);
        reg [31:0] sh;
        a_push_valid = 0; a_push_data = d; a_push_lane = lane; a_push_cnt = cnt;
        @(negedge clk);
        while (!a_push_ready) @(negedge clk);
        a_push_valid = 1;
        @(negedge clk);
        a_push_valid = 0;
        sh = d >> {lane, 3'b000};
        for (int j = 0; j < cnt; j++) aq.push_back(sh[j*8 +: 8]);
    endtask

    task automatic al_pop(input [1:0] lane, input [2:0] cnt, output [31:0] d, output [3:0] s);
        a_pop_ready = 0; a_pop_lane = lane; a_pop_cnt = cnt;
        @(negedge clk);
        while (!a_pop_valid) @(negedge clk);
        a_pop_ready = 1;
        d = a_pop_data; s = a_pop_strb;
        @(negedge clk);
        a_pop_ready = 0;
    endtask

    // Nha va so voi mo hinh
    // So sanh byte qua bien trung gian (XSim 2025.1 so sanh sai
    // part-select co chi so dong voi phan tu queue byte)
    function automatic bit byte_eq(input [31:0] w, input [7:0] e);
        reg [7:0] g;
        g = w[7:0];
        return g === e;
    endfunction

    task automatic al_pop_chk(input string nm, input [1:0] lane, input [2:0] cnt);
        reg [31:0] d; reg [3:0] s; bit ok;
        al_pop(lane, cnt, d, s);
        ok = (s === (((4'b1 << cnt) - 1) << lane));
        for (int j = 0; j < cnt; j++) begin
            if (!byte_eq(d >> ((lane+j)*8), aq[0])) ok = 0;
            void'(aq.pop_front());
        end
        chk($sformatf("%s lane %0d cnt %0d: data %h strb %b", nm, lane, cnt, d, s), ok);
    endtask

    task automatic al_flush;
        a_flush = 1; @(negedge clk); a_flush = 0; @(negedge clk);
        aq.delete();
    endtask

    // =========================================================================
    // PHAN B - dma_iopmp (instance rieng)
    // =========================================================================
    localparam N_RGN = `DMA_IOPMP_N;
    reg  [N_RGN*32-1:0] p_w0 = 0, p_w1 = 0;
    reg  [31:0] p_addr = 0;
    reg  [12:0] p_bytes = 1;
    reg         p_is_wr = 0;
    reg  [3:0]  p_ch_oh = 4'b0001;
    wire        p_allow;

    dma_iopmp #(.ADDR_W(32), .N_CH(4), .N_RGN(N_RGN)) u_iopmp (
        .cfg_word0(p_w0), .cfg_word1(p_w1), .req_addr(p_addr), .req_bytes(p_bytes),
        .req_is_wr(p_is_wr), .req_ch_oh(p_ch_oh), .allow(p_allow)
    );

    task automatic rgn_set(input integer i, input [31:0] base, input [31:0] limit,
                           input [3:0] chm, input en, input pw, input pr);
        p_w0[i*32 +: 32] = {base[31:4], chm};
        p_w1[i*32 +: 32] = {limit[31:4], 1'b0, en, pw, pr};
    endtask

    function automatic bit iop_model(input [N_RGN*32-1:0] w0, input [N_RGN*32-1:0] w1,
                                     input [31:0] a, input [12:0] nb, input wr, input [3:0] ch);
        bit any_en = 0, hit = 0;
        reg [31:0] last;
        reg [27:0] b, l, fg, lg;
        last = a + {19'd0, nb} - 32'd1;
        fg = a[31:4]; lg = last[31:4];
        for (int r = 0; r < N_RGN; r++) begin
            b = w0[r*32+4 +: 28]; l = w1[r*32+4 +: 28];
            if (w1[r*32+2]) begin
                any_en = 1;
                if (|(ch & w0[r*32 +: 4]) && fg >= b && fg <= l && lg >= b && lg <= l &&
                    (wr ? w1[r*32+1] : w1[r*32]))
                    hit = 1;
            end
        end
        return !any_en || hit;
    endfunction

    task automatic iop_chk(input string nm, input bit expv);
        #1;
        chk($sformatf("%s (addr %h bytes %0d wr %b ch %b) allow=%b mong %b",
                      nm, p_addr, p_bytes, p_is_wr, p_ch_oh, p_allow, expv),
            p_allow === expv && p_allow === iop_model(p_w0, p_w1, p_addr, p_bytes, p_is_wr, p_ch_oh));
    endtask

    // =========================================================================
    // PHAN C - dma_channel + mo hinh slave / bo nho
    // =========================================================================
    reg [7:0] mem  [0:MEM_BYTES-1];
    reg [7:0] gold [0:MEM_BYTES-1];

    function automatic [15:0] mi(input [31:0] a);
        return a[15:0];
    endfunction

    function automatic [31:0] rd_word(input [31:0] a);
        reg [31:0] b;
        b = {a[31:2], 2'b00};
        return {mem[mi(b+3)], mem[mi(b+2)], mem[mi(b+1)], mem[mi(b)]};
    endfunction

    reg [ADDR_W-1:0]      cfg_src_addr = 0, cfg_dst_addr = 0;
    reg [LEN_FIELD_W-1:0] cfg_len = 0;
    reg [31:0]            cfg_ctrl = 0;
    reg [ADDR_W-1:0]      cfg_desc_ptr = 0;
    reg [31:0]            cfg_src_stride = 0, cfg_dst_stride = 0;
    reg [15:0]            cfg_num_lines = 1;
    reg [ADDR_W-1:0]      cfg_sh_src = 0, cfg_sh_dst = 0;
    reg [LEN_FIELD_W-1:0] cfg_sh_len = 0;
    reg [31:0]            cfg_sh_ctrl = 0;
    reg [TOKEN_W-1:0]     cfg_tokens = 0;
    reg [OUT_W-1:0]       cfg_rd_out = 0, cfg_wr_out = 0;

    reg                    ch_start = 0;
    wire                   ch_done, ch_active, ch_susp, ch_chain;
    wire [`DMA_ERR_W-1:0]  ch_err;
    wire [ADDR_W-1:0]      ch_err_addr;
    wire [LEN_FIELD_W-1:0] ch_xfer_cnt;
    wire                   ch_half_pulse, ch_chain_pulse;

    wire                   desc_req;
    wire [ADDR_W-1:0]      desc_addr;
    reg                    desc_ack = 0;
    reg  [`DESC_BEATS*32-1:0] desc_data = 0;
    reg                    desc_fail = 0;

    reg  [31:1]            periph_req = 0;
    wire [31:1]            periph_clr;

    wire                   rd_cmd_valid, wr_cmd_valid;
    wire [ADDR_W-1:0]      rd_cmd_addr, wr_cmd_addr;
    wire [LEN_W-1:0]       rd_cmd_len, wr_cmd_len;
    wire [2:0]             rd_cmd_size, wr_cmd_size;
    wire [1:0]             rd_cmd_burst, wr_cmd_burst;
    wire [ID_W-1:0]        rd_cmd_id, wr_cmd_id;
    wire [12:0]            rd_cmd_bytes, wr_cmd_bytes;

    reg                    rd_dat_valid = 0, rd_dat_last = 0;
    wire                   rd_dat_ready;
    reg  [31:0]            rd_dat_data = 0;
    reg                    rd_rsp_valid = 0;
    reg  [1:0]             rd_rsp_err = 0;

    wire                   wr_dat_valid;
    reg                    wr_dat_ready = 0;
    wire [31:0]            wr_dat_data;
    wire [3:0]             wr_dat_strb;
    reg                    wr_rsp_valid = 0;
    reg  [1:0]             wr_rsp_err = 0;

    wire [2:0]             axi_prot;
    wire [3:0]             axi_cache;
    reg                    timeout_rd = 0, timeout_wr_aw = 0, timeout_wr_w = 0;

    // --- cmd ready + IOPMP tich hop (mo phong dma_engine) ---------------------
    reg         rd_rdy_base = 1, wr_rdy_base = 1;
    integer     rd_rdy_rand = 0, wr_rdy_rand = 0;      // % chu ky ready = 0
    reg         iop_on = 0;
    reg  [N_RGN*32-1:0] q_w0 = 0, q_w1 = 0;
    reg         rd_viol_inj = 0, wr_viol_inj = 0;
    wire        rd_allow, wr_allow;

    dma_iopmp #(.ADDR_W(32), .N_CH(4), .N_RGN(N_RGN)) u_iop_rd (
        .cfg_word0(q_w0), .cfg_word1(q_w1), .req_addr(rd_cmd_addr), .req_bytes(rd_cmd_bytes),
        .req_is_wr(1'b0), .req_ch_oh(4'b1 << CH_NUM), .allow(rd_allow));
    dma_iopmp #(.ADDR_W(32), .N_CH(4), .N_RGN(N_RGN)) u_iop_wr (
        .cfg_word0(q_w0), .cfg_word1(q_w1), .req_addr(wr_cmd_addr), .req_bytes(wr_cmd_bytes),
        .req_is_wr(1'b1), .req_ch_oh(4'b1 << CH_NUM), .allow(wr_allow));

    // Engine chan lenh vi pham: KHONG nhan (ready = 0) va bao viol
    wire rd_cmd_ready = rd_rdy_base & (~iop_on | rd_allow);
    wire wr_cmd_ready = wr_rdy_base & (~iop_on | wr_allow);
    wire rd_viol      = rd_viol_inj | (iop_on & rd_cmd_valid & ~rd_allow);
    wire wr_viol      = wr_viol_inj | (iop_on & wr_cmd_valid & ~wr_allow);

    dma_channel #(
        .ADDR_W(ADDR_W), .LEN_W(LEN_W), .ID_W(ID_W), .N_CH_W(N_CH_W),
        .CH_IDX(CH_NUM), .FIFO_DEPTH(16), .MAX_BURST(64), .BURST_W(BURST_W),
        .TOKEN_W(TOKEN_W), .OUT_W(OUT_W), .PERIPH_NUM_W(5),
        .LEN_FIELD_W(LEN_FIELD_W)
    ) u_ch (
        .clk(clk), .rst_n(rst_n),
        .cfg_src_addr(cfg_src_addr), .cfg_dst_addr(cfg_dst_addr),
        .cfg_len(cfg_len), .cfg_ctrl(cfg_ctrl), .cfg_desc_ptr(cfg_desc_ptr),
        .cfg_src_stride(cfg_src_stride), .cfg_dst_stride(cfg_dst_stride),
        .cfg_num_lines(cfg_num_lines),
        .cfg_sh_src(cfg_sh_src), .cfg_sh_dst(cfg_sh_dst),
        .cfg_sh_len(cfg_sh_len), .cfg_sh_ctrl(cfg_sh_ctrl),
        .cfg_tokens(cfg_tokens), .cfg_rd_out_max(cfg_rd_out), .cfg_wr_out_max(cfg_wr_out),
        .start(ch_start), .done(ch_done), .active(ch_active),
        .suspended(ch_susp), .chain_active(ch_chain),
        .err(ch_err), .err_addr(ch_err_addr), .xfer_cnt(ch_xfer_cnt),
        .half_pulse(ch_half_pulse), .chain_pulse(ch_chain_pulse),
        .desc_req(desc_req), .desc_addr(desc_addr), .desc_ack(desc_ack),
        .desc_data(desc_data), .desc_fail(desc_fail),
        .periph_req(periph_req), .periph_clr(periph_clr),
        .rd_cmd_valid(rd_cmd_valid), .rd_cmd_ready(rd_cmd_ready),
        .rd_cmd_addr(rd_cmd_addr), .rd_cmd_len(rd_cmd_len),
        .rd_cmd_size(rd_cmd_size), .rd_cmd_burst(rd_cmd_burst),
        .rd_cmd_id(rd_cmd_id), .rd_cmd_bytes(rd_cmd_bytes), .rd_viol(rd_viol),
        .rd_dat_valid(rd_dat_valid), .rd_dat_ready(rd_dat_ready),
        .rd_dat_data(rd_dat_data), .rd_dat_last(rd_dat_last),
        .rd_rsp_valid(rd_rsp_valid), .rd_rsp_err(rd_rsp_err),
        .wr_cmd_valid(wr_cmd_valid), .wr_cmd_ready(wr_cmd_ready),
        .wr_cmd_addr(wr_cmd_addr), .wr_cmd_len(wr_cmd_len),
        .wr_cmd_size(wr_cmd_size), .wr_cmd_burst(wr_cmd_burst),
        .wr_cmd_id(wr_cmd_id), .wr_cmd_bytes(wr_cmd_bytes), .wr_viol(wr_viol),
        .wr_dat_valid(wr_dat_valid), .wr_dat_ready(wr_dat_ready),
        .wr_dat_data(wr_dat_data), .wr_dat_strb(wr_dat_strb),
        .wr_rsp_valid(wr_rsp_valid), .wr_rsp_err(wr_rsp_err),
        .axi_prot(axi_prot), .axi_cache(axi_cache),
        .timeout_rd(timeout_rd), .timeout_wr_aw(timeout_wr_aw), .timeout_wr_w(timeout_wr_w)
    );

    // --- monitor lenh ----------------------------------------------------------
    typedef struct packed {
        logic [31:0] addr;
        logic [3:0]  len;
        logic [1:0]  burst;
        logic [2:0]  size;
        logic [12:0] nbytes;
    } cmd_t;

    cmd_t rq[$], wq[$];
    integer cross4k_err = 0, bytes_err = 0, id_err = 0, size_err = 0, outs_err = 0;
    integer rready_drop = 0, strb_err = 0;
    integer n_rd_cmd = 0, n_wr_cmd = 0;
    integer rd_out_cnt = 0, wr_out_cnt = 0;
    integer max_rd_beats = 0, max_wr_beats = 0;
    reg [1:0] rd_seq = 0, wr_seq = 0;
    cmd_t last_rd, last_wr;
    reg slave_kill = 0;

    task automatic check_cmd(input cmd_t c, input string dir);
        reg [31:0] lastb;
        if (c.burst == `AXI_BURST_INCR) begin
            lastb = c.addr + (c.len + 1) * 4 - 1;
            if (c.addr[31:12] != lastb[31:12]) begin
                cross4k_err++;
                $display("[TB][FAIL] t=%0t %s burst cat bien 4KB: addr=%08h len=%0d", $time, dir, c.addr, c.len);
            end
            if (c.size != `AXI_SIZE_4B || c.addr[1:0] != 2'b00) begin
                size_err++;
                $display("[TB][FAIL] t=%0t %s INCR size=%0d addr=%h", $time, dir, c.size, c.addr);
            end
            if (c.nbytes != (c.len + 1) * 4) begin
                bytes_err++;
                $display("[TB][FAIL] t=%0t %s INCR cmd_bytes=%0d len=%0d", $time, dir, c.nbytes, c.len);
            end
        end else if (c.burst == `AXI_BURST_FIXED) begin
            if (c.nbytes == 0 || c.nbytes > (c.len + 1) * (1 << c.size)) begin
                bytes_err++;
                $display("[TB][FAIL] t=%0t %s FIXED cmd_bytes=%0d len=%0d size=%0d", $time, dir, c.nbytes, c.len, c.size);
            end
        end else begin
            size_err++;
            $display("[TB][FAIL] t=%0t %s AxBURST=%b", $time, dir, c.burst);
        end
    endtask

    always @(negedge clk) begin
        #0.5;
        if (rd_rdy_rand != 0) rd_rdy_base = (($urandom % 100) >= rd_rdy_rand);
        if (wr_rdy_rand != 0) wr_rdy_base = (($urandom % 100) >= wr_rdy_rand);
        #0.5;
        if (!ch_active) begin rd_seq = 0; wr_seq = 0; end
        if (rst_n && !slave_kill && rd_cmd_valid && rd_cmd_ready) begin
            last_rd = '{rd_cmd_addr, rd_cmd_len, rd_cmd_burst, rd_cmd_size, rd_cmd_bytes};
            check_cmd(last_rd, "RD");
            if (rd_cmd_id !== {CH_NUM[1:0], rd_seq}) begin
                id_err++; $display("[TB][FAIL] t=%0t ARID=%h mong %h", $time, rd_cmd_id, {CH_NUM[1:0], rd_seq});
            end
            rd_seq++;
            if (rd_cmd_len + 1 > max_rd_beats) max_rd_beats = rd_cmd_len + 1;
            rq.push_back(last_rd);
            n_rd_cmd++; rd_out_cnt++;
            if (cfg_rd_out != 0 && rd_out_cnt > cfg_rd_out) begin
                outs_err++; $display("[TB][FAIL] t=%0t doc dang bay %0d > %0d", $time, rd_out_cnt, cfg_rd_out);
            end
        end
        if (rst_n && !slave_kill && wr_cmd_valid && wr_cmd_ready) begin
            last_wr = '{wr_cmd_addr, wr_cmd_len, wr_cmd_burst, wr_cmd_size, wr_cmd_bytes};
            check_cmd(last_wr, "WR");
            if (wr_cmd_id !== {CH_NUM[1:0], wr_seq}) begin
                id_err++; $display("[TB][FAIL] t=%0t AWID=%h mong %h", $time, wr_cmd_id, {CH_NUM[1:0], wr_seq});
            end
            wr_seq++;
            if (wr_cmd_len + 1 > max_wr_beats) max_wr_beats = wr_cmd_len + 1;
            wq.push_back(last_wr);
            n_wr_cmd++; wr_out_cnt++;
            if (cfg_wr_out != 0 && wr_out_cnt > cfg_wr_out) begin
                outs_err++; $display("[TB][FAIL] t=%0t ghi dang bay %0d > %0d", $time, wr_out_cnt, cfg_wr_out);
            end
        end
        // Dat cho FIFO: RREADY khong duoc ha khi slave dang dua beat R
        if (rst_n && !slave_kill && rd_dat_valid && !rd_dat_ready) begin
            rready_drop++;
            if (rready_drop < 4) $display("[TB][FAIL] t=%0t RREADY ha giua burst", $time);
        end
    end

    // --- tiem loi theo so thu tu burst -----------------------------------------
    integer rd_err_at = -1, wr_err_at = -1;
    reg [1:0] rd_err_code = `AXI_RESP_SLVERR, wr_err_code = `AXI_RESP_SLVERR;
    integer rd_burst_n = 0, wr_burst_n = 0;
    integer rd_gap = 0, wr_gap = 0;          // chu ky cho truoc moi beat
    bit     rd_gap_rand = 0, wr_gap_rand = 0;

    // --- slave doc ---------------------------------------------------------------
    task automatic serve_read(input cmd_t c);
        reg [31:0] a; integer g;
        @(negedge clk);
        if (slave_kill) return;
        a = {c.addr[31:2], 2'b00};
        for (int i = 0; i <= c.len; i++) begin
            g = rd_gap_rand ? ($urandom % (rd_gap + 1)) : rd_gap;
            repeat (g) @(negedge clk);
            if (slave_kill) return;
            rd_dat_valid = 1; rd_dat_data = rd_word(a); rd_dat_last = (i == c.len);
            while (!rd_dat_ready && !slave_kill) @(negedge clk);
            @(negedge clk);
            rd_dat_valid = 0; rd_dat_last = 0;
            if (slave_kill) return;
            if (c.burst == `AXI_BURST_INCR) a = a + 4;
        end
        rd_rsp_valid = 1;
        rd_rsp_err   = (rd_burst_n == rd_err_at) ? rd_err_code : `AXI_RESP_OKAY;
        @(negedge clk);
        rd_rsp_valid = 0; rd_rsp_err = `AXI_RESP_OKAY;
        rd_burst_n++; rd_out_cnt--;
    endtask

    initial begin : read_slave
        forever begin
            @(negedge clk);
            while (rq.size() > 0 && !slave_kill) serve_read(rq.pop_front());
        end
    end

    // --- slave ghi ---------------------------------------------------------------
    task automatic serve_write(input cmd_t c);
        reg [31:0] a; integer g;
        @(negedge clk);
        if (slave_kill) return;
        a = {c.addr[31:2], 2'b00};
        for (int i = 0; i <= c.len; i++) begin
            wr_dat_ready = 0;
            while (!wr_dat_valid && !slave_kill) @(negedge clk);
            g = wr_gap_rand ? ($urandom % (wr_gap + 1)) : wr_gap;
            repeat (g) @(negedge clk);
            if (slave_kill) return;
            wr_dat_ready = 1;
            if (wr_dat_strb == 4'b0000) begin
                strb_err++; $display("[TB][FAIL] t=%0t WSTRB = 0", $time);
            end
            if (c.burst == `AXI_BURST_FIXED && (wr_dat_strb & ~(((4'b1 << (1 << c.size)) - 1) << c.addr[1:0])) != 0) begin
                strb_err++; $display("[TB][FAIL] t=%0t WSTRB %b ngoai lan FIXED", $time, wr_dat_strb);
            end
            for (int b = 0; b < 4; b++)
                if (wr_dat_strb[b]) mem[mi(a + b)] = wr_dat_data[8*b +: 8];
            @(negedge clk);
            if (c.burst == `AXI_BURST_INCR) a = a + 4;
        end
        wr_dat_ready = 0;
        wr_rsp_valid = 1;
        wr_rsp_err   = (wr_burst_n == wr_err_at) ? wr_err_code : `AXI_RESP_OKAY;
        @(negedge clk);
        wr_rsp_valid = 0; wr_rsp_err = `AXI_RESP_OKAY;
        wr_burst_n++; wr_out_cnt--;
    endtask

    initial begin : write_slave
        forever begin
            @(negedge clk);
            while (wq.size() > 0 && !slave_kill) serve_write(wq.pop_front());
        end
    end

    // --- slave descriptor --------------------------------------------------------
    integer desc_lat = 3;
    reg     desc_fail_inj = 0;
    reg [31:0] desc_log[$];

    initial begin : desc_slave
        forever begin
            @(negedge clk);
            if (desc_req && !desc_ack && !slave_kill) begin
                desc_log.push_back(desc_addr);
                repeat (desc_lat) @(negedge clk);
                for (int k = 0; k < `DESC_BEATS; k++)
                    desc_data[32*k +: 32] = rd_word(desc_addr + 4*k);
                desc_ack  = 1;
                desc_fail = desc_fail_inj;
                @(negedge clk);
                desc_ack = 0; desc_fail = 0;
            end
        end
    end

    // --- dem xung -----------------------------------------------------------------
    integer half_seen = 0, chain_seen = 0, done_seen = 0, clr_seen = 0;
    reg [31:1] clr_last = 0;
    always @(posedge clk) if (rst_n) begin
        if (ch_half_pulse)  half_seen++;
        if (ch_chain_pulse) chain_seen++;
        if (ch_done)        done_seen++;
        if (periph_clr != 0) begin clr_seen++; clr_last = periph_clr; end
    end

    // =========================================================================
    // Tien ich
    // =========================================================================
    task automatic do_reset;
        slave_kill = 1;
        rst_n = 0;
        repeat (6) @(negedge clk);
        rq.delete(); wq.delete();
        rd_dat_valid = 0; rd_dat_last = 0; rd_rsp_valid = 0; rd_rsp_err = 0;
        wr_dat_ready = 0; wr_rsp_valid = 0; wr_rsp_err = 0;
        desc_ack = 0; desc_fail = 0;
        rd_out_cnt = 0; wr_out_cnt = 0;
        rst_n = 1;
        slave_kill = 0;
        @(negedge clk);
    endtask

    task automatic resync;
        for (int i = 0; i < MEM_BYTES; i++) gold[i] = mem[i];
    endtask

    task automatic mem_init;
        for (int i = 0; i < MEM_BYTES; i++) begin
            mem[i]  = i[7:0] ^ i[15:8] ^ 8'h5A;
            gold[i] = mem[i];
        end
    endtask

    task automatic wr_w(input [31:0] a, input [31:0] v);
        for (int k = 0; k < 4; k++) begin
            mem[mi(a + k)]  = v[8*k +: 8];
            gold[mi(a + k)] = v[8*k +: 8];
        end
    endtask

    task automatic wr_desc(input [31:0] at, input [31:0] s, input [31:0] d, input [31:0] len,
                           input [31:0] c, input [31:0] nxt, input [31:0] ss, input [31:0] dstr,
                           input [31:0] nl);
        wr_w(at + 4*`DESC_W_SRC, s);      wr_w(at + 4*`DESC_W_DST, d);
        wr_w(at + 4*`DESC_W_LEN, len);    wr_w(at + 4*`DESC_W_CTRL, c);
        wr_w(at + 4*`DESC_W_NEXT, nxt);   wr_w(at + 4*`DESC_W_SSTRIDE, ss);
        wr_w(at + 4*`DESC_W_DSTRIDE, dstr); wr_w(at + 4*`DESC_W_NLINES, nl);
    endtask

    task automatic cfg_clear;
        cfg_src_addr = 0; cfg_dst_addr = 0; cfg_len = 0; cfg_ctrl = 0; cfg_desc_ptr = 0;
        cfg_src_stride = 0; cfg_dst_stride = 0; cfg_num_lines = 1;
        cfg_sh_src = 0; cfg_sh_dst = 0; cfg_sh_len = 0; cfg_sh_ctrl = 0;
        cfg_tokens = 0; cfg_rd_out = 0; cfg_wr_out = 0;
        rd_viol_inj = 0; wr_viol_inj = 0; iop_on = 0;
        timeout_rd = 0; timeout_wr_aw = 0; timeout_wr_w = 0;
        rd_err_at = -1; wr_err_at = -1; rd_burst_n = 0; wr_burst_n = 0;
        rd_gap = 0; wr_gap = 0; rd_gap_rand = 0; wr_gap_rand = 0;
        rd_rdy_rand = 0; wr_rdy_rand = 0; rd_rdy_base = 1; wr_rdy_base = 1;
        desc_lat = 3; desc_fail_inj = 0; desc_log.delete();
        half_seen = 0; chain_seen = 0; done_seen = 0; clr_seen = 0; clr_last = 0;
        n_rd_cmd = 0; n_wr_cmd = 0; max_rd_beats = 0; max_wr_beats = 0;
    endtask

    function automatic [31:0] ctrl_mm(input integer dummy);
        return (32'h1 << `CTRL_SI) | (32'h1 << `CTRL_DI);
    endfunction

    function automatic integer wbytes(input [1:0] w);
        return (w == `DMA_W8) ? 1 : (w == `DMA_W16) ? 2 : 4;
    endfunction

    function automatic [15:0] nl_eff(input [31:0] c, input [15:0] nl);
        return (!c[`CTRL_TWO_D]) ? 16'd1 : (nl == 0) ? 16'd1 : nl;
    endfunction

    // Mo hinh vang: cap nhat gold theo mot transfer (nguon doc tu gold truoc do)
    task automatic model_xfer(input [31:0] s, input [31:0] d, input [31:0] len, input [31:0] c,
                              input [15:0] nl, input [31:0] ss, input [31:0] ds);
        byte unsigned st[$];
        integer sb, db, k, cnt;
        reg [31:0] sl, dl;
        sb = c[`CTRL_SI] ? 4 : wbytes(c[`CTRL_SW_LSB +: 2]);
        db = c[`CTRL_DI] ? 4 : wbytes(c[`CTRL_DW_LSB +: 2]);
        for (int l = 0; l < nl; l++) begin
            sl = s + l * ss;
            for (k = 0; k < len; k++)
                st.push_back(c[`CTRL_SI] ? gold[mi(sl + k)] : gold[mi(sl + (k % sb))]);
        end
        for (int l = 0; l < nl; l++) begin
            dl = d + l * ds;
            if (c[`CTRL_DI]) begin
                for (k = 0; k < len; k++) gold[mi(dl + k)] = st[l*len + k];
            end else begin
                k = 0;
                while (k < len) begin
                    cnt = (len - k < db) ? (len - k) : db;
                    for (int j = 0; j < cnt; j++) gold[mi(dl + j)] = st[l*len + k + j];
                    k += cnt;
                end
            end
        end
    endtask

    task automatic cmp_all(input string nm);
        integer bad = 0, shown = 0;
        for (int i = 0; i < MEM_BYTES; i++)
            if (mem[i] !== gold[i]) begin
                bad++;
                if (shown < 4) begin
                    $display("       %s: mem[%04h] = %02h, mong %02h", nm, i, mem[i], gold[i]);
                    shown++;
                end
            end
        chk($sformatf("%s: bo nho = mo hinh (%0d byte sai)", nm, bad), bad == 0);
        if (bad != 0) resync;
    endtask

    task automatic wait_fifo_clean(input integer max_cyc, output integer hung);
        integer n = 0;
        while ((u_ch.fifo_count !== 0) && (n < max_cyc)) begin @(negedge clk); n++; end
        hung = (u_ch.fifo_count !== 0);
    endtask

    task automatic pulse_start_raw;
        ch_start = 1; @(negedge clk); ch_start = 0; @(negedge clk);
    endtask

    integer fifo_hung;
    task automatic pulse_start;
        wait_fifo_clean(64, fifo_hung);
        pulse_start_raw;
    endtask

    task automatic wait_idle(input integer max_cyc, output integer hung);
        integer n = 0;
        while (ch_active && (n < max_cyc)) begin @(negedge clk); n++; end
        hung = ch_active;
        repeat (3) @(negedge clk);
    endtask

    task automatic wait_state(input [2:0] st, input integer max_cyc);
        integer n = 0;
        while (u_ch.state !== st && n < max_cyc) begin @(negedge clk); n++; end
    endtask

    // Mot transfer binh thuong: cfg + mo hinh + chay + kiem
    task automatic run_xfer(input string nm, input [31:0] s, input [31:0] d, input [31:0] len,
                            input [31:0] c, input [15:0] nl, input [31:0] ss, input [31:0] ds,
                            input integer max_cyc = 40000);
        integer hung;
        reg [15:0] ne;
        cfg_src_addr = s; cfg_dst_addr = d; cfg_len = len; cfg_ctrl = c;
        cfg_num_lines = nl; cfg_src_stride = ss; cfg_dst_stride = ds;
        ne = nl_eff(c, nl);
        model_xfer(s, d, len, c, ne, ss, ds);
        pulse_start;
        wait_idle(max_cyc, hung);
        chk($sformatf("%s: khong treo", nm), hung == 0);
        if (hung) begin
            do_reset; resync;
        end else begin
            chk($sformatf("%s: err = NONE (%0d)", nm, ch_err), ch_err === `DMA_ERR_NONE);
            chk($sformatf("%s: xfer_cnt = %0d (doc %0d)", nm, len * ne, ch_xfer_cnt),
                ch_xfer_cnt === len * ne);
            cmp_all(nm);
        end
    endtask

    // Transfer co loi mong doi
    task automatic run_err(input string nm, input [2:0] exp_err, input integer max_cyc = 40000);
        integer hung;
        wait_idle(max_cyc, hung);
        chk($sformatf("%s: khong treo", nm), hung == 0);
        if (hung) do_reset;
        chk($sformatf("%s: err = %0d (doc %0d)", nm, exp_err, ch_err), ch_err === exp_err);
        resync;
    endtask

    // =========================================================================
    // Chuong trinh chinh
    // =========================================================================
    int lens[7] = '{1, 2, 3, 4, 5, 6, 9};
    int bm[9]   = '{1, 2, 3, 4, 8, 12, 64, 100, 127};
    int capb[9] = '{1, 1, 1, 1, 2, 3, 16, 16, 16};
    int wsel[4] = '{0, 1, 2, 3};
    int lane[4] = '{1, 2, 0, 0};
    int wsel2[3] = '{0, 1, 2};
    int lane2[3] = '{3, 2, 0};
    integer hung, bad, errs, k, n0, n1;
    reg [31:0] dw, ctrl, s, d, len, ss, ds;
    reg [3:0]  dsb;
    reg [15:0] nl;

    initial begin
        mem_init;
        do_reset;

        // ---------------------------------------------------------------------
        $display("=== A. dma_align ===");
        aq.delete();
        al_push(32'hDEADBEEF, 0, 4);
        al_pop_chk("A1 pass-through", 0, 4);
        al_push(32'hAABBCCDD, 1, 3);
        al_pop_chk("A2 dich xuong", 0, 3);
        al_push(32'h11223344, 0, 4);
        al_pop_chk("A3 nha lan 2", 2, 2);
        al_pop_chk("A3 phan con lai", 0, 2);
        al_flush;
        chk("A4 flush -> level 0", a_level === 5'd0);
        al_push(32'h01020304, 0, 4);
        al_push(32'h05060708, 0, 4);
        chk("A4 level = 8", a_level === 5'd8);
        chk("A4 day -> push_ready = 0", a_push_ready === 1'b0);
        al_flush;

        // A5 moi to hop push (lane,cnt) x pop (lane,cnt)
        errs = n_fail;
        for (int pl = 0; pl < 4; pl++)
            for (int pc = 1; pc <= 4 - pl; pc++)
                for (int ql = 0; ql < 4; ql++)
                    for (int qc = 1; qc <= 4 - ql; qc++) begin
                        while (aq.size() < qc) al_push($urandom, pl, pc);
                        al_pop_chk("A5", ql, qc);
                        al_flush;
                    end
        chk("A5 tong hop moi to hop lan/cnt", n_fail == errs);

        // A6 push + pop cung chu ky khi day; pop_valid khi thieu byte
        al_push(32'hA1A2A3A4, 0, 4);
        al_push(32'hB1B2B3B4, 0, 4);
        a_push_data = 32'hC1C2C3C4; a_push_lane = 0; a_push_cnt = 4;
        a_pop_lane = 0; a_pop_cnt = 4;
        a_push_valid = 1; a_pop_ready = 1;
        #1;
        chk("A6 day + pop cung chu ky -> push_ready = 1", a_push_ready === 1'b1);
        chk("A6 pop_data = word dau", a_pop_data === 32'hA1A2A3A4);
        @(negedge clk);
        a_push_valid = 0; a_pop_ready = 0;
        void'(aq.pop_front()); void'(aq.pop_front()); void'(aq.pop_front()); void'(aq.pop_front());
        for (int j = 0; j < 4; j++) aq.push_back(8'hC4 - j);
        chk("A6 level giu 8", a_level === 5'd8);
        al_pop_chk("A6 thu tu 1", 0, 4);
        al_pop_chk("A6 thu tu 2", 0, 4);
        al_push(32'h0000_BEEF, 0, 2);
        a_pop_cnt = 3; #1;
        chk("A6 level 2 < cnt 3 -> pop_valid = 0", a_pop_valid === 1'b0);
        a_pop_cnt = 2; #1;
        chk("A6 level 2 = cnt 2 -> pop_valid = 1", a_pop_valid === 1'b1);
        al_pop_chk("A6 2 byte", 1, 2);

        // A7 ngau nhien so voi mo hinh
        al_flush;
        errs = 0;
        for (k = 0; k < 4000; k++) begin
            reg [31:0] pd, sh; reg [1:0] pl, ql; reg [2:0] pc, qc; reg pv, qr, fl, qf, pf;
            @(negedge clk);
            fl = (($urandom % 80) == 0);
            pv = $urandom % 2; pd = $urandom; pl = $urandom; pc = 1 + $urandom % 4;
            qr = $urandom % 2; ql = $urandom % 4; qc = 1 + $urandom % (4 - ql);
            a_flush = fl; a_push_valid = pv; a_push_data = pd; a_push_lane = pl; a_push_cnt = pc;
            a_pop_ready = qr; a_pop_lane = ql; a_pop_cnt = qc;
            #1;
            if (a_level !== aq.size()) errs++;
            if (a_pop_valid !== (aq.size() >= qc)) errs++;
            if (a_push_ready !== ((aq.size() - ((a_pop_valid && qr) ? qc : 0) + pc) <= 8)) errs++;
            if (fl) aq.delete();
            else begin
                qf = a_pop_valid & qr; pf = pv & a_push_ready;
                if (qf) begin
                    if (a_pop_strb !== (((4'b1 << qc) - 1) << ql)) errs++;
                    for (int j = 0; j < qc; j++) begin
                        if (!byte_eq(a_pop_data >> ((ql+j)*8), aq[0])) errs++;
                        void'(aq.pop_front());
                    end
                end
                if (pf) begin
                    sh = pd >> {pl, 3'b000};
                    for (int j = 0; j < pc; j++) aq.push_back(sh[j*8 +: 8]);
                end
            end
            if (errs == 1) begin $display("[TB][FAIL] t=%0t A7 lech mo hinh dau tien", $time); errs++; end
        end
        @(negedge clk);
        a_flush = 0; a_push_valid = 0; a_pop_ready = 0;
        chk($sformatf("A7 ngau nhien 4000 chu ky (%0d lech)", errs), errs == 0);
        al_flush;

        // A8 kiem gia dinh (khoi ifndef SYNTHESIS) + mat na mac dinh
        $display("--- A8: 5 dong [dma_align] ERROR ben duoi la CO Y");
        a_push_data = 32'h12345678; a_push_lane = 0;
        a_push_cnt = 0; a_push_valid = 1; @(negedge clk);
        a_push_cnt = 5; @(negedge clk);
        a_push_valid = 0;
        a_pop_cnt = 0; a_pop_lane = 0; a_pop_ready = 1; @(negedge clk);
        a_pop_cnt = 5; @(negedge clk);
        a_pop_cnt = 2; a_pop_lane = 3; @(negedge clk);
        a_pop_ready = 0;
        al_flush;
        chk("A8 flush sau cnt sai -> level 0", a_level === 5'd0);
        al_push(32'hCAFEF00D, 0, 4);
        do_reset;
        aq.delete();
        chk("A8 reset -> level 0", a_level === 5'd0 && a_pop_valid === 1'b0);

        // ---------------------------------------------------------------------
        $display("=== B. dma_iopmp ===");
        p_addr = 32'h2000; p_bytes = 64; p_is_wr = 0; p_ch_oh = 4'b0001;
        iop_chk("B1 khong vung nao bat", 1);
        rgn_set(0, 32'h2000, 32'h2FF0, 4'b0001, 1, 1, 1);
        iop_chk("B2 trong vung", 1);
        p_addr = 32'h3000; iop_chk("B3 ngoai vung", 0);
        p_addr = 32'h2FF0; p_bytes = 64; iop_chk("B4 cuoi burst ra ngoai", 0);
        p_bytes = 16; iop_chk("B4 vua du", 1);
        p_addr = 32'h2000; p_ch_oh = 4'b0010; iop_chk("B5 sai kenh", 0);
        p_ch_oh = 4'b0001;
        rgn_set(0, 32'h2000, 32'h2FF0, 4'b0001, 1, 0, 1);
        p_is_wr = 1; iop_chk("B6 thieu PERM_W", 0);
        p_is_wr = 0; iop_chk("B6 doc van duoc", 1);
        rgn_set(0, 0, 0, 0, 0, 0, 0);
        p_addr = 32'h9999; iop_chk("B7 tat het", 1);

        // B8 tung vung
        for (int r = 0; r < N_RGN; r++) begin
            p_w0 = 0; p_w1 = 0;
            rgn_set(r, 32'h1000 * (r + 1), 32'h1000 * (r + 1) + 32'hFF0, 4'b1111, 1, 1, 1);
            p_addr = 32'h1000 * (r + 1) + 32'h10; p_bytes = 32; p_ch_oh = 4'b1000;
            iop_chk($sformatf("B8 vung %0d trong", r), 1);
            p_addr = 32'h1000 * (r + 2) + 32'h10;
            iop_chk($sformatf("B8 vung %0d ngoai", r), 0);
        end
        // B9 CH_MASK x kenh
        p_w0 = 0; p_w1 = 0;
        for (int m = 0; m < 4; m++)
            for (int c = 0; c < 4; c++) begin
                rgn_set(3, 32'h4000, 32'h4FF0, 4'b1 << m, 1, 1, 1);
                p_addr = 32'h4100; p_bytes = 16; p_ch_oh = 4'b1 << c; p_is_wr = c[0];
                iop_chk($sformatf("B9 mask %0d kenh %0d", m, c), m == c);
            end
        // B10 bien
        p_w0 = 0; p_w1 = 0; p_ch_oh = 4'b0001; p_is_wr = 0;
        rgn_set(2, 32'h5000, 32'h50F0, 4'b0001, 1, 1, 1);
        p_addr = 32'h5000; p_bytes = 256; iop_chk("B10 dung BASE..LIMIT+15", 1);
        p_addr = 32'h4FFF; p_bytes = 2;   iop_chk("B10 dau = BASE-1", 0);
        p_addr = 32'h50FF; p_bytes = 1;   iop_chk("B10 byte cuoi LIMIT+15", 1);
        p_addr = 32'h50FF; p_bytes = 2;   iop_chk("B10 vuot LIMIT+15", 0);
        p_addr = 32'h4FF0; p_bytes = 32;  iop_chk("B10 dau < BASE, cuoi trong", 0);
        // B11 quay vong qua 0xFFFF_FFFF: tung ve cua covers sai rieng
        p_w0 = 0; p_w1 = 0;
        rgn_set(0, 32'h0000_0000, 32'h0000_0FF0, 4'b0001, 1, 1, 1);
        p_addr = 32'hFFFF_FFF0; p_bytes = 32; iop_chk("B11 dau > LIMIT, cuoi quay ve trong", 0);
        rgn_set(0, 32'h0000_0100, 32'hFFFF_FFF0, 4'b0001, 1, 1, 1);
        iop_chk("B11 dau trong, cuoi quay ve < BASE", 0);
        p_addr = 32'hFFFF_FF00; p_bytes = 32; iop_chk("B11 cuoi = vung tren cung", 1);
        p_bytes = 13'h1FFF; p_addr = 32'h0000_0100; iop_chk("B11 bytes toi da", 1);
        // B12 quyen x chieu
        p_w0 = 0; p_w1 = 0;
        for (int pw = 0; pw < 2; pw++)
            for (int pr = 0; pr < 2; pr++)
                for (int w = 0; w < 2; w++) begin
                    rgn_set(5, 32'h6000, 32'h6FF0, 4'b0001, 1, pw, pr);
                    p_addr = 32'h6040; p_bytes = 8; p_is_wr = w;
                    iop_chk($sformatf("B12 W%0d R%0d wr%0d", pw, pr, w), w ? pw : pr);
                end
        // B13 nhieu vung
        p_w0 = 0; p_w1 = 0; p_is_wr = 0;
        rgn_set(1, 32'h7000, 32'h70F0, 4'b0001, 1, 1, 1);
        rgn_set(6, 32'h8000, 32'h80F0, 4'b0001, 1, 1, 1);
        p_addr = 32'h8010; p_bytes = 16; iop_chk("B13 vung 6 khop, vung 1 khong", 1);
        p_addr = 32'h9010; iop_chk("B13 bat 2 vung, khong vung nao khop", 0);
        // B14 quet toggle + ngau nhien
        for (int t = 0; t < 4; t++) begin
            p_w0 = {N_RGN{(t % 2) ? 32'h0 : 32'hFFFF_FFFF}};
            p_w1 = {N_RGN{(t % 2) ? 32'h0 : 32'hFFFF_FFFB}};
            p_addr = (t % 2) ? 32'h0 : 32'hFFFF_FFFF; p_bytes = (t % 2) ? 0 : 13'h1FFF;
            p_ch_oh = (t % 2) ? 4'h0 : 4'hF; p_is_wr = t % 2;
            #2;
        end
        for (int b = 0; b < 32; b++) begin p_addr = 32'h1 << b; p_bytes = 13'h1 << (b % 13); #1; end
        errs = 0;
        for (k = 0; k < 3000; k++) begin
            reg [31:0] base, lim;
            for (int r = 0; r < N_RGN; r++) begin
                base = $urandom & 32'h000F_FFF0;
                lim  = ($urandom % 8 == 0) ? base - 32'h10 : base + ($urandom & 32'h0000_3FF0);
                rgn_set(r, base, lim, $urandom, ($urandom % 3 != 0), $urandom, $urandom);
            end
            if ($urandom % 10 == 0) p_w1 = 0;
            p_addr  = p_w0[($urandom % N_RGN)*32 +: 32] + ($urandom & 32'h0000_1FFF);
            p_bytes = ($urandom % 2) ? ($urandom % 64 + 1) : ($urandom % 8192);
            p_is_wr = $urandom; p_ch_oh = 4'b1 << ($urandom % 4);
            #1;
            if (p_allow !== iop_model(p_w0, p_w1, p_addr, p_bytes, p_is_wr, p_ch_oh)) begin
                errs++;
                if (errs < 4) $display("[TB][FAIL] B14 addr %h bytes %0d allow %b", p_addr, p_bytes, p_allow);
            end
        end
        chk($sformatf("B14 ngau nhien 3000 vector (%0d lech)", errs), errs == 0);
        p_w0 = 0; p_w1 = 0;

        // ---------------------------------------------------------------------
        $display("=== C. dma_channel: copy INCR ===");
        ctrl = ctrl_mm(0);
        cfg_clear; run_xfer("C1 64B can word", 32'h1000, 32'h8000, 64, ctrl, 1, 0, 0);
        cfg_clear; run_xfer("C2 4B",           32'h1100, 32'h8100, 4, ctrl, 1, 0, 0);
        cfg_clear; run_xfer("C3 1B",           32'h1200, 32'h8200, 1, ctrl, 1, 0, 0);
        cfg_clear; run_xfer("C4 1024B",        32'h1400, 32'hA000, 1024, ctrl, 1, 0, 0);
        cfg_clear; run_xfer("C5 src lech 1",   32'h1801, 32'h8400, 13, ctrl, 1, 0, 0);
        cfg_clear; run_xfer("C6 dst lech 2",   32'h1900, 32'h8502, 7, ctrl, 1, 0, 0);
        cfg_clear; run_xfer("C7 ca hai lech",  32'h1A03, 32'h8601, 17, ctrl, 1, 0, 0);
        cfg_clear; run_xfer("C8 lech 300B",    32'h1B02, 32'h8703, 300, ctrl, 1, 0, 0);
        cfg_clear; run_xfer("C9 cat bien 4KB", 32'h0FE3, 32'h8FE6, 200, ctrl, 1, 0, 0);
        // C10 16 to hop lan x do dai
        k = 0;
        for (int sl = 0; sl < 4; sl++)
            for (int dl = 0; dl < 4; dl++)
                for (int i = 0; i < 7; i++) begin
                    cfg_clear;
                    run_xfer($sformatf("C10 lan %0d->%0d len %0d", sl, dl, lens[i]),
                             32'h2000 + 16*k + sl, 32'hB000 + 16*k + dl, lens[i], ctrl, 1, 0, 0);
                    k++;
                end
        // C11 BMAX
        for (int i = 0; i < 9; i++) begin
            cfg_clear;
            run_xfer($sformatf("C11 bmax %0d", bm[i]), 32'h3001, 32'hC000 + 128*i, 100,
                     ctrl | (bm[i] << `CTRL_BMAX_LSB), 1, 0, 0);
            chk($sformatf("C11 bmax %0d: beat/burst %0d/%0d <= %0d", bm[i], max_rd_beats, max_wr_beats, capb[i]),
                max_rd_beats <= capb[i] && max_wr_beats <= capb[i] && max_rd_beats == capb[i]);
        end

        // ---------------------------------------------------------------------
        $display("=== D. FIXED (ngoai vi) ===");
        // nguon FIXED: (dia chi, do rong) - can theo do rong
        for (int i = 0; i < 4; i++) begin
            cfg_clear;
            ctrl = (32'h1 << `CTRL_DI) | (wsel[i] << `CTRL_SW_LSB);
            run_xfer($sformatf("D1 src FIXED W%0d", wsel[i]), 32'h2400 + 16*i + lane[i], 32'hC800 + 32*i, 11, ctrl, 1, 0, 0);
            chk($sformatf("D1 W%0d AR burst FIXED size %0d", wsel[i], last_rd.size),
                last_rd.burst == `AXI_BURST_FIXED && last_rd.size == ((wsel[i] == 3) ? 2 : wsel[i]) &&
                last_rd.addr == 32'h2400 + 16*i + lane[i]);
        end
        for (int i = 0; i < 3; i++) begin
            cfg_clear;
            ctrl = (32'h1 << `CTRL_SI) | (wsel2[i] << `CTRL_DW_LSB);
            run_xfer($sformatf("D2 dst FIXED W%0d", wsel2[i]), 32'h2500 + 3*i, 32'hC900 + 16*i + lane2[i], 9, ctrl, 1, 0, 0);
            chk($sformatf("D2 W%0d AW burst FIXED size %0d", wsel2[i], last_wr.size),
                last_wr.burst == `AXI_BURST_FIXED && last_wr.size == wsel2[i]);
        end
        // ca hai FIXED, do rong khac nhau
        cfg_clear; run_xfer("D3 W8 -> W32", 32'h2601, 32'hCA00, 8, (0 << `CTRL_SW_LSB) | (2 << `CTRL_DW_LSB), 1, 0, 0);
        cfg_clear; run_xfer("D3 W32 -> W16", 32'h2610, 32'hCA12, 10, (2 << `CTRL_SW_LSB) | (1 << `CTRL_DW_LSB), 1, 0, 0);
        cfg_clear; run_xfer("D3 W16 -> W8", 32'h2622, 32'hCA23, 6, (1 << `CTRL_SW_LSB) | (0 << `CTRL_DW_LSB), 1, 0, 0);
        cfg_clear; run_xfer("D3 W8 bmax 127 (cap 16 beat)", 32'h2633, 32'hCA40, 40,
                            (32'h1 << `CTRL_DI) | (127 << `CTRL_BMAX_LSB), 1, 0, 0);
        chk($sformatf("D3 W8 bmax 127 -> 16 beat (%0d)", max_rd_beats), max_rd_beats == 16);
        cfg_clear; run_xfer("D3 W16 bmax 8 (4 beat)", 32'h2640, 32'hCA80, 40,
                            (32'h1 << `CTRL_DI) | (1 << `CTRL_SW_LSB) | (8 << `CTRL_BMAX_LSB), 1, 0, 0);
        chk($sformatf("D3 W16 bmax 8 -> 4 beat (%0d)", max_rd_beats), max_rd_beats == 4);

        // ---------------------------------------------------------------------
        $display("=== E. Loi ===");
        ctrl = ctrl_mm(0);
        cfg_clear; cfg_src_addr = 32'h1000; cfg_dst_addr = 32'hD000; cfg_len = 256; cfg_ctrl = ctrl;
        rd_err_at = 0; rd_err_code = `AXI_RESP_SLVERR;
        pulse_start; run_err("E1 RRESP SLVERR", `DMA_ERR_SLVERR);
        chk($sformatf("E1 err_addr trong vung nguon (%h)", ch_err_addr),
            ch_err_addr >= 32'h1000 && ch_err_addr <= 32'h1100);

        cfg_clear; cfg_src_addr = 32'h1000; cfg_dst_addr = 32'hD100; cfg_len = 256; cfg_ctrl = ctrl;
        wr_err_at = 0; wr_err_code = `AXI_RESP_DECERR;
        pulse_start; run_err("E2 BRESP DECERR", `DMA_ERR_DECERR);
        chk($sformatf("E2 err_addr trong vung dich (%h)", ch_err_addr),
            ch_err_addr >= 32'hD100 && ch_err_addr <= 32'hD200);

        cfg_clear; cfg_src_addr = 32'h1000; cfg_dst_addr = 32'hD200; cfg_len = 256; cfg_ctrl = ctrl;
        pulse_start; repeat (10) @(negedge clk);
        timeout_rd = 1; @(negedge clk); timeout_rd = 0;
        run_err("E3 timeout_rd o RUN", `DMA_ERR_TIMEOUT);

        cfg_clear; cfg_src_addr = 32'h1000; cfg_dst_addr = 32'hD300; cfg_len = 256; cfg_ctrl = ctrl;
        pulse_start; repeat (6) @(negedge clk);
        rd_viol_inj = 1; @(negedge clk); rd_viol_inj = 0;
        run_err("E4 rd_viol", `DMA_ERR_ACCESS);
        chk($sformatf("E4 err_addr = rd_addr (%h)", ch_err_addr), ch_err_addr >= 32'h1000 && ch_err_addr <= 32'h1100);

        cfg_clear; cfg_src_addr = 32'h1000; cfg_dst_addr = 32'hD400; cfg_len = 2048; cfg_ctrl = ctrl;
        pulse_start; repeat (12) @(negedge clk);
        cfg_ctrl = ctrl | (32'h1 << `CTRL_ABORT);
        run_err("E5 abort o RUN", `DMA_ERR_ABORT);
        cfg_ctrl = ctrl;

        cfg_clear; cfg_src_addr = 32'h1000; cfg_dst_addr = 32'hD500; cfg_len = 0; cfg_ctrl = ctrl;
        pulse_start; wait_idle(200, hung);
        chk("E6 LEN=0 ket thuc ngay", hung == 0);
        chk("E6 LEN=0 khong phat lenh", n_rd_cmd == 0 && n_wr_cmd == 0);
        chk("E6 LEN=0 done 1 lan, err NONE", done_seen == 1 && ch_err === `DMA_ERR_NONE);

        wait_fifo_clean(64, fifo_hung);
        chk("E7 FIFO xa het khi ve IDLE", fifo_hung == 0);
        chk("E7 bo can byte sach khi ve IDLE", u_ch.al_level === 5'd0);

        // E8 start ngay sau abort (FIFO con rac) -> start_pend
        cfg_clear; cfg_src_addr = 32'h1000; cfg_dst_addr = 32'hD600; cfg_len = 2048; cfg_ctrl = ctrl;
        rd_gap = 2;
        pulse_start; repeat (12) @(negedge clk);
        cfg_ctrl = ctrl | (32'h1 << `CTRL_ABORT);
        wait_idle(20000, hung);
        cfg_ctrl = ctrl;
        chk("E8 abort khong treo", hung == 0);
        resync;
        cfg_clear;
        cfg_src_addr = 32'h1200; cfg_dst_addr = 32'hD700; cfg_len = 64; cfg_ctrl = ctrl;
        model_xfer(32'h1200, 32'hD700, 64, ctrl, 1, 0, 0);
        n0 = u_ch.fifo_count;
        pulse_start_raw;
        chk($sformatf("E8 start khi FIFO con %0d muc -> chot start_pend", n0),
            n0 == 0 || u_ch.start_pend === 1'b1 || ch_active === 1'b1);
        repeat (40) @(negedge clk);
        wait_idle(20000, hung);
        chk("E8 khoi dong ngay sau abort khong treo", hung == 0);
        if (hung) begin do_reset; resync; end
        else begin
            cmp_all("E8 du lieu dung sau abort");
            chk("E8 err = NONE", ch_err === `DMA_ERR_NONE);
        end

        // E9 ma loi khac
        cfg_clear; cfg_src_addr = 32'h1000; cfg_dst_addr = 32'hD800; cfg_len = 512; cfg_ctrl = ctrl;
        rd_err_at = 2; rd_err_code = `AXI_RESP_DECERR;
        pulse_start; run_err("E9 RRESP DECERR burst 2", `DMA_ERR_DECERR);
        cfg_clear; cfg_src_addr = 32'h1000; cfg_dst_addr = 32'hDA00; cfg_len = 512; cfg_ctrl = ctrl;
        wr_err_at = 1; wr_err_code = `AXI_RESP_SLVERR;
        pulse_start; run_err("E9 BRESP SLVERR burst 1", `DMA_ERR_SLVERR);

        // E10 loi den khi da o ST_DRAIN (len 32 = 1 burst doc, R cham)
        for (int i = 0; i < 4; i++) begin
            cfg_clear; cfg_src_addr = 32'h1000; cfg_dst_addr = 32'hDC00; cfg_len = 32; cfg_ctrl = ctrl;
            rd_gap = 3;
            if (i < 2) begin rd_err_at = 0; rd_err_code = i ? `AXI_RESP_DECERR : `AXI_RESP_SLVERR; end
            else       begin wr_err_at = 0; wr_err_code = (i == 3) ? `AXI_RESP_DECERR : `AXI_RESP_SLVERR; end
            pulse_start;
            wait_state(ST_DRAIN, 200);
            chk($sformatf("E10.%0d da vao DRAIN truoc khi loi ve", i), u_ch.state === ST_DRAIN);
            run_err($sformatf("E10.%0d loi o DRAIN", i),
                    (i == 0 || i == 2) ? `DMA_ERR_SLVERR : `DMA_ERR_DECERR);
        end

        // E11 timeout_wr_aw o RUN, timeout_wr_w o DRAIN
        cfg_clear; cfg_src_addr = 32'h1000; cfg_dst_addr = 32'hDD00; cfg_len = 512; cfg_ctrl = ctrl;
        pulse_start; repeat (30) @(negedge clk);
        timeout_wr_aw = 1; @(negedge clk); timeout_wr_aw = 0;
        run_err("E11 timeout_wr_aw o RUN", `DMA_ERR_TIMEOUT);
        cfg_clear; cfg_src_addr = 32'h1000; cfg_dst_addr = 32'hDE00; cfg_len = 32; cfg_ctrl = ctrl;
        rd_gap = 3;
        pulse_start; wait_state(ST_DRAIN, 200);
        timeout_wr_w = 1; @(negedge clk); timeout_wr_w = 0;
        run_err("E11 timeout_wr_w o DRAIN", `DMA_ERR_TIMEOUT);

        // E12 wr_viol o RUN
        cfg_clear; cfg_src_addr = 32'h1000; cfg_dst_addr = 32'hDF00; cfg_len = 1024; cfg_ctrl = ctrl;
        pulse_start;
        while (n_wr_cmd < 2) @(negedge clk);
        wr_viol_inj = 1; @(negedge clk); wr_viol_inj = 0;
        run_err("E12 wr_viol o RUN", `DMA_ERR_ACCESS);
        chk($sformatf("E12 err_addr = wr_addr (%h)", ch_err_addr), ch_err_addr >= 32'hDF00 && ch_err_addr <= 32'hE300);

        // E13 abort khi dang fetch descriptor
        cfg_clear;
        wr_desc(32'hF000, 32'h1000, 32'hE400, 32, ctrl, 0, 0, 0, 1);
        desc_lat = 20;
        cfg_desc_ptr = 32'hF000; cfg_ctrl = ctrl | (32'h1 << `CTRL_SG_EN);
        pulse_start; repeat (3) @(negedge clk);
        chk("E13 dang o FETCH", u_ch.state === ST_FETCH && desc_req === 1'b1);
        cfg_ctrl = cfg_ctrl | (32'h1 << `CTRL_ABORT);
        run_err("E13 abort o FETCH", `DMA_ERR_ABORT);
        cfg_ctrl = ctrl;
        chk("E13 khong phat lenh doc", n_rd_cmd == 0);
        repeat (30) @(negedge clk);

        // E14 abort khi da o DRAIN nhung con lenh ghi chua phat
        cfg_clear; cfg_src_addr = 32'h1000; cfg_dst_addr = 32'hE500; cfg_len = 32; cfg_ctrl = ctrl;
        wr_rdy_base = 0;                     // giu lenh ghi
        pulse_start; wait_state(ST_DRAIN, 200);
        repeat (20) @(negedge clk);
        chk("E14 o DRAIN, chua lenh ghi nao", u_ch.state === ST_DRAIN && n_wr_cmd == 0);
        cfg_ctrl = ctrl | (32'h1 << `CTRL_ABORT);
        repeat (2) @(negedge clk);
        wr_rdy_base = 1;
        wait_idle(2000, hung);
        cfg_ctrl = ctrl;
        chk("E14 abort o DRAIN khong treo", hung == 0);
        chk($sformatf("E14 transfer chua xong (xfer_cnt %0d) -> err = ABORT (doc %0d)", ch_xfer_cnt, ch_err),
            ch_xfer_cnt == 32 || ch_err === `DMA_ERR_ABORT);
        if (hung) do_reset;
        resync;

        // ---------------------------------------------------------------------
        $display("=== F. 2D / stride ===");
        ctrl = ctrl_mm(0) | (32'h1 << `CTRL_TWO_D);
        cfg_clear; run_xfer("F1 4x16B stride 32/24", 32'h1000, 32'h9100, 16, ctrl, 4, 32, 24);
        cfg_clear; run_xfer("F2 stride nguon am", 32'h3000, 32'h9200, 16, ctrl, 4, -32, 20);
        cfg_clear; run_xfer("F2 stride dich am", 32'h3100, 32'h9380, 12, ctrl, 5, 16, -24);
        cfg_clear; run_xfer("F3 len 5 stride le 7/9", 32'h3201, 32'h9403, 5, ctrl, 4, 7, 9);
        cfg_clear; run_xfer("F3 len 6 stride 13/6", 32'h3302, 32'h9501, 6, ctrl, 6, 13, 6);
        cfg_clear; run_xfer("F4 dong dai 100B lech", 32'h3401, 32'h9602, 100, ctrl, 3, 128, 112);
        cfg_clear; run_xfer("F5 TWO_D nlines 0 -> 1", 32'h3500, 32'h9900, 20, ctrl, 0, 32, 32);
        cfg_clear; run_xfer("F5 TWO_D = 0, nlines 5 -> 1", 32'h3600, 32'h9A00, 20, ctrl_mm(0), 5, 32, 32);
        cfg_clear; run_xfer("F6 FIXED W32 + 2D", 32'h3700, 32'h9B00, 8,
                            (32'h1 << `CTRL_DI) | (32'h1 << `CTRL_TWO_D) | (2 << `CTRL_SW_LSB), 3, 4, 12);
        cfg_clear; run_xfer("F6 2D -> FIXED W16", 32'h3800, 32'h9C02, 6,
                            (32'h1 << `CTRL_SI) | (32'h1 << `CTRL_TWO_D) | (1 << `CTRL_DW_LSB), 3, 8, 4);

        // ---------------------------------------------------------------------
        $display("=== G. Scatter-gather ===");
        ctrl = ctrl_mm(0);
        cfg_clear;
        wr_desc(32'hF000, 32'h1000, 32'h9D00, 32, ctrl, 32'hF020, 0, 0, 1);
        wr_desc(32'hF020, 32'h1101, 32'h9E03, 21, ctrl | (32'h1 << `CTRL_TWO_D), 32'hF040, 40, 30, 3);
        wr_desc(32'hF040, 32'h1200, 32'h9F00, 48, ctrl | (32'h1 << `CTRL_TWO_D), 32'h0, 0, 0, 0);
        model_xfer(32'h1000, 32'h9D00, 32, ctrl, 1, 0, 0);
        model_xfer(32'h1101, 32'h9E03, 21, ctrl, 3, 40, 30);
        model_xfer(32'h1200, 32'h9F00, 48, ctrl, 1, 0, 0);
        cfg_desc_ptr = 32'hF000; cfg_ctrl = ctrl | (32'h1 << `CTRL_SG_EN); cfg_len = 0;
        pulse_start;
        chk("G1 chain_active khi chay SG", ch_chain === 1'b1);
        wait_idle(40000, hung);
        chk("G1 SG khong treo", hung == 0);
        if (hung) begin do_reset; resync; end
        else begin
            cmp_all("G1 chuoi 3 descriptor");
            chk($sformatf("G2 chain_pulse = 2 (%0d)", chain_seen), chain_seen == 2);
            chk("G3 err = NONE", ch_err === `DMA_ERR_NONE);
            chk("G4 desc_addr theo chuoi", desc_log.size() == 3 && desc_log[0] == 32'hF000 &&
                desc_log[1] == 32'hF020 && desc_log[2] == 32'hF040);
            chk("G4 chain_active ha sau khi xong", ch_chain === 1'b0);
            chk($sformatf("G4 xfer_cnt = desc cuoi 48 (%0d)", ch_xfer_cnt), ch_xfer_cnt == 48);
        end
        // G5 NEXT khong can 32B
        cfg_clear;
        wr_desc(32'hF060, 32'h1000, 32'hA800, 16, ctrl, 32'hF071, 0, 0, 1);
        cfg_desc_ptr = 32'hF060; cfg_ctrl = ctrl | (32'h1 << `CTRL_SG_EN);
        pulse_start; run_err("G5 NEXT lech", `DMA_ERR_DESC);
        chk($sformatf("G5 err_addr = desc (%h)", ch_err_addr), ch_err_addr == 32'hF060);
        // G7 LEN = 0 / desc_fail / desc hong giua chuoi
        cfg_clear;
        wr_desc(32'hF080, 32'h1000, 32'hA800, 0, ctrl, 0, 0, 0, 1);
        cfg_desc_ptr = 32'hF080; cfg_ctrl = ctrl | (32'h1 << `CTRL_SG_EN);
        pulse_start; run_err("G7 desc LEN = 0", `DMA_ERR_DESC);
        cfg_clear;
        wr_desc(32'hF0A0, 32'h1000, 32'hA800, 16, ctrl, 0, 0, 0, 1);
        desc_fail_inj = 1;
        cfg_desc_ptr = 32'hF0A0; cfg_ctrl = ctrl | (32'h1 << `CTRL_SG_EN);
        pulse_start; run_err("G7 desc_fail", `DMA_ERR_DESC);
        cfg_clear;
        wr_desc(32'hF0C0, 32'h1000, 32'hA800, 16, ctrl, 32'hF0E0, 0, 0, 1);
        wr_desc(32'hF0E0, 32'h1000, 32'hA900, 0, ctrl, 0, 0, 0, 1);
        cfg_desc_ptr = 32'hF0C0; cfg_ctrl = ctrl | (32'h1 << `CTRL_SG_EN);
        pulse_start; run_err("G7 desc hong giua chuoi", `DMA_ERR_DESC);
        chk($sformatf("G7 err_addr = desc thu 2 (%h)", ch_err_addr), ch_err_addr == 32'hF0E0);
        chk("G7 chain_active ha", ch_chain === 1'b0);
        // G8 SG_EN nhung ptr = 0 -> transfer thuong
        cfg_clear;
        run_xfer("G8 SG_EN, desc_ptr = 0", 32'h1300, 32'hAA00, 40, ctrl | (32'h1 << `CTRL_SG_EN), 1, 0, 0);

        // ---------------------------------------------------------------------
        $display("=== H. Reload (shadow) ===");
        cfg_clear;
        cfg_sh_src = 32'h1100; cfg_sh_dst = 32'hAB01; cfg_sh_len = 37;
        cfg_sh_ctrl = ctrl | (4 << `CTRL_BMAX_LSB);
        model_xfer(32'h1100, 32'hAB01, 37, ctrl, 1, 0, 0);
        run_xfer("H1 lan dau + nap lai", 32'h1000, 32'hAC00, 32, ctrl | (32'h1 << `CTRL_RELOAD), 1, 0, 0);
        chk($sformatf("H2 done 2 lan (%0d)", done_seen), done_seen == 2);
        chk($sformatf("H2 xfer_cnt = lan nap lai 37 (%0d)", ch_xfer_cnt), ch_xfer_cnt == 37);
        cfg_clear; cfg_sh_len = 0; cfg_sh_src = 32'h1100; cfg_sh_dst = 32'hAD00;
        run_xfer("H3 RELOAD, sh_len = 0 -> dung", 32'h1000, 32'hAE00, 32, ctrl | (32'h1 << `CTRL_RELOAD), 1, 0, 0);
        chk("H3 done 1 lan", done_seen == 1);

        // ---------------------------------------------------------------------
        $display("=== I. Ngat HALF ===");
        cfg_clear; run_xfer("I1 len 256", 32'h1000, 32'hAF00, 256, ctrl, 1, 0, 0);
        chk($sformatf("I1 half_pulse 1 lan (%0d)", half_seen), half_seen == 1);
        cfg_clear; run_xfer("I2 len 1", 32'h1000, 32'hB800, 1, ctrl, 1, 0, 0);
        chk($sformatf("I2 half_pulse 1 lan (%0d)", half_seen), half_seen == 1);

        // ---------------------------------------------------------------------
        $display("=== J. PROT / CACHE ===");
        cfg_clear;
        cfg_src_addr = 32'h1000; cfg_dst_addr = 32'hB900; cfg_len = 16;
        cfg_ctrl = ctrl | (32'h1 << `CTRL_PRIV) | (32'hA << `CTRL_CACHE_LSB);
        model_xfer(32'h1000, 32'hB900, 16, ctrl, 1, 0, 0);
        pulse_start;
        chk("J1 PRIV=1 SECURE=0 -> prot 011", axi_prot === 3'b011);
        chk("J1 cache = A", axi_cache === 4'hA);
        wait_idle(20000, hung);
        cfg_ctrl = ctrl | (32'h1 << `CTRL_SECURE) | (32'h5 << `CTRL_CACHE_LSB);
        model_xfer(32'h1000, 32'hB900, 16, ctrl, 1, 0, 0);
        pulse_start;
        chk("J2 PRIV=0 SECURE=1 -> prot 000", axi_prot === 3'b000);
        chk("J2 cache = 5", axi_cache === 4'h5);
        wait_idle(20000, hung);
        cmp_all("J du lieu");

        // ---------------------------------------------------------------------
        $display("=== K. Outstanding / token ===");
        cfg_clear; cfg_tokens = 2; cfg_rd_out = 1; cfg_wr_out = 1;
        run_xfer("K1 out 1/1 token 2", 32'h1000, 32'hBA00, 512, ctrl, 1, 0, 0, 60000);
        cfg_clear; cfg_tokens = 1; cfg_rd_out = 2; cfg_wr_out = 3; wr_gap = 2;
        run_xfer("K2 out 2/3 token 1, lech", 32'h1003, 32'hBC01, 400, ctrl, 1, 0, 0, 60000);
        cfg_clear; cfg_tokens = 15; rd_gap = 1;
        run_xfer("K3 token 15", 32'h1000, 32'hBE00, 300, ctrl | (8 << `CTRL_BMAX_LSB), 1, 0, 0, 60000);
        // K4 phan hoi le khi outs = 0 (o FETCH)
        cfg_clear;
        wr_desc(32'hF100, 32'h1000, 32'hBF80, 16, ctrl, 0, 0, 0, 1);
        model_xfer(32'h1000, 32'hBF80, 16, ctrl, 1, 0, 0);
        desc_lat = 12;
        cfg_desc_ptr = 32'hF100; cfg_ctrl = ctrl | (32'h1 << `CTRL_SG_EN); cfg_tokens = 3;
        pulse_start; repeat (2) @(negedge clk);
        rd_rsp_valid = 1; wr_rsp_valid = 1; @(negedge clk);
        rd_rsp_valid = 0; wr_rsp_valid = 0; @(negedge clk);
        chk("K4 rsp le: rd_outs/wr_outs giu 0", u_ch.rd_outs === 0 && u_ch.wr_outs === 0);
        wait_idle(20000, hung);
        chk("K4 khong treo", hung == 0);
        cmp_all("K4 du lieu");

        // ---------------------------------------------------------------------
        $display("=== L. Ngoai vi (PNUM) ===");
        cfg_clear;
        periph_req = 0;
        cfg_src_addr = 32'h2700; cfg_dst_addr = 32'hC000; cfg_len = 32;
        cfg_ctrl = (32'h1 << `CTRL_DI) | (2 << `CTRL_SW_LSB) | (3 << `CTRL_PNUM_LSB) | (4 << `CTRL_BMAX_LSB);
        model_xfer(32'h2700, 32'hC000, 32, cfg_ctrl, 1, 0, 0);
        pulse_start;
        repeat (20) @(negedge clk);
        chk("L1 periph_req[3] = 0 -> khong phat doc", n_rd_cmd == 0 && ch_active === 1'b1);
        fork
            begin : periph_model
                periph_req[3] = 1;
                forever begin
                    @(negedge clk);
                    if (periph_clr[3]) begin
                        periph_req[3] = 0; repeat (2) @(negedge clk); periph_req[3] = 1;
                    end
                end
            end
            begin
                wait_idle(20000, hung);
                disable periph_model;
            end
        join
        periph_req = 0;
        chk("L1 khong treo", hung == 0);
        chk($sformatf("L1 periph_clr moi lenh doc (%0d / %0d)", clr_seen, n_rd_cmd), clr_seen == n_rd_cmd && n_rd_cmd == 8);
        chk($sformatf("L1 periph_clr = bit 3 (%h)", clr_last), clr_last == (31'h1 << 2));
        cmp_all("L1 du lieu");
        errs = 0;
        periph_req = 31'h7FFF_FFFF;
        for (int p = 1; p < 32; p++) begin
            cfg_clear;
            cfg_src_addr = 32'h2800; cfg_dst_addr = 32'hC100 + 4*p; cfg_len = 4;
            cfg_ctrl = (32'h1 << `CTRL_DI) | (2 << `CTRL_SW_LSB) | (p << `CTRL_PNUM_LSB);
            model_xfer(32'h2800, 32'hC100 + 4*p, 4, cfg_ctrl, 1, 0, 0);
            pulse_start; wait_idle(2000, hung);
            if (hung || clr_seen != 1 || clr_last != (31'h1 << (p - 1))) begin
                errs++; $display("[TB][FAIL] L2 PNUM %0d: clr %h (%0d lan)", p, clr_last, clr_seen);
            end
        end
        periph_req = 0;
        chk($sformatf("L2 PNUM 1..31 periph_clr dung bit (%0d sai)", errs), errs == 0);
        cmp_all("L2 du lieu");

        // ---------------------------------------------------------------------
        $display("=== M. Suspend ===");
        cfg_clear;
        cfg_ctrl = ctrl | (32'h1 << `CTRL_SUSPEND);
        #1 chk("M1 IDLE + SUSPEND -> suspended = 0", ch_susp === 1'b0);
        cfg_src_addr = 32'h1000; cfg_dst_addr = 32'hC400; cfg_len = 512; cfg_ctrl = ctrl;
        model_xfer(32'h1000, 32'hC400, 512, ctrl, 1, 0, 0);
        pulse_start; repeat (20) @(negedge clk);
        cfg_ctrl = ctrl | (32'h1 << `CTRL_SUSPEND);
        repeat (40) @(negedge clk);
        chk("M1 suspended = 1", ch_susp === 1'b1 && ch_active === 1'b1);
        n0 = n_rd_cmd; n1 = n_wr_cmd;
        repeat (60) @(negedge clk);
        chk("M1 khong lenh moi khi suspend", n_rd_cmd == n0 && n_wr_cmd == n1);
        cfg_ctrl = ctrl;
        wait_idle(20000, hung);
        chk("M1 tiep tuc va xong", hung == 0 && ch_err === `DMA_ERR_NONE);
        cmp_all("M1 du lieu");

        // ---------------------------------------------------------------------
        $display("=== N. Circular ===");
        cfg_clear;
        cfg_src_addr = 32'h1000; cfg_dst_addr = 32'hC800; cfg_len = 64;
        cfg_ctrl = ctrl | (32'h1 << `CTRL_CIRCULAR);
        model_xfer(32'h1000, 32'hC800, 64, ctrl, 1, 0, 0);
        pulse_start;
        k = 0;
        while (done_seen < 3 && k < 5000) begin @(negedge clk); k++; end
        chk($sformatf("N1 lap >= 3 lan (%0d)", done_seen), done_seen >= 3);
        chk($sformatf("N1 half moi lan (%0d)", half_seen), half_seen >= 3);
        cfg_ctrl = cfg_ctrl | (32'h1 << `CTRL_ABORT);
        run_err("N1 abort dung vong", `DMA_ERR_ABORT);
        cfg_ctrl = ctrl;
        cmp_all("N1 du lieu");

        // ---------------------------------------------------------------------
        $display("=== O. Start khi dang chay ===");
        cfg_clear;
        cfg_src_addr = 32'h1000; cfg_dst_addr = 32'hC900; cfg_len = 128; cfg_ctrl = ctrl;
        model_xfer(32'h1000, 32'hC900, 128, ctrl, 1, 0, 0);
        pulse_start; repeat (10) @(negedge clk);
        pulse_start_raw;
        wait_idle(20000, hung);
        repeat (20) @(negedge clk);
        chk("O1 start khi dang chay bi bo qua", ch_active === 1'b0 && done_seen == 1);
        cmp_all("O1 du lieu");

        // ---------------------------------------------------------------------
        $display("=== P. Ep nguoc ===");
        cfg_clear; wr_gap = 4;
        run_xfer("P1 WREADY cham", 32'h1001, 32'hCA00, 300, ctrl, 1, 0, 0, 80000);
        cfg_clear; rd_rdy_rand = 50; wr_rdy_rand = 50; rd_gap = 3; rd_gap_rand = 1;
        run_xfer("P2 ready ngau nhien + R cham", 32'h1102, 32'hCC03, 500, ctrl, 1, 0, 0, 80000);
        cfg_clear; wr_gap = 6; wr_gap_rand = 1;
        run_xfer("P3 FIFO day (W rat cham)", 32'h1000, 32'hCE00, 1024, ctrl, 1, 0, 0, 120000);
        cfg_clear; wr_gap = 12;
        run_xfer("P4 AW nhan som, W rat cham", 32'h1003, 32'hD003, 700, ctrl | (16 << `CTRL_BMAX_LSB), 1, 0, 0, 120000);

        // ---------------------------------------------------------------------
        $display("=== Q. IOPMP tich hop ===");
        q_w0 = 0; q_w1 = 0;
        q_w0[0*32 +: 32] = {28'h0001_000, 4'b0100}; q_w1[0*32 +: 32] = {28'h0001_FFF, 4'b0101};   // 0x1000..0x1FFF R
        q_w0[1*32 +: 32] = {28'h0000_E00, 4'b0100}; q_w1[1*32 +: 32] = {28'h0000_E7F, 4'b0110};   // 0xE000..0xE7FF W
        cfg_clear; iop_on = 1;
        run_xfer("Q1 trong vung cho phep", 32'h1000, 32'hE000, 128, ctrl, 1, 0, 0);
        cfg_clear; iop_on = 1;
        cfg_src_addr = 32'h3000; cfg_dst_addr = 32'hE100; cfg_len = 64; cfg_ctrl = ctrl;
        pulse_start; run_err("Q2 doc bi chan", `DMA_ERR_ACCESS, 2000);
        chk($sformatf("Q2 err_addr = 0x3000 (%h), khong lenh doc", ch_err_addr), ch_err_addr == 32'h3000 && n_rd_cmd == 0);
        cfg_clear; iop_on = 1;
        cfg_src_addr = 32'h1000; cfg_dst_addr = 32'hE900; cfg_len = 32; cfg_ctrl = ctrl;
        pulse_start; run_err("Q3 ghi bi chan (lenh ghi o DRAIN)", `DMA_ERR_ACCESS, 2000);
        chk($sformatf("Q3 khong lenh ghi nao di qua (%0d)", n_wr_cmd), n_wr_cmd == 0);
        cfg_clear; iop_on = 1;
        cfg_src_addr = 32'h1000; cfg_dst_addr = 32'hE7C0; cfg_len = 256; cfg_ctrl = ctrl;
        pulse_start; run_err("Q4 burst vuot LIMIT", `DMA_ERR_ACCESS, 4000);
        q_w0 = 0; q_w1 = 0; iop_on = 0;

        // ---------------------------------------------------------------------
        $display("=== R. Toggle: dia chi / LEN / stride cao ===");
        cfg_clear;
        periph_req = 31'h7FFF_FFFF;
        cfg_src_addr = 32'hFFFF_FF01; cfg_dst_addr = 32'hFFFF_7003; cfg_len = 32'hFFFF_FFFF;
        cfg_src_stride = 32'hFFFF_FFFF; cfg_dst_stride = 32'hFFFF_FFFF; cfg_num_lines = 16'hFFFF;
        cfg_ctrl = 32'hFFFF_FFFF & ~(32'h1 << `CTRL_ABORT) & ~(32'h1 << `CTRL_SUSPEND);
        cfg_sh_len = 0; cfg_tokens = 4'hF; cfg_rd_out = 4'hF; cfg_wr_out = 4'hF;
        wr_err_at = 4; wr_err_code = `AXI_RESP_SLVERR;
        pulse_start;
        chk("R1 axi_prot = {0,~SECURE,PRIV} = 001", axi_prot === 3'b001 && axi_cache === 4'hF);
        run_err("R1 dia chi/LEN cao, loi ghi burst 4", `DMA_ERR_SLVERR, 20000);
        chk($sformatf("R1 err_addr cao (%h)", ch_err_addr), ch_err_addr[31:16] == 16'hFFFF || ch_err_addr[31:16] == 16'h0000);
        periph_req = 0;
        // R2 SG o dia chi descriptor cao
        cfg_clear;
        wr_desc(32'hFFFF_FFE0, 32'hFFFF_F0F1, 32'h7FFF_A0F2, 33, ctrl, 32'hAAAA_F120, 32'h5555_5555, 32'hAAAA_AAAA, 16'h5555);
        wr_desc(32'hAAAA_F120, 32'h5555_1000, 32'h0000_A1F0, 30, ctrl, 0, 0, 0, 0);
        model_xfer(32'hFFFF_F0F1, 32'h7FFF_A0F2, 33, ctrl, 1, 0, 0);
        model_xfer(32'h5555_1000, 32'h0000_A1F0, 30, ctrl, 1, 0, 0);
        cfg_desc_ptr = 32'hFFFF_FFE0; cfg_ctrl = ctrl | (32'h1 << `CTRL_SG_EN);
        pulse_start; wait_idle(20000, hung);
        chk("R2 SG dia chi cao khong treo, err NONE", hung == 0 && ch_err === `DMA_ERR_NONE);
        cmp_all("R2 du lieu");
        // R3 transfer 1 MB (2D, stride 0) -> xfer_cnt toi 2^20
        cfg_clear;
        $display("--- R3: 2D 4096 x 256B (1 MB), mat vai giay");
        run_xfer("R3 1 MB", 32'h1000, 32'hD100, 256, ctrl | (32'h1 << `CTRL_TWO_D), 16'd4096, 0, 0, 2_000_000);

        // ---------------------------------------------------------------------
        $display("=== S. Ngau nhien ===");
        errs = n_fail;
        for (int t = 0; t < 80; t++) begin
            reg [1:0] sw, dwd; reg si, di, td;
            cfg_clear;
            si = ($urandom % 4) != 0; di = ($urandom % 4) != 0; td = ($urandom % 3) == 0;
            sw = $urandom % 3; dwd = $urandom % 3;
            len = 1 + $urandom % 200;
            nl  = td ? (1 + $urandom % 4) : 1;
            ss  = si ? ($urandom % 2 ? len + $urandom % 40 : -(len + $urandom % 40)) : 4 * ($urandom % 8);
            ds  = di ? len + $urandom % 40 : 4 * ($urandom % 8);
            s   = 32'h1000 + ($urandom % 32'h2000);
            d   = 32'h9000 + ($urandom % 32'h2000);
            if (!si) s = s & ~((1 << sw) - 1);
            if (!di) d = d & ~((1 << dwd) - 1);
            ctrl = (si << `CTRL_SI) | (di << `CTRL_DI) | (sw << `CTRL_SW_LSB) | (dwd << `CTRL_DW_LSB) |
                   (td << `CTRL_TWO_D) | (($urandom % 4 == 0 ? $urandom % 128 : 0) << `CTRL_BMAX_LSB);
            cfg_tokens = ($urandom % 3 == 0) ? $urandom % 4 : 0;
            cfg_rd_out = ($urandom % 3 == 0) ? $urandom % 4 : 0;
            cfg_wr_out = ($urandom % 3 == 0) ? $urandom % 4 : 0;
            rd_gap = $urandom % 3; rd_gap_rand = $urandom; wr_gap = $urandom % 3; wr_gap_rand = $urandom;
            rd_rdy_rand = ($urandom % 3 == 0) ? 30 : 0; wr_rdy_rand = ($urandom % 3 == 0) ? 30 : 0;
            run_xfer($sformatf("S%0d si%0d di%0d w%0d/%0d len %0d nl %0d ss %0d ds %0d s %h d %h",
                               t, si, di, sw, dwd, len, nl, $signed(ss), $signed(ds), s, d),
                     s, d, len, ctrl, nl, ss, ds, 60000);
        end
        chk("S tong hop 80 transfer ngau nhien", n_fail == errs);

        // ---------------------------------------------------------------------
        $display("=== T. Quet cfg (toggle) ===");
        for (int t = 0; t < 4; t++) begin
            dw = (t % 2) ? 32'h0 : 32'hFFFF_FFFF;
            cfg_src_addr = dw; cfg_dst_addr = dw; cfg_len = dw; cfg_desc_ptr = dw;
            cfg_src_stride = dw; cfg_dst_stride = dw; cfg_num_lines = dw[15:0];
            cfg_sh_src = dw; cfg_sh_dst = dw; cfg_sh_len = dw; cfg_sh_ctrl = dw;
            cfg_ctrl = dw; cfg_tokens = dw[3:0]; cfg_rd_out = dw[3:0]; cfg_wr_out = dw[3:0];
            periph_req = dw[31:1];
            timeout_rd = 0; rd_dat_data = dw; rd_dat_last = dw[0];
            repeat (3) @(negedge clk);
        end
        cfg_clear; rd_dat_data = 0; rd_dat_last = 0;
        repeat (4) @(negedge clk);
        chk("T kenh van IDLE sau quet cfg", ch_active === 1'b0);
        cfg_clear; run_xfer("T copy sau quet", 32'h1000, 32'hD200, 64, ctrl_mm(0), 1, 0, 0);

        // ---------------------------------------------------------------------
        $display("=== Z. Monitor giao thuc ===");
        chk($sformatf("Z1 khong burst cat bien 4KB (%0d)", cross4k_err), cross4k_err == 0);
        chk($sformatf("Z2 cmd_bytes dung (%0d)", bytes_err), bytes_err == 0);
        chk($sformatf("Z3 AxID = {CH_IDX, seq} (%0d)", id_err), id_err == 0);
        chk($sformatf("Z4 AxSIZE/AxBURST (%0d)", size_err), size_err == 0);
        chk($sformatf("Z5 outstanding <= max (%0d)", outs_err), outs_err == 0);
        chk($sformatf("Z6 RREADY khong ha giua burst (%0d)", rready_drop), rready_drop == 0);
        chk($sformatf("Z7 WSTRB hop le (%0d)", strb_err), strb_err == 0);

        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        $display("RESULT: %s", n_fail == 0 ? "PASS" : "FAIL");
        $finish;
    end

    initial begin
        repeat (400) #1_000_000;
        $display("[TB][FAIL] het gio (watchdog)");
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail + 1);
        $display("RESULT: FAIL");
        $finish;
    end

endmodule
