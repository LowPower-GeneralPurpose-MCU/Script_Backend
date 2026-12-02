`timescale 1ns / 1ps
// =============================================================================
// tb_apb_spi.sv - test chuc nang block-level cho peripheral/apb_spi.v
//     ./run_block_sim.sh apb_spi          (COV=1 de lay code coverage)
//
// Tu kiem tra.  Nhip APB bam axi_to_apb_bridge (setup 1 chu ky, access giu toi
// khi thay pready) VA mo hinh apb_interconnect: penable toi slave bi che khi
// chinh slave dang bao pready (PREADY_REG) - dung nhu DUT thay trong SoC.
// Slave SPI hanh vi 4 mode kiem du lieu that tren day + kiem hold MOSI.
//
//   T1  reset: gia tri mac dinh, chan ra
//   T2  doc/ghi thanh ghi, mat na, dia chi sai (pslverr=0), pstrb, CS
//   T3  truyen 4 mode x nhieu DIV: du lieu MOSI/MISO, tan so SCLK, muc nghi,
//       hold MOSI o canh lay mau; DIV < 2 (gioi han 2FF)
//   T4  burst 16 byte, TX full, RX full, moi lenh doc RX pop 1 byte, doc rong,
//       BUSY / DONE
//   T5  DONE W1C, spi_irq, dma_tx_req, dma_rx_req
//   T6  reset giua luc truyen
// =============================================================================
module tb_apb_spi;
    localparam real T = 10.0;

    localparam [11:0] A_CTRL = 12'h000, A_CS = 12'h004, A_DIV = 12'h008, A_TX = 12'h00C,
                      A_RX = 12'h010, A_STAT = 12'h014, A_DMA = 12'h018;
    // STATUS = {rx_empty, tx_full, done, busy}
    localparam [31:0] ST_BUSY = 32'h1, ST_DONE = 32'h2, ST_TXF = 32'h4, ST_RXE = 32'h8;

    reg         pclk = 0, presetn = 0;
    reg  [11:0] paddr = 0;
    reg         psel = 0, penable = 0, pwrite = 0;
    reg  [31:0] pwdata = 0;
    reg  [3:0]  pstrb = 4'hF;
    wire        pready, pslverr;
    wire [31:0] prdata;
    wire        sclk, mosi, cs_n, spi_irq, dma_tx_req, dma_rx_req;
    reg         s_miso = 1'b0;

    // apb_interconnect: che penable toi slave co pready la FLOP khi no dang bao pready
    wire penable_s = penable & ~pready;

    apb_spi dut (
        .pclk(pclk), .presetn(presetn), .psel(psel), .penable(penable_s), .pwrite(pwrite),
        .paddr(paddr), .pwdata(pwdata), .pstrb(pstrb), .pready(pready), .prdata(prdata),
        .pslverr(pslverr), .sclk(sclk), .mosi(mosi), .miso(s_miso), .cs_n(cs_n),
        .spi_irq(spi_irq), .dma_tx_req(dma_tx_req), .dma_rx_req(dma_rx_req)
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

    // =========================================================================
    // SPI slave hanh vi.  s_mode = {CPOL, CPHA} phai trung CTRL cua DUT.
    //   CPHA=0: lay mau MOSI o canh DAU, day MISO o canh SAU (bit dau khi CS xuong)
    //   CPHA=1: day MISO o canh DAU, lay mau MOSI o canh SAU
    // Lay mau gia tri MOSI NGAY TRUOC canh (mosi_d, tre 0.1 ns) nhu mot flop that,
    // va dem vi pham hold: MOSI doi o DUNG thoi diem canh lay mau.
    // MISO doi sau canh 1 ns (clk-to-q).
    // =========================================================================
    reg [1:0]  s_mode = 2'b00;
    reg [7:0]  s_txq [$];
    reg [7:0]  s_rxq [$];
    reg [7:0]  s_tx_sr = 0, s_rx_sr = 0;
    integer    s_nbit = 0;
    integer    hold_viol = 0;
    realtime   t_mosi = -1.0, t_samp = -1.0;
    wire       mosi_d;
    assign #0.1 mosi_d = mosi;

    // canh sclk trong luc truyen: do chu ky
    realtime   t_edge_last = 0.0, half_min = 1e9, half_max = 0.0;
    integer    n_edges = 0;

    function automatic [7:0] s_next_tx();
        if (s_txq.size() > 0) return s_txq.pop_front();
        return 8'hFF;
    endfunction

    always @(mosi) begin
        if (!cs_n && t_samp == $realtime) hold_viol++;
        t_mosi = $realtime;
    end

    always @(negedge cs_n) begin
        s_nbit  = 0;
        s_rx_sr = 0;
        if (!s_mode[0]) begin
            s_tx_sr = s_next_tx();
            s_miso <= #1 s_tx_sr[7];
        end
    end

    always @(sclk) begin
        if (!cs_n && presetn) begin
            bit leading, sample;
            if (n_edges > 0) begin
                realtime h = $realtime - t_edge_last;
                if (h < half_min) half_min = h;
                if (h > half_max) half_max = h;
            end
            n_edges++;
            t_edge_last = $realtime;
            leading = (sclk !== s_mode[1]);
            sample  = (leading == !s_mode[0]);
            if (sample) begin
                t_samp = $realtime;
                if (t_mosi == $realtime) hold_viol++;
                s_rx_sr = {s_rx_sr[6:0], mosi_d};
                s_nbit++;
                if (s_nbit == 8) begin
                    s_rxq.push_back(s_rx_sr);
                    s_nbit = 0;
                end
            end else begin
                if (s_nbit == 0) s_tx_sr = s_next_tx();
                s_miso <= #1 s_tx_sr[7 - s_nbit];
            end
        end
    end

    task automatic edge_stats_reset();
        n_edges = 0; half_min = 1e9; half_max = 0.0;
    endtask

    // Cho het truyen (busy = 0), toi da lim lan doc
    task automatic wait_idle(input integer lim, output bit ok);
        reg [31:0] s;
        ok = 0;
        for (int i = 0; i < lim; i++) begin
            rd(A_STAT, s);
            if (!(s & ST_BUSY)) begin ok = 1; break; end
            cycles(10);
        end
    endtask

    // Mot phien truyen n byte (n <= 16): MOSI ngau nhien, slave tra byte ngau nhien
    reg [7:0] m_tx [0:31];
    reg [7:0] sl_tx [0:31];
    task automatic xfer(input [1:0] mode, input [31:0] div, input integer n, input bit chk_rx,
                        input string tag);
        bit ok;
        reg [31:0] d;
        integer i;
        wr(A_CTRL, mode);
        wr(A_DIV, div);
        s_mode = mode;
        s_txq.delete(); s_rxq.delete();
        for (i = 0; i < n; i++) begin
            m_tx[i]  = $urandom;
            sl_tx[i] = $urandom;
            s_txq.push_back(sl_tx[i]);
        end
        cycles(2);
        check(sclk === mode[1], $sformatf("%s: sclk nghi = CPOL (%b)", tag, sclk));
        hold_viol = 0;
        edge_stats_reset();
        wr(A_CS, 0);
        for (i = 0; i < n; i++) wr(A_TX, m_tx[i]);
        wait_idle(2000, ok);
        check(ok, {tag, ": het truyen (busy ve 0)"});
        cycles(4);
        wr(A_CS, 1);
        check(sclk === mode[1], $sformatf("%s: sclk ve muc nghi sau truyen", tag));
        check(s_rxq.size() == n, $sformatf("%s: slave nhan %0d byte, mong %0d", tag, s_rxq.size(), n));
        for (i = 0; i < n && i < s_rxq.size(); i++)
            check(s_rxq[i] === m_tx[i], $sformatf("%s: MOSI byte %0d = %02h, mong %02h", tag, i, s_rxq[i], m_tx[i]));
        check(hold_viol == 0, $sformatf("%s: %0d lan MOSI doi dung canh lay mau cua slave (vi pham hold)", tag, hold_viol));
        check(n_edges == 16 * n, $sformatf("%s: %0d canh sclk, mong %0d", tag, n_edges, 16 * n));
        check(half_min == (div + 1) * T, $sformatf("%s: nua chu ky sclk nho nhat %0t, mong %0t", tag, half_min, (div + 1) * T));
        // giua hai byte FSM qua IDLE them 1 chu ky: nua chu ky do = DIV+2
        check(half_max == (div + (n > 1 ? 2 : 1)) * T,
              $sformatf("%s: nua chu ky sclk lon nhat %0t (giua byte = DIV+2)", tag, half_max));
        for (i = 0; i < n; i++) begin
            rd(A_RX, d);
            if (chk_rx)
                check(d === {24'h0, sl_tx[i]}, $sformatf("%s: RX byte %0d = %02h, mong %02h", tag, i, d[7:0], sl_tx[i]));
        end
        expect_rd(A_STAT, ST_DONE | ST_RXE, {tag, ": STATUS sau khi doc het RX"});
        wr(A_STAT, 32'h2);
    endtask

    // =========================================================================
    reg [31:0] d, d2;
    realtime t0, t1;
    integer i, k;
    bit ok;
    initial begin
        $display("=== tb_apb_spi ===");
        presetn = 0;
        cycles(5);
        #1 presetn = 1;
        cycles(2);

        // ------------------------------------------------------------- T1
        $display("[TB] --- T1 reset ---");
        check(cs_n === 1'b1 && sclk === 1'b0 && spi_irq === 1'b0 && dma_tx_req === 1'b0 &&
              dma_rx_req === 1'b0 && pready === 1'b0 && pslverr === 1'b0,
              "chan ra sau reset: cs_n=1 sclk=0 irq=0 dma=0");
        expect_rd(A_CTRL, 32'h0, "CTRL reset");
        expect_rd(A_CS,   32'h1, "CS reset");
        expect_rd(A_DIV,  32'h2, "DIV reset");
        expect_rd(A_STAT, ST_RXE, "STATUS reset");
        expect_rd(A_DMA,  32'h0, "DMA_INT reset");

        // ------------------------------------------------------------- T2
        $display("[TB] --- T2 thanh ghi ---");
        for (k = 0; k < 4; k++) begin
            wr(A_CTRL, pat[k]); expect_rd(A_CTRL, pat[k] & 32'h3, "CTRL R/W");
            wr(A_CS,   pat[k]); expect_rd(A_CS,   pat[k] & 32'h1, "CS R/W");
            check(cs_n === pat[k][0], "chan cs_n = CS[0]");
            wr(A_DIV,  pat[k]); expect_rd(A_DIV,  pat[k], "DIV R/W");
            wr(A_DMA,  pat[k]); expect_rd(A_DMA,  pat[k] & 32'hF, "DMA_INT R/W");
        end
        wr(A_CTRL, 0); wr(A_CS, 1); wr(A_DMA, 0);
        // pstrb bi bo qua
        pstrb = 4'h0; wr(A_DIV, 32'h1234_5678); pstrb = 4'hF;
        expect_rd(A_DIV, 32'h1234_5678, "pstrb=0 van ghi du 32 bit");
        wr(A_DIV, 2);
        expect_rd(A_TX, 32'h0, "TX_DATA doc = 0");
        wr(A_RX, 32'hA5);
        expect_rd(A_STAT, ST_RXE, "ghi RX_DATA khong tac dung");
        // dia chi sai: moi bit paddr, doc = 0, khong loi, khong thanh ghi nao doi
        for (k = 0; k < 12; k++) begin
            reg [11:0] a;
            a = 12'h1 << k;
            if (a == A_CS || a == A_DIV || a == A_RX) a = a | 12'h800;
            wr(a, 32'hFFFF_FFFF);
            check(last_err === 1'b0, $sformatf("ghi dia chi sai 0x%03h: pslverr = 0", a));
            rd(a, d);
            check(d === 32'h0 && last_err === 1'b0, $sformatf("doc dia chi sai 0x%03h = 0x%08h", a, d));
        end
        wr(12'h01C, 32'hFFFF_FFFF); rd(12'hFFC, d);
        check(d === 0, "doc 0xFFC = 0");
        expect_rd(A_CTRL, 32'h0, "CTRL khong doi sau ghi dia chi sai");
        expect_rd(A_CS,   32'h1, "CS khong doi sau ghi dia chi sai");
        expect_rd(A_DIV,  32'h2, "DIV khong doi sau ghi dia chi sai");
        expect_rd(A_DMA,  32'h0, "DMA khong doi sau ghi dia chi sai");
        expect_rd(A_STAT, ST_RXE, "STATUS khong doi sau ghi dia chi sai");

        // ------------------------------------------------------------- T3
        $display("[TB] --- T3 truyen 4 mode ---");
        for (k = 0; k < 4; k++) begin
            xfer(k[1:0], 2, 8, 1, $sformatf("mode%0d DIV=2", k));
            xfer(k[1:0], 3, 3, 1, $sformatf("mode%0d DIV=3", k));
            xfer(k[1:0], 7, 2, 1, $sformatf("mode%0d DIV=7", k));
        end
        xfer(2'b00, 40, 1, 1, "mode0 DIV=40");
        xfer(2'b11, 40, 1, 1, "mode3 DIV=40");
        // DIV < 2: chi kiem MOSI (gioi han 2FF tren MISO)
        xfer(2'b00, 0, 4, 0, "mode0 DIV=0");
        xfer(2'b01, 1, 4, 0, "mode1 DIV=1");
        xfer(2'b00, 2, 1, 1, "mode0 lan cuoi");

        // ------------------------------------------------------------- T4
        $display("[TB] --- T4 burst / FIFO ---");
        // Burst 16 byte, DONE chi o cuoi
        wr(A_CTRL, 0); wr(A_DIV, 2); s_mode = 0;
        s_txq.delete(); s_rxq.delete();
        for (i = 0; i < 16; i++) begin m_tx[i] = i * 17 + 3; sl_tx[i] = 8'hF0 ^ i; s_txq.push_back(sl_tx[i]); end
        wr(A_CS, 0);
        for (i = 0; i < 16; i++) wr(A_TX, m_tx[i]);
        rd(A_STAT, d);
        check((d & ST_BUSY) != 0 && (d & ST_DONE) == 0, $sformatf("burst: busy=1 done=0 giua chung (STATUS=%h)", d));
        wait_idle(2000, ok);
        wr(A_CS, 1);
        check(s_rxq.size() == 16, $sformatf("burst: slave nhan %0d byte", s_rxq.size()));
        for (i = 0; i < 16 && i < s_rxq.size(); i++)
            check(s_rxq[i] === m_tx[i], $sformatf("burst: byte %0d = %02h mong %02h", i, s_rxq[i], m_tx[i]));
        // moi lenh doc RX pop dung mot byte
        rd(A_RX, d); check(d === sl_tx[0], $sformatf("RX doc 1 = %02h mong %02h", d, sl_tx[0]));
        rd(A_RX, d); check(d === sl_tx[1], $sformatf("RX doc 2 = %02h mong %02h (moi lenh doc pop 1 byte)", d, sl_tx[1]));
        for (i = 2; i < 16; i++) begin
            rd(A_RX, d);
            check(d === sl_tx[i], $sformatf("RX doc %0d = %02h mong %02h", i + 1, d, sl_tx[i]));
        end
        expect_rd(A_STAT, ST_DONE | ST_RXE, "burst: done=1, RX rong");
        // doc RX khi rong: khong pop, rx_empty van 1
        rd(A_RX, d); rd(A_RX, d);
        expect_rd(A_STAT, ST_DONE | ST_RXE, "doc RX khi rong khong lam hong FIFO");
        wr(A_STAT, 2);

        // TX full: DIV=40 -> 1 byte dang truyen + 16 trong FIFO; byte 18 bi bo.
        // Slave tra 17 byte -> RX tran: 16 byte dau giu, byte 17 mat.
        wr(A_DIV, 40); wr(A_DMA, 32'h4);
        check(dma_tx_req === 1'b1, "dma_tx_req = 1 khi TX chua day va en2");
        s_txq.delete(); s_rxq.delete();
        for (i = 0; i < 18; i++) begin m_tx[i] = 8'h30 + i; sl_tx[i] = 8'hC0 + i; s_txq.push_back(sl_tx[i]); end
        wr(A_CS, 0);
        for (i = 0; i < 18; i++) wr(A_TX, m_tx[i]);
        rd(A_STAT, d);
        check((d & ST_TXF) != 0, $sformatf("TX full sau 18 lan ghi (STATUS=%h)", d));
        check(dma_tx_req === 1'b0, "dma_tx_req = 0 khi TX day");
        wait_idle(4000, ok);
        check(ok, "TX full: het truyen");
        wr(A_CS, 1);
        check(s_rxq.size() == 17, $sformatf("TX full: slave nhan %0d byte, mong 17 (byte 18 bi bo)", s_rxq.size()));
        for (i = 0; i < 17 && i < s_rxq.size(); i++)
            check(s_rxq[i] === m_tx[i], $sformatf("TX full: byte %0d = %02h mong %02h", i, s_rxq[i], m_tx[i]));
        for (i = 0; i < 16; i++) begin
            rd(A_RX, d);
            check(d === sl_tx[i], $sformatf("RX tran: byte %0d = %02h mong %02h", i, d, sl_tx[i]));
        end
        expect_rd(A_STAT, ST_DONE | ST_RXE, "RX tran: byte 17 bi mat, RX rong");
        wr(A_STAT, 2); wr(A_DMA, 0);

        // ------------------------------------------------------------- T5
        $display("[TB] --- T5 DONE W1C / irq / dma ---");
        xfer(2'b00, 2, 1, 1, "T5 truyen 1 byte");      // ket thuc da xoa DONE
        // tao lai DONE + 1 byte trong RX
        s_txq.delete(); s_txq.push_back(8'h5A); s_rxq.delete();
        wr(A_CS, 0); wr(A_TX, 8'h11); wait_idle(500, ok); wr(A_CS, 1);
        expect_rd(A_STAT, ST_DONE, "DONE=1, RX co du lieu");
        // irq / dma theo moi to hop DMA_INT, voi done=1 rx_empty=0
        for (k = 0; k < 16; k++) begin
            wr(A_DMA, k);
            check(spi_irq === (k[0] | k[1]), $sformatf("irq voi done=1 rx=1 DMA_INT=%h", k));
            check(dma_rx_req === k[3], $sformatf("dma_rx_req voi rx=1 DMA_INT=%h", k));
            check(dma_tx_req === k[2], $sformatf("dma_tx_req voi TX rong DMA_INT=%h", k));
        end
        // W1C: ghi bit1 = 0 khong xoa
        wr(A_STAT, 32'hFFFF_FFFD);
        expect_rd(A_STAT, ST_DONE, "ghi STATUS bit1=0 khong xoa DONE");
        wr(A_STAT, 32'h2);
        expect_rd(A_STAT, 32'h0, "ghi STATUS bit1=1 xoa DONE");
        wr(A_DMA, 1); check(spi_irq === 1'b0, "irq: done=0, en0 -> 0");
        wr(A_DMA, 2); check(spi_irq === 1'b1, "irq: rx co du lieu, en1 -> 1");
        rd(A_RX, d); check(d === 8'h5A, "RX = byte slave 0x5A");
        check(spi_irq === 1'b0, "irq: rx rong, en1 -> 0");
        wr(A_DMA, 8); check(dma_rx_req === 1'b0, "dma_rx_req: rx rong -> 0");
        wr(A_DMA, 0);

        // ------------------------------------------------------------- T6
        $display("[TB] --- T6 DIV lon + reset giua truyen ---");
        // DIV = 0x1FFFF: canh SCLK dau tien sau 131072 chu ky (clk_cnt dem len bit 16)
        wr(A_CTRL, 2); wr(A_DIV, 32'h0001_FFFF); s_mode = 2;
        s_txq.delete(); s_txq.push_back(8'h00);
        wr(A_CS, 0); wr(A_TX, 8'hFF);
        t0 = $realtime;
        fork
            begin @(sclk); t1 = $realtime; end
            begin #(140000 * T); t1 = -1.0; end
        join_any
        disable fork;
        check(t1 > 0 && (t1 - t0) >= 131072 * T && (t1 - t0) <= 131076 * T,
              $sformatf("DIV=0x1FFFF: canh sclk dau sau %0d chu ky, mong ~131072", int'((t1 - t0) / T)));
        wr(A_TX, 8'h01);
        cycles(100);
        rd(A_STAT, d);
        check((d & ST_BUSY) != 0, "dang truyen truoc khi reset");
        #3 presetn = 0;
        #1;
        check(cs_n === 1'b1 && sclk === 1'b0 && mosi === 1'b0 && pready === 1'b0,
              "reset giua truyen: cs_n=1, sclk=0, mosi=0");
        cycles(3);
        #1 presetn = 1;
        expect_rd(A_STAT, ST_RXE, "sau reset: STATUS mac dinh, FIFO rong");
        expect_rd(A_CTRL, 32'h0, "sau reset: CTRL=0");
        expect_rd(A_DIV, 32'h2, "sau reset: DIV=2");

        // ------------------------------------------------------------- T7
        // Trang thai FSM bat hop le (vd. SEU): case(state) khong co default nen
        // FSM KET o do toi khi reset - ghi nhan (khong phai loi chuc nang).
        $display("[TB] --- T7 trang thai FSM bat hop le ---");
        @(posedge pclk); #1 force dut.state = 3'd3;
        @(posedge pclk); #1 release dut.state;
        cycles(50);
        rd(A_STAT, d);
        check((d & ST_BUSY) != 0 && dut.state === 3'd3, "state=3: FSM ket, busy=1 (khong tu thoat)");
        #3 presetn = 0; cycles(2); #1 presetn = 1;
        expect_rd(A_STAT, ST_RXE, "reset dua FSM ve IDLE");

        // -------------------------------------------------------------
        cycles(5);
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        if (n_fail == 0) $display("RESULT: PASS");
        else             $display("RESULT: FAIL");
        $finish;
    end

    initial begin
        #20ms;
        $display("[TB][FAIL] timeout");
        $display("RESULT: FAIL");
        $finish;
    end
endmodule
