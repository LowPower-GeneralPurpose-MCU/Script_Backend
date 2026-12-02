`timescale 1ns / 1ps
// =============================================================================
// tb_cache_sram_array.sv - test block-level cho memory/cache_sram_array.v
//     ./run_block_sim.sh cache_sram_array      (COV=1 de lay code coverage)
//
//   u_dat  cache_data_array WAYS=2 ADDR_W=11      (cau hinh I/D-cache SoC)
//   u_tg9  cache_tag_array  WAYS=2 ADDR_W=9  TAG_W=19  -> macro tag, pad du lieu
//   u_tg8  cache_tag_array  WAYS=2 ADDR_W=8  TAG_W=20  -> macro tag, pad dia chi
//   u_tgA  cache_tag_array  WAYS=2 ADDR_W=9  TAG_W=31  -> fallback macro data (TAG_W > 20)
// Ca bon dung chung read / write_en / addr / du lieu; scoreboard rieng tung way.
//
//   T1  quet moi dia chi: ghi tung way, doc lai ca hai way
//   T2  doc + ghi cung chu ky (way ghi khong doc), dataout giu
//   T3  mau 0/1/AA/55
//   T4  ngau nhien
// =============================================================================
module tb_cache_sram_array;
    reg         clk = 0;
    reg         rd_en = 0;
    reg  [1:0]  wen = 0;
    reg  [10:0] addr = 0;
    reg  [31:0] wdata = 0;
    wire [63:0] rd_dat;
    wire [37:0] rd_tg9;
    wire [39:0] rd_tg8;
    wire [61:0] rd_tgA;

    cache_data_array #(.WAYS(2), .ADDR_W(11)) u_dat (
        .clk(clk), .addr(addr), .read(rd_en), .write_en(wen), .write_data(wdata), .read_data(rd_dat));
    cache_tag_array #(.WAYS(2), .ADDR_W(9), .TAG_W(19)) u_tg9 (
        .clk(clk), .addr(addr[8:0]), .read(rd_en), .write_en(wen), .write_tag(wdata[18:0]), .read_tag(rd_tg9));
    cache_tag_array #(.WAYS(2), .ADDR_W(8), .TAG_W(20)) u_tg8 (
        .clk(clk), .addr(addr[7:0]), .read(rd_en), .write_en(wen), .write_tag(wdata[19:0]), .read_tag(rd_tg8));
    cache_tag_array #(.WAYS(2), .ADDR_W(9), .TAG_W(31)) u_tgA (
        .clk(clk), .addr(addr[8:0]), .read(rd_en), .write_en(wen), .write_tag(wdata[30:0]), .read_tag(rd_tgA));

    always #5 clk = ~clk;

    // tham chieu [way][dia chi]
    reg [31:0] r_dat [0:1][0:2047];
    reg [18:0] r_tg9 [0:1][0:511];
    reg [19:0] r_tg8 [0:1][0:255];
    reg [30:0] r_tgA [0:1][0:511];
    reg        v_dat [0:1][0:2047];
    reg        v_tg9 [0:1][0:511];
    reg        v_tg8 [0:1][0:255];
    reg        v_tgA [0:1][0:511];
    // dataout mong doi cua moi way (giu khi way do khong doc)
    reg [31:0] e_dat [0:1];
    reg [18:0] e_tg9 [0:1];
    reg [19:0] e_tg8 [0:1];
    reg [30:0] e_tgA [0:1];
    reg        k_dat [0:1], k_tg9 [0:1], k_tg8 [0:1], k_tgA [0:1];

    integer n_pass = 0, n_fail = 0;
    task automatic check(input bit ok, input string what);
        if (ok) n_pass++;
        else begin
            n_fail++;
            $display("[TB][FAIL] t=%0t %s", $time, what);
        end
    endtask

    // Mot chu ky truy cap; sau canh len so dataout moi way voi mong doi.
    task automatic op(input bit r, input [1:0] we, input [10:0] a, input [31:0] d, input string what);
        @(negedge clk);
        rd_en = r; wen = we; addr = a; wdata = d;
        @(posedge clk); #1;
        rd_en = 0; wen = 0;
        for (int w = 0; w < 2; w++) begin
            if (we[w]) begin
                r_dat[w][a] = d;              v_dat[w][a] = 1;
                r_tg9[w][a[8:0]] = d[18:0];   v_tg9[w][a[8:0]] = 1;
                r_tg8[w][a[7:0]] = d[19:0];   v_tg8[w][a[7:0]] = 1;
                r_tgA[w][a[8:0]] = d[30:0];   v_tgA[w][a[8:0]] = 1;
            end else if (r) begin
                e_dat[w] = r_dat[w][a];       k_dat[w] = v_dat[w][a];
                e_tg9[w] = r_tg9[w][a[8:0]];  k_tg9[w] = v_tg9[w][a[8:0]];
                e_tg8[w] = r_tg8[w][a[7:0]];  k_tg8[w] = v_tg8[w][a[7:0]];
                e_tgA[w] = r_tgA[w][a[8:0]];  k_tgA[w] = v_tgA[w][a[8:0]];
            end
        end
        for (int w = 0; w < 2; w++) begin
            if (k_dat[w]) check(rd_dat[w*32 +: 32] === e_dat[w], $sformatf("%s data w%0d @%h = %h mong %h", what, w, a, rd_dat[w*32 +: 32], e_dat[w]));
            if (k_tg9[w]) check(rd_tg9[w*19 +: 19] === e_tg9[w], $sformatf("%s tag9 w%0d = %h mong %h", what, w, rd_tg9[w*19 +: 19], e_tg9[w]));
            if (k_tg8[w]) check(rd_tg8[w*20 +: 20] === e_tg8[w], $sformatf("%s tag8 w%0d = %h mong %h", what, w, rd_tg8[w*20 +: 20], e_tg8[w]));
            if (k_tgA[w]) check(rd_tgA[w*31 +: 31] === e_tgA[w], $sformatf("%s tagA w%0d = %h mong %h", what, w, rd_tgA[w*31 +: 31], e_tgA[w]));
        end
    endtask

    reg [31:0] pat [0:3];
    integer i, k;

    initial begin
        $display("=== tb_cache_sram_array ===");
        pat[0] = 32'hFFFF_FFFF; pat[1] = 32'h0000_0000; pat[2] = 32'hAAAA_AAAA; pat[3] = 32'h5555_5555;
        for (int w = 0; w < 2; w++) begin
            k_dat[w] = 0; k_tg9[w] = 0; k_tg8[w] = 0; k_tgA[w] = 0;
            for (i = 0; i < 2048; i++) v_dat[w][i] = 0;
            for (i = 0; i < 512; i++)  v_tg9[w][i] = 0;
            for (i = 0; i < 256; i++)  v_tg8[w][i] = 0;
            for (i = 0; i < 512; i++)  v_tgA[w][i] = 0;
        end
        repeat (3) @(posedge clk);

        // ---------------- T1 quet ------------------------------------------
        $display("--- T1 quet moi dia chi");
        for (i = 0; i < 2048; i++) begin
            op(0, 2'b01, i[10:0], i * 32'h9E37_79B9, "T1 ghi w0");
            op(0, 2'b10, i[10:0], ~(i * 32'h85EB_CA6B), "T1 ghi w1");
        end
        for (i = 0; i < 2048; i++) op(1, 2'b00, i[10:0], 0, "T1 doc");

        // ---------------- T2 doc + ghi ---------------------------------------
        $display("--- T2 doc + ghi cung chu ky");
        op(1, 2'b00, 11'h123, 0, "T2 doc truoc");
        op(1, 2'b01, 11'h124, 32'h0BAD_F00D, "T2 ghi w0 doc w1");
        op(1, 2'b10, 11'h125, 32'h1357_9BDF, "T2 ghi w1 doc w0");
        op(1, 2'b11, 11'h126, 32'h2468_ACE0, "T2 ghi ca hai");
        for (i = 0; i < 4; i++) op(0, 2'b11, 11'h200 + i, 32'hDEAD_0000 + i, "T2 ghi, dataout giu");
        op(1, 2'b00, 11'h124, 0, "T2 doc lai 124");
        op(1, 2'b00, 11'h125, 0, "T2 doc lai 125");
        op(1, 2'b00, 11'h126, 0, "T2 doc lai 126");

        // ---------------- T3 mau --------------------------------------------
        $display("--- T3 mau du lieu");
        for (k = 0; k < 4; k++) begin
            op(0, 2'b11, 11'h000, pat[k], "T3 ghi dau");
            op(0, 2'b11, 11'h7FF, pat[k], "T3 ghi cuoi");
            op(1, 2'b00, 11'h000, 0, $sformatf("T3 mau %0d dau", k));
            op(1, 2'b00, 11'h7FF, 0, $sformatf("T3 mau %0d cuoi", k));
        end

        // ---------------- T4 ngau nhien --------------------------------------
        $display("--- T4 ngau nhien");
        for (i = 0; i < 3000; i++)
            op($urandom % 2, $urandom % 4, $urandom, $urandom, "T4");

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
