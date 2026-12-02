`timescale 1ns / 1ps
// =============================================================================
// tb_apb_timer.sv - test chuc nang block-level cho peripheral/apb_timer.v
//     ./run_block_sim.sh apb_timer          (COV=1 de lay code coverage)
//
// Tu kiem tra (khong chi chay cho co coverage).  Nhip APB bam axi_to_apb_bridge:
// setup 1 chu ky, access giu toi khi thay pready (pready la thanh ghi nen moi
// lenh ghi duoc DUT thuc hien HAI chu ky - giong het trong SoC).
//
//   T1  reset: gia tri mac dinh moi thanh ghi
//   T2  doc/ghi: 0/1/mau xen ke tren moi bit, mat na do rong, EGR doc = 0
//   T3  dia chi sai: ghi/doc -> PSLVERR, prdata = 0; dia chi dung -> khong loi
//   T4  bo dem: chu ky tran = (ARR+1)(PSC+1), UIF/irq, OPM tu xoa CEN, UG,
//       ghi CNT khi dang chay, PSC = 0xFFFF, CNT tran tu 0xFFFF_FFFF
//   T5  compare 4 kenh: OCM 000..111, CCxP dao cuc, ch_oe, CCxIF khi khop,
//       do rong PWM1/PWM2, CCxG
//   T6  capture 4 kenh: canh len / xuong / ca hai, loc 1/2/4/8 mau (xung
//       ngan bi loai), over-capture CCxOF, CCxE = 0 khong chup, CCxG chup CNT
//   T7  SR W1C tung bit, irq theo tung bit DIER
// =============================================================================
module tb_apb_timer;
    localparam real T = 10.0;

    localparam [11:0] A_CR = 12'h000, A_PSC = 12'h004, A_ARR = 12'h008, A_CNT = 12'h00C,
                      A_SR = 12'h010, A_DIER = 12'h014, A_EGR = 12'h018, A_CCMR = 12'h01C,
                      A_CCER = 12'h020, A_CCR0 = 12'h024;

    reg         pclk = 0, presetn = 0;
    reg  [11:0] paddr = 0;
    reg         psel = 0, penable = 0, pwrite = 0;
    reg  [31:0] pwdata = 0;
    reg  [3:0]  pstrb = 4'hF;
    wire        pready, pslverr, irq;
    wire [31:0] prdata;
    reg  [3:0]  ch_i = 4'h0;
    wire [3:0]  ch_o, ch_oe;

    apb_timer dut (
        .pclk(pclk), .presetn(presetn), .paddr(paddr), .psel(psel), .penable(penable),
        .pwrite(pwrite), .pwdata(pwdata), .pstrb(pstrb), .pready(pready), .prdata(prdata),
        .pslverr(pslverr), .ch_i(ch_i), .ch_o(ch_o), .ch_oe(ch_oe), .irq(irq)
    );

    always #(T / 2) pclk = ~pclk;

    // Mau doc/ghi: 1, 0, xen ke - lat moi bit thanh ghi ca hai chieu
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

    // Dung timer, dua cau hinh ve mac dinh
    task automatic stop_all();
        wr(A_CR, 0); wr(A_DIER, 0); wr(A_CCER, 0); wr(A_CCMR, 0);
        wr(A_PSC, 0); wr(A_CNT, 0);
        for (int c = 0; c < 4; c++) wr(A_CCR0 + 4 * c, 0);
        ch_i = 4'h0;
        cycles(20);                         // 2FF + bo loc ve trang thai nghi
        wr(A_SR, 32'h1FF);
    endtask

    // Cho irq len, toi da `lim` chu ky; waited = so chu ky da cho (-1: het gio)
    task automatic wait_irq(input integer lim, output integer waited);
        waited = -1;
        for (int i = 0; i < lim; i++) begin
            @(negedge pclk);
            if (irq) begin waited = i; break; end
        end
    endtask

    // =========================================================================
    reg [31:0] d, d2;
    integer w, hi, edges;
    realtime t0, t1;
    initial begin
        $display("=== tb_apb_timer ===");
        cycles(3);
        presetn = 1;
        cycles(2);

        // ---------------- T1 reset ------------------------------------------
        $display("--- T1 reset");
        expect_rd(A_CR,   32'h0,         "T1 CR");
        expect_rd(A_PSC,  32'h0,         "T1 PSC");
        expect_rd(A_ARR,  32'hFFFF_FFFF, "T1 ARR");
        expect_rd(A_CNT,  32'h0,         "T1 CNT");
        expect_rd(A_SR,   32'h0,         "T1 SR");
        expect_rd(A_DIER, 32'h0,         "T1 DIER");
        expect_rd(A_EGR,  32'h0,         "T1 EGR");
        expect_rd(A_CCMR, 32'h0,         "T1 CCMR");
        expect_rd(A_CCER, 32'h0,         "T1 CCER");
        for (int c = 0; c < 4; c++) expect_rd(A_CCR0 + 4 * c, 32'h0, $sformatf("T1 CCR%0d", c));
        check(irq === 1'b0 && ch_oe === 4'h0 && ch_o === 4'h0, "T1 irq/ch_oe/ch_o sau reset");

        // ---------------- T2 doc/ghi ----------------------------------------
        $display("--- T2 doc/ghi");
        for (int i = 0; i < 4; i++) begin
            wr(A_PSC, pat[i]);  expect_rd(A_PSC,  pat[i] & 32'h0000_FFFF, "T2 PSC");
            wr(A_ARR, pat[i]);  expect_rd(A_ARR,  pat[i],                 "T2 ARR");
            wr(A_CNT, pat[i]);  expect_rd(A_CNT,  pat[i],                 "T2 CNT");
            wr(A_DIER, pat[i]); expect_rd(A_DIER, pat[i] & 32'h1F,        "T2 DIER");
            wr(A_CCER, pat[i] & 32'h0000_00AA);     // chi bit cuc tinh: khong lai chan / khong chup
            expect_rd(A_CCER, pat[i] & 32'h0000_00AA, "T2 CCER");
            for (int c = 0; c < 4; c++) begin
                wr(A_CCR0 + 4 * c, pat[i]);
                expect_rd(A_CCR0 + 4 * c, pat[i], $sformatf("T2 CCR%0d", c));
            end
        end
        wr(A_CCER, 0);
        for (int i = 0; i < 4; i++) begin           // CCMR voi CCER = 0: khong chup, khong lai chan
            wr(A_CCMR, pat[i]); expect_rd(A_CCMR, pat[i], "T2 CCMR");
        end
        wr(A_CCMR, 0);
        wr(A_CCER, 32'hFF); expect_rd(A_CCER, 32'hFF, "T2 CCER = FF");
        check(ch_oe === 4'hF, "T2 CCxE = 1, compare -> ch_oe = F");
        wr(A_CCER, 0);
        wr(A_CR, 32'h2); expect_rd(A_CR, 32'h2, "T2 CR OPM");
        wr(A_CR, 32'h0); expect_rd(A_CR, 32'h0, "T2 CR = 0");
        wr(A_ARR, 32'hFFFF_FFFF);
        stop_all();

        // ---------------- T3 dia chi sai ------------------------------------
        $display("--- T3 dia chi sai");
        wr(12'h034, 32'h1234); check(last_err === 1'b1, "T3 ghi 0x034 -> PSLVERR");
        wr(12'hFFC, 32'h1234); check(last_err === 1'b1, "T3 ghi 0xFFC -> PSLVERR");
        rd(12'h034, d); check(last_err === 1'b1 && d === 32'h0, "T3 doc 0x034 -> PSLVERR, 0");
        rd(12'h800, d); check(last_err === 1'b1 && d === 32'h0, "T3 doc 0x800 -> PSLVERR, 0");
        wr(A_PSC, 0);   check(last_err === 1'b0, "T3 ghi dung -> khong loi");

        // ---------------- T4 bo dem -----------------------------------------
        $display("--- T4 bo dem");
        wr(A_PSC, 2); wr(A_ARR, 9); wr(A_EGR, 1);          // UG: CNT = 0, UIF = 1
        expect_rd(A_SR, 32'h1, "T4 UG dat UIF");
        expect_rd(A_CNT, 32'h0, "T4 UG xoa CNT");
        wr(A_SR, 1); expect_rd(A_SR, 32'h0, "T4 W1C UIF");
        wr(A_DIER, 1);
        wr(A_CR, 1);
        wait_irq(200, w); check(w >= 0, "T4 irq UIF lan 1");
        wr(A_SR, 1);
        // Khoang cach hai lan tran: PSC = 2, ARR = 9 -> 30 chu ky
        wait_irq(200, w); t0 = $realtime; wr(A_SR, 1);
        wait_irq(200, w); t1 = $realtime;
        check((t1 - t0) == 30 * T, $sformatf("T4 chu ky tran = %0.1f ns, mong %0.1f", t1 - t0, 30 * T));
        wr(A_CR, 0); wr(A_SR, 1);
        check(irq === 1'b0, "T4 xoa UIF -> irq = 0");
        // Ghi CNT khi dung / khi chay
        wr(A_CNT, 5); expect_rd(A_CNT, 5, "T4 ghi CNT khi dung");
        wr(A_CR, 1); wr(A_CNT, 7); rd(A_CNT, d);
        check(d >= 7 && d <= 9, $sformatf("T4 ghi CNT khi chay -> %0d", d));
        wr(A_EGR, 1); rd(A_CNT, d); check(d <= 1, $sformatf("T4 UG khi chay -> CNT %0d", d));
        wr(A_CR, 0); wr(A_SR, 1); wr(A_DIER, 0);
        // One-pulse: CEN tu xoa khi tran
        wr(A_PSC, 0); wr(A_ARR, 15); wr(A_CNT, 0);
        wr(A_CR, 3);
        cycles(40);
        expect_rd(A_CR, 32'h2, "T4 OPM: CEN tu xoa sau tran");
        rd(A_SR, d); check(d[0] === 1'b1, "T4 OPM dat UIF");
        rd(A_CNT, d); cycles(10); rd(A_CNT, d2);
        check(d === d2, "T4 OPM: CNT dung sau tran");
        wr(A_CR, 0); wr(A_SR, 1);
        // PSC = 0xFFFF, ARR = 0: tran moi 65536 chu ky (lat moi bit psc_cnt)
        wr(A_PSC, 32'hFFFF); wr(A_ARR, 0); wr(A_EGR, 1); wr(A_SR, 1);
        wr(A_DIER, 1); wr(A_CR, 1);
        wait_irq(70000, w); check(w > 65000, $sformatf("T4 PSC=FFFF: tran sau %0d chu ky", w));
        wr(A_CR, 0); wr(A_SR, 1);
        // CNT tran tu 0xFFFF_FFFF (lat moi bit cnt 1 -> 0)
        wr(A_PSC, 0); wr(A_ARR, 32'hFFFF_FFFF); wr(A_CNT, 32'hFFFF_FFF0); wr(A_CR, 1);
        wait_irq(50, w); check(w >= 0, "T4 tran tai ARR = FFFF_FFFF");
        rd(A_CNT, d); check(d < 32'd40, $sformatf("T4 CNT quay ve 0 -> %0d", d));
        stop_all();

        // ---------------- T5 compare ----------------------------------------
        $display("--- T5 compare");
        wr(A_PSC, 0); wr(A_ARR, 19);
        for (int c = 0; c < 4; c++) begin
            integer sh;
            sh = 8 * c;
            wr(A_CCR0 + 4 * c, 7);
            wr(A_CCER, 32'h1 << (2 * c));                    // CCxE, cuc thuong
            check(ch_oe === (4'h1 << c), $sformatf("T5 k%0d ch_oe", c));
            // 100 ep 0, 101 ep 1 (tuc thi)
            wr(A_CCMR, 32'h4 << sh); cycles(2); check(ch_o[c] === 1'b0, $sformatf("T5 k%0d ep 0", c));
            wr(A_CCMR, 32'h5 << sh); cycles(2); check(ch_o[c] === 1'b1, $sformatf("T5 k%0d ep 1", c));
            // 000 frozen: giu muc 1 khi dem qua diem khop
            wr(A_CCMR, 32'h0); wr(A_CNT, 0); wr(A_CR, 1); cycles(45); wr(A_CR, 0);
            check(ch_o[c] === 1'b1, $sformatf("T5 k%0d frozen giu muc", c));
            // 010 ve 0 khi khop (tu 1), dat CCxIF
            wr(A_SR, 32'h1FF);
            wr(A_CCMR, 32'h2 << sh); wr(A_CNT, 0); wr(A_CR, 1); cycles(25); wr(A_CR, 0);
            check(ch_o[c] === 1'b0, $sformatf("T5 k%0d OCM 010 ve 0", c));
            rd(A_SR, d); check(d[c + 1] === 1'b1, $sformatf("T5 k%0d khop dat CC%0dIF", c, c));
            // 001 len 1 khi khop
            wr(A_CCMR, 32'h1 << sh); wr(A_CNT, 0); wr(A_CR, 1); cycles(25); wr(A_CR, 0);
            check(ch_o[c] === 1'b1, $sformatf("T5 k%0d OCM 001 len 1", c));
            // 011 dao khi khop: 80 chu ky = 4 chu ky dem -> 4 canh
            wr(A_CCMR, 32'h3 << sh); wr(A_CNT, 0); wr(A_CR, 1);
            edges = 0;
            begin
                reg prev;
                @(negedge pclk); prev = ch_o[c];
                repeat (80) begin @(negedge pclk); if (ch_o[c] !== prev) edges++; prev = ch_o[c]; end
            end
            wr(A_CR, 0);
            check(edges == 4, $sformatf("T5 k%0d OCM 011 dao: %0d canh / 80 chu ky (mong 4)", c, edges));
            // PWM1 (110): 1 khi CNT < CCR -> 7/20; PWM2 (111): 13/20; CCxP dao cuc
            for (int mode = 6; mode <= 7; mode++) begin
                for (int pol = 0; pol <= 1; pol++) begin
                    integer exp_hi;
                    wr(A_CCER, (32'h1 | (pol << 1)) << (2 * c));
                    wr(A_CCMR, mode << sh); wr(A_CNT, 0); wr(A_CR, 1);
                    cycles(25);
                    hi = 0;
                    repeat (20) begin @(negedge pclk); if (ch_o[c] === 1'b1) hi++; end
                    wr(A_CR, 0);
                    exp_hi = (mode == 6) ? 7 : 13;
                    if (pol) exp_hi = 20 - exp_hi;
                    check(hi == exp_hi, $sformatf("T5 k%0d PWM%0d pol %0d: %0d/20 cao, mong %0d",
                                                  c, mode - 5, pol, hi, exp_hi));
                end
            end
            // CCxG o che do compare -> CCxIF, khong doi CCR, khong OF
            wr(A_SR, 32'h1FF); wr(A_EGR, 32'h2 << c);
            rd(A_SR, d); check(d[c + 1] === 1'b1 && d[c + 5] === 1'b0, $sformatf("T5 k%0d CC%0dG dat CC%0dIF", c, c, c));
            expect_rd(A_CCR0 + 4 * c, 7, $sformatf("T5 k%0d CC%0dG compare khong doi CCR", c, c));
            wr(A_CCER, 0); check(ch_oe[c] === 1'b0, $sformatf("T5 k%0d CCxE = 0 -> khong lai chan", c));
            wr(A_CCMR, 0); wr(A_SR, 32'h1FF);
        end
        stop_all();

        // ---------------- T6 capture ----------------------------------------
        $display("--- T6 capture");
        wr(A_PSC, 0); wr(A_ARR, 32'hFFFF_FFFF);
        for (int c = 0; c < 4; c++) begin
            integer sh;
            reg [31:0] cnt_lo, cnt_hi;
            sh = 8 * c;
            // canh len, khong loc
            wr(A_CCMR, 32'h08 << sh); wr(A_CCER, 32'h1 << (2 * c));
            check(ch_oe[c] === 1'b0, $sformatf("T6 k%0d capture khong lai chan", c));
            wr(A_CNT, 100); wr(A_CR, 1); cycles(5);
            rd(A_CNT, cnt_lo); ch_i[c] = 1'b1; cycles(8); rd(A_CNT, cnt_hi);
            rd(A_CCR0 + 4 * c, d);
            check(d > cnt_lo && d < cnt_hi, $sformatf("T6 k%0d canh len: CCR %0d trong (%0d, %0d)", c, d, cnt_lo, cnt_hi));
            rd(A_SR, d2); check(d2[c + 1] === 1'b1 && d2[c + 5] === 1'b0, $sformatf("T6 k%0d CC%0dIF, chua OF", c, c));
            // canh xuong khong chup o che do canh len
            wr(A_SR, 32'h1FF); ch_i[c] = 1'b0; cycles(8);
            rd(A_SR, d2); check(d2[c + 1] === 1'b0, $sformatf("T6 k%0d canh xuong khong chup (ICE=00)", c));
            // ICE = 01 canh xuong
            wr(A_CCMR, 32'h18 << sh); ch_i[c] = 1'b1; cycles(8);
            rd(A_SR, d2); check(d2[c + 1] === 1'b0, $sformatf("T6 k%0d ICE=01 canh len khong chup", c));
            ch_i[c] = 1'b0; cycles(8);
            rd(A_SR, d2); check(d2[c + 1] === 1'b1, $sformatf("T6 k%0d ICE=01 canh xuong chup", c));
            // ICE = 1x: hai canh lien tiep khi CCxIF con dat -> over-capture
            wr(A_SR, 32'h1FF); wr(A_CCMR, 32'h28 << sh);
            ch_i[c] = 1'b1; cycles(8); ch_i[c] = 1'b0; cycles(8);
            rd(A_SR, d2); check(d2[c + 1] === 1'b1 && d2[c + 5] === 1'b1, $sformatf("T6 k%0d ca hai canh + CC%0dOF", c, c));
            wr(A_SR, 32'h1FF);
            // Loc ICF 01/10/11 = 2/4/8 mau: xung ngan hon bi loai, xung dai duoc chup
            for (int f = 1; f <= 3; f++) begin
                integer flen;
                flen = 1 << f;
                wr(A_CCMR, ((f << 6) | 32'h08) << sh); wr(A_SR, 32'h1FF);
                ch_i[c] = 1'b1; cycles(flen - 1); ch_i[c] = 1'b0; cycles(flen + 6);
                rd(A_SR, d2); check(d2[c + 1] === 1'b0, $sformatf("T6 k%0d loc %0d mau: xung %0d chu ky bi loai", c, flen, flen - 1));
                ch_i[c] = 1'b1; cycles(flen + 4);
                rd(A_SR, d2); check(d2[c + 1] === 1'b1, $sformatf("T6 k%0d loc %0d mau: xung dai duoc chup", c, flen));
                ch_i[c] = 1'b0; cycles(flen + 6);
            end
            // CCxE = 0: khong chup
            wr(A_CCER, 0); wr(A_CCMR, 32'h28 << sh); wr(A_SR, 32'h1FF);
            ch_i[c] = 1'b1; cycles(8); ch_i[c] = 1'b0; cycles(8);
            rd(A_SR, d2); check(d2[c + 1] === 1'b0, $sformatf("T6 k%0d CCxE = 0 khong chup", c));
            // CCxG o che do capture: chup CNT bang phan mem
            wr(A_CNT, 32'h1234_0000); wr(A_EGR, 32'h2 << c);
            rd(A_CCR0 + 4 * c, d);
            check(d >= 32'h1234_0000 && d < 32'h1234_0020, $sformatf("T6 k%0d CC%0dG chup CNT = %h", c, c, d));
            wr(A_CR, 0); wr(A_CCMR, 0); wr(A_SR, 32'h1FF);
        end
        stop_all();

        // ---------------- T7 SR W1C + DIER ----------------------------------
        $display("--- T7 SR W1C + irq");
        // UG -> UIF; CCxG o che do capture (lenh ghi chay 2 chu ky) -> CCxIF + CCxOF
        wr(A_CCMR, 32'h0808_0808); wr(A_EGR, 32'h1F);
        rd(A_SR, d); check(d === 32'h1FF, $sformatf("T7 dat du 9 co: SR = %h", d));
        for (int b = 0; b < 9; b++) begin
            wr(A_SR, 32'h1 << b);
            rd(A_SR, d2); check(d2 === (d & ~(32'h1 << b)), $sformatf("T7 W1C bit %0d: SR = %h", b, d2));
            d = d2;
        end
        for (int b = 0; b < 5; b++) begin
            wr(A_EGR, 32'h1 << b);
            wr(A_DIER, 0); cycles(1); check(irq === 1'b0, $sformatf("T7 DIER = 0 -> irq 0 (bit %0d)", b));
            wr(A_DIER, 32'h1 << b); cycles(1); check(irq === 1'b1, $sformatf("T7 DIER bit %0d -> irq", b));
            wr(A_DIER, 32'h1F & ~(32'h1 << b)); cycles(1); check(irq === 1'b0, $sformatf("T7 chi bit khac -> irq 0 (bit %0d)", b));
            wr(A_SR, 32'h1FF);
        end
        wr(A_DIER, 0); wr(A_CCMR, 0);
        pstrb = 4'h0; wr(A_PSC, 32'h55); expect_rd(A_PSC, 32'h55, "T7 pstrb khong dung"); pstrb = 4'hF;

        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        $display("RESULT: %s", n_fail == 0 ? "PASS" : "FAIL");
        $finish;
    end

    initial begin
        #50_000_000;
        $display("[TB][FAIL] het gio");
        $display("RESULT: FAIL");
        $finish;
    end
endmodule
