`timescale 1ns / 1ps
// =============================================================================
// tb_asap7_sram_1rw.sv - test block-level cho memory/asap7_sram_1rw.v
//     ./run_block_sim.sh asap7_sram_1rw        (COV=1 de lay code coverage)
//
// Ba cau hinh de phu ca ba nhanh generate:
//   u_bk  ADDR_W=12 DATA_W=32  -> 4 macro, read_bank_q chon bank
//   u_one ADDR_W=10 DATA_W=32  -> 1 macro, khong pad
//   u_nar ADDR_W=9  DATA_W=31  -> 1 macro, pad dia chi + pad du lieu (1 bit pad moi loai)
// Ca ba dung chung read/write/addr/wdata (cat theo do rong), scoreboard la
// mang tham chieu rieng cho moi inst.
//
//   T1  moi dia chi: ghi mau, doc lai (dia chi dau/cuoi them 0/1/AA/55)
//   T2  bank: cung hang o 4 bank, read_bank_q nho bank da doc
//   T3  rdata giu toi lan doc ke; read+write cung luc -> ghi thang
//   T4  ngau nhien 4000 thao tac
// =============================================================================
module tb_asap7_sram_1rw;
    reg         clk = 0;
    reg         rd_en = 0, wr_en = 0;
    reg  [11:0] addr = 0;
    reg  [31:0] wdata = 0;
    wire [31:0] rd_bk, rd_one;
    wire [30:0] rd_nar;

    asap7_sram_1rw #(.ADDR_W(12), .DATA_W(32)) u_bk (
        .clk(clk), .read(rd_en), .write(wr_en), .addr(addr), .wdata(wdata), .rdata(rd_bk));
    asap7_sram_1rw #(.ADDR_W(10), .DATA_W(32)) u_one (
        .clk(clk), .read(rd_en), .write(wr_en), .addr(addr[9:0]), .wdata(wdata), .rdata(rd_one));
    asap7_sram_1rw #(.ADDR_W(9), .DATA_W(31)) u_nar (
        .clk(clk), .read(rd_en), .write(wr_en), .addr(addr[8:0]), .wdata(wdata[30:0]), .rdata(rd_nar));

    always #5 clk = ~clk;

    reg [31:0] ref_bk  [0:4095];
    reg [31:0] ref_one [0:1023];
    reg [30:0] ref_nar [0:511];
    reg        vld_bk  [0:4095];
    reg        vld_one [0:1023];
    reg        vld_nar [0:511];

    integer n_pass = 0, n_fail = 0;
    task automatic check(input bit ok, input string what);
        if (ok) n_pass++;
        else begin
            n_fail++;
            $display("[TB][FAIL] t=%0t %s", $time, what);
        end
    endtask

    // Mot chu ky: dat tin hieu sau canh xuong, macro lay o canh len ke tiep.
    task automatic op(input bit r, input bit wr, input [11:0] a, input [31:0] d);
        @(negedge clk);
        rd_en = r; wr_en = wr; addr = a; wdata = d;
        @(posedge clk); #1;
        rd_en = 0; wr_en = 0;
        if (wr) begin
            ref_bk[a] = d;             vld_bk[a] = 1;
            ref_one[a[9:0]] = d;       vld_one[a[9:0]] = 1;
            ref_nar[a[8:0]] = d[30:0]; vld_nar[a[8:0]] = 1;
        end
    endtask

    // Doc va so ca ba inst
    task automatic rd_chk(input [11:0] a, input string what);
        op(1, 0, a, 32'h0);
        if (vld_bk[a])
            check(rd_bk === ref_bk[a], $sformatf("%s u_bk @%03h = %h mong %h", what, a, rd_bk, ref_bk[a]));
        if (vld_one[a[9:0]])
            check(rd_one === ref_one[a[9:0]], $sformatf("%s u_one @%03h = %h mong %h", what, a[9:0], rd_one, ref_one[a[9:0]]));
        if (vld_nar[a[8:0]])
            check(rd_nar === ref_nar[a[8:0]], $sformatf("%s u_nar @%03h = %h mong %h", what, a[8:0], rd_nar, ref_nar[a[8:0]]));
    endtask

    reg [31:0] pat [0:3];
    reg [31:0] hold_bk;
    reg [11:0] ra;
    integer i, b, k;

    initial begin
        $display("=== tb_asap7_sram_1rw ===");
        pat[0] = 32'hFFFF_FFFF; pat[1] = 32'h0000_0000; pat[2] = 32'hAAAA_AAAA; pat[3] = 32'h5555_5555;
        for (i = 0; i < 4096; i++) vld_bk[i] = 0;
        for (i = 0; i < 1024; i++) vld_one[i] = 0;
        for (i = 0; i < 512; i++)  vld_nar[i] = 0;
        repeat (3) @(posedge clk);

        // ---------------- T1 moi dia chi -------------------------------------
        $display("--- T1 moi dia chi");
        for (k = 0; k < 4; k++) begin
            op(0, 1, 12'h000, pat[k]); rd_chk(12'h000, $sformatf("T1 mau %0d dau", k));
            op(0, 1, 12'hFFF, pat[k]); rd_chk(12'hFFF, $sformatf("T1 mau %0d cuoi", k));
        end
        for (i = 0; i < 4096; i++) op(0, 1, i[11:0], (i * 32'h9E37_79B9) ^ {i[7:0], 24'h5A_A55A});
        for (i = 0; i < 4096; i++) rd_chk(i[11:0], "T1 quet");

        // ---------------- T2 bank ---------------------------------------------
        $display("--- T2 bank");
        for (b = 0; b < 4; b++) op(0, 1, {b[1:0], 10'h155}, 32'hB000_0000 | b);
        for (b = 0; b < 4; b++) rd_chk({b[1:0], 10'h155}, $sformatf("T2 bank %0d", b));
        // doc bank 3, chu ky sau ghi bank 0: rdata van la bank 3
        op(1, 0, 12'hD55, 0); hold_bk = rd_bk;
        op(0, 1, 12'h155, 32'h1234_5678);
        check(rd_bk === hold_bk && hold_bk === ref_bk[12'hD55], $sformatf("T2 read_bank_q giu bank 3: %h", rd_bk));
        rd_chk(12'h155, "T2 bank 0 sau ghi");
        rd_chk(12'hD55, "T2 bank 3 khong doi");

        // ---------------- T3 giu du lieu + read&write --------------------------
        $display("--- T3 giu du lieu");
        rd_chk(12'h010, "T3 doc truoc");
        hold_bk = rd_bk;
        for (i = 0; i < 5; i++) op(0, 1, 12'h011 + i, 32'hC0DE_0000 + i);
        repeat (5) @(posedge clk); #1;
        check(rd_bk === hold_bk, "T3 rdata giu sau nhieu lan ghi");
        op(1, 1, 12'h010, 32'hFACE_B00C);           // ghi thang, khong doc
        check(rd_bk === hold_bk, "T3 read+write: dataout khong doi");
        rd_chk(12'h010, "T3 read+write: word moi da ghi");

        // ---------------- T4 ngau nhien ---------------------------------------
        $display("--- T4 ngau nhien");
        for (i = 0; i < 4000; i++) begin
            ra = $urandom;
            case ($urandom % 3)
                0: op(0, 1, ra, $urandom);
                1: rd_chk(ra, "T4");
                default: @(posedge clk);
            endcase
        end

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
