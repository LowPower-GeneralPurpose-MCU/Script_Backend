`timescale 1ns / 1ps
// =============================================================================
// tb_apb_gpio.sv - test chuc nang block-level cho peripheral/apb_gpio.v
//     ./run_block_sim.sh apb_gpio          (COV=1 de lay code coverage)
// vplan: tests/vplan/apb_gpio.csv
//
// Tu kiem tra.  Nhip APB bam axi_to_apb_bridge (setup 1 chu ky, access giu toi
// khi thay pready - pready la thanh ghi nen moi lenh ghi chay HAI chu ky).
//
//   T1  reset: gia tri mac dinh moi thanh ghi + chan ra
//   T2  doc/ghi: 0/1/AA/55/ngau nhien moi thanh ghi R/W, gpio_out/gpio_dir
//   T3  dia chi sai / khong thang hang / ghi DATA_IN -> PSLVERR
//   T4  DATA_IN qua dong bo 2FF: gia tri + do tre
//   T5  ngat co huong: canh xuong / len / hai canh / muc cao / muc thap, chan out
//   T6  ngau nhien 32 chan so voi mo hinh
//   T7  INT_STAT W1C tung phan, ghi 0, EN = 0, irq theo tung bit EN, W1C vs muc
// =============================================================================
module tb_apb_gpio;
    localparam real T = 10.0;

    localparam [11:0] A_IN = 12'h000, A_OUT = 12'h004, A_DIR = 12'h008, A_EN = 12'h00C,
                      A_TYPE = 12'h010, A_POL = 12'h014, A_BOTH = 12'h018, A_STAT = 12'h01C;

    reg         pclk = 0, presetn = 0;
    reg  [11:0] paddr = 0;
    reg         psel = 0, penable = 0, pwrite = 0;
    reg  [31:0] pwdata = 0;
    wire        pready, pslverr;
    wire [31:0] prdata;
    reg  [31:0] gpio_in = 0;
    wire [31:0] gpio_out, gpio_dir;
    wire        gpio_irq;

    apb_gpio dut (
        .pclk(pclk), .presetn(presetn), .psel(psel), .penable(penable), .pwrite(pwrite),
        .paddr(paddr), .pwdata(pwdata), .pready(pready), .prdata(prdata), .pslverr(pslverr),
        .gpio_in(gpio_in), .gpio_out(gpio_out), .gpio_dir(gpio_dir), .gpio_irq(gpio_irq)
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

    // ---- mo hinh ngat -------------------------------------------------------
    function automatic [31:0] lvl(input [31:0] x, input [31:0] pol);
        lvl = (pol & x) | (~pol & ~x);
    endfunction
    function automatic [31:0] edg(input [31:0] a, input [31:0] b, input [31:0] pol, input [31:0] both);
        edg = (both & (a ^ b)) | (~both & ((pol & b & ~a) | (~pol & a & ~b)));
    endfunction

    task automatic cfg(input [31:0] ty, input [31:0] po, input [31:0] bo, input [31:0] di, input [31:0] en);
        wr(A_TYPE, ty); wr(A_POL, po); wr(A_BOTH, bo); wr(A_DIR, di); wr(A_EN, en);
    endtask

    // ---- theo doi toggle reg ma XSim bo sot ---------------------------------
    reg [31:0] tg_f2_01 = 0, tg_f2_10 = 0, tg_f3_01 = 0, tg_f3_10 = 0;
    reg [31:0] pv_f2 = 0, pv_f3 = 0;
    always @(posedge pclk) if (presetn) begin
        tg_f2_01 |= ~pv_f2 & dut.sync_f2;  tg_f2_10 |= pv_f2 & ~dut.sync_f2;
        tg_f3_01 |= ~pv_f3 & dut.sync_f3;  tg_f3_10 |= pv_f3 & ~dut.sync_f3;
        pv_f2 = dut.sync_f2; pv_f3 = dut.sync_f3;
    end

    // =========================================================================
    reg [31:0] d, a, b, ty, po, bo, di, en, ex, mask;
    initial begin
        $display("=== tb_apb_gpio ===");
        cycles(3);
        presetn = 1;
        cycles(2);

        // ---------------- T1 reset ------------------------------------------
        $display("--- T1 reset");
        expect_rd(A_IN,   32'h0, "T1 DATA_IN");
        expect_rd(A_OUT,  32'h0, "T1 OUT");
        expect_rd(A_DIR,  32'h0, "T1 DIR");
        expect_rd(A_EN,   32'h0, "T1 INT_EN");
        expect_rd(A_TYPE, 32'h0, "T1 INT_TYPE");
        expect_rd(A_POL,  32'h0, "T1 INT_POL");
        expect_rd(A_BOTH, 32'h0, "T1 INT_BOTH");
        expect_rd(A_STAT, 32'h0, "T1 INT_STAT");
        check(gpio_out === 32'h0 && gpio_dir === 32'h0 && gpio_irq === 1'b0, "T1 chan ra sau reset");

        // ---------------- T2 doc/ghi ----------------------------------------
        $display("--- T2 doc/ghi");
        for (int i = 0; i < 12; i++) begin
            reg [31:0] v;
            v = (i < 4) ? pat[i] : $urandom;
            wr(A_OUT, v);  expect_rd(A_OUT, v, "T2 OUT");
            check(gpio_out === v, "T2 gpio_out = OUT");
            wr(A_DIR, v);  expect_rd(A_DIR, v, "T2 DIR");
            check(gpio_dir === v, "T2 gpio_dir = DIR");
            wr(A_EN, v);   expect_rd(A_EN, v, "T2 INT_EN");
            wr(A_TYPE, v); expect_rd(A_TYPE, v, "T2 INT_TYPE");
            wr(A_POL, v);  expect_rd(A_POL, v, "T2 INT_POL");
            wr(A_BOTH, v); expect_rd(A_BOTH, v, "T2 INT_BOTH");
        end
        cfg(0, 0, 0, 32'hFFFF_FFFF, 0); wr(A_OUT, 0);
        wr(A_STAT, 32'hFFFF_FFFF);
        expect_rd(A_STAT, 32'h0, "T2 INT_STAT sach truoc T3");

        // ---------------- T3 dia chi sai ------------------------------------
        $display("--- T3 dia chi sai");
        wr(12'h020, 32'hFFFF_FFFF); check(last_err === 1'b1, "T3 ghi 0x020 -> PSLVERR");
        wr(12'h001, 32'hFFFF_FFFF); check(last_err === 1'b1, "T3 ghi 0x001 -> PSLVERR");
        wr(12'h002, 32'hFFFF_FFFF); check(last_err === 1'b1, "T3 ghi 0x002 -> PSLVERR");
        wr(12'h800, 32'hFFFF_FFFF); check(last_err === 1'b1, "T3 ghi 0x800 -> PSLVERR");
        wr(12'hFFC, 32'hFFFF_FFFF); check(last_err === 1'b1, "T3 ghi 0xFFC -> PSLVERR");
        wr(12'hFFF, 32'hFFFF_FFFF); check(last_err === 1'b1, "T3 ghi 0xFFF -> PSLVERR");
        wr(A_IN,   32'hFFFF_FFFF); check(last_err === 1'b1, "T3 ghi DATA_IN (chi doc) -> PSLVERR");
        rd(12'h020, d); check(last_err === 1'b1 && d === 32'h0, "T3 doc 0x020 -> PSLVERR, 0");
        rd(12'h003, d); check(last_err === 1'b1 && d === 32'h0, "T3 doc 0x003 -> PSLVERR, 0");
        rd(12'h800, d); check(last_err === 1'b1 && d === 32'h0, "T3 doc 0x800 -> PSLVERR, 0");
        rd(12'hFFC, d); check(last_err === 1'b1 && d === 32'h0, "T3 doc 0xFFC -> PSLVERR, 0");
        expect_rd(A_OUT, 32'h0,         "T3 OUT khong doi");
        expect_rd(A_DIR, 32'hFFFF_FFFF, "T3 DIR khong doi");
        expect_rd(A_EN,  32'h0,         "T3 EN khong doi");
        wr(A_OUT, 0); check(last_err === 1'b0, "T3 ghi dung -> khong loi");

        // ---------------- T4 DATA_IN ----------------------------------------
        $display("--- T4 DATA_IN");
        for (int i = 0; i < 12; i++) begin
            reg [31:0] v;
            v = (i < 4) ? pat[i] : $urandom;
            gpio_in = v; cycles(3);
            expect_rd(A_IN, v, "T4 DATA_IN = gpio_in (chan output van doc duoc)");
        end
        // Do tre: doi chan ngay sau canh setup; canh 1 -> sync_f1, canh 2 -> sync_f2
        // (canh 2 cung la canh lenh doc lay mau sync_f2 cu, nen prdata la gia tri cu).
        gpio_in = 32'h0; cycles(4);
        @(posedge pclk); #1;
        psel = 1; penable = 0; pwrite = 0; paddr = A_IN;
        gpio_in = 32'h1234_5678;
        @(posedge pclk); #1; penable = 1;
        check(dut.sync_f1 === 32'h1234_5678 && dut.sync_f2 === 32'h0, "T4 sau 1 canh: chi sync_f1 doi");
        @(posedge pclk); #1;
        check(dut.sync_f2 === 32'h1234_5678, "T4 sau 2 canh: sync_f2 = gia tri moi");
        do @(negedge pclk); while (!pready);
        @(posedge pclk); #1; psel = 0; penable = 0;
        expect_rd(A_IN, 32'h1234_5678, "T4 DATA_IN sau dong bo");

        // ---------------- T5 ngat co huong ----------------------------------
        $display("--- T5 ngat co huong");
        // Canh xuong: TYPE=0 POL=0 BOTH=0
        gpio_in = 32'hFFFF_FFFF; cycles(4);
        cfg(0, 0, 0, 0, 32'hFFFF_FFFF); wr(A_STAT, 32'hFFFF_FFFF);
        expect_rd(A_STAT, 0, "T5 truoc canh xuong");
        check(gpio_irq === 1'b0, "T5 irq = 0 truoc canh");
        gpio_in = 32'h0; cycles(4);
        expect_rd(A_STAT, 32'hFFFF_FFFF, "T5 canh xuong dat moi bit");
        check(gpio_irq === 1'b1, "T5 canh xuong -> irq");
        wr(A_STAT, 32'hFFFF_FFFF);
        gpio_in = 32'hFFFF_FFFF; cycles(4);
        expect_rd(A_STAT, 0, "T5 canh len khong dat o che do canh xuong");
        // Canh len: POL = 1
        cfg(0, 32'hFFFF_FFFF, 0, 0, 32'hFFFF_FFFF); wr(A_STAT, 32'hFFFF_FFFF);
        gpio_in = 32'h0; cycles(4);
        expect_rd(A_STAT, 0, "T5 canh xuong khong dat o che do canh len");
        gpio_in = 32'hFFFF_FFFF; cycles(4);
        expect_rd(A_STAT, 32'hFFFF_FFFF, "T5 canh len dat moi bit");
        // Hai canh: BOTH = 1, POL = AA (khong anh huong)
        cfg(0, 32'hAAAA_AAAA, 32'hFFFF_FFFF, 0, 32'hFFFF_FFFF); wr(A_STAT, 32'hFFFF_FFFF);
        gpio_in = 32'h0; cycles(4);
        expect_rd(A_STAT, 32'hFFFF_FFFF, "T5 BOTH: canh xuong dat");
        wr(A_STAT, 32'hFFFF_FFFF);
        gpio_in = 32'hFFFF_FFFF; cycles(4);
        expect_rd(A_STAT, 32'hFFFF_FFFF, "T5 BOTH: canh len dat");
        // Muc cao (POL=1) / muc thap (POL=0): W1C khong xoa khi muc con
        cfg(32'hFFFF_FFFF, 32'hFFFF_0000, 0, 0, 32'hFFFF_FFFF);
        gpio_in = 32'hFFFF_FFFF; cycles(4); wr(A_STAT, 32'hFFFF_FFFF);
        expect_rd(A_STAT, 32'hFFFF_0000, "T5 muc cao giu bit sau W1C");
        gpio_in = 32'h0; cycles(4); wr(A_STAT, 32'hFFFF_FFFF);
        expect_rd(A_STAT, 32'h0000_FFFF, "T5 muc thap giu bit sau W1C");
        // Chan output khong bao ngat
        cfg(0, 0, 32'hFFFF_FFFF, 32'hFFFF_FFFF, 32'hFFFF_FFFF); wr(A_STAT, 32'hFFFF_FFFF);
        gpio_in = 32'hFFFF_FFFF; cycles(4); gpio_in = 32'h0; cycles(4);
        expect_rd(A_STAT, 0, "T5 DIR = 1 -> khong ghi nhan");
        check(gpio_irq === 1'b0, "T5 DIR = 1 -> irq = 0");

        // ---------------- T6 ngau nhien -------------------------------------
        $display("--- T6 ngau nhien so mo hinh");
        for (int i = 0; i < 300; i++) begin
            a = $urandom; b = $urandom;
            ty = $urandom; po = $urandom; bo = $urandom; di = $urandom & $urandom; en = $urandom;
            if (i % 4 == 0) b = ~a;                   // moi chan deu co canh
            gpio_in = a; cycles(4);
            cfg(ty, po, bo, di, en);
            wr(A_STAT, 32'hFFFF_FFFF);
            gpio_in = b; cycles(5);
            ex = ~di & ((ty & (lvl(a, po) | lvl(b, po))) | (~ty & edg(a, b, po, bo)));
            rd(A_STAT, d);
            check(d === ex, $sformatf("T6 #%0d STAT %h mong %h (a %h b %h ty %h po %h bo %h di %h)",
                                      i, d, ex, a, b, ty, po, bo, di));
            check(gpio_irq === |(ex & en), $sformatf("T6 #%0d irq %b", i, gpio_irq));
        end

        // ---------------- T7 W1C + irq --------------------------------------
        $display("--- T7 W1C + irq");
        gpio_in = 32'h0; cycles(4);
        cfg(0, 0, 32'hFFFF_FFFF, 0, 0); wr(A_STAT, 32'hFFFF_FFFF);
        gpio_in = 32'hFFFF_FFFF; cycles(4);
        expect_rd(A_STAT, 32'hFFFF_FFFF, "T7 dat moi bit khi EN = 0");
        check(gpio_irq === 1'b0, "T7 EN = 0 -> irq = 0");
        wr(A_STAT, 0); expect_rd(A_STAT, 32'hFFFF_FFFF, "T7 ghi 0 khong doi STAT");
        d = 32'hFFFF_FFFF;
        for (int i = 0; i < 8; i++) begin
            mask = $urandom & $urandom;
            wr(A_STAT, mask); d = d & ~mask;
            expect_rd(A_STAT, d, $sformatf("T7 W1C mask %h", mask));
        end
        wr(A_STAT, 32'hFFFF_FFFF);
        // irq theo tung bit EN: chi STAT[i] = 1
        for (int i = 0; i < 32; i++) begin
            wr(A_STAT, 32'hFFFF_FFFF); wr(A_EN, 0);
            gpio_in[i] = 1'b0; cycles(4); wr(A_STAT, 32'hFFFF_FFFF);
            gpio_in[i] = 1'b1; cycles(4);
            expect_rd(A_STAT, 32'h1 << i, $sformatf("T7 chi bit %0d", i));
            wr(A_EN, ~(32'h1 << i)); check(gpio_irq === 1'b0, $sformatf("T7 EN bit khac -> irq 0 (bit %0d)", i));
            wr(A_EN, 32'h1 << i);    check(gpio_irq === 1'b1, $sformatf("T7 EN bit %0d -> irq", i));
        end
        wr(A_STAT, 32'hFFFF_FFFF);
        check(gpio_irq === 1'b0, "T7 W1C het -> irq 0");
        // W1C dung luc muc con: bit giu (trigger thang W1C)
        // (bit 0 muc cao; bit khac canh len - chan giu 1 nen khong co canh)
        cfg(32'h0000_0001, 32'hFFFF_FFFF, 0, 0, 32'h1);
        gpio_in = 32'hFFFF_FFFF; cycles(4);
        wr(A_STAT, 32'hFFFF_FFFF); rd(A_STAT, d);
        check(d === 32'h1 && gpio_irq === 1'b1, $sformatf("T7 W1C khi muc con -> bit 0 van 1 (STAT %h)", d));
        gpio_in = 32'hFFFF_FFFE; cycles(4); wr(A_STAT, 32'h1);
        expect_rd(A_STAT, 0, "T7 het muc -> W1C xoa duoc");
        check(gpio_irq === 1'b0, "T7 het muc -> irq 0");
        cfg(0, 0, 0, 0, 0);

        // Toggle sync_f2/sync_f3 do TB tu do (XSim 2025.1 khong ghi toggle cho
        // reg doc trong generate - xem vplan muc 22)
        check(&tg_f2_01 && &tg_f2_10 && &tg_f3_01 && &tg_f3_10,
              $sformatf("TG sync_f2 01 %h 10 %h, sync_f3 01 %h 10 %h", tg_f2_01, tg_f2_10, tg_f3_01, tg_f3_10));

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
