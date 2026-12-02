`timescale 1ns / 1ps
// =============================================================================
// tb_rob.sv - test block-level cho utils/ROB.v
//     (axi_read_reorder_buffer + _core + rob_onehot_mux / oh2bin / rot_pri_enc,
//      skid_buffer SBUF_TYPE=1 trong utils/utils_axi_interconnect.v)
//     COV=1 ./run_block_sim.sh rob
//
// LUU Y: ROB.v la CODE CHET trong SoC (tcl/rtl_filelist.tcl dong 13-14: kenh doc
// AXI bo ROB, dung FIFO thu tu). Test nay chi kiem block doc lap.
//
// tb dong vai AXI master (cap phat AR qua alloc_*) + SLV_AMT slave tra R ngoai
// thu tu, xen beat giua cac giao dich. Mo hinh tham chieu: moi tag giu ID/len/
// du lieu tung beat; beat ra master phai thuoc giao dich som nhat chua xong cua
// RID do, dung beat, dung RRESP, RLAST dung beat cuoi.
//
//   T1 reset       T2 co ban          T3 cung ID tra nguoc   T4 ROB day / ID day
//   T5 burst 64 + len qua dai   T6 DECERR   T7 backpressure   T8 ngau nhien
//   T9 co loi (RLAST sai, tag la)   T10 reset giua luong
// =============================================================================
module tb_rob;
    localparam integer SLV   = 4;
    localparam integer DW    = 32;
    localparam integer IW    = 5;
    localparam integer LW    = 8;
    localparam integer RW    = 2;
    localparam integer DEPTH = 8;
    localparam integer MAXB  = 64;
    localparam integer TW    = 3;
    localparam integer RIDW  = TW + IW;
    localparam integer NID   = 32;

    reg                 clk = 1'b0, rst_n = 1'b0;
    reg                 alloc_valid = 1'b0, alloc_err = 1'b0;
    reg  [IW-1:0]       alloc_id = 0;
    reg  [LW-1:0]       alloc_len = 0;
    wire                alloc_ready, alloc_fire;
    wire [TW-1:0]       alloc_tag;
    reg  [RIDW*SLV-1:0] sa_rid = 0;
    reg  [DW*SLV-1:0]   sa_rdata = 0;
    reg  [RW*SLV-1:0]   sa_rresp = 0;
    reg  [SLV-1:0]      sa_rlast = 0, sa_rvalid = 0;
    wire [SLV-1:0]      sa_rready;
    wire                m_rvalid, m_rlast;
    reg                 m_rready = 1'b0;
    wire [IW-1:0]       m_rid;
    wire [DW-1:0]       m_rdata;
    wire [RW-1:0]       m_rresp;
    wire                rob_full, id_full, f_unexp, f_ovf, f_lastmm;

    axi_read_reorder_buffer #(.SLV_AMT(SLV)) dut (
        .ACLK_i(clk), .ARESETn_i(rst_n),
        .alloc_valid_i(alloc_valid), .alloc_ready_o(alloc_ready), .alloc_id_i(alloc_id),
        .alloc_len_i(alloc_len), .alloc_err_i(alloc_err), .alloc_tag_o(alloc_tag),
        .alloc_fire_o(alloc_fire),
        .sa_RID_i(sa_rid), .sa_RDATA_i(sa_rdata), .sa_RRESP_i(sa_rresp),
        .sa_RLAST_i(sa_rlast), .sa_RVALID_i(sa_rvalid), .sa_RREADY_o(sa_rready),
        .m_RVALID_o(m_rvalid), .m_RREADY_i(m_rready), .m_RID_o(m_rid),
        .m_RDATA_o(m_rdata), .m_RRESP_o(m_rresp), .m_RLAST_o(m_rlast),
        .rob_full_o(rob_full), .id_order_full_o(id_full),
        .r_unexpected_tag_o(f_unexp), .r_overflow_o(f_ovf), .r_last_mismatch_o(f_lastmm));

    always #5 clk = ~clk;

    integer n_pass = 0, n_fail = 0;
    task automatic check(input bit ok, input string what);
        if (ok) n_pass++;
        else begin n_fail++; if (n_fail < 40) $display("[TB][FAIL] t=%0t %s", $time, what); end
    endtask

    // ---- mo hinh tham chieu (theo tag) ---------------------------------------------
    bit        t_used [DEPTH];
    bit        t_err  [DEPTH];
    bit        t_hold [DEPTH];
    integer    t_id   [DEPTH];
    integer    t_len  [DEPTH];
    integer    t_seq  [DEPTH];
    integer    t_sent [DEPTH];
    integer    t_out  [DEPTH];
    integer    t_slv  [DEPTH];
    reg [DW-1:0] t_data [DEPTH][MAXB];
    reg [RW-1:0] t_resp [DEPTH][MAXB];
    integer    id_cnt [NID];
    integer    seq_ctr = 0, cur_tag = -1;
    integer    n_alloc = 0, n_txn_done = 0, n_beats_out = 0, n_rbeats = 0, n_err_txn = 0;
    integer    n_same_cycle = 0, max_len_done = 0;

    // hang doi yeu cau AR
    integer    rq_id [$];
    integer    rq_len[$];
    bit        rq_err[$];
    bit        rq_hold[$];
    integer    fired_tags[$];
    bit        presenting = 0;

    // slave
    bit        s_busy [SLV];
    integer    s_tag  [SLV];

    // nut dieu khien
    integer    p_valid = 70, p_ready = 70, alloc_gap = 20;
    bit        auto_slv = 1, auto_alloc = 1, last_flip = 0, inject = 0;
    integer    inject_tag = 0;

    // on dinh m_R*
    bit        prev_stall = 0;
    reg [IW-1:0] p_rid; reg [DW-1:0] p_data; reg [RW-1:0] p_resp; bit p_last;

    function automatic integer n_used();
        integer k; n_used = 0;
        for (k = 0; k < DEPTH; k++) if (t_used[k]) n_used++;
    endfunction

    function automatic integer lowest_free();
        integer k;
        for (k = 0; k < DEPTH; k++) if (!t_used[k]) return k;
        return -1;
    endfunction

    task automatic model_clear();
        integer k;
        for (k = 0; k < DEPTH; k++) begin t_used[k] = 0; t_hold[k] = 0; end
        for (k = 0; k < NID; k++) id_cnt[k] = 0;
        for (k = 0; k < SLV; k++) s_busy[k] = 0;
        rq_id.delete(); rq_len.delete(); rq_err.delete(); rq_hold.delete();
        presenting = 0; cur_tag = -1; prev_stall = 0;
    endtask

    // ---- lay mau o canh len (gia tri truoc canh) ------------------------------------
    task automatic sample();
        integer k, tg, b, best, s;
        bit exp_last;
        reg [DW-1:0] ed; reg [RW-1:0] er;
        // on dinh kenh R master
        if (prev_stall)
            check(m_rvalid && m_rid === p_rid && m_rdata === p_data && m_rresp === p_resp && m_rlast === p_last,
                  "m_R* thay doi khi RVALID=1 & RREADY=0");
        prev_stall = m_rvalid && !m_rready;
        p_rid = m_rid; p_data = m_rdata; p_resp = m_rresp; p_last = m_rlast;
        if (!m_rvalid)
            check(m_rid === 0 && m_rdata === 0 && m_rresp === 0 && m_rlast === 0, "m_R* phai = 0 khi RVALID=0");
        check(rob_full === (n_used() == DEPTH), $sformatf("rob_full=%b dung %0d entry", rob_full, n_used()));
        check(f_ovf === 1'b0, "r_overflow_o bat");
        check($countones(sa_rready) <= 1, "sa_RREADY khong one-hot");
        // ---- AR / alloc ----
        if (alloc_valid) begin
            bit er_ok;
            er_ok = (n_used() < DEPTH) && (id_cnt[alloc_id] < DEPTH) && (alloc_len <= MAXB - 1);
            check(alloc_ready === er_ok, $sformatf("alloc_ready=%b mong %b (used %0d idcnt %0d len %0d)",
                  alloc_ready, er_ok, n_used(), id_cnt[alloc_id], alloc_len));
            check(alloc_fire === er_ok, "alloc_fire");
            check(id_full === (id_cnt[alloc_id] == DEPTH), "id_order_full_o");
            if (alloc_ready && er_ok) begin
                tg = alloc_tag;
                check(tg == lowest_free(), $sformatf("alloc_tag=%0d mong tag trong thap nhat %0d", tg, lowest_free()));
                t_used[tg] = 1; t_id[tg] = alloc_id; t_len[tg] = alloc_len; t_err[tg] = alloc_err;
                t_seq[tg] = seq_ctr++; t_sent[tg] = 0; t_out[tg] = 0; t_slv[tg] = $urandom_range(SLV - 1);
                t_hold[tg] = (presenting && rq_hold.size() > 0) ? rq_hold[0] : 0;
                for (b = 0; b <= alloc_len; b++) begin
                    t_data[tg][b] = $urandom;
                    case ($urandom_range(15))
                        0: t_resp[tg][b] = 2'b10;    // SLVERR
                        1: t_resp[tg][b] = 2'b01;    // EXOKAY
                        2: t_resp[tg][b] = 2'b11;    // DECERR tu slave
                        default: t_resp[tg][b] = 2'b00;
                    endcase
                end
                id_cnt[alloc_id]++;
                n_alloc++; if (alloc_err) n_err_txn++;
                fired_tags.push_back(tg);
                if (presenting) begin
                    void'(rq_id.pop_front()); void'(rq_len.pop_front());
                    void'(rq_err.pop_front()); void'(rq_hold.pop_front());
                    presenting = 0;
                end
            end
        end else begin
            check(alloc_fire === 1'b0, "alloc_fire khi alloc_valid=0");
        end
        // ---- R tu slave ----
        for (s = 0; s < SLV; s++)
            if (sa_rvalid[s] && sa_rready[s] && s_busy[s]) begin
                t_sent[s_tag[s]]++; s_busy[s] = 0; n_rbeats++;
            end
        // ---- R ra master ----
        if (m_rvalid && m_rready) begin
            if (cur_tag < 0) begin
                best = -1;
                for (k = 0; k < DEPTH; k++)
                    if (t_used[k] && t_id[k] == m_rid && (best < 0 || t_seq[k] < t_seq[best])) best = k;
                check(best >= 0, $sformatf("RID=%0d khong co giao dich cho", m_rid));
                if (best >= 0) check(t_out[best] == 0, "burst bat dau giua chung");
                cur_tag = best;
            end else begin
                check(m_rid == t_id[cur_tag], $sformatf("xen burst: RID=%0d giua burst ID %0d", m_rid, t_id[cur_tag]));
            end
            if (cur_tag >= 0) begin
                tg = cur_tag; b = t_out[tg];
                ed = t_err[tg] ? {DW{1'b0}} : t_data[tg][b];
                er = t_err[tg] ? 2'b11 : t_resp[tg][b];
                exp_last = (b == t_len[tg]);
                check(m_rdata === ed && m_rresp === er,
                      $sformatf("ID %0d tag %0d beat %0d: data %h resp %0d mong %h %0d", t_id[tg], tg, b, m_rdata, m_rresp, ed, er));
                check(m_rlast === exp_last, $sformatf("ID %0d beat %0d/%0d RLAST=%b", t_id[tg], b, t_len[tg], m_rlast));
                check(t_err[tg] || b < t_sent[tg], "beat ra truoc khi slave gui");
                t_out[tg]++; n_beats_out++;
                if (exp_last) begin
                    if (alloc_valid && alloc_ready && alloc_id == t_id[tg]) n_same_cycle++;
                    if (t_len[tg] > max_len_done) max_len_done = t_len[tg];
                    t_used[tg] = 0; id_cnt[t_id[tg]]--; cur_tag = -1; n_txn_done++;
                end
            end
        end
    endtask

    // ---- lai tin hieu sau canh len -----------------------------------------------------
    task automatic drive();
        integer s, k, n, pick, tg, b;
        integer cand[$];
        // AR
        if (auto_alloc) begin
            if (!presenting && rq_id.size() > 0 && $urandom_range(99) >= alloc_gap) presenting = 1;
            alloc_valid = presenting;
            if (presenting) begin
                alloc_id = rq_id[0]; alloc_len = rq_len[0]; alloc_err = rq_err[0];
            end else begin
                alloc_id = $urandom; alloc_len = $urandom_range(7); alloc_err = $urandom;
            end
        end
        // slave
        for (s = 0; s < SLV; s++) begin
            if (auto_slv && !s_busy[s] && $urandom_range(99) < p_valid) begin
                cand.delete();
                for (k = 0; k < DEPTH; k++)
                    if (t_used[k] && !t_err[k] && !t_hold[k] && t_slv[k] == s && t_sent[k] <= t_len[k])
                        cand.push_back(k);
                if (cand.size() > 0) begin
                    s_busy[s] = 1; s_tag[s] = cand[$urandom_range(cand.size() - 1)];
                end
            end
            sa_rvalid[s] = s_busy[s];
            if (s_busy[s]) begin
                tg = s_tag[s]; b = t_sent[tg];
                sa_rid[RIDW*s +: RIDW]  = {tg[TW-1:0], t_id[tg][IW-1:0]};
                sa_rdata[DW*s +: DW]    = t_data[tg][b];
                sa_rresp[RW*s +: RW]    = t_resp[tg][b];
                sa_rlast[s]             = (b == t_len[tg]) ^ last_flip;
            end else if (!(inject && s == 1)) begin
                sa_rid[RIDW*s +: RIDW]  = $urandom;
                sa_rdata[DW*s +: DW]    = $urandom;
                sa_rresp[RW*s +: RW]    = $urandom;
                sa_rlast[s]             = $urandom;
            end
        end
        if (inject) begin
            sa_rvalid[1] = 1'b1;
            sa_rid[RIDW*1 +: RIDW] = {inject_tag[TW-1:0], 5'd9};
            sa_rlast[1] = 1'b1;
        end
        m_rready = ($urandom_range(99) < p_ready);
    endtask

    bit run_en = 0;
    initial begin
        forever begin
            @(posedge clk);
            if (rst_n && run_en) sample();
            #1;
            if (rst_n && run_en) drive();
        end
    end

    // ---- tien ich -----------------------------------------------------------------------
    task automatic cyc(input integer n);
        repeat (n) @(negedge clk);
    endtask

    task automatic req(input integer id, input integer len, input bit err, input bit hold);
        rq_id.push_back(id); rq_len.push_back(len); rq_err.push_back(err); rq_hold.push_back(hold);
    endtask

    function automatic bit busy_all();
        integer k;
        if (rq_id.size() > 0 || n_used() > 0 || m_rvalid) return 1;
        for (k = 0; k < SLV; k++) if (s_busy[k]) return 1;
        return 0;
    endfunction

    task automatic drain(input string tag, input integer tmo = 200000);
        integer c;
        c = 0;
        while (busy_all() && c < tmo) begin @(negedge clk); c++; end
        check(c < tmo, $sformatf("%s: TIMEOUT xa ROB (used %0d, rq %0d)", tag, n_used(), rq_id.size()));
        cyc(4);
        check(!m_rvalid && !rob_full, {tag, ": ROB rong sau khi xa"});
    endtask

    task automatic do_reset();
        @(negedge clk);
        run_en = 0; rst_n = 1'b0;
        alloc_valid = 0; sa_rvalid = 0; m_rready = 0; inject = 0; last_flip = 0;
        model_clear();
        #1;
        check(!m_rvalid && m_rid === 0 && m_rdata === 0 && m_rresp === 0 && !m_rlast, "reset: m_R* = 0");
        check(!f_unexp && !f_ovf && !f_lastmm && !rob_full, "reset: co trang thai = 0");
        check(sa_rready === 0, "reset: sa_RREADY = 0 khi khong co RVALID");
        cyc(3);
        rst_n = 1'b1;
        cyc(2);
        run_en = 1;
    endtask

    task automatic release_tag(input integer tg);
        t_hold[tg] = 0;
    endtask

    task automatic wait_received(input integer tg, input integer tmo = 20000);
        integer c; c = 0;
        while (t_used[tg] && t_sent[tg] <= t_len[tg] && c < tmo) begin @(negedge clk); c++; end
        check(c < tmo, $sformatf("TIMEOUT cho slave gui xong tag %0d", tg));
    endtask

    task automatic wait_alloc(input integer n, input integer tmo = 20000);
        integer c; c = 0;
        while (fired_tags.size() < n && c < tmo) begin @(negedge clk); c++; end
        check(c < tmo, $sformatf("TIMEOUT cho %0d alloc", n));
    endtask

    function automatic integer rnd_len();
        integer r; r = $urandom_range(99);
        if (r < 60) return $urandom_range(3);
        if (r < 90) return $urandom_range(4, 15);
        return $urandom_range(16, 63);
    endfunction

    initial begin : watchdog
        #200_000_000;
        $display("[TB][FAIL] watchdog timeout");
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail + 1);
        $display("RESULT: FAIL");
        $finish;
    end

    integer i, j, tg0, tgs[8];

    initial begin
        $display("=== tb_rob (axi_read_reorder_buffer, CODE CHET trong SoC) ===");
        model_clear();
        // ---------------- T1 reset ------------------------------------------------
        do_reset();
        check(alloc_ready === 1'b1, "T1 alloc_ready=1 sau reset (len 0..7)");

        // ---------------- T2 co ban: moi ID mot giao dich -------------------------
        p_valid = 100; p_ready = 100; alloc_gap = 0;
        for (i = 0; i < NID; i++) req(i, i % 8, 0, 0);
        drain("T2");

        // ---------------- T3 cung ID, slave tra nguoc --------------------------------
        fired_tags.delete();
        req(3, 3, 0, 1); req(3, 0, 0, 1); req(3, 5, 0, 1); req(3, 1, 0, 1); req(7, 2, 0, 1);
        wait_alloc(5);
        cyc(5);
        check(!m_rvalid, "T3 chua co R thi chua co gi ra master");
        release_tag(fired_tags[4]); wait_received(fired_tags[4]);       // ID 7 vuot truoc
        for (i = 3; i >= 0; i--) begin
            release_tag(fired_tags[i]); wait_received(fired_tags[i]);
            cyc(10);
        end
        drain("T3");
        // xen ke: hai ID, moi ID 3 giao dich, tra ngau nhien
        p_valid = 60;
        for (i = 0; i < 40; i++) req($urandom_range(1), rnd_len(), $urandom_range(9) == 0, 0);
        drain("T3b");

        // ---------------- T4 ROB day / ID day ---------------------------------------
        fired_tags.delete(); p_valid = 100;
        for (i = 0; i < 9; i++) req(10 + i, 1, 0, i < 8);
        wait_alloc(8);
        cyc(6);
        check(rob_full === 1'b1 && alloc_valid && alloc_ready === 1'b0, "T4 ROB day: rob_full=1 alloc_ready=0");
        for (i = 0; i < 8; i++) release_tag(fired_tags[i]);
        drain("T4");
        fired_tags.delete();
        for (i = 0; i < 9; i++) req(21, $urandom_range(2), i == 4, i < 8);
        wait_alloc(8);
        cyc(6);
        check(id_full === 1'b1 && rob_full === 1'b1 && alloc_ready === 1'b0, "T4 cung ID day: id_order_full=1");
        for (i = 0; i < 8; i++) release_tag(fired_tags[7 - i]);
        drain("T4b");

        // ---------------- T5 burst toi da + len qua dai -----------------------------------
        p_valid = 100; p_ready = 100;
        for (i = 0; i < 8; i++) req($urandom_range(31), MAXB - 1, 0, 0);
        drain("T5");
        check(max_len_done == MAXB - 1, "T5 da xa burst 64 beat");
        auto_alloc = 0;
        @(negedge clk); #1;
        alloc_valid = 1; alloc_id = 4; alloc_len = MAXB; alloc_err = 0;
        cyc(3);
        alloc_len = 8'hFF; alloc_err = 1;
        cyc(3);
        alloc_valid = 0;
        auto_alloc = 1;
        cyc(2);
        check(n_used() == 0, "T5 len qua dai khong duoc cap phat");

        // ---------------- T6 DECERR ----------------------------------------------------
        p_valid = 50; p_ready = 80;
        for (i = 0; i < 60; i++) req($urandom_range(5, 6), (i % 7 == 0) ? 63 : rnd_len(), $urandom_range(2) == 0, 0);
        drain("T6");

        // ---------------- T7 backpressure -----------------------------------------------
        p_valid = 100; p_ready = 10;
        for (i = 0; i < 80; i++) req($urandom_range(31), rnd_len(), $urandom_range(9) == 0, 0);
        drain("T7a");
        p_valid = 20; p_ready = 100; alloc_gap = 0;
        for (i = 0; i < 80; i++) req($urandom_range(31), rnd_len(), $urandom_range(9) == 0, 0);
        drain("T7b");

        // ---------------- T8 ngau nhien ---------------------------------------------------
        for (j = 0; j < 6; j++) begin
            case (j % 3)
                0: begin p_valid = 90; p_ready = 90; alloc_gap = 0;  end
                1: begin p_valid = 40; p_ready = 60; alloc_gap = 30; end
                default: begin p_valid = 75; p_ready = 25; alloc_gap = 10; end
            endcase
            for (i = 0; i < 500; i++)
                req(($urandom_range(1) ? $urandom_range(3) : $urandom_range(31)), rnd_len(),
                    $urandom_range(99) < 8, 0);
            drain($sformatf("T8.%0d", j));
        end

        // ---------------- T9 co loi --------------------------------------------------------
        check(!f_unexp && !f_lastmm, "T9 chua co loi truoc khi tiem");
        p_valid = 100; p_ready = 100; last_flip = 1;
        req(2, 2, 0, 0);          // RLAST dao: beat 0 co last=1 (som), beat cuoi last=0 (thieu)
        drain("T9 last");
        last_flip = 0;
        check(f_lastmm === 1'b1, "T9 r_last_mismatch_o=1 khi RLAST slave sai");
        check(!f_unexp, "T9 r_unexpected_tag_o van 0");
        do_reset();
        check(!f_lastmm, "T9 reset xoa r_last_mismatch_o");
        // tag chua cap phat
        inject_tag = 5; inject = 1;
        cyc(8);
        check(f_unexp === 1'b1, "T9 r_unexpected_tag_o=1 khi R cho tag chua cap phat");
        do_reset();
        // R cho entry DECERR (khong nhan R tu slave)
        fired_tags.delete();
        req(9, 0, 1, 1);
        wait_alloc(1);
        tg0 = fired_tags[0];
        inject_tag = tg0; inject = 1;
        cyc(6);
        check(f_unexp === 1'b1, "T9 r_unexpected_tag_o=1 khi R cho entry DECERR");
        do_reset();

        // ---------------- T10 reset giua luong ---------------------------------------------
        p_valid = 80; p_ready = 70; alloc_gap = 0;
        for (i = 0; i < 100; i++) req($urandom_range(31), rnd_len(), $urandom_range(9) == 0, 0);
        cyc(300);
        check(n_used() > 0, "T10 dang co giao dich khi reset");
        do_reset();
        for (i = 0; i < 300; i++) req($urandom_range(7), rnd_len(), $urandom_range(9) == 0, 0);
        drain("T10");

        $display("Thong ke: alloc %0d (DECERR %0d), xong %0d, beat R vao %0d, beat ra %0d, xa+cap phat cung ID cung chu ky %0d",
                 n_alloc, n_err_txn, n_txn_done, n_rbeats, n_beats_out, n_same_cycle);
        check(n_same_cycle > 0, "da gap truong hop xa + cap phat cung ID cung chu ky");
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        $display("RESULT: %s", (n_fail == 0) ? "PASS" : "FAIL");
        $finish;
    end
endmodule
