`timescale 1ns / 1ps
// =============================================================================
// tb_apb_ascon.sv - test chuc nang block-level cho apb_ascon/apb_ascon.v
//     bash run_block_sim.sh apb_ascon          (COV=1 de lay code coverage)
//
// Driver APB theo nhip axi_to_apb_bridge (setup 1 chu ky, access toi khi
// PREADY; apb_ascon PREADY = 1 nen access 1 chu ky).  Loi con that (ascon_core,
// trng_128b, ro_puf) - chung co block test rieng; o day kiem duong noi va
// thanh ghi.  Vector KAT sinh boi tests/gen_ascon_kat.py.
//
//   T1  reset: moi thanh ghi doc = mac dinh; irq / o_active = 0; PRDATA = 0
//       ngoai pha access
//   T2  R/W CTRL, PUF_CTRL (0/1/AA/55); KEY/NONCE/DATA_IN den dung cong loi;
//       DATA_VALID tu xoa; PENABLE khong co PSEL khong ghi
//   T3  dia chi: 13 dia chi ghi + 24 dia chi doc hop le khong loi; dia chi
//       sai -> PSLVERR, PRDATA = 0, khong ghi de (khong alias 12 bit)
//   T4  ASCON qua APB: 19 vector KAT (AEAD + Hash), DATA_OUT chot, TAG/HASH,
//       mux 0x050 theo MODE, DONE sticky W1C + irq, ghi STATUS khong bit 1,
//       DATA_VALID khi loi ban (bo qua, DATA_OUT giu)
//   T5  o_active theo tung nguon
//   T6  TRNG: TRNG_EN / VALID sau 2048 chu ky / RAND on dinh / TRNG_RST /
//       PRESETn xoa TRNG
//   T7  PUF: do 1 cap + quet 128 cap qua APB
// =============================================================================
module tb_apb_ascon;
    localparam real T = 10.0;

    localparam [11:0] A_CTRL = 12'h000, A_STATUS = 12'h004, A_KEY = 12'h010, A_NONCE = 12'h020,
                      A_DIN = 12'h030, A_DOUT = 12'h040, A_TAG = 12'h050, A_HASH = 12'h060,
                      A_RAND = 12'h070, A_PCTRL = 12'h080, A_PSTAT = 12'h084, A_PCNTA = 12'h088,
                      A_PCNTB = 12'h08C, A_PRESP = 12'h090;

    reg         PCLK = 0, PRESETn = 0;
    reg         PSEL = 0, PENABLE = 0, PWRITE = 0;
    reg  [11:0] PADDR = 0;
    reg  [31:0] PWDATA = 0;
    wire [31:0] PRDATA;
    wire        PREADY, PSLVERR, ascon_irq, o_active;

    apb_ascon dut (
        .PCLK(PCLK), .PRESETn(PRESETn), .PSEL(PSEL), .PENABLE(PENABLE), .PWRITE(PWRITE),
        .PADDR(PADDR), .PWDATA(PWDATA), .PRDATA(PRDATA), .PREADY(PREADY), .PSLVERR(PSLVERR),
        .ascon_irq(ascon_irq), .o_active(o_active)
    );

    always #(T / 2) PCLK = ~PCLK;

    reg [31:0] pat [0:3];
    initial begin
        pat[0] = 32'hFFFF_FFFF; pat[1] = 32'h0000_0000;
        pat[2] = 32'hAAAA_AAAA; pat[3] = 32'h5555_5555;
    end

    integer n_pass = 0, n_fail = 0;
    task automatic check(input bit ok, input string what);
        if (ok) n_pass++;
        else begin
            n_fail++;
            $display("[TB][FAIL] t=%0t %s", $time, what);
        end
    endtask

    // ---- APB master (nhip cua axi_to_apb_bridge) ----------------------------
    reg last_err;
    task automatic apb(input bit wr, input [11:0] addr, input [31:0] wdata, output [31:0] rdata);
        @(posedge PCLK); #1;
        PSEL = 1; PENABLE = 0; PWRITE = wr; PADDR = addr; PWDATA = wdata;
        @(posedge PCLK); #1;
        PENABLE = 1;
        do @(negedge PCLK); while (!PREADY);
        rdata = PRDATA;
        last_err = PSLVERR;
        @(posedge PCLK); #1;
        PSEL = 0; PENABLE = 0; PWRITE = 0;
    endtask

    task automatic wr(input [11:0] addr, input [31:0] d);
        reg [31:0] dummy;
        apb(1, addr, d, dummy);
    endtask
    task automatic rd(input [11:0] addr, output [31:0] d);
        apb(0, addr, 32'h0, d);
    endtask
    task automatic expect_rd(input [11:0] addr, input [31:0] exp, input string what);
        reg [31:0] d;
        rd(addr, d);
        check(d === exp && last_err === 1'b0,
              $sformatf("%s: doc 0x%03h = 0x%08h (loi %b), mong 0x%08h", what, addr, d, last_err, exp));
    endtask
    task automatic cycles(input integer k);
        repeat (k) @(negedge PCLK);
    endtask

    // PRDATA = 0 ngoai pha doc
    always @(negedge PCLK) if (PRESETn && !(PSEL && PENABLE && !PWRITE) && PRDATA !== 32'h0)
        check(0, $sformatf("PRDATA = %h ngoai pha doc", PRDATA));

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

    // Cho thanh ghi thoa mask/val (toi da lim lan doc)
    task automatic poll(input [11:0] addr, input [31:0] mask, input [31:0] val, input integer lim,
                        output integer n, output [31:0] d);
        n = 0;
        do begin rd(addr, d); n++; end while ((d & mask) !== val && n < lim);
        if ((d & mask) !== val) check(0, $sformatf("het gio cho 0x%03h & %h == %h (doc %h)", addr, mask, val, d));
    endtask

    // Chay mot vector qua APB; dv_busy = 1 thi xung DATA_VALID them khi loi ban
    task automatic run_vec(input integer v, input bit dv_busy);
        integer n, b, nb;
        reg [31:0] d, d2;
        reg [255:0] got;
        string tag;
        tag = $sformatf("T4 v%0d(%s)", v, v_mode[v] ? "hash" : "aead");
        for (int i = 0; i < 4; i++) begin
            wr(A_KEY + 4 * i,   v_key[v][127 - 32 * i -: 32]);
            wr(A_NONCE + 4 * i, v_nonce[v][127 - 32 * i -: 32]);
        end
        check(dut.full_key === v_key[v] && dut.full_nonce === v_nonce[v], {tag, " KEY/NONCE den loi"});
        wr(A_CTRL, {30'h0, v_mode[v], 1'b1});
        rd(A_CTRL, d);
        check(d === {30'h0, v_mode[v], 1'b0}, $sformatf("%s START tu xoa: CTRL = %h", tag, d));
        for (b = 0; b < v_nblk[v]; b++) begin
            nb = v_first[v] + b;
            poll(A_STATUS, 32'h9, 32'h9, 50, n, d);
            wr(A_DIN, b_data[nb][63:32]);
            wr(A_DIN + 4, b_data[nb][31:0]);
            check(dut.full_data === b_data[nb], {tag, " DATA_IN den loi"});
            wr(A_CTRL, {24'h0, b_cmd[nb], 1'b1, 2'b00, v_mode[v], 1'b0});
            if (dv_busy && b_cmd[nb] == 3'd2) begin
                // loi dang PROCESS (ready = 0): DATA_VALID them bi bo qua, DATA_OUT giu
                wr(A_CTRL, {24'h0, b_cmd[nb], 1'b1, 2'b00, v_mode[v], 1'b0});
                check(dut.ascon_ready === 1'b0, {tag, " loi van ban (PROCESS) sau xung DATA_VALID them"});
            end
            if (b_cmd[nb] == 3'd2 || b_cmd[nb] == 3'd3) begin
                rd(A_DOUT, d); rd(A_DOUT + 4, d2);
                check({d, d2} === b_ct[nb], $sformatf("%s khoi %0d DATA_OUT = %h%h, mong %h", tag, b, d, d2, b_ct[nb]));
            end
        end
        poll(A_STATUS, 32'h2, 32'h2, 50, n, d);
        check(ascon_irq === 1'b1 && d[0] === 1'b1, {tag, " DONE -> irq, READY"});
        for (int i = 0; i < 8; i++) begin
            rd(A_TAG + 4 * i, d);
            got[255 - 32 * i -: 32] = d;
        end
        if (v_mode[v]) check(got === v_exp[v], $sformatf("%s HASH = %h, mong %h", tag, got, v_exp[v]));
        else           check(got[255:128] === v_exp[v][127:0], $sformatf("%s TAG = %h, mong %h", tag, got[255:128], v_exp[v][127:0]));
        // ghi STATUS khong co bit 1 -> DONE giu
        wr(A_STATUS, 32'hFFFF_FFFD);
        rd(A_STATUS, d);
        check(d[1] === 1'b1 && ascon_irq === 1'b1, {tag, " ghi STATUS bit1=0: DONE giu"});
        wr(A_STATUS, 32'h2);
        rd(A_STATUS, d);
        check(d[1] === 1'b0 && ascon_irq === 1'b0, {tag, " W1C DONE -> irq = 0"});
    endtask

    function automatic integer popc(input [127:0] x);
        popc = 0;
        for (int i = 0; i < 128; i++) popc += x[i];
    endfunction

    // =========================================================================
    reg [31:0] d, d2, st;
    reg [127:0] r128;
    integer n, c0;
    reg [11:0] bad_wr [0:9];
    reg [11:0] bad_rd [0:9];
    reg [11:0] ok_wr  [0:12];
    initial begin
        $display("=== tb_apb_ascon ===");
        load_kat();
        bad_wr = '{12'h008, 12'h00C, 12'h040, 12'h050, 12'h070, 12'h084, 12'h090, 12'h100, 12'h800, 12'hFFC};
        bad_rd = '{12'h008, 12'h010, 12'h01C, 12'h020, 12'h030, 12'h03C, 12'h0A0, 12'h100, 12'h480, 12'hFFC};
        ok_wr  = '{12'h000, 12'h004, 12'h010, 12'h014, 12'h018, 12'h01C, 12'h020, 12'h024, 12'h028,
                   12'h02C, 12'h030, 12'h034, 12'h080};

        // ---------------- T1 reset --------------------------------------------
        $display("--- T1 reset");
        cycles(3);
        check(ascon_irq === 0 && o_active === 0 && PREADY === 1 && PRDATA === 0, "T1 trong reset: irq/o_active = 0");
        PRESETn = 1;
        cycles(2);
        expect_rd(A_CTRL, 0, "T1 CTRL");
        expect_rd(A_STATUS, 32'h1, "T1 STATUS = READY");
        for (int a = 12'h040; a <= 12'h09C; a += 4)
            if (a != 12'h048 && a != 12'h04C) expect_rd(a, 0, "T1 thanh ghi doc = 0");
        check(ascon_irq === 0 && o_active === 0, "T1 irq/o_active = 0");

        // ---------------- T2 thanh ghi ----------------------------------------
        $display("--- T2 thanh ghi");
        for (int p = 0; p < 4; p++) begin
            wr(A_CTRL, pat[p] & ~32'h0000_001D);          // khong START/DATA_VALID/TRNG
            expect_rd(A_CTRL, pat[p] & ~32'h0000_001D, $sformatf("T2 CTRL mau %0d", p));
            wr(A_PCTRL, pat[p] & ~32'h1);
            expect_rd(A_PCTRL, pat[p] & ~32'h1, $sformatf("T2 PUF_CTRL mau %0d", p));
            for (int i = 0; i < 4; i++) begin
                wr(A_KEY + 4 * i, pat[p] ^ i); wr(A_NONCE + 4 * i, ~pat[p] ^ i);
            end
            wr(A_DIN, pat[p]); wr(A_DIN + 4, ~pat[p]);
            check(dut.full_key === {pat[p] ^ 32'd0, pat[p] ^ 32'd1, pat[p] ^ 32'd2, pat[p] ^ 32'd3} &&
                  dut.full_nonce === {~pat[p] ^ 32'd0, ~pat[p] ^ 32'd1, ~pat[p] ^ 32'd2, ~pat[p] ^ 32'd3} &&
                  dut.full_data === {pat[p], ~pat[p]}, $sformatf("T2 KEY/NONCE/DATA_IN mau %0d", p));
        end
        wr(A_CTRL, 0); wr(A_PCTRL, 0);
        // DATA_VALID khi loi IDLE: tu xoa, loi bo qua
        wr(A_CTRL, 32'h10);
        expect_rd(A_CTRL, 0, "T2 DATA_VALID tu xoa");
        check(dut.ascon_busy === 1'b0, "T2 DATA_VALID o IDLE: loi khong chay");
        // PENABLE khong co PSEL: khong ghi
        @(posedge PCLK); #1 PSEL = 0; PENABLE = 1; PWRITE = 1; PADDR = A_CTRL; PWDATA = 32'h0000_0F00;
        @(posedge PCLK); #1 PENABLE = 0; PWRITE = 0;
        expect_rd(A_CTRL, 0, "T2 PENABLE khong PSEL: khong ghi");

        // ---------------- T3 dia chi ------------------------------------------
        $display("--- T3 dia chi");
        wr(A_CTRL, 32'h0000_AB00); wr(A_PCTRL, 32'h0012_0500);
        for (int i = 0; i < 4; i++) begin wr(A_KEY + 4 * i, 32'h1111_1111 * i); wr(A_NONCE + 4 * i, 32'h2222_2222 * i); end
        r128 = dut.full_key;
        for (int i = 0; i < 10; i++) begin
            wr(bad_wr[i], 32'hFFFF_FFFF);
            check(last_err === 1'b1, $sformatf("T3 ghi 0x%03h -> PSLVERR", bad_wr[i]));
        end
        expect_rd(A_CTRL, 32'h0000_AB00, "T3 CTRL khong bi ghi de");
        expect_rd(A_PCTRL, 32'h0012_0500, "T3 PUF_CTRL khong bi ghi de");
        check(dut.full_key === r128 && dut.done_sticky === 1'b0, "T3 KEY khong bi ghi de");
        for (int i = 0; i < 10; i++) begin
            rd(bad_rd[i], d);
            check(last_err === 1'b1 && d === 32'h0, $sformatf("T3 doc 0x%03h -> PSLVERR, PRDATA = %h", bad_rd[i], d));
        end
        for (int i = 0; i < 13; i++) begin
            wr(ok_wr[i], (ok_wr[i] == A_CTRL || ok_wr[i] == A_PCTRL) ? 32'h0 : 32'h0000_0001);
            check(last_err === 1'b0, $sformatf("T3 ghi 0x%03h khong loi", ok_wr[i]));
        end
        for (int a = 0; a <= 12'h09C; a += 4)
            if ((a <= 12'h004) || (a >= 12'h040 && a != 12'h048 && a != 12'h04C)) begin
                rd(a, d);
                check(last_err === 1'b0, $sformatf("T3 doc 0x%03h khong loi", a));
            end

        // ---------------- T4 ASCON qua APB ------------------------------------
        $display("--- T4 ASCON KAT qua APB (%0d vector)", nvec);
        for (int v = 0; v < nvec; v++) run_vec(v, v == 1);
        // mux 0x050: vector cuoi la Hash -> MODE=0 hien TAG cu, MODE=1 hien HASH
        wr(A_CTRL, 32'h0);
        rd(A_TAG, d);
        check(d === dut.ascon_tag_out[127:96], "T4 MODE=0: 0x050 = TAG[127:96]");
        wr(A_CTRL, 32'h2);
        rd(A_TAG, d);
        check(d === dut.ascon_hash_out[255:224], "T4 MODE=1: 0x050 = HASH[255:224]");
        wr(A_CTRL, 32'h0);

        // ---------------- T5 o_active -----------------------------------------
        $display("--- T5 o_active");
        check(o_active === 1'b0, "T5 ranh: o_active = 0");
        fork
            wr(A_CTRL, 32'h1);                                   // START AEAD
            begin
                @(posedge PCLK iff (PSEL && PENABLE)); #1;
                check(o_active === 1'b1 && dut.ascon_busy === 1'b0 && dut.ctrl_reg[0], "T5 o_active do START");
                @(posedge PCLK); #1;
                check(o_active === 1'b1 && dut.ascon_busy === 1'b1 && !dut.ctrl_reg[0], "T5 o_active do loi ban");
            end
        join
        // bo giao dich do dang: reset
        cycles(20);
        PRESETn = 0; cycles(2); PRESETn = 1;
        fork
            wr(A_CTRL, 32'h10);                                  // DATA_VALID khi IDLE
            begin
                @(posedge PCLK iff (PSEL && PENABLE)); #1;
                check(o_active === 1'b1 && dut.ascon_busy === 1'b0 && dut.ctrl_reg[4], "T5 o_active do DATA_VALID");
            end
        join
        cycles(2);
        check(o_active === 1'b0, "T5 o_active ve 0");
        wr(A_CTRL, 32'h8);
        check(o_active === 1'b1, "T5 o_active do TRNG_EN");
        wr(A_CTRL, 32'h0);
        check(o_active === 1'b0, "T5 tat TRNG_EN -> 0");
        fork
            wr(A_PCTRL, 32'h0004_0401);                          // PUF START, chal 4, win 4
            begin
                @(posedge PCLK iff (PSEL && PENABLE)); #1;
                check(o_active === 1'b1 && dut.puf_busy === 1'b0 && dut.puf_ctrl_reg[0], "T5 o_active do PUF START");
                @(posedge PCLK); #1;
                check(o_active === 1'b1 && dut.puf_busy === 1'b1 && !dut.puf_ctrl_reg[0], "T5 o_active do PUF busy");
            end
        join
        poll(A_PSTAT, 32'h3, 32'h2, 50, n, d);
        check(o_active === 1'b0, "T5 PUF xong -> o_active = 0");

        // ---------------- T6 TRNG ---------------------------------------------
        $display("--- T6 TRNG");
        rd(A_STATUS, d);
        check(d[2] === 1'b0, "T6 VALID = 0 khi chua bat");
        wr(A_CTRL, 32'h8);
        c0 = $time / 10;
        poll(A_STATUS, 32'h4, 32'h4, 1000, n, d);
        n = $time / 10 - c0;
        check(n >= 2048 && n <= 2060, $sformatf("T6 VALID sau ~%0d chu ky (2048)", n));
        for (int i = 0; i < 4; i++) begin rd(A_RAND + 4 * i, d); r128[127 - 32 * i -: 32] = d; end
        check(r128 === dut.trng_rand_out && r128 !== 0, $sformatf("T6 RAND = %h", r128));
        cycles(100);
        rd(A_RAND, d);
        check(d === r128[127:96], "T6 RAND on dinh khi VALID");
        wr(A_CTRL, 32'hC);                                       // TRNG_RST
        rd(A_STATUS, d);
        check(d[2] === 1'b0, "T6 TRNG_RST -> VALID = 0");
        expect_rd(A_RAND, 0, "T6 TRNG_RST -> RAND = 0");
        wr(A_CTRL, 32'h8);
        poll(A_STATUS, 32'h4, 32'h4, 1000, n, d);
        check(dut.trng_valid === 1'b1, "T6 mau moi sau TRNG_RST");
        PRESETn = 0; #1;
        check(dut.u_trng.reset === 1'b1, "T6 PRESETn -> reset TRNG");
        cycles(2); PRESETn = 1;
        cycles(2);
        check(dut.trng_valid === 1'b0 && dut.trng_rand_out === 0 && dut.ctrl_reg === 0, "T6 PRESETn xoa TRNG");

        // ---------------- T7 PUF -----------------------------------------------
        $display("--- T7 PUF");
        wr(A_PCTRL, {8'h0, 8'd9, 3'b0, 5'd6, 6'b0, 1'b0, 1'b1});   // chal 9, win 6, START
        expect_rd(A_PCTRL, {8'h0, 8'd9, 3'b0, 5'd6, 6'b0, 1'b0, 1'b0}, "T7 PUF START tu xoa");
        rd(A_PSTAT, d);
        check(d[0] === 1'b1, "T7 PUF BUSY");
        poll(A_PSTAT, 32'h3, 32'h2, 100, n, d);
        rd(A_PCNTA, d); rd(A_PCNTB, d2);
        check(d >= 130 && d <= 175 && d2 >= 130 && d2 <= 175, $sformatf("T7 CNT_A = %0d CNT_B = %0d (~152)", d, d2));
        rd(A_PSTAT, st);
        check(st[2] === (d > d2), "T7 LAST_BIT = CNT_A > CNT_B");
        wr(A_PCTRL, {8'h0, 8'd0, 3'b0, 5'd6, 6'b0, 1'b1, 1'b1});   // SCAN
        poll(A_PSTAT, 32'h3, 32'h2, 5000, n, d);
        for (int i = 0; i < 4; i++) begin rd(A_PRESP + 4 * i, d); r128[127 - 32 * i -: 32] = d; end
        check(r128 === dut.puf_resp, "T7 PUF_RESP = resp noi bo");
        check(popc(r128) >= 30 && popc(r128) <= 98, $sformatf("T7 PUF_RESP %h (%0d bit 1)", r128, popc(r128)));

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
