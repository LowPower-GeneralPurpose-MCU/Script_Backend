`timescale 1ns / 1ps
// =============================================================================
// tb_apb_i2c.sv - test chuc nang block-level cho peripheral/apb_i2c.v
//     ./run_block_sim.sh apb_i2c          (COV=1 de lay code coverage)
//
// Tu kiem tra.  Nhip APB bam axi_to_apb_bridge + apb_interconnect (penable toi
// slave bi che khi slave dang bao pready).  Bus I2C open-drain (keo len) voi
// slave hanh vi dia chi 0x50: phat hien START / START lap / STOP, ACK dia chi
// va byte ghi, gui byte khi doc, ghi lai ACK/NACK cua master.
//
//   T1  reset            T2  thanh ghi, loi bus, CMD khong kich hoat
//   T3  START+W, ghi du lieu, STOP, nhip SCL (PRER=4, PRER=0)
//   T4  doc 2 byte ACK/NACK + STOP; moi lenh doc RX pop 1 byte
//   T5  NACK dia chi, START rieng, START lap, STOP rieng, WRITE khi TX rong
//   T6  TX full / RX full / dma
//   T7  IRQ W1C, i2c_irq
//   T8  PRER=FFFF (tick 16 bit), reset giua giao dich
// =============================================================================
module tb_apb_i2c;
    localparam real T = 10.0;
    localparam [11:0] A_PRER = 12'h000, A_TX = 12'h004, A_RX = 12'h008, A_CMD = 12'h00C,
                      A_STAT = 12'h010, A_DMA = 12'h014;
    // CMD
    localparam [7:0] C_STA = 8'h80, C_STO = 8'h40, C_RD = 8'h20, C_WR = 8'h10, C_NACK = 8'h08;
    // STAT = {rx_ack, busy, 0, 0, rx_empty, tx_full, xfer, irq}
    localparam [31:0] S_IRQ = 32'h01, S_XFER = 32'h02, S_TXF = 32'h04, S_RXE = 32'h08,
                      S_BUSY = 32'h40, S_NACK = 32'h80;
    localparam [6:0] SLV = 7'h50;

    reg         pclk = 0, presetn = 0;
    reg  [11:0] paddr = 0;
    reg         psel = 0, penable = 0, pwrite = 0;
    reg  [31:0] pwdata = 0;
    reg  [3:0]  pstrb = 4'hF;
    wire        pready, pslverr;
    wire [31:0] prdata;
    wire        scl_o, scl_oen, sda_o, sda_oen, i2c_irq, dma_tx_req, dma_rx_req;
    reg         s_sda = 1'b1;

    // bus open-drain: oen=1 -> nha (keo len), oen=0 -> keo xuong muc *_o (=0)
    wire scl = scl_oen ? 1'b1 : scl_o;
    wire sda = (sda_oen ? 1'b1 : sda_o) & s_sda;

    wire penable_s = penable & ~pready;

    apb_i2c dut (
        .pclk(pclk), .presetn(presetn), .psel(psel), .penable(penable_s), .pwrite(pwrite),
        .paddr(paddr), .pwdata(pwdata), .pstrb(pstrb), .prdata(prdata), .pready(pready),
        .pslverr(pslverr), .scl_o(scl_o), .scl_oen(scl_oen), .scl_i(scl), .sda_o(sda_o),
        .sda_oen(sda_oen), .sda_i(sda), .i2c_irq(i2c_irq), .dma_tx_req(dma_tx_req),
        .dma_rx_req(dma_rx_req)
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
    // Slave I2C hanh vi, dia chi SLV
    // =========================================================================
    wire scl_d;
    assign #0.1 scl_d = scl;

    integer n_start = 0, n_stop = 0, n_rstart = 0;
    bit     s_active = 0, s_addr_ph = 0, s_match = 0, s_tx = 0, s_inack = 0, s_tx_end = 0;
    integer s_bit = 0;
    reg [7:0] s_sr = 0, s_cur = 0;
    reg [7:0] s_wq [$];      // byte slave nhan duoc (ghi)
    reg [7:0] s_rq [$];      // byte slave se gui (doc)
    reg [7:0] s_addr_log [$];
    reg       s_mack [$];    // ACK(0)/NACK(1) cua master sau moi byte slave gui
    integer   n_scl_pulse = 0;

    function automatic [7:0] s_next();
        if (s_rq.size() > 0) return s_rq.pop_front();
        return 8'hEE;
    endfunction

    // START / STOP: SDA doi khi SCL cao (on dinh truoc va sau canh SDA)
    always @(negedge sda) begin
        #0.05;
        if (scl === 1'b1 && scl_d === 1'b1 && presetn) begin
            n_start++;
            if (s_active) n_rstart++;
            s_active = 1; s_addr_ph = 1; s_bit = 0; s_inack = 0; s_tx = 0; s_tx_end = 0;
            s_sda <= 1'b1;
        end
    end
    always @(posedge sda) begin
        #0.05;
        if (scl === 1'b1 && scl_d === 1'b1 && presetn) begin
            n_stop++;
            s_active = 0; s_tx = 0;
            s_sda <= 1'b1;
        end
    end

    always @(posedge scl) begin
        n_scl_pulse++;
        if (s_active) begin
            if (!s_inack) begin
                s_sr = {s_sr[6:0], sda};
                s_bit++;
                if (s_bit == 8) begin
                    if (s_addr_ph) begin
                        s_addr_log.push_back(s_sr);
                        s_match = (s_sr[7:1] == SLV);
                    end else if (!s_tx) s_wq.push_back(s_sr);
                end
            end else if (s_tx) begin
                s_mack.push_back(sda);
                if (sda) s_tx_end = 1;
            end
        end
    end

    always @(negedge scl) begin
        if (s_active) begin
            if (!s_inack && s_bit == 8) begin
                s_inack = 1;
                s_sda <= #1 (!s_tx && s_match) ? 1'b0 : 1'b1;
            end else if (s_inack) begin
                s_inack = 0;
                s_bit = 0;
                if (s_addr_ph) begin
                    s_addr_ph = 0;
                    s_tx = s_match && s_sr[0];
                    if (!s_match) s_active = 0;
                    if (s_tx) begin s_cur = s_next(); s_sda <= #1 s_cur[7]; end
                    else s_sda <= #1 1'b1;
                end else if (s_tx && !s_tx_end) begin
                    s_cur = s_next(); s_sda <= #1 s_cur[7];
                end else s_sda <= #1 1'b1;
            end else if (s_tx && !s_tx_end && s_bit < 8) begin
                s_sda <= #1 s_cur[7 - s_bit];
            end
        end
    end

    // do do rong xung SCL
    realtime t_rise = 0, t_fall = 0, hi_min = 1e9, hi_max = 0, lo_min = 1e9;
    always @(posedge scl) begin
        if (t_fall > 0 && ($realtime - t_fall) < lo_min) lo_min = $realtime - t_fall;
        t_rise = $realtime;
    end
    always @(negedge scl) begin
        if (t_rise > 0) begin
            if ($realtime - t_rise < hi_min) hi_min = $realtime - t_rise;
            if ($realtime - t_rise > hi_max) hi_max = $realtime - t_rise;
        end
        t_fall = $realtime;
    end
    task automatic scl_stats_reset();
        t_rise = 0; t_fall = 0; hi_min = 1e9; hi_max = 0; lo_min = 1e9;
    endtask

    // Cho giao dich xong (busy=0 va xfer=0); st = STAT luc xong
    task automatic wait_done(output [31:0] st, input integer lim = 5000);
        bit ok;
        reg [31:0] s;
        ok = 0;
        for (int i = 0; i < lim; i++) begin
            rd(A_STAT, s);
            if (!(s & (S_BUSY | S_XFER))) begin ok = 1; break; end
        end
        check(ok, "giao dich ket thuc (busy=0, xfer=0)");
        st = s;
    endtask

    task automatic cmd(input [7:0] c, output [31:0] st, input integer lim = 5000);
        wr(A_CMD, c);
        wait_done(st, lim);
    endtask

    task automatic slave_clear();
        s_wq.delete(); s_rq.delete(); s_addr_log.delete(); s_mack.delete();
        n_start = 0; n_stop = 0; n_rstart = 0;
        s_active = 0;   // coi bus nhu nghi (vd. sau START rieng khong STOP)
    endtask

    // =========================================================================
    reg [31:0] d, st;
    integer i, k, p0;
    realtime t0;
    initial begin
        $display("=== tb_apb_i2c ===");
        cycles(5);
        #1 presetn = 1;
        cycles(2);

        // ------------------------------------------------------------- T1
        $display("[TB] --- T1 reset ---");
        check(scl_oen === 1 && sda_oen === 1 && scl_o === 0 && sda_o === 0 && i2c_irq === 0 &&
              dma_tx_req === 0 && dma_rx_req === 0 && pslverr === 0 && pready === 0,
              "chan ra sau reset: bus nha, irq=0, dma=0");
        expect_rd(A_PRER, 32'hFFFF, "PRER reset");
        expect_rd(A_CMD,  32'h0, "CMD reset");
        expect_rd(A_STAT, S_RXE, "STAT reset");
        expect_rd(A_DMA,  32'h0, "DMA_INT reset");

        // ------------------------------------------------------------- T8a
        // PRER=FFFF mac dinh: START rieng -> 3 pha x 65536 chu ky, tick_cnt dem qua moi gia tri
        $display("[TB] --- T8a START voi PRER=FFFF ---");
        slave_clear();
        t0 = $realtime;
        cmd(C_STA, st, 100000);
        check(n_start == 1 && st === (S_IRQ | S_RXE), $sformatf("START rieng PRER=FFFF: n_start=%0d STAT=%h", n_start, st));
        check($realtime - t0 >= 3 * 65536 * T, "PRER=FFFF: moi pha 65536 chu ky");
        wr(A_STAT, 1);

        // ------------------------------------------------------------- T2
        $display("[TB] --- T2 thanh ghi ---");
        for (k = 0; k < 4; k++) begin
            wr(A_PRER, pat[k]); expect_rd(A_PRER, pat[k] & 32'hFFFF, "PRER R/W");
            wr(A_DMA,  pat[k]); expect_rd(A_DMA,  pat[k] & 32'hF, "DMA_INT R/W");
        end
        wr(A_DMA, 0);
        wr(A_CMD, 32'hFFFF_FF0F); expect_rd(A_CMD, 32'h0F, "CMD [7:4]=0 khong kich hoat (0x0F)");
        expect_rd(A_STAT, S_RXE, "CMD [7:4]=0: khong busy, xfer=0");
        wr(A_CMD, 32'h05); expect_rd(A_CMD, 32'h05, "CMD 0x05");
        wr(A_CMD, 32'h0A); expect_rd(A_CMD, 32'h0A, "CMD 0x0A");
        wr(A_CMD, 32'h00);
        pstrb = 4'h0; wr(A_PRER, 32'h0000_1234); pstrb = 4'hF;
        expect_rd(A_PRER, 32'h1234, "pstrb bi bo qua");
        // loi bus
        wr(A_RX, 32'h55);
        check(last_err === 1'b1, "ghi RX_DATA (chi doc) -> pslverr");
        rd(A_TX, d);
        check(d === 0 && last_err === 0, "doc TX_DATA = 0, khong loi");
        for (k = 0; k < 12; k++) begin
            reg [11:0] a;
            a = 12'h1 << k;
            if (a == A_TX || a == A_RX || a == A_STAT) a = a | 12'h800;
            wr(a, 32'hFFFF_FFFF);
            check(last_err === 1'b1, $sformatf("ghi dia chi sai 0x%03h -> pslverr", a));
            rd(a, d);
            check(d === 0 && last_err === 0, $sformatf("doc dia chi sai 0x%03h = 0, khong loi", a));
        end
        expect_rd(A_PRER, 32'h1234, "PRER khong doi sau ghi sai");
        expect_rd(A_CMD, 32'h0, "CMD khong doi sau ghi sai");
        expect_rd(A_STAT, S_RXE, "STAT khong doi sau ghi sai");
        expect_rd(A_DMA, 32'h0, "DMA khong doi sau ghi sai");

        // ------------------------------------------------------------- T3
        $display("[TB] --- T3 START+W, ghi, STOP ---");
        wr(A_PRER, 4);
        slave_clear(); scl_stats_reset();
        wr(A_TX, {SLV, 1'b0});
        wr(A_CMD, C_STA | C_WR);
        cycles(3);
        rd(A_STAT, d);
        check((d & S_BUSY) && (d & S_XFER), $sformatf("dang giao dich: busy=1 xfer=1 (STAT=%h)", d));
        wait_done(st);
        check(st === (S_IRQ | S_RXE), $sformatf("START+W: ACK, irq=1 (STAT=%h)", st));
        check(n_start == 1 && s_addr_log.size() == 1 && s_addr_log[0] === {SLV, 1'b0}, "slave thay START + dia chi 0x50 W");
        expect_rd(A_CMD, 32'h0, "CMD tu xoa khi xong");
        wr(A_STAT, 1);
        wr(A_TX, 8'h3C); cmd(C_WR, st);
        check(st === (S_IRQ | S_RXE), $sformatf("WRITE 3C: ACK (STAT=%h)", st));
        wr(A_STAT, 1);
        wr(A_TX, 8'hC3); cmd(C_WR | C_STO, st);
        check(st === (S_IRQ | S_RXE), $sformatf("WRITE C3+STOP: ACK (STAT=%h)", st));
        check(s_wq.size() == 2 && s_wq[0] === 8'h3C && s_wq[1] === 8'hC3, $sformatf("slave nhan %0d byte: 3C C3", s_wq.size()));
        check(n_stop == 1 && n_rstart == 0, "slave thay STOP");
        check(scl === 1 && sda === 1, "bus nha sau STOP");
        check(hi_min == 10 * T && hi_max == 10 * T, $sformatf("PRER=4: SCL cao %0t..%0t, mong %0t", hi_min, hi_max, 10 * T));
        check(lo_min == 10 * T, $sformatf("PRER=4: SCL thap nho nhat %0t", lo_min));
        wr(A_STAT, 1);
        // PRER = 0
        wr(A_PRER, 0); slave_clear(); scl_stats_reset();
        wr(A_TX, {SLV, 1'b0}); wr(A_TX, 8'h96);
        cmd(C_STA | C_WR, st);
        cmd(C_WR | C_STO, st);
        check(st === (S_IRQ | S_RXE) && s_wq.size() == 1 && s_wq[0] === 8'h96, "PRER=0: ghi 0x96 dung");
        check(hi_min == 2 * T && hi_max == 2 * T && lo_min == 2 * T, $sformatf("PRER=0: SCL cao %0t thap %0t", hi_min, lo_min));
        wr(A_STAT, 1);

        // ------------------------------------------------------------- T4
        $display("[TB] --- T4 doc ---");
        wr(A_PRER, 3); slave_clear();
        s_rq.push_back(8'hA7); s_rq.push_back(8'h5E);
        wr(A_TX, {SLV, 1'b1});
        cmd(C_STA | C_WR, st);
        check(st === (S_IRQ | S_RXE), "START+R dia chi: ACK");
        cmd(C_RD, st);                       // ACK=0
        check(st === (S_IRQ), $sformatf("READ 1: RX co du lieu, rx_ack = 0 (STAT=%h)", st));
        cmd(C_RD | C_NACK | C_STO, st);
        check(st === (S_IRQ | S_NACK), $sformatf("READ 2 NACK: rx_ack=1 (STAT=%h)", st));
        check(s_mack.size() == 2 && s_mack[0] === 0 && s_mack[1] === 1, "slave thay master ACK roi NACK");
        check(n_stop == 1, "STOP sau doc");
        rd(A_RX, d); check(d === 32'hA7, $sformatf("RX doc 1 = %02h mong A7", d));
        rd(A_RX, d); check(d === 32'h5E, $sformatf("RX doc 2 = %02h mong 5E (moi lenh doc pop 1 byte)", d));
        expect_rd(A_STAT, S_IRQ | S_NACK | S_RXE, "RX rong sau 2 lan doc");
        rd(A_RX, d);
        expect_rd(A_STAT, S_IRQ | S_NACK | S_RXE, "doc RX khi rong khong hong FIFO");
        wr(A_STAT, 1);

        // ------------------------------------------------------------- T5
        $display("[TB] --- T5 NACK / START / START lap / STOP rieng ---");
        slave_clear();
        wr(A_TX, {7'h42, 1'b0});
        cmd(C_STA | C_WR | C_STO, st);
        check(st === (S_IRQ | S_NACK | S_RXE), $sformatf("dia chi 0x42 khong co slave: NACK (STAT=%h)", st));
        wr(A_STAT, 1);
        slave_clear();
        wr(A_TX, {SLV, 1'b0}); cmd(C_STA | C_WR, st);
        wr(A_TX, {SLV, 1'b0}); cmd(C_STA | C_WR, st);
        check(st === (S_IRQ | S_RXE) && n_start == 2 && n_rstart == 1, $sformatf("START lap: n_start=%0d n_rstart=%0d", n_start, n_rstart));
        p0 = n_scl_pulse;
        cmd(C_STO, st);
        check(n_stop == 1, "STOP rieng: co STOP");
        check(n_scl_pulse - p0 == 10, $sformatf("STOP rieng clock %0d xung SCL (9 + 1 cua STOP) - ghi nhan", n_scl_pulse - p0));
        wr(A_STAT, 1);
        slave_clear();
        wr(A_TX, {SLV, 1'b0}); cmd(C_STA | C_WR, st);
        cmd(C_WR | C_STO, st);
        check(s_wq.size() == 1 && s_wq[0] === 8'hFF, "WRITE khi TX rong gui 0xFF");
        slave_clear();
        p0 = n_scl_pulse;
        cmd(C_STA, st);
        check(n_start == 1 && n_scl_pulse == p0, "START rieng: khong clock bit nao");
        cmd(C_STO, st);
        wr(A_STAT, 1);

        // ------------------------------------------------------------- T6
        $display("[TB] --- T6 FIFO full / dma ---");
        wr(A_PRER, 1);
        wr(A_DMA, 4'hC);
        check(dma_tx_req === 1 && dma_rx_req === 0, "dma: TX khong day -> tx_req; RX rong -> khong rx_req");
        for (i = 0; i < 17; i++) wr(A_TX, 8'h10 + i);
        rd(A_STAT, d);
        check((d & S_TXF) != 0 && dma_tx_req === 0, $sformatf("TX full sau 17 lan ghi, dma_tx_req=0 (STAT=%h)", d));
        slave_clear();
        cmd(C_STA | C_WR, st);              // byte 0x10 lam dia chi (khong khop -> NACK)
        for (i = 1; i < 16; i++) cmd(C_WR, st);
        rd(A_STAT, d);
        check((d & S_TXF) == 0, "TX rong dan");
        cmd(C_STO, st);
        check(s_addr_log.size() == 1 && s_addr_log[0] === 8'h10, "byte dau = 0x10");
        slave_clear();
        wr(A_TX, {SLV, 1'b0}); cmd(C_STA | C_WR, st);
        cmd(C_WR | C_STO, st);
        check(s_wq.size() == 1 && s_wq[0] === 8'hFF, "byte 17 bi bo khi TX day");
        wr(A_STAT, 1);
        slave_clear();
        for (i = 0; i < 17; i++) s_rq.push_back(8'h80 + i);
        wr(A_TX, {SLV, 1'b1}); cmd(C_STA | C_WR, st);
        for (i = 0; i < 16; i++) cmd(C_RD, st);
        check(dma_rx_req === 1, "dma_rx_req khi RX co du lieu");
        cmd(C_RD | C_NACK | C_STO, st);
        for (i = 0; i < 16; i++) begin
            rd(A_RX, d);
            check(d === 8'h80 + i, $sformatf("RX full: byte %0d = %02h", i, d));
        end
        rd(A_STAT, d);
        check((d & S_RXE) != 0, "byte 17 bi bo khi RX day");
        wr(A_STAT, 1); wr(A_DMA, 0);

        // ------------------------------------------------------------- T7
        $display("[TB] --- T7 IRQ W1C / i2c_irq ---");
        slave_clear(); s_rq.push_back(8'h3D);
        wr(A_TX, {SLV, 1'b1}); cmd(C_STA | C_WR, st);
        cmd(C_RD | C_NACK | C_STO, st);
        for (k = 0; k < 16; k++) begin
            wr(A_DMA, k);
            check(i2c_irq === (k[0] | k[1]) && dma_rx_req === k[3] && dma_tx_req === k[2],
                  $sformatf("irq/dma voi irq=1 rx=1 DMA_INT=%h", k));
        end
        wr(A_STAT, 32'hFFFF_FFFE);
        rd(A_STAT, d); check(d[0] === 1, "ghi STAT bit0=0 khong xoa irq");
        wr(A_STAT, 1);
        rd(A_STAT, d); check(d[0] === 0, "ghi STAT bit0=1 xoa irq");
        wr(A_DMA, 1); check(i2c_irq === 0, "irq: co=0 en0 -> 0");
        wr(A_DMA, 2); check(i2c_irq === 1, "irq: rx co du lieu en1 -> 1");
        rd(A_RX, d); check(d === 8'h3D, "RX = 0x3D");
        check(i2c_irq === 0, "irq: rx rong en1 -> 0");
        wr(A_DMA, 0);

        // ------------------------------------------------------------- T6b
        // Day 0xFF roi 0x00 qua moi o cua ca hai FIFO (16 byte moi luot)
        $display("[TB] --- T6b moi o FIFO 0xFF / 0x00 ---");
        wr(A_PRER, 0);
        for (k = 0; k < 2; k++) begin
            reg [7:0] v;
            v = k ? 8'h00 : 8'hFF;
            slave_clear();
            for (i = 0; i < 16; i++) wr(A_TX, v);
            cmd(C_STA | C_WR, st);            // byte dau lam dia chi (khong khop)
            for (i = 1; i < 16; i++) cmd(C_WR, st);
            cmd(C_STO, st);
            slave_clear();
            for (i = 0; i < 16; i++) s_rq.push_back(v);
            wr(A_TX, {SLV, 1'b1}); cmd(C_STA | C_WR, st);
            for (i = 0; i < 15; i++) cmd(C_RD, st);
            cmd(C_RD | C_NACK | C_STO, st);
            for (i = 0; i < 16; i++) begin
                rd(A_RX, d);
                check(d === v, $sformatf("FIFO RX o %0d = %02h mong %02h", i, d, v));
            end
        end
        wr(A_STAT, 1);

        // ------------------------------------------------------------- T7b
        // Trang thai FSM bat hop le: case(state) khong co default -> ket toi reset
        $display("[TB] --- T7b trang thai FSM bat hop le ---");
        @(posedge pclk); #1 force dut.state = 5'd20;
        @(posedge pclk); #1 release dut.state;
        cycles(50);
        rd(A_STAT, d);
        check((d & S_BUSY) != 0 && dut.state === 5'd20, "state=20: FSM ket, busy=1 (ghi nhan)");
        #3 presetn = 0; cycles(2); #1 presetn = 1;
        expect_rd(A_STAT, S_RXE, "reset dua FSM ve IDLE");

        // ------------------------------------------------------------- T8b
        $display("[TB] --- T8b reset giua giao dich ---");
        wr(A_PRER, 20);
        wr(A_TX, {SLV, 1'b0}); wr(A_CMD, C_STA | C_WR);
        cycles(300);
        rd(A_STAT, d);
        check((d & S_BUSY) != 0, "dang giao dich truoc reset");
        #3 presetn = 0;
        #1 check(scl_oen === 1 && sda_oen === 1, "reset: bus nha");
        cycles(3);
        #1 presetn = 1;
        expect_rd(A_STAT, S_RXE, "sau reset: STAT mac dinh");
        expect_rd(A_PRER, 32'hFFFF, "sau reset: PRER=FFFF");

        cycles(5);
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        if (n_fail == 0) $display("RESULT: PASS");
        else             $display("RESULT: FAIL");
        $finish;
    end

    initial begin
        #50ms;
        $display("[TB][FAIL] timeout");
        $display("RESULT: FAIL");
        $finish;
    end
endmodule
