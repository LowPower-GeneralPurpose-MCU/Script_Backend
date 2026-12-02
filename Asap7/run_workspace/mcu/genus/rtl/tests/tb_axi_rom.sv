`timescale 1ns / 1ps
// =============================================================================
// tb_axi_rom.sv - test block-level cho memory/axi_rom.v (boot ROM, mask ROM)
//     ./run_block_sim.sh axi_rom              (COV=1 de lay code coverage)
//
// Cau hinh nhu top_soc: ID_WIDTH 7, ADDR_MASK 0x7FFF, MEM_DEPTH 8192.
// Tham chieu: memory/boot.mem doc bang $readmemh - chinh la nguon genus.tcl
// dung de sinh memory/boot_rom_image.vh, nen test nay cung kiem hai file khop nhau.
//
//   T1  reset
//   T2  noi dung: moi word trong anh, ngoai anh = 0, alias ADDR_MASK
//   T3  burst INCR len 1..31, backpressure, ARSIZE hep, FIXED (xu ly nhu INCR)
//   T4  kenh ghi: luon SLVERR; ghi + doc song song
//   T5  FSM: trang thai 3 -> IDLE (force)
// =============================================================================
module tb_axi_rom;
    localparam IDW = 7;
    localparam [1:0] FIXED = 2'b00, INCR = 2'b01;

    reg clk = 1'b0;
    reg rst_n = 1'b0;
    always #5 clk = ~clk;

    reg  [IDW-1:0] awid = 0;
    reg  [31:0]    awaddr = 0;
    reg  [7:0]     awlen = 0;
    reg  [2:0]     awsize = 0;
    reg  [1:0]     awburst = 0;
    reg            awvalid = 0;
    wire           awready;
    reg  [31:0]    wdata = 0;
    reg  [3:0]     wstrb = 0;
    reg            wlast = 0;
    reg            wvalid = 0;
    wire           wready;
    wire [IDW-1:0] bid;
    wire [1:0]     bresp;
    wire           bvalid;
    reg            bready = 0;
    reg  [IDW-1:0] arid = 0;
    reg  [31:0]    araddr = 0;
    reg  [7:0]     arlen = 0;
    reg  [2:0]     arsize = 0;
    reg  [1:0]     arburst = 0;
    reg            arvalid = 0;
    wire           arready;
    wire [IDW-1:0] rid;
    wire [31:0]    rdata;
    wire [1:0]     rresp;
    wire           rlast;
    wire           rvalid;
    reg            rready = 0;

    axi_rom #(.ID_WIDTH(IDW), .ADDR_MASK(32'h0000_7FFF), .MEM_DEPTH(8192)) dut (
        .clk(clk), .rst_n(rst_n),
        .s_axi_awid(awid), .s_axi_awaddr(awaddr), .s_axi_awlen(awlen),
        .s_axi_awsize(awsize), .s_axi_awburst(awburst),
        .s_axi_awlock(1'b0), .s_axi_awcache(4'b0), .s_axi_awprot(3'b0),
        .s_axi_awqos(4'b0), .s_axi_awregion(4'b0),
        .s_axi_awvalid(awvalid), .s_axi_awready(awready),
        .s_axi_wdata(wdata), .s_axi_wstrb(wstrb), .s_axi_wlast(wlast),
        .s_axi_wvalid(wvalid), .s_axi_wready(wready),
        .s_axi_bid(bid), .s_axi_bresp(bresp), .s_axi_bvalid(bvalid), .s_axi_bready(bready),
        .s_axi_arid(arid), .s_axi_araddr(araddr), .s_axi_arlen(arlen),
        .s_axi_arsize(arsize), .s_axi_arburst(arburst),
        .s_axi_arlock(1'b0), .s_axi_arcache(4'b0), .s_axi_arprot(3'b0),
        .s_axi_arqos(4'b0), .s_axi_arregion(4'b0),
        .s_axi_arvalid(arvalid), .s_axi_arready(arready),
        .s_axi_rid(rid), .s_axi_rdata(rdata), .s_axi_rresp(rresp),
        .s_axi_rlast(rlast), .s_axi_rvalid(rvalid), .s_axi_rready(rready)
    );

    integer n_pass = 0, n_fail = 0;
    task automatic check(input bit ok, input string what);
        if (ok) n_pass++;
        else begin
            n_fail++;
            $display("[TB][FAIL] t=%0t %s", $time, what);
        end
    endtask

    // ---- tham chieu: boot.mem (chay trong tests/sim_work/blocks/axi_rom) -----
    reg [31:0] img [0:8191];
    function automatic [31:0] rom_word(input [31:0] a);
        rom_word = img[(a & 32'h7FFF) >> 2];
    endfunction

    reg [31:0] rbuf [0:300];
    reg [1:0]  rrsp [0:300];
    reg        rlst [0:300];
    reg [IDW-1:0] ridb [0:300];
    bit        bp = 0;

    task automatic gap();
        if (bp) repeat ($urandom % 3) @(negedge clk);
    endtask

    task automatic axi_wr(input [IDW-1:0] id, input [31:0] a, input [7:0] len, input integer nbeats,
                          output [1:0] resp, output [IDW-1:0] rbid);
        @(negedge clk);
        awid = id; awaddr = a; awlen = len; awsize = 3'd2; awburst = INCR; awvalid = 1;
        while (!awready) @(negedge clk);
        @(posedge clk); #1 awvalid = 0;
        for (int i = 0; i < nbeats; i++) begin
            @(negedge clk);
            gap();
            wdata = $urandom; wstrb = $urandom; wlast = (i == nbeats - 1); wvalid = 1;
            while (!wready) @(negedge clk);
            @(posedge clk); #1 wvalid = 0; wlast = 0;
        end
        @(negedge clk);
        gap();
        bready = 1;
        while (!bvalid) @(negedge clk);
        resp = bresp; rbid = bid;
        @(posedge clk); #1 bready = 0;
    endtask

    task automatic axi_rd(input [IDW-1:0] id, input [31:0] a, input [7:0] len, input [2:0] sz,
                          input [1:0] bt, output integer nb);
        @(negedge clk);
        arid = id; araddr = a; arlen = len; arsize = sz; arburst = bt; arvalid = 1;
        while (!arready) @(negedge clk);
        @(posedge clk); #1 arvalid = 0;
        nb = 0;
        for (int guard = 0; guard < 5000; guard++) begin
            @(negedge clk);
            rready = bp ? ($urandom % 3 != 0) : 1'b1;
            if (rvalid && rready) begin
                rbuf[nb] = rdata; rrsp[nb] = rresp; rlst[nb] = rlast; ridb[nb] = rid;
                nb++;
                @(posedge clk); #1;
                if (rlst[nb - 1] || nb > 300) break;
            end
        end
        rready = 0;
    endtask

    // doc + so: beat i o dia chi a + i*(1<<sz)
    task automatic rd_chk(input [IDW-1:0] id, input [31:0] a, input [7:0] len, input [2:0] sz,
                          input [1:0] bt, input string what);
        integer nb; reg [31:0] ad;
        axi_rd(id, a, len, sz, bt, nb);
        check(nb == len + 1, $sformatf("%s: %0d beat, mong %0d", what, nb, len + 1));
        ad = a;
        for (int i = 0; i < nb && i <= len; i++) begin
            check(rbuf[i] === rom_word(ad) && rrsp[i] === 2'b00 && rlst[i] === (i == len) && ridb[i] === id,
                  $sformatf("%s beat %0d @%h: %h mong %h (RRESP %b RLAST %b RID %h)",
                            what, i, ad, rbuf[i], rom_word(ad), rrsp[i], rlst[i], ridb[i]));
            ad = ad + (32'd1 << sz);
        end
    endtask

    integer i, nb, len;
    reg [1:0] r;
    reg [IDW-1:0] b;
    reg [1:0] fst;

    initial begin
        $display("=== tb_axi_rom ===");
        for (i = 0; i < 8192; i++) img[i] = 32'h0;
        $readmemh("../../../../memory/boot.mem", img);
        check(img[0] !== 32'h0 && ^img[0] !== 1'bx, $sformatf("doc duoc boot.mem: word 0 = %h", img[0]));

        // ---------------- T1 reset --------------------------------------------
        $display("--- T1 reset");
        repeat (3) @(posedge clk); #1;
        check(awready === 0 && arready === 0 && wready === 0 && bvalid === 0 && rvalid === 0 && rlast === 0,
              "T1 cong ra trong reset");
        @(negedge clk); rst_n = 1;
        @(negedge clk);
        check(awready === 1 && arready === 1, "T1 awready/arready = 1 sau reset");

        // ---------------- T2 noi dung -----------------------------------------
        $display("--- T2 noi dung ROM");
        for (i = 0; i < 32; i++) rd_chk(i, 32'h0001_0000 + 4 * i, 0, 3'd2, INCR, $sformatf("T2 word %0d", i));
        for (i = 0; i < 40; i++) begin
            reg [31:0] ad;
            ad = {$urandom} & 32'h7FFC;
            rd_chk(7'h40, 32'h0001_0000 | ad, 0, 3'd2, INCR, "T2 ngau nhien trong 32 KiB");
        end
        rd_chk(7'h7F, 32'h0001_7FFC, 0, 3'd2, INCR, "T2 word cuoi");
        rd_chk(7'h00, 32'hFFFF_8004, 0, 3'd2, INCR, "T2 alias 0xFFFF_8004");
        rd_chk(7'h55, 32'hAAAA_8008, 0, 3'd2, INCR, "T2 alias 0xAAAA_8008");
        rd_chk(7'h2A, 32'h5555_000C, 0, 3'd2, INCR, "T2 alias 0x5555_000C");

        // ---------------- T3 burst --------------------------------------------
        $display("--- T3 burst");
        for (len = 1; len <= 31; len++)
            rd_chk(len, 32'h0001_0000, len, 3'd2, INCR, $sformatf("T3 INCR len %0d", len));
        rd_chk(7'h11, 32'h0001_0040, 255, 3'd2, INCR, "T3 INCR len 255");
        bp = 1;
        for (i = 0; i < 6; i++) rd_chk(7'h12, 32'h0001_0000 + 8 * i, 7, 3'd2, INCR, "T3 backpressure len 7");
        bp = 0;
        rd_chk(7'h13, 32'h0001_0000, 3, 3'd1, INCR, "T3 ARSIZE=1 len 3");
        rd_chk(7'h14, 32'h0001_0004, 5, 3'd0, INCR, "T3 ARSIZE=0 len 5");
        rd_chk(7'h15, 32'h0001_0008, 3, 3'd2, FIXED, "T3 FIXED (xu ly nhu INCR)");
        bp = 1;
        for (i = 0; i < 300; i++) begin
            reg [31:0] ad;
            ad = ({$urandom} & 32'hFFFF_FFFC);
            if (i % 2) ad[14:7] = 0;               // nua so lan roi vao vung co anh
            rd_chk($urandom, ad, $urandom % 9, 3'd2, INCR, $sformatf("T3 ngau nhien #%0d", i));
        end
        bp = 0;

        // ---------------- T4 ghi ------------------------------------------------
        $display("--- T4 kenh ghi");
        axi_wr(7'h01, 32'h0001_0000, 0, 1, r, b);
        check(r === 2'b10 && b === 7'h01, $sformatf("T4 ghi single: BRESP %b BID %h", r, b));
        bp = 1;
        axi_wr(7'h7E, 32'h0001_0010, 3, 4, r, b);
        check(r === 2'b10 && b === 7'h7E, $sformatf("T4 ghi burst + gap: BRESP %b BID %h", r, b));
        for (i = 0; i < 6; i++) begin
            axi_wr($urandom, $urandom, 0, 1 + $urandom % 4, r, b);
            check(r === 2'b10, "T4 ghi ngau nhien SLVERR");
        end
        bp = 0;
        rd_chk(7'h01, 32'h0001_0000, 7, 3'd2, INCR, "T4 ROM khong doi sau ghi");
        fork
            axi_wr(7'h33, 32'h0001_0000, 1, 2, r, b);
            rd_chk(7'h44, 32'h0001_0000, 15, 3'd2, INCR, "T4 doc song song voi ghi");
        join
        check(r === 2'b10 && b === 7'h33, "T4 ghi song song voi doc");

        // ---------------- T5 FSM trang thai 3 ----------------------------------
        $display("--- T5 trang thai khong hop le");
        fst = 2'd3;
        @(negedge clk); force dut.w_state = fst; force dut.r_state = fst;
        @(negedge clk); release dut.w_state; release dut.r_state;
        @(posedge clk); #1;
        check(dut.w_state === 2'd0 && dut.r_state === 2'd0, "T5 state 3 -> IDLE");
        axi_wr(7'h05, 32'h0001_0000, 0, 1, r, b);
        check(r === 2'b10, "T5 ghi sau phuc hoi");
        rd_chk(7'h06, 32'h0001_0000, 3, 3'd2, INCR, "T5 doc sau phuc hoi");

        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        $display("RESULT: %s", n_fail == 0 ? "PASS" : "FAIL");
        $finish;
    end

    initial begin
        #10_000_000;
        $display("[TB][FAIL] het gio");
        $display("RESULT: FAIL");
        $finish;
    end
endmodule
