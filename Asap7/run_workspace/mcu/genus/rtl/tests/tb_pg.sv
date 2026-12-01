`timescale 1ns / 1ps

// =============================================================================
// tb_pg.sv - power gating giai doan 1: mien PD_ACC (CORDIC + ASCON/TRNG).
//
// Giong tb_periph.sv: testbench FORCE phia master APB cua top_soc, CPU va boot
// ROM khong lien quan. Moi kiem tra thu tu bat/tat nam trong SVA cua
// pmu_pd_ctrl.v va top_soc.v; runner (run_soc_sim.sh pg) dem so dong "[SVA]"
// trong log va coi bat ky dong nao la FAIL.
//
//   T1  sau reset mien ON, CORDIC/ASCON chay, chot ket qua tham chieu
//   T2  tat mien: PWR_STATUS -> OFF, iso=1, ack=0, dau ra THO cua mien la X
//       (mo hinh mat nguon dang hoat dong) nhung dau ra SAU isolation sach
//   T3  CPU truy cap mien dang tat: PSLVERR, prdata = 0, KHONG treo bus
//   T4  clock vao mien dung han khi tat, ke ca khi dang bi truy cap
//   T5  bat lai: moi thanh ghi ve gia tri reset (khong retention), CORDIC tinh
//       lai DUNG ket qua tham chieu; do do tre bat / tat (chu ky)
//   T6  doi yeu cau giua chuoi bat/tat, 5 vong lien tiep
//   T7  tat khi CORDIC dang tinh, bat lai van dung
//   T8  warm reset (SW_RESET) luc mien dang tat -> mien tu bat lai dung thu tu
// =============================================================================
module tb_pg;

    integer pass_count = 0;
    integer fail_count = 0;

    task automatic chk32(input [511:0] name, input [31:0] got, input [31:0] exp);
        begin
            if (got === exp) begin
                pass_count = pass_count + 1;
                $display("[TB][PASS] %0s = %08h", name, got);
            end else begin
                fail_count = fail_count + 1;
                $display("[TB][FAIL] %0s = %08h  (mong doi %08h)  t=%0t", name, got, exp, $time);
            end
        end
    endtask

    task automatic chk(input [511:0] name, input ok);
        begin
            if (ok) begin
                pass_count = pass_count + 1;
                $display("[TB][PASS] %0s", name);
            end else begin
                fail_count = fail_count + 1;
                $display("[TB][FAIL] %0s  t=%0t", name, $time);
            end
        end
    endtask

    // ---- clock / reset -------------------------------------------------------
    reg clk, rtc_clk, rst_n;
    initial begin clk     = 0; forever #2.0   clk     = ~clk;     end
    initial begin rtc_clk = 0; forever #15258 rtc_clk = ~rtc_clk; end

    wire [31:0] pad_out, pad_oe;
    wire [31:0] pad_in = (pad_oe & pad_out) | (~pad_oe & 32'h0000_0002);

    reg  tck, trst_n, tms, tdi;
    wire tdo;
    wire flash_sck, flash_cs_n;
    wire [3:0]  flash_io, dut_flash_io_o, dut_flash_io_oe;
    wire sdram_clk, sdram_cke, sdram_cs_n, sdram_ras_n, sdram_cas_n, sdram_we_n;
    wire [1:0]  sdram_ba, sdram_dqm;
    wire [12:0] sdram_addr;
    wire [15:0] sdram_dq, dut_sdram_dq_o;
    wire        dut_sdram_dq_oe;
    assign flash_io = 4'hF;
    assign sdram_dq = 16'h0000;

    top_soc dut (
        .clk(clk), .rtc_clk(rtc_clk), .rst_n(rst_n),
        .tck(tck), .trst_n(trst_n), .tms(tms), .tdi(tdi), .tdo(tdo),
        .pad_in(pad_in), .pad_out(pad_out), .pad_oe(pad_oe),
        .flash_sck(flash_sck), .flash_cs_n(flash_cs_n),
        .flash_io_i(flash_io), .flash_io_o(dut_flash_io_o), .flash_io_oe(dut_flash_io_oe),
        .sdram_clk(sdram_clk), .sdram_cke(sdram_cke), .sdram_cs_n(sdram_cs_n),
        .sdram_ras_n(sdram_ras_n), .sdram_cas_n(sdram_cas_n), .sdram_we_n(sdram_we_n),
        .sdram_ba(sdram_ba), .sdram_addr(sdram_addr),
        .sdram_dq_i(sdram_dq), .sdram_dq_o(dut_sdram_dq_o), .sdram_dq_oe(dut_sdram_dq_oe),
        .sdram_dqm(sdram_dqm)
    );

    // ---- APB master (force phia master cua apb_interconnect) -----------------
    reg [31:0] apb_addr, apb_wdata;
    reg [3:0]  apb_pstrb;
    reg        apb_psel, apb_penable, apb_pwrite;
    initial begin
        apb_addr = 0; apb_wdata = 0; apb_pstrb = 0;
        apb_psel = 0; apb_penable = 0; apb_pwrite = 0;
        force dut.apb_paddr   = apb_addr;
        force dut.apb_pwdata  = apb_wdata;
        force dut.apb_pstrb   = apb_pstrb;
        force dut.apb_pprot   = 3'b000;
        force dut.apb_psel    = apb_psel;
        force dut.apb_penable = apb_penable;
        force dut.apb_pwrite  = apb_pwrite;
    end

    reg [31:0] rd;
    reg        err;
    integer    wait_n;     // so chu ky ACCESS cua giao dich vua roi
    task automatic apb_xfer(input [31:0] a, input wr, input [31:0] d, input [3:0] strb);
        integer n;
        begin
            @(posedge clk);
            apb_addr <= a; apb_wdata <= d; apb_pwrite <= wr;
            apb_pstrb <= wr ? strb : 4'h0;
            apb_psel <= 1'b1; apb_penable <= 1'b0;
            @(posedge clk);
            apb_penable <= 1'b1;
            n = 0;
            do begin
                @(negedge clk);
                n = n + 1;
            end while (dut.apb_pready !== 1'b1 && n < 200);
            wait_n = n;
            rd  = dut.apb_prdata;
            err = dut.apb_pslverr;
            @(posedge clk);
            apb_psel <= 1'b0; apb_penable <= 1'b0; apb_pwrite <= 1'b0;
        end
    endtask
    task automatic wr32(input [31:0] a, input [31:0] d);
        apb_xfer(a, 1'b1, d, 4'hF);
    endtask
    task automatic rd32(input [31:0] a);
        apb_xfer(a, 1'b0, 32'd0, 4'h0);
    endtask

    localparam [31:0] SYSCON     = 32'h4000_7000;
    localparam [31:0] PWR_CTRL   = SYSCON + 32'h014;
    localparam [31:0] PWR_STATUS = SYSCON + 32'h018;
    localparam [31:0] SW_RESET   = SYSCON + 32'h00C;
    localparam [31:0] CORDIC     = 32'h4000_6000;
    localparam [31:0] ASCON      = 32'h4000_C000;

    // Cho PWR_STATUS co bit `bitpos`.
    integer t_start, lat_on, lat_off;
    task automatic wait_status(input integer bitpos, input [511:0] what);
        integer g;
        begin
            g = 0;
            do begin rd32(PWR_STATUS); g = g + 1; end while (rd[bitpos] !== 1'b1 && g < 200);
            chk(what, rd[bitpos] === 1'b1);
        end
    endtask

    // CORDIC: goc z (BAM), tra ve {X_OUT, Y_OUT}
    reg [31:0] cx, cy;
    task automatic cordic_run(input [31:0] z);
        integer g;
        begin
            wr32(CORDIC + 32'h010, z);
            wr32(CORDIC + 32'h000, 32'h1);
            g = 0;
            do begin rd32(CORDIC + 32'h004); g = g + 1; end while (rd[0] !== 1'b1 && g < 100);
            rd32(CORDIC + 32'h014); cx = rd;
            rd32(CORDIC + 32'h018); cy = rd;
        end
    endtask

    // Dem canh clock vao mien
    integer cordic_edges = 0, ascon_edges = 0;
    always @(posedge dut.clk_cordic) cordic_edges = cordic_edges + 1;
    always @(posedge dut.clk_ascon)  ascon_edges  = ascon_edges + 1;

    reg [31:0] ref_x, ref_y;
    integer i, e0, e1;

    initial begin
        tck = 0; trst_n = 0; tms = 0; tdi = 0;
        rst_n = 1'b0;
        repeat (50) @(posedge clk);
        rst_n = 1'b1; trst_n = 1'b1;
        repeat (100) @(posedge clk);

        $display("");
        $display("=== tb_pg: power gating mien PD_ACC (CORDIC + ASCON) ===");

        // ----------------------------------------------------------- T1
        $display("[TB] --- T1 mien ON sau reset ---");
        rd32(PWR_CTRL);    chk32("PWR_CTRL reset = 1 (ACC_ON)", rd, 32'h1);
        rd32(PWR_STATUS);  chk32("PWR_STATUS = ON, ack=1, iso=0", rd, 32'h5);
        cordic_run(32'h2000_0000);                       // 45 do
        ref_x = cx; ref_y = cy;
        $display("[TB][INFO] CORDIC 45 do: X=%08h Y=%08h", ref_x, ref_y);
        chk("CORDIC 45 do: cos ~ sin ~ 0.707 (Q16.16 ~ 0xB505)",
            (ref_x > 32'h0000_B400) && (ref_x < 32'h0000_B600) &&
            (ref_y > 32'h0000_B400) && (ref_y < 32'h0000_B600));
        wr32(CORDIC + 32'h008, 32'h0000_1234);
        rd32(CORDIC + 32'h008);  chk32("CORDIC X_IN ghi/doc", rd, 32'h0000_1234);
        wr32(CORDIC + 32'h008, 32'd39797);              // tra K ve cho cac lan tinh sau
        wr32(ASCON + 32'h000, 32'h0000_0002);           // MODE = HASH
        rd32(ASCON + 32'h000);   chk32("ASCON CTRL ghi/doc", rd, 32'h0000_0002);

        // ----------------------------------------------------------- T2
        $display("[TB] --- T2 tat mien ---");
        t_start = $time;
        wr32(PWR_CTRL, 32'h0);
        wait_status(1, "PWR_STATUS.ACC_IS_OFF = 1");
        lat_off = ($time - t_start) / 4;
        chk32("PWR_STATUS = OFF, ack=0, iso=1", rd, 32'hA);
        chk("dau ra THO cua mien la X (mo hinh mat nguon)",
            $isunknown(dut.cordic_prdata_pd) && $isunknown(dut.ascon_prdata_pd));
        chk("dau ra SAU isolation sach (khong X)",
            !$isunknown({dut.prdata_6, dut.pready_6, dut.pslverr_6, dut.cordic_active,
                         dut.prdata_10, dut.pready_10, dut.pslverr_10, dut.ascon_irq, dut.ascon_active}));
        chk("clamp: pready=1 pslverr=1 active=0 irq=0",
            dut.pready_6 === 1'b1 && dut.pslverr_6 === 1'b1 && dut.cordic_active === 1'b0 &&
            dut.pready_10 === 1'b1 && dut.pslverr_10 === 1'b1 && dut.ascon_irq === 1'b0 &&
            dut.ascon_active === 1'b0);
        chk("mien bi giu reset khi tat", dut.acc_rst_n === 1'b0);

        // ----------------------------------------------------------- T3 + T4
        $display("[TB] --- T3/T4 truy cap mien dang tat, clock dung ---");
        e0 = cordic_edges; e1 = ascon_edges;
        rd32(CORDIC + 32'h014);
        chk("doc CORDIC khi tat: PSLVERR, prdata=0", err === 1'b1 && rd === 32'h0);
        chk("doc CORDIC khi tat: khong treo (<= 2 chu ky ACCESS)", wait_n <= 2);
        wr32(CORDIC + 32'h008, 32'hDEAD_BEEF);
        chk("ghi CORDIC khi tat: PSLVERR", err === 1'b1);
        rd32(ASCON + 32'h000);
        chk("doc ASCON khi tat: PSLVERR, prdata=0", err === 1'b1 && rd === 32'h0);
        wr32(SYSCON + 32'h004, 32'h0000_00A3);          // ep bat clock CORDIC/ASCON
        repeat (100) @(posedge clk);
        chk("clock CORDIC/ASCON dung han khi tat (ke ca bi truy cap / CLK_GATE bat)",
            cordic_edges == e0 && ascon_edges == e1);
        wr32(SYSCON + 32'h004, 32'h0000_0003);

        // ----------------------------------------------------------- T5
        $display("[TB] --- T5 bat lai ---");
        t_start = $time;
        wr32(PWR_CTRL, 32'h1);
        wait_status(0, "PWR_STATUS.ACC_IS_ON = 1");
        lat_on = ($time - t_start) / 4;
        chk32("PWR_STATUS = ON, ack=1, iso=0", rd, 32'h5);
        rd32(CORDIC + 32'h008);  chk32("CORDIC X_IN ve gia tri reset (39797)", rd, 32'd39797);
        rd32(CORDIC + 32'h014);  chk32("CORDIC X_OUT ve 0 (mat trang thai)", rd, 32'h0);
        rd32(ASCON + 32'h000);   chk32("ASCON CTRL ve 0 (mat trang thai)", rd, 32'h0);
        cordic_run(32'h2000_0000);
        chk32("CORDIC 45 do sau khi bat lai: X", cx, ref_x);
        chk32("CORDIC 45 do sau khi bat lai: Y", cy, ref_y);
        $display("[TB][INFO] do tre (tinh ca giao dich APB polling): tat ~%0d chu ky, bat ~%0d chu ky",
                 lat_off, lat_on);

        // ----------------------------------------------------------- T6
        $display("[TB] --- T6 doi yeu cau giua chuoi, 5 vong ---");
        for (i = 0; i < 5; i = i + 1) begin
            wr32(PWR_CTRL, 32'h0);
            repeat (i) @(posedge clk);
            wr32(PWR_CTRL, 32'h1);                       // doi y khi dang tat
        end
        wait_status(0, "T6: cuoi cung mien ON");
        cordic_run(32'h2000_0000);
        chk("T6: CORDIC van dung sau 5 vong", cx === ref_x && cy === ref_y);

        // ----------------------------------------------------------- T7
        $display("[TB] --- T7 tat khi CORDIC dang tinh ---");
        wr32(CORDIC + 32'h010, 32'h2000_0000);
        wr32(CORDIC + 32'h000, 32'h1);                   // START
        wr32(PWR_CTRL, 32'h0);                           // tat ngay
        wait_status(1, "T7: mien OFF du dang tinh");
        wr32(PWR_CTRL, 32'h1);
        wait_status(0, "T7: mien ON lai");
        rd32(CORDIC + 32'h004);  chk32("T7: STATUS ve 0 (lenh dang do bi huy)", rd, 32'h0);
        cordic_run(32'h2000_0000);
        chk("T7: CORDIC tinh dung lai", cx === ref_x && cy === ref_y);

        // ----------------------------------------------------------- T8
        $display("[TB] --- T8 warm reset luc mien dang tat ---");
        wr32(PWR_CTRL, 32'h0);
        wait_status(1, "T8: mien OFF truoc warm reset");
        wr32(SW_RESET, 32'h05FA_0001);
        repeat (400) @(posedge clk);
        rd32(PWR_CTRL);    chk32("T8: PWR_CTRL ve 1 sau warm reset", rd, 32'h1);
        wait_status(0, "T8: mien tu bat lai sau warm reset");
        cordic_run(32'h2000_0000);
        chk("T8: CORDIC dung sau warm reset", cx === ref_x && cy === ref_y);

        // ----------------------------------------------------------- KET QUA
        $display("");
        $display("[TB] PASS COUNT = %0d", pass_count);
        $display("[TB] FAIL COUNT = %0d", fail_count);
        $display("[TB] RESULT: %0s", (fail_count == 0) ? "PASS" : "FAIL");
        $finish;
    end

    initial begin
        #5_000_000;
        $display("[TB][FAIL] timeout");
        $display("[TB] RESULT: FAIL");
        $finish;
    end

endmodule
