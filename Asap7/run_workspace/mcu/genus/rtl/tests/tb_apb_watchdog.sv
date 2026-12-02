`timescale 1ns / 1ps
// =============================================================================
// tb_apb_watchdog.sv - test chuc nang block-level cho peripheral/apb_watchdog.v
//     ./run_block_sim.sh apb_watchdog          (COV=1 de lay code coverage)
// vplan: tests/vplan/apb_watchdog.csv
//
// Tu kiem tra.  Nhip APB bam axi_to_apb_bridge.  rtc_tick la xung 1 chu ky pclk
// do TB tao.  counter khong doc duoc qua APB -> doc phan cap dut.counter.
//
//   T1  reset            T2  doc/ghi LOAD/CTRL      T3  loi APB + pstrb
//   T4  FEED dung / sai
//   T5  dem theo tick, EN = 0, het gio -> IRQ / RST / ca hai, tick khi = 0
//   T6  irq/rst giu toi FEED, FEED trung tick, bat EN truoc FEED
//   T7  lat moi bit counter
// =============================================================================
module tb_apb_watchdog;
    localparam real T = 10.0;
    localparam [11:0] A_LOAD = 12'h000, A_CTRL = 12'h004, A_FEED = 12'h008;
    localparam [31:0] MAGIC = 32'h5A5A_5A5A;

    reg         pclk = 0, presetn = 0;
    reg  [11:0] paddr = 0;
    reg         psel = 0, penable = 0, pwrite = 0;
    reg  [31:0] pwdata = 0;
    reg  [3:0]  pstrb = 4'hF;
    reg         rtc_tick = 0;
    wire        pready, pslverr, wdt_irq, wdt_rst;
    wire [31:0] prdata;

    apb_watchdog dut (
        .pclk(pclk), .presetn(presetn), .psel(psel), .penable(penable), .pwrite(pwrite),
        .paddr(paddr), .pwdata(pwdata), .pstrb(pstrb), .prdata(prdata), .pready(pready),
        .pslverr(pslverr), .rtc_tick(rtc_tick), .wdt_irq(wdt_irq), .wdt_rst(wdt_rst)
    );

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

    // ---- APB master (nhip cua axi_to_apb_bridge) ----------------------------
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

    // k xung rtc_tick, moi xung 1 chu ky, cach nhau 3 chu ky
    task automatic ticks(input integer k);
        repeat (k) begin
            @(negedge pclk); rtc_tick = 1;
            @(negedge pclk); rtc_tick = 0;
            @(negedge pclk); @(negedge pclk);
        end
    endtask

    task automatic feed(input [31:0] load);
        wr(A_LOAD, load); wr(A_FEED, MAGIC); cycles(1);
    endtask

    // =========================================================================
    reg [31:0] d;
    initial begin
        $display("=== tb_apb_watchdog ===");
        cycles(3);
        presetn = 1;
        cycles(2);

        // ---------------- T1 reset ------------------------------------------
        $display("--- T1 reset");
        expect_rd(A_LOAD, 32'hFFFF_FFFF, "T1 LOAD");
        expect_rd(A_CTRL, 32'h0,         "T1 CTRL");
        check(dut.counter === 32'h0, "T1 counter = 0");
        check(wdt_irq === 1'b0 && wdt_rst === 1'b0, "T1 irq/rst = 0");

        // ---------------- T2 doc/ghi ----------------------------------------
        $display("--- T2 doc/ghi");
        for (int i = 0; i < 10; i++) begin
            reg [31:0] v;
            v = (i < 4) ? pat[i] : $urandom;
            wr(A_LOAD, v); expect_rd(A_LOAD, v, "T2 LOAD");
        end
        feed(32'hFFFF_FFFF);              // counter != 0: bat EN khong het gio
        for (int i = 0; i < 8; i++) begin
            wr(A_CTRL, 32'hFFFF_FFF8 | i); expect_rd(A_CTRL, i, $sformatf("T2 CTRL = %0d", i));
        end
        wr(A_CTRL, 32'hAAAA_AAAA); expect_rd(A_CTRL, 32'h2, "T2 CTRL AA");
        wr(A_CTRL, 32'h5555_5555); expect_rd(A_CTRL, 32'h5, "T2 CTRL 55");
        wr(A_CTRL, 0);
        check(wdt_irq === 1'b0 && wdt_rst === 1'b0, "T2 khong het gio");

        // ---------------- T3 loi APB ----------------------------------------
        $display("--- T3 loi APB");
        wr(A_LOAD, 32'h1234_5678); wr(A_CTRL, 32'h6);
        wr(12'h00C, 32'hFFFF_FFFF); check(last_err === 1'b1, "T3 ghi 0x00C -> PSLVERR");
        wr(12'h001, 32'hFFFF_FFFF); check(last_err === 1'b1, "T3 ghi 0x001 -> PSLVERR");
        wr(12'h002, 32'hFFFF_FFFF); check(last_err === 1'b1, "T3 ghi 0x002 -> PSLVERR");
        wr(12'h800, 32'hFFFF_FFFF); check(last_err === 1'b1, "T3 ghi 0x800 -> PSLVERR");
        wr(12'hFFC, 32'hFFFF_FFFF); check(last_err === 1'b1, "T3 ghi 0xFFC -> PSLVERR");
        wr(12'hFFF, 32'hFFFF_FFFF); check(last_err === 1'b1, "T3 ghi 0xFFF -> PSLVERR");
        rd(A_FEED, d);  check(last_err === 1'b0 && d === 0, "T3 doc FEED -> 0, khong loi");
        rd(12'h00C, d); check(last_err === 1'b0 && d === 0, "T3 doc 0x00C -> 0, khong loi");
        rd(12'h800, d); check(last_err === 1'b0 && d === 0, "T3 doc 0x800 -> 0, khong loi");
        rd(12'hFFF, d); check(last_err === 1'b0 && d === 0, "T3 doc 0xFFF -> 0, khong loi");
        expect_rd(A_LOAD, 32'h1234_5678, "T3 LOAD khong doi");
        expect_rd(A_CTRL, 32'h6,         "T3 CTRL khong doi");
        wr(A_LOAD, 0); check(last_err === 1'b0, "T3 ghi dung -> khong loi");
        pstrb = 4'h0; wr(A_LOAD, 32'hCAFE_F00D); expect_rd(A_LOAD, 32'hCAFE_F00D, "T3 pstrb = 0 bi bo qua");
        pstrb = 4'hF; wr(A_CTRL, 0);

        // ---------------- T4 FEED -------------------------------------------
        $display("--- T4 FEED");
        feed(100);
        check(dut.counter === 100, $sformatf("T4 FEED dung -> counter = %0d", dut.counter));
        wr(A_LOAD, 50);
        wr(A_FEED, 32'hDEAD_BEEF); wr(A_FEED, MAGIC + 1); wr(A_FEED, 0); wr(A_FEED, ~MAGIC);
        check(dut.counter === 100, "T4 FEED sai bi bo qua");
        wr(A_FEED, MAGIC); cycles(1);
        check(dut.counter === 50, "T4 FEED dung nap LOAD moi");

        // ---------------- T5 dem + het gio ----------------------------------
        $display("--- T5 dem + het gio");
        feed(5);
        wr(A_CTRL, 32'h3);                       // EN | IE
        cycles(20);
        check(dut.counter === 5, "T5 khong tick -> khong giam");
        ticks(4);
        check(dut.counter === 1 && wdt_irq === 1'b0, $sformatf("T5 4 tick -> counter %0d, irq %b", dut.counter, wdt_irq));
        ticks(1);
        check(dut.counter === 0 && wdt_irq === 1'b1 && wdt_rst === 1'b0, "T5 tick thu 5 -> het gio, IRQ, khong RST");
        ticks(3);
        check(dut.counter === 0, "T5 tick khi counter = 0 -> giu 0");
        wr(A_CTRL, 0); feed(7);
        check(wdt_irq === 1'b0, "T5 FEED xoa IRQ");
        ticks(3);
        check(dut.counter === 7, "T5 EN = 0 -> khong giam");
        feed(3); wr(A_CTRL, 32'h5);              // EN | RE
        ticks(3); cycles(1);
        check(wdt_rst === 1'b1 && wdt_irq === 1'b0, "T5 EN|RE het gio -> RST, khong IRQ");
        wr(A_CTRL, 0); feed(2); wr(A_CTRL, 32'h7);
        check(wdt_rst === 1'b0, "T5 FEED xoa RST");
        ticks(2); cycles(1);
        check(wdt_rst === 1'b1 && wdt_irq === 1'b1, "T5 EN|IE|RE -> ca hai");
        wr(A_CTRL, 0); feed(2); wr(A_CTRL, 32'h1);
        ticks(3); cycles(1);
        check(dut.counter === 0 && wdt_irq === 1'b0 && wdt_rst === 1'b0, "T5 EN khong IE/RE -> khong bao");

        // ---------------- T6 sticky + FEED vs tick + EN truoc FEED ----------
        $display("--- T6 sticky / corner");
        wr(A_CTRL, 32'h7); cycles(2);
        check(wdt_irq === 1'b1 && wdt_rst === 1'b1, "T6 bat IE/RE khi counter = 0 -> bao ngay");
        wr(A_CTRL, 0); cycles(5);
        check(wdt_irq === 1'b1 && wdt_rst === 1'b1, "T6 tat EN: irq/rst van giu");
        wr(A_FEED, 32'h1);
        check(wdt_irq === 1'b1, "T6 FEED sai khong xoa irq");
        wr(A_LOAD, 40); wr(A_CTRL, 32'h1);
        fork
            wr(A_FEED, MAGIC);
            begin
                repeat (8) begin
                    @(negedge pclk); rtc_tick = dut.wdt_feed;
                end
                rtc_tick = 0;
            end
        join
        @(negedge pclk);
        check(dut.counter === 40, $sformatf("T6 FEED trung tick -> counter = LOAD (%0d)", dut.counter));
        check(wdt_irq === 1'b0 && wdt_rst === 1'b0, "T6 FEED xoa irq/rst");
        wr(A_CTRL, 0);
        presetn = 0; cycles(2); presetn = 1; cycles(2);
        check(dut.counter === 0 && wdt_irq === 1'b0, "T6 sau reset lai: counter 0, irq 0");
        wr(A_CTRL, 32'h3);
        cycles(1);
        check(wdt_irq === 1'b1, "T6 bat EN|IE truoc FEED -> IRQ ngay (hanh vi RTL, ghi nhan)");
        feed(32'hFFFF_FFFF); wr(A_CTRL, 0);
        check(wdt_irq === 1'b0, "T6 FEED sau do xoa IRQ");

        // ---------------- T7 lat moi bit counter ----------------------------
        $display("--- T7 toggle counter");
        feed(32'hFFFF_FFFF); check(dut.counter === 32'hFFFF_FFFF, "T7 counter = FFFF_FFFF");
        feed(32'h8000_0000); wr(A_CTRL, 32'h1); ticks(1); wr(A_CTRL, 0);
        check(dut.counter === 32'h7FFF_FFFF, $sformatf("T7 8000_0000 - 1 = %h", dut.counter));
        feed(32'h0); check(dut.counter === 32'h0, "T7 counter = 0");
        feed(32'h8000_0000); check(dut.counter === 32'h8000_0000, "T7 counter = 8000_0000");
        feed(32'h0);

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
