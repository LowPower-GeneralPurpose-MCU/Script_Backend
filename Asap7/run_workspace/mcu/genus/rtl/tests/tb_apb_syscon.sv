`timescale 1ns / 1ps
// =============================================================================
// tb_apb_syscon.sv - test chuc nang block-level cho peripheral/apb_syscon.v
//     ./run_block_sim.sh apb_syscon          (COV=1 de lay code coverage)
//
// Tu kiem tra.  Nhip APB bam axi_to_apb_bridge + apb_interconnect (penable toi
// slave bi che khi slave dang bao pready).  Tham so mac dinh nhu top_soc
// (DBG_DECIDE_CYCLES = 4096).
//
//   T1  POR: gia tri mac dinh moi thanh ghi + dau ra
//   T2  doc/ghi RESET_VECTOR, CLK_GATE (bit6 chi doc), PWR_CTRL, PWR_STATUS,
//       SW_RESET doc 0, loi bus (dia chi sai, ghi PWR_STATUS)
//   T3  warm reset: mien POR song sot, mien warm ve mac dinh
//   T4  RST_CAUSE: WDT / NDM / SW (khoa dung, khoa sai), W1C, set thang clear
//   T5  BOOT_LOCK
//   T6  khoa debug: het cua so -> OPEN; OPEN som; LOCK; OPEN+LOCK; OPEN->LOCKED;
//       LOCKED khong mo lai, song qua warm reset
//   T7  ngu / thuc CPU: WFI, irq, haltreq, uu tien, DBG_SLEEP
// =============================================================================
module tb_apb_syscon;
    localparam real T = 10.0;
    localparam integer DECIDE = 4096;
    localparam [11:0] A_VEC = 12'h000, A_CG = 12'h004, A_CAUSE = 12'h008, A_SWR = 12'h00C,
                      A_SEC = 12'h010, A_PWR = 12'h014, A_PST = 12'h018;
    localparam [31:0] KEY = 32'h05FA_0001;

    reg         pclk = 0, presetn = 0, porn = 0;
    reg  [11:0] paddr = 0;
    reg         psel = 0, penable = 0, pwrite = 0;
    reg  [31:0] pwdata = 0;
    wire        pready, pslverr;
    wire [31:0] prdata;
    wire [31:0] o_reset_vector;
    reg         i_wfi_sleep = 0, i_ext_irq = 0, i_dbg_halt_req = 0, i_dbg_keep_clk = 0;
    reg         i_wdt_rst = 0, i_ndm_rst = 0, i_dbg_clk_on = 0;
    reg  [3:0]  i_acc_pwr_status = 4'h0;
    wire        o_sw_rst_req, o_dbg_allow, o_acc_pwr_req, o_cpu_clk_en;
    wire        o_pwm_clk_en, o_urt_clk_en, o_spi_clk_en, o_i2c_clk_en, o_gpo_clk_en,
                o_acc_clk_en, o_asc_clk_en, o_ur1_clk_en, o_tm0_clk_en, o_tm1_clk_en;

    wire penable_s = penable & ~pready;

    apb_syscon dut (
        .pclk(pclk), .presetn(presetn), .porn(porn), .paddr(paddr), .psel(psel),
        .penable(penable_s), .pwrite(pwrite), .pwdata(pwdata), .pready(pready),
        .prdata(prdata), .pslverr(pslverr), .o_reset_vector(o_reset_vector),
        .i_wfi_sleep(i_wfi_sleep), .i_ext_irq(i_ext_irq), .i_dbg_halt_req(i_dbg_halt_req),
        .i_dbg_keep_clk(i_dbg_keep_clk), .i_wdt_rst(i_wdt_rst), .i_ndm_rst(i_ndm_rst),
        .o_sw_rst_req(o_sw_rst_req), .i_dbg_clk_on(i_dbg_clk_on), .o_dbg_allow(o_dbg_allow),
        .o_acc_pwr_req(o_acc_pwr_req), .i_acc_pwr_status(i_acc_pwr_status),
        .o_cpu_clk_en(o_cpu_clk_en), .o_pwm_clk_en(o_pwm_clk_en), .o_urt_clk_en(o_urt_clk_en),
        .o_spi_clk_en(o_spi_clk_en), .o_i2c_clk_en(o_i2c_clk_en), .o_gpo_clk_en(o_gpo_clk_en),
        .o_acc_clk_en(o_acc_clk_en), .o_asc_clk_en(o_asc_clk_en), .o_ur1_clk_en(o_ur1_clk_en),
        .o_tm0_clk_en(o_tm0_clk_en), .o_tm1_clk_en(o_tm1_clk_en)
    );

    wire [10:0] clk_en_vec = {o_tm1_clk_en, o_tm0_clk_en, o_ur1_clk_en, o_asc_clk_en, 1'b0,
                              o_acc_clk_en, o_gpo_clk_en, o_i2c_clk_en, o_spi_clk_en,
                              o_urt_clk_en, o_pwm_clk_en};

    always #(T / 2) pclk = ~pclk;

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

    reg last_err;
    task automatic apb(input bit wr, input [11:0] addr, input [31:0] wdata, output [31:0] rdata);
        @(posedge pclk); #1;
        psel = 1; penable = 0; pwrite = wr; paddr = addr; pwdata = wdata;
        @(posedge pclk); #1;
        penable = 1;
        do @(negedge pclk); while (!pready);
        rdata = prdata;
        last_err = pslverr;
        @(posedge pclk); #1;
        psel = 0; penable = 0; pwrite = 0;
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
        repeat (k) @(posedge pclk);
    endtask

    task automatic por();
        @(posedge pclk); #2;
        porn = 0; presetn = 0;
        cycles(3); #1;
        porn = 1; presetn = 1;
    endtask
    task automatic warm_reset();
        @(posedge pclk); #2;
        presetn = 0;
        cycles(3); #1;
        presetn = 1;
    endtask

    // =========================================================================
    reg [31:0] d;
    integer i, k;
    initial begin
        $display("=== tb_apb_syscon ===");
        cycles(3);
        #1 porn = 1; presetn = 1;

        // ------------------------------------------------------------- T1
        $display("[TB] --- T1 POR ---");
        check(o_reset_vector === 32'h0001_0000 && o_acc_pwr_req === 1 && o_dbg_allow === 0 &&
              o_sw_rst_req === 0 && o_cpu_clk_en === 1 && clk_en_vec === 11'h003 && pready === 0 &&
              pslverr === 0, "dau ra sau POR");
        expect_rd(A_VEC,   32'h0001_0000, "RESET_VECTOR POR");
        expect_rd(A_CG,    32'h003, "CLK_GATE POR");
        expect_rd(A_CAUSE, 32'h1, "RST_CAUSE POR = EXT");
        expect_rd(A_SWR,   32'h0, "SW_RESET doc 0");
        expect_rd(A_SEC,   32'h0, "SEC POR = UNDECIDED");
        expect_rd(A_PWR,   32'h1, "PWR_CTRL POR = 1");
        expect_rd(A_PST,   32'h0, "PWR_STATUS = dau vao 0");

        // ------------------------------------------------------------- T2
        $display("[TB] --- T2 thanh ghi ---");
        for (k = 0; k < 4; k++) begin
            wr(A_VEC, pat[k]);
            check(last_err === 0, "ghi RESET_VECTOR khong loi");
            expect_rd(A_VEC, pat[k], "RESET_VECTOR R/W");
            check(o_reset_vector === pat[k], "o_reset_vector = thanh ghi");
            wr(A_CG, pat[k]);
            i_dbg_clk_on = ~pat[k][6];
            #1;
            expect_rd(A_CG, (pat[k] & 32'h7BF) | (i_dbg_clk_on << 6), "CLK_GATE R/W, bit6 = i_dbg_clk_on");
            check(clk_en_vec === (pat[k][10:0] & 11'h7BF), $sformatf("o_*_clk_en = CLK_GATE (%h)", clk_en_vec));
            wr(A_PWR, pat[k]);
            expect_rd(A_PWR, pat[k] & 1, "PWR_CTRL R/W");
            check(o_acc_pwr_req === pat[k][0], "o_acc_pwr_req = PWR_CTRL[0]");
        end
        for (k = 0; k < 11; k++) begin
            wr(A_CG, 32'h1 << k);
            check(clk_en_vec === ((11'h1 << k) & 11'h7BF), $sformatf("CLK_GATE chi bit %0d", k));
        end
        i_dbg_clk_on = 0;
        for (k = 0; k < 16; k++) begin
            i_acc_pwr_status = k;
            expect_rd(A_PST, k, "PWR_STATUS = i_acc_pwr_status");
        end
        i_acc_pwr_status = 0;
        wr(A_PST, 32'hF);
        check(last_err === 1, "ghi PWR_STATUS -> pslverr");
        for (k = 0; k < 12; k++) begin
            reg [11:0] a;
            a = 12'h1 << k;
            if (a == A_CG || a == A_CAUSE || a == A_SEC) a = a | 12'h800;
            wr(a, 32'hFFFF_FFFF);
            check(last_err === 1, $sformatf("ghi dia chi sai 0x%03h -> pslverr", a));
            rd(a, d);
            check(d === 0 && last_err === 1, $sformatf("doc dia chi sai 0x%03h -> 0 + pslverr", a));
        end
        wr(12'h01C, 0); check(last_err === 1, "ghi 0x01C -> pslverr");
        expect_rd(A_VEC, 32'h5555_5555, "RESET_VECTOR khong doi sau ghi sai");
        expect_rd(A_CG, 32'h400, "CLK_GATE khong doi sau ghi sai");
        expect_rd(A_PWR, 32'h1, "PWR_CTRL khong doi sau ghi sai");
        expect_rd(A_CAUSE, 32'h1, "RST_CAUSE khong doi sau ghi sai");

        // ------------------------------------------------------------- T4
        $display("[TB] --- T4 RST_CAUSE ---");
        wr(A_CAUSE, 32'hF);
        expect_rd(A_CAUSE, 32'h0, "W1C xoa EXT");
        @(posedge pclk); #1 i_wdt_rst = 1; @(posedge pclk); #1 i_wdt_rst = 0;
        expect_rd(A_CAUSE, 32'h2, "WDT -> bit1");
        @(posedge pclk); #1 i_ndm_rst = 1; @(posedge pclk); #1 i_ndm_rst = 0;
        expect_rd(A_CAUSE, 32'h6, "NDM -> bit2 (cong don)");
        wr(A_SWR, 32'h05FA_0000); check(last_err === 1 && o_sw_rst_req === 0, "SW_RESET khoa sai 05FA_0000 -> pslverr, khong req");
        wr(A_SWR, 32'h0000_0001); check(last_err === 1 && o_sw_rst_req === 0, "SW_RESET khoa sai 0000_0001");
        wr(A_SWR, 32'hFFFF_FFFF); check(last_err === 1 && o_sw_rst_req === 0, "SW_RESET khoa sai FFFF_FFFF");
        expect_rd(A_CAUSE, 32'h6, "khoa sai khong dat bit SW");
        wr(A_CAUSE, 32'h0);
        expect_rd(A_CAUSE, 32'h6, "ghi 0 khong xoa");
        wr(A_CAUSE, 32'h4);
        expect_rd(A_CAUSE, 32'h2, "W1C chi xoa bit2");
        i_wdt_rst = 1;
        wr(A_CAUSE, 32'h2);
        i_wdt_rst = 0;
        expect_rd(A_CAUSE, 32'h2, "WDT set thang W1C cung chu ky");
        wr(A_CAUSE, 32'h2);
        expect_rd(A_CAUSE, 32'h0, "W1C xoa bit1");
        wr(A_SWR, KEY);
        check(last_err === 0, "SW_RESET khoa dung: khong loi");
        cycles(5);
        check(o_sw_rst_req === 1, "o_sw_rst_req = 1 va giu");
        expect_rd(A_CAUSE, 32'h8, "SW -> bit3");
        warm_reset();
        check(o_sw_rst_req === 0, "warm reset xoa o_sw_rst_req");
        expect_rd(A_CAUSE, 32'h8, "RST_CAUSE song qua warm reset");

        // ------------------------------------------------------------- T3
        $display("[TB] --- T3 warm reset ---");
        wr(A_VEC, 32'hCAFE_0100);
        wr(A_CG, 32'h7FF); wr(A_PWR, 0);
        @(posedge pclk); #1 i_wfi_sleep = 1; @(posedge pclk); #1 i_wfi_sleep = 0;
        check(o_cpu_clk_en === 0, "CPU dang ngu truoc warm reset");
        warm_reset();
        check(o_cpu_clk_en === 1, "warm reset xoa trang thai ngu");
        expect_rd(A_VEC, 32'hCAFE_0100, "RESET_VECTOR song qua warm reset");
        expect_rd(A_CG, 32'h003, "CLK_GATE ve mac dinh");
        expect_rd(A_PWR, 32'h1, "PWR_CTRL ve 1");
        check(o_reset_vector === 32'hCAFE_0100 && clk_en_vec === 11'h003 && o_acc_pwr_req === 1, "dau ra sau warm reset");

        // ------------------------------------------------------------- T5
        $display("[TB] --- T5 BOOT_LOCK ---");
        wr(A_SEC, 32'h1);
        rd(A_SEC, d); check(d[0] === 1, "BOOT_LOCK = 1");
        wr(A_VEC, 32'h1234_5678);
        check(last_err === 0, "ghi vector khi khoa: khong loi");
        expect_rd(A_VEC, 32'hCAFE_0100, "ghi vector bi bo qua khi BOOT_LOCK");
        wr(A_SEC, 32'h0);
        rd(A_SEC, d); check(d[0] === 1, "ghi SEC=0 khong mo (RW1S)");
        warm_reset();
        rd(A_SEC, d); check(d[0] === 1, "BOOT_LOCK song qua warm reset");
        wr(A_VEC, 32'h1234_5678);
        expect_rd(A_VEC, 32'hCAFE_0100, "van khoa sau warm reset");

        // ------------------------------------------------------------- T6
        $display("[TB] --- T6 khoa debug ---");
        // (a) het cua so -> OPEN
        por();
        expect_rd(A_VEC, 32'h0001_0000, "POR: vector ve mac dinh, BOOT_LOCK mo");
        expect_rd(A_CAUSE, 32'h1, "POR: RST_CAUSE = EXT");
        rd(A_SEC, d); check(d === 0, "POR: SEC = 0");
        wait (dut.dbg_tmr_q == DECIDE - 2);
        @(posedge pclk); #1;
        check(o_dbg_allow === 0, "truoc het cua so: chua OPEN");
        @(posedge pclk); #1;
        check(o_dbg_allow === 1, "het cua so DBG_DECIDE_CYCLES -> OPEN");
        expect_rd(A_SEC, 32'h2, "SEC = DBG_OPEN");
        wr(A_SEC, 32'h2); wr(A_SEC, 32'h1);
        expect_rd(A_SEC, 32'h3, "OPEN: ghi SEC khong co bit2 -> van OPEN");
        wr(A_SEC, 32'h4);
        check(o_dbg_allow === 0, "OPEN -> LOCKED");
        expect_rd(A_SEC, 32'h5, "SEC = DBG_LOCK | BOOT_LOCK");
        wr(A_SEC, 32'h2);
        expect_rd(A_SEC, 32'h5, "LOCKED: ghi OPEN khong mo");
        warm_reset();
        expect_rd(A_SEC, 32'h5, "LOCKED song qua warm reset");
        check(o_dbg_allow === 0, "LOCKED: dbg_allow = 0");
        // (b) ghi DBG_OPEN som
        por();
        cycles(5);
        wr(A_SEC, 32'h2);
        check(o_dbg_allow === 1, "OPEN som bang ghi SEC bit1");
        expect_rd(A_SEC, 32'h2, "SEC = 0x2");
        // (c) ghi DBG_LOCK trong UNDECIDED, het cua so khong mo
        por();
        wr(A_SEC, 32'h4);
        cycles(DECIDE + 10);
        check(o_dbg_allow === 0, "UNDECIDED -> LOCKED, het cua so khong mo");
        expect_rd(A_SEC, 32'h4, "SEC = 0x4");
        // (d) OPEN + LOCK cung luc -> LOCK
        por();
        wr(A_SEC, 32'h6);
        expect_rd(A_SEC, 32'h4, "OPEN+LOCK cung luc -> LOCKED");
        // (e) UNDECIDED: ghi SEC chi bit0 -> van UNDECIDED
        por();
        wr(A_SEC, 32'h1);
        expect_rd(A_SEC, 32'h1, "UNDECIDED: ghi BOOT_LOCK khong doi trang thai debug");
        check(o_dbg_allow === 0, "UNDECIDED: dbg_allow = 0");

        // ------------------------------------------------------------- T7
        $display("[TB] --- T7 ngu / thuc ---");
        @(posedge pclk); #1 i_wfi_sleep = 1;
        @(posedge pclk); #1 i_wfi_sleep = 0;
        check(o_cpu_clk_en === 0, "WFI -> cpu_clk_en = 0");
        cycles(3);
        check(o_cpu_clk_en === 0, "van ngu khi khong co su kien");
        i_dbg_keep_clk = 1; #1;
        check(o_cpu_clk_en === 1, "DBG_SLEEP giu clock khi ngu");
        i_dbg_keep_clk = 0; #1;
        check(o_cpu_clk_en === 0, "bo DBG_SLEEP -> tat clock");
        @(posedge pclk); #1 i_ext_irq = 1;
        @(posedge pclk); #1 i_ext_irq = 0;
        check(o_cpu_clk_en === 1, "irq danh thuc");
        @(posedge pclk); #1 i_wfi_sleep = 1;
        @(posedge pclk); #1 i_wfi_sleep = 0;
        check(o_cpu_clk_en === 0, "ngu lai");
        @(posedge pclk); #1 i_dbg_halt_req = 1;
        @(posedge pclk); #1 i_dbg_halt_req = 0;
        check(o_cpu_clk_en === 1, "haltreq danh thuc");
        @(posedge pclk); #1 i_wfi_sleep = 1; i_ext_irq = 1;
        @(posedge pclk); #1 i_wfi_sleep = 0; i_ext_irq = 0;
        check(o_cpu_clk_en === 1, "irq + wfi cung chu ky -> khong ngu");
        @(posedge pclk); #1 i_wfi_sleep = 1; i_dbg_halt_req = 1;
        @(posedge pclk); #1 i_wfi_sleep = 0; i_dbg_halt_req = 0;
        check(o_cpu_clk_en === 1, "haltreq + wfi cung chu ky -> khong ngu");

        cycles(5);
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        if (n_fail == 0) $display("RESULT: PASS");
        else             $display("RESULT: FAIL");
        $finish;
    end

    initial begin
        #5ms;
        $display("[TB][FAIL] timeout");
        $display("RESULT: FAIL");
        $finish;
    end
endmodule
