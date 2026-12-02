`timescale 1ns / 1ps
// =============================================================================
// tb_ascon_core.sv - test chuc nang block-level cho apb_ascon/ascon_core.v
//     bash run_block_sim.sh ascon_core          (COV=1 de lay code coverage)
//
// Tu kiem tra bang KAT: vector sinh boi tests/gen_ascon_kat.py (mo hinh tham
// chieu ASCON-128 v1.2 / ASCON-Hash, tu kiem voi KAT NIST LWC truoc khi in).
// Phan mem lam padding nen moi vector la chuoi khoi 64-bit + lenh.
//
//   T1  reset, IDLE: cong ra mac dinh; data_valid o IDLE bi bo qua
//   T2  AEAD: 11 vector (NIST Count=1, vector SoC, AD/PT 0..32 byte, khoa FF)
//       - so CT (data_out o chu ky data_valid) va TAG; dem chu ky INIT/PROCESS
//   T3  Hash: 8 vector (0..31 byte) - so 256 bit hash, dem chu ky squeeze
//   T4  goc: data_valid / start khi ban, cmd = 7, reset giua giao dich
//   T5  fault inject: round = 13 -> hang so vong default (khong xay ra that)
//   Kiem tra lien tuc: done 1 chu ky; ready=1 khi busy => FSM o WAIT_DATA;
//   !busy => ready
// =============================================================================
module tb_ascon_core;
    localparam real T = 10.0;

    reg          clk = 0, rst_n = 0;
    reg          start = 0, mode = 0, data_valid = 0;
    reg  [127:0] key_in = 0, nonce_in = 0;
    reg  [63:0]  data_in = 0;
    reg  [2:0]   data_cmd = 0;
    wire [63:0]  data_out;
    wire [127:0] tag_out;
    wire [255:0] hash_out;
    wire         ready, busy, done;

    ascon_core dut (
        .clk(clk), .rst_n(rst_n), .start(start), .mode(mode),
        .key_in(key_in), .nonce_in(nonce_in), .data_in(data_in),
        .data_valid(data_valid), .data_cmd(data_cmd),
        .data_out(data_out), .tag_out(tag_out), .hash_out(hash_out),
        .ready(ready), .busy(busy), .done(done)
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

    // ---- bang vector KAT ------------------------------------------------------
    localparam NV = 32, NB = 128;
    reg          v_mode  [0:NV-1];
    reg  [127:0] v_key   [0:NV-1];
    reg  [127:0] v_nonce [0:NV-1];
    reg  [255:0] v_exp   [0:NV-1];
    integer      v_first [0:NV-1];
    integer      v_nblk  [0:NV-1];
    reg  [2:0]   b_cmd   [0:NB-1];
    reg  [63:0]  b_data  [0:NB-1];
    reg  [63:0]  b_ct    [0:NB-1];
    integer nvec = 0, nblk = 0;

    task automatic new_vec(input m, input [127:0] k, input [127:0] n, input [255:0] e);
        v_mode[nvec] = m; v_key[nvec] = k; v_nonce[nvec] = n; v_exp[nvec] = e;
        v_first[nvec] = nblk; v_nblk[nvec] = 0;
        nvec++;
    endtask
    task automatic add_blk(input [2:0] c, input [63:0] d, input [63:0] o);
        b_cmd[nblk] = c; b_data[nblk] = d; b_ct[nblk] = o;
        nblk++;
        v_nblk[nvec - 1]++;
    endtask

    task automatic load_kat();
        // ---- sinh boi gen_ascon_kat.py: 19 vector, 59 khoi ----
        new_vec(0, 128'h000102030405060708090a0b0c0d0e0f, 128'h000102030405060708090a0b0c0d0e0f, 256'h00000000000000000000000000000000e355159f292911f794cb1432a0103a8a); // AD 0 B, PT 0 B
        add_blk(3'd6, 64'h0000000000000000, 64'h0000000000000000);
        add_blk(3'd3, 64'h8000000000000000, 64'h3c830fbef3a1651b);
        new_vec(0, 128'h000102030405060708090a0b0c0d0e0f, 128'h101112131415161718191a1b1c1d1e1f, 256'h0000000000000000000000000000000036969abd80f491042d4200d3700c0867); // AD 8 B, PT 12 B
        add_blk(3'd0, 64'h4142434445464748, 64'h0000000000000000);
        add_blk(3'd1, 64'h8000000000000000, 64'h0000000000000000);
        add_blk(3'd2, 64'h0011223344556677, 64'hea6ba66348113df6);
        add_blk(3'd3, 64'h8899aabb80000000, 64'h984f4ce52c807298);
        new_vec(0, 128'h24e7f73f263b312afeff11e4ed153a23, 128'h52f4e209d374d72c9fa9184dc82adc89, 256'h00000000000000000000000000000000d589b761493f0e49e5e64f12f1a5c369); // AD 0 B, PT 1 B
        add_blk(3'd6, 64'h0000000000000000, 64'h0000000000000000);
        add_blk(3'd3, 64'h9b80000000000000, 64'hf5eb24e40f0514e2);
        new_vec(0, 128'h8ef5a554998dd7d7b84065eb779c9496, 128'h1b825d8c7007b8bb444ff4dd2ee36c08, 256'h0000000000000000000000000000000060440f4f1bb8b7ee2ab2b0f653fd679b); // AD 1 B, PT 0 B
        add_blk(3'd1, 64'h6680000000000000, 64'h0000000000000000);
        add_blk(3'd3, 64'h8000000000000000, 64'h43a6e81bbd7a90e6);
        new_vec(0, 128'h9f572d4e7d1e2781f660a1ef52ada865, 128'hde2e35822ce1a845a767dd69d83be1d0, 256'h00000000000000000000000000000000b6859b1eaffe2aebd78d4afcde72c6c5); // AD 7 B, PT 8 B
        add_blk(3'd1, 64'h8b942089fce84880, 64'h0000000000000000);
        add_blk(3'd2, 64'he976fb0b39501d9e, 64'hda2e914edb14cb55);
        add_blk(3'd3, 64'h8000000000000000, 64'h78fd837e41961f59);
        new_vec(0, 128'hd51487c1f4dcf9aec9cbefb590528731, 128'h551a53b478921d713e4186927336f2b4, 256'h00000000000000000000000000000000a646c7f9514799cafc57ccd4554ffea7); // AD 8 B, PT 7 B
        add_blk(3'd0, 64'hb0733c401a2d9f34, 64'h0000000000000000);
        add_blk(3'd1, 64'h8000000000000000, 64'h0000000000000000);
        add_blk(3'd3, 64'h1e7ceb05a8326d80, 64'hfb2d7499c4717394);
        new_vec(0, 128'hbf13ac97fbf316def052b456a87ad892, 128'h7c56bce42398e42f3ccf18174910887d, 256'h000000000000000000000000000000007bf1a408e95df83537e2f3fdaceca069); // AD 16 B, PT 16 B
        add_blk(3'd0, 64'h4d0a72c5b2f088ec, 64'h0000000000000000);
        add_blk(3'd0, 64'h887088857b096e31, 64'h0000000000000000);
        add_blk(3'd1, 64'h8000000000000000, 64'h0000000000000000);
        add_blk(3'd2, 64'h6e3f3cc765ac5fd6, 64'ha3c2e742f34a78a6);
        add_blk(3'd2, 64'h3fe782ce53d2205a, 64'h3708e14632786798);
        add_blk(3'd3, 64'h8000000000000000, 64'h770e42f962056cb8);
        new_vec(0, 128'h4b14395ed0c8e2ca0843048648bd4d5a, 128'h632542d7ab427f0fd014d933b9691bff, 256'h00000000000000000000000000000000c23da26345d6ea449dfcf5a6bfc10f8a); // AD 3 B, PT 23 B
        add_blk(3'd1, 64'hd3d6548000000000, 64'h0000000000000000);
        add_blk(3'd2, 64'h8ae454f040c87af8, 64'hd44e070813e769b7);
        add_blk(3'd2, 64'h846190f3476872d0, 64'h2365c357072eca92);
        add_blk(3'd3, 64'h988a906277cd6d80, 64'h07d49bd616f924a4);
        new_vec(0, 128'hb49f201103e91d83025b7cabae478a1c, 128'h872ffde4d288e26a77e65694cdba613d, 256'h0000000000000000000000000000000047c3d1ac904e2bdb3bc737303c695e84); // AD 24 B, PT 5 B
        add_blk(3'd0, 64'hffd55f2fed231c1e, 64'h0000000000000000);
        add_blk(3'd0, 64'h19899751749b617b, 64'h0000000000000000);
        add_blk(3'd0, 64'h7f818931e88a4ed5, 64'h0000000000000000);
        add_blk(3'd1, 64'h8000000000000000, 64'h0000000000000000);
        add_blk(3'd3, 64'h24f3518959800000, 64'h3baf3fe35ba45737);
        new_vec(0, 128'h5c5bb7d802c80b5dcd9b2cde331c2aea, 128'hd6e66bceb52412364fc14d3f66b016d7, 256'h000000000000000000000000000000008c17ccbd92a3b14f8355695959109c8f); // AD 0 B, PT 32 B
        add_blk(3'd6, 64'h0000000000000000, 64'h0000000000000000);
        add_blk(3'd2, 64'h2a9a8ea793c4f84a, 64'ha00d715846a712c7);
        add_blk(3'd2, 64'h2892bdcfc7fcdc72, 64'h98d545549b5fbd4f);
        add_blk(3'd2, 64'h4c0e9810140b0e31, 64'h0d55d3344a77278f);
        add_blk(3'd2, 64'he45325225a963ce1, 64'h8750e8de7d6acead);
        add_blk(3'd3, 64'h8000000000000000, 64'habf74ac7b9e23e0d);
        new_vec(0, 128'hffffffffffffffffffffffffffffffff, 128'hffffffffffffffffffffffffffffffff, 256'h00000000000000000000000000000000fe53fa954b9969bd081896340114be66); // AD 9 B, PT 9 B
        add_blk(3'd0, 64'hffffffffffffffff, 64'h0000000000000000);
        add_blk(3'd1, 64'hff80000000000000, 64'h0000000000000000);
        add_blk(3'd2, 64'hffffffffffffffff, 64'h96616b89c94d106d);
        add_blk(3'd3, 64'hff80000000000000, 64'h1c299b35c05c4262);
        new_vec(1, 128'h0, 128'h0, 256'h7346bc14f036e87ae03d0997913088f5f68411434b3cf8b54fa796a80d251f91); // MSG 0 B
        add_blk(3'd5, 64'h8000000000000000, 64'h0000000000000000);
        new_vec(1, 128'h0, 128'h0, 256'h8a5eb7e1fdf089db9f426ff435f743da6722e2eb9cdf10d6f28ad4bcbaafb948); // MSG 8 B
        add_blk(3'd4, 64'h459f9da484b2639b, 64'h0000000000000000);
        add_blk(3'd5, 64'h8000000000000000, 64'h0000000000000000);
        new_vec(1, 128'h0, 128'h0, 256'h51a16e60dce75be161eef086959e9b4d087be85c0ee9331e53f89c384460fbcf); // MSG 1 B
        add_blk(3'd5, 64'h0680000000000000, 64'h0000000000000000);
        new_vec(1, 128'h0, 128'h0, 256'h1e2e93af53cc4d692d33a6f8e0f5aab5fdf3432ddde5e7d0cf046d7876e6a37d); // MSG 7 B
        add_blk(3'd5, 64'h43462cc220dd5680, 64'h0000000000000000);
        new_vec(1, 128'h0, 128'h0, 256'h459e29b594e36a781f333ba79060743d5ffef30ae10cd533ac7e1e61b578b7aa); // MSG 15 B
        add_blk(3'd4, 64'h4499e9258ae83697, 64'h0000000000000000);
        add_blk(3'd5, 64'h4423ae16313aae80, 64'h0000000000000000);
        new_vec(1, 128'h0, 128'h0, 256'hda263da05b154518d75c85d9f6710451e1de930c369f79087c2e6f8ec030f8aa); // MSG 16 B
        add_blk(3'd4, 64'h238ea09afdd9fe60, 64'h0000000000000000);
        add_blk(3'd4, 64'h4e42dffe007b83aa, 64'h0000000000000000);
        add_blk(3'd5, 64'h8000000000000000, 64'h0000000000000000);
        new_vec(1, 128'h0, 128'h0, 256'he4cfea492c7cea21b8c3a63beecd023c8e6d2125521de31f08e109ce423269cd); // MSG 31 B
        add_blk(3'd4, 64'hd8d5cd66dc528bd5, 64'h0000000000000000);
        add_blk(3'd4, 64'h47f29f6972d07282, 64'h0000000000000000);
        add_blk(3'd4, 64'h9bc3b5fc80fb0f6f, 64'h0000000000000000);
        add_blk(3'd5, 64'hde676476a344f880, 64'h0000000000000000);
        new_vec(1, 128'h0, 128'h0, 256'hf377bc0355f96f00c5f4a43c87a4f3aa5d3b248f6d07b3056fdf33f4e42fd439); // MSG 24 B
        add_blk(3'd4, 64'hffffffffffffffff, 64'h0000000000000000);
        add_blk(3'd4, 64'hffffffffffffffff, 64'h0000000000000000);
        add_blk(3'd4, 64'hffffffffffffffff, 64'h0000000000000000);
        add_blk(3'd5, 64'h8000000000000000, 64'h0000000000000000);
    endtask

    // ---- giam sat lien tuc ----------------------------------------------------
    reg done_q = 0;
    bit inj = 0;        // dang tiem loi: tat monitor
    integer n_done = 0;
    always @(negedge clk) if (rst_n && !inj) begin
        if (done && done_q) check(0, "done keo dai hon 1 chu ky");
        if (busy && ready && dut.fsm_state !== 3'd2)
            check(0, $sformatf("ready=1 khi busy nhung FSM = %0d (khong phai WAIT_DATA)", dut.fsm_state));
        if (!busy && !ready) check(0, "busy=0 nhung ready=0");
        if (done) n_done++;
        done_q = done;
    end

    task automatic cycles(input integer k);
        repeat (k) @(negedge clk);
    endtask

    // Cho ready (toi da lim chu ky) -> so canh am da cho, -1 neu het gio
    task automatic wait_ready(input integer lim, output integer waited);
        waited = -1;
        for (int i = 0; i < lim; i++) begin
            if (ready) begin waited = i; break; end
            @(negedge clk);
        end
    endtask

    // Cho done - so chu ky tinh tu canh nap lenh cuoi
    task automatic wait_done(input integer lim, output integer waited);
        waited = -1;
        for (int i = 1; i <= lim; i++) begin
            @(negedge clk);
            if (done) begin waited = i; break; end
        end
    endtask

    // Chay mot vector; sub7 = 1 thi doi lenh AD (0) dau tien thanh cmd 7;
    // glitch = 1 thi xung start / data_valid rac luc loi dang ban
    task automatic run_vec(input integer v, input bit sub7, input bit glitch);
        integer w, b, nb, exp_w;
        string tag;
        bit subbed;
        tag = $sformatf("v%0d(%s)", v, v_mode[v] ? "hash" : "aead");
        subbed = 0;
        @(negedge clk);
        key_in = v_key[v]; nonce_in = v_nonce[v]; mode = v_mode[v];
        start = 1;
        @(negedge clk);
        start = 0;
        check(busy === 1'b1 && ready === 1'b0, {tag, " busy=1 ready=0 sau start"});
        if (glitch) begin
            cycles(3);
            // start + data_valid giua INIT: phai bi bo qua
            start = 1; data_valid = 1; data_cmd = 3'd3; data_in = 64'hDEAD_BEEF_0BAD_F00D;
            @(negedge clk);
            start = 0; data_valid = 0;
        end
        // INIT = 12 vong: ready thay o canh am thu 13 sau canh nhan start
        wait_ready(40, w);
        check(w == (glitch ? 8 : 12), $sformatf("%s INIT 12 vong: cho ready %0d canh", tag, w));
        for (b = 0; b < v_nblk[v]; b++) begin
            nb = v_first[v] + b;
            wait_ready(40, w);
            check(w >= 0 && busy, $sformatf("%s khoi %0d: cho WAIT_DATA", tag, b));
            if ((v + b) % 3 == 1) begin
                // phan mem cham: o WAIT_DATA vai chu ky khong co data_valid
                cycles(2);
                check(ready === 1'b1 && busy === 1'b1, $sformatf("%s khoi %0d: giu WAIT_DATA khi khong co du lieu", tag, b));
            end
            data_in = b_data[nb];
            data_cmd = (sub7 && !subbed && b_cmd[nb] == 3'd0) ? 3'd7 : b_cmd[nb];
            if (data_cmd == 3'd7) subbed = 1;
            data_valid = 1;
            #1;
            if (b_cmd[nb] == 3'd2 || b_cmd[nb] == 3'd3)
                check(data_out === b_ct[nb], $sformatf("%s khoi %0d CT = %h, mong %h", tag, b, data_out, b_ct[nb]));
            @(negedge clk);
            data_valid = 0;
            if (b_cmd[nb] == 3'd6) begin
                check(ready === 1'b1, {tag, " EMPTY_AD: van o WAIT_DATA"});
            end else if (b == v_nblk[v] - 1) begin
                // lenh cuoi: AEAD pa 12 vong; Hash pa + 3 lan squeeze x 12 vong
                wait_done(80, w);
                check(w == (v_mode[v] ? 48 : 12),
                      $sformatf("%s done sau %0d chu ky (mong %0d)", tag, w, v_mode[v] ? 48 : 12));
            end else begin
                check(ready === 1'b0, $sformatf("%s khoi %0d: ready=0 khi PROCESS", tag, b));
                if (glitch) begin
                    // data_valid + start khi PROCESS: bo qua
                    start = 1; data_valid = 1; data_cmd = 3'd5; data_in = 64'hFFFF_FFFF_FFFF_FFFF;
                    @(negedge clk);
                    start = 0; data_valid = 0;
                end
                // HASH: pa 12 vong; AD/PT/cmd7: pb 6 vong
                exp_w = ((b_cmd[nb] == 3'd4) ? 12 : 6) - (glitch ? 1 : 0);
                wait_ready(40, w);
                check(w == exp_w, $sformatf("%s khoi %0d cmd %0d: PROCESS %0d canh (mong %0d)",
                                            tag, b, data_cmd, w, exp_w));
            end
        end
        if (sub7) check(subbed, {tag, " da thay cmd 7"});
        if (v_mode[v])
            check(hash_out === v_exp[v], $sformatf("%s HASH = %h, mong %h", tag, hash_out, v_exp[v]));
        else
            check(tag_out === v_exp[v][127:0], $sformatf("%s TAG = %h, mong %h", tag, tag_out, v_exp[v][127:0]));
        check(busy === 1'b0 && ready === 1'b1, {tag, " ve IDLE sau done"});
    endtask

    // =========================================================================
    integer w, nd0;
    initial begin
        $display("=== tb_ascon_core ===");
        load_kat();
        $display("nap %0d vector, %0d khoi", nvec, nblk);

        // ---------------- T1 reset / IDLE -------------------------------------
        $display("--- T1 reset / IDLE");
        cycles(3);
        check(ready === 1'b1 && busy === 1'b0 && done === 1'b0 && tag_out === 128'h0 && hash_out === 256'h0,
              "T1 gia tri reset");
        rst_n = 1;
        cycles(2);
        data_valid = 1; data_cmd = 3'd3; data_in = 64'h1234;
        cycles(5);
        data_valid = 0;
        check(ready === 1'b1 && busy === 1'b0 && done === 1'b0 && dut.fsm_state === 3'd0,
              "T1 data_valid o IDLE bi bo qua");

        // ---------------- T2/T3 KAT -------------------------------------------
        $display("--- T2/T3 KAT AEAD + Hash");
        nd0 = n_done;
        for (int v = 0; v < nvec; v++) run_vec(v, 0, 0);
        #1 check(n_done - nd0 == nvec, $sformatf("T2/T3 so xung done = %0d / %0d vector", n_done - nd0, nvec));

        // ---------------- T4 goc ----------------------------------------------
        $display("--- T4 goc");
        // xung start/data_valid rac khi ban: vector SoC (v1) va 1 hash nhieu khoi
        run_vec(1, 0, 1);
        for (int v = 0; v < nvec; v++)
            if (v_mode[v] && v_nblk[v] > 2) begin run_vec(v, 0, 1); break; end
        // cmd = 7 xu ly nhu AD: doi khoi AD dau tien thanh 7, TAG phai khong doi
        for (int v = 0; v < nvec; v++)
            if (!v_mode[v] && b_cmd[v_first[v]] == 3'd0) begin run_vec(v, 1, 0); break; end
        // reset giua giao dich (dang PROCESS)
        @(negedge clk);
        key_in = v_key[1]; nonce_in = v_nonce[1]; mode = 0; start = 1;
        @(negedge clk); start = 0;
        wait_ready(40, w);
        data_in = 64'h4142434445464748; data_cmd = 3'd0; data_valid = 1;
        @(negedge clk); data_valid = 0;
        cycles(2);
        check(busy === 1'b1 && ready === 1'b0, "T4 dang PROCESS truoc reset");
        #2 rst_n = 0;
        #1 check(busy === 1'b0 && ready === 1'b1 && tag_out === 0 && hash_out === 0 && done === 0,
                 "T4 reset bat dong bo giua giao dich");
        cycles(2);
        rst_n = 1;
        run_vec(1, 0, 0);
        run_vec(nvec - 1, 0, 0);

        // ---------------- T5 fault inject: round > 11 ---------------------------
        $display("--- T5 fault inject round");
        @(negedge clk);
        force dut.round = 4'd13;
        #1 check(dut.cr === 8'h00, "T5 round=13 -> cr = 0 (default)");
        @(negedge clk);
        force dut.round = 4'd15;
        #1 check(dut.cr === 8'h00, "T5 round=15 -> cr = 0");
        @(negedge clk);
        release dut.round;
        run_vec(0, 0, 0);
        // fsm_state = 5..7 (khong co nhanh default): FSM KET o trang thai la
        // toi khi reset - ghi nhan (khuyen nghi them default -> ST_IDLE)
        @(negedge clk);
        inj = 1;
        force dut.fsm_state = 3'd5;
        @(negedge clk);
        release dut.fsm_state;
        cycles(20);
        check(dut.fsm_state === 3'd5 && busy === 1'b1, "T5 fsm_state=5: ket (khong co default) - phai reset");
        #2 rst_n = 0;
        #1 check(busy === 1'b0 && ready === 1'b1, "T5 reset thoat trang thai la");
        cycles(2);
        rst_n = 1; inj = 0;
        run_vec(2, 0, 0);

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
