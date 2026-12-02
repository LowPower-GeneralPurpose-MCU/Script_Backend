`timescale 1ns / 1ps
// =============================================================================
// tb_apb_path.sv - test chuc nang block-level cho duong AXI -> APB cua SoC:
//     bus/axi_to_apb_bridge.v          (AXI4 slave -> APB4 master, ID 7 bit)
//     bus/apb_interconnect/apb_interconnect.v  (15 slave, tham so mac dinh =
//                                       cau hinh top_soc)
//     ./run_block_sim.sh apb_path          (COV=1 de lay code coverage)
//
// 15 slave mo hinh, 16 tu moi slave (paddr[5:2]); paddr[11:8] = E -> PSLVERR:
//   slave chan  : kieu SoC - pready <= psel & penable, GHI O MOI CANH thay
//                 psel & penable (nen neu interconnect khong che penable se ghi 2 lan)
//   slave le    : chen 0..3 chu ky cho, ghi khi bao pready
//   S10 (ASCON) : pready = 1 to hop (PREADY_REG[10] = 0)
//
//   T1  reset            T2  ghi/doc don nhip tung slave, giai ma, pstrb/pprot
//   T3  burst INCR len 1..7, size 0/1/2
//   T4  PSLVERR + default slave (0x4001_0000, 0x5000_0000) -> SLVERR, bresp tich luy
//   T5  AW/W + AR dong thoi, bready/rready tre
//   T6  200 giao dich ngau nhien, scoreboard
//   T7  so lan slave ghi = so nhip AXI ghi (khong ghi doi)
// =============================================================================
module ap_slave #(
    parameter IDX  = 0,
    parameter MODE = 0      // 0 kieu SoC, 1 wait state, 2 pready to hop
)(
    input  wire        clk,
    input  wire [31:0] paddr,
    input  wire        psel,
    input  wire        penable,
    input  wire        pwrite,
    input  wire [31:0] pwdata,
    input  wire [3:0]  pstrb,
    input  wire [2:0]  pprot,
    output wire        pready,
    output wire [31:0] prdata,
    output wire        pslverr
);
    reg [31:0] mem [0:15];
    reg        rdy_q = 0, err_q = 0;
    reg [31:0] rd_q = 0;
    integer    nwr = 0, wcnt = 0;
    reg [3:0]  last_strb = 0;
    reg [2:0]  last_prot = 0;
    reg [31:0] last_addr = 0;
    wire       err_a = (paddr[11:8] == 4'hE);
    initial for (int i = 0; i < 16; i++) mem[i] = 32'h0;

    task automatic do_op();
        if (pwrite && !err_a) begin
            mem[paddr[5:2]] = pwdata;
            nwr++;
        end
        last_strb = pstrb; last_prot = pprot; last_addr = paddr;
    endtask

    generate
        if (MODE == 2) begin : g_comb
            assign pready  = 1'b1;
            assign prdata  = err_a ? 32'hDEAD_0000 : mem[paddr[5:2]];
            assign pslverr = psel & err_a;
            always @(posedge clk) if (psel && penable) do_op();
        end else begin : g_reg
            assign pready  = rdy_q;
            assign prdata  = rd_q;
            assign pslverr = err_q;
            always @(posedge clk) begin
                if (MODE == 0) begin
                    rdy_q <= psel && penable;
                    if (psel && penable) begin
                        rd_q  <= mem[paddr[5:2]];
                        err_q <= err_a;
                        do_op();
                    end
                end else begin
                    if (rdy_q) rdy_q <= 1'b0;
                    else if (psel && penable) begin
                        if (wcnt == 0) begin
                            rdy_q <= 1'b1;
                            rd_q  <= mem[paddr[5:2]];
                            err_q <= err_a;
                            do_op();
                            wcnt = $urandom_range(3);
                        end else wcnt--;
                    end
                end
            end
        end
    endgenerate
endmodule

// -----------------------------------------------------------------------------
`define SPORT(n) .s``n``_paddr(sa[n]), .s``n``_psel(ss[n]), .s``n``_penable(se[n]), .s``n``_pwrite(sw[n]), .s``n``_pwdata(sd[n]), .s``n``_pready(sr[n]), .s``n``_prdata(sq[n]), .s``n``_pslverr(sx[n])
`define SSTRB(n) .s``n``_pstrb(sb[n])
`define SPROT(n) .s``n``_pprot(sp[n])

module tb_apb_path;
    localparam real T = 10.0;
    localparam IDW = 7;
    reg clk = 0, rst_n = 0;
    always #(T / 2) clk = ~clk;

    integer n_pass = 0, n_fail = 0;
    task automatic check(input bit ok, input string what);
        if (ok) n_pass++;
        else begin
            n_fail++;
            $display("[TB][FAIL] t=%0t %s", $time, what);
        end
    endtask

    // ---- AXI phia master -------------------------------------------------------
    reg  [IDW-1:0] awid = 0, arid = 0;
    reg  [31:0]    awaddr = 0, araddr = 0, wdata = 0;
    reg  [7:0]     awlen = 0, arlen = 0;
    reg  [2:0]     awsize = 2, arsize = 2, awprot = 0, arprot = 0;
    reg  [1:0]     awburst = 1, arburst = 1;
    reg  [3:0]     wstrb = 4'hF;
    reg            awvalid = 0, wvalid = 0, wlast = 0, bready = 0, arvalid = 0, rready = 0;
    wire           awready, wready, bvalid, arready, rvalid, rlast;
    wire [IDW-1:0] bid, rid;
    wire [1:0]     bresp, rresp;
    wire [31:0]    rdata;
    // ---- APB bridge -> interconnect ---------------------------------------------
    wire [31:0] m_paddr, m_pwdata, m_prdata;
    wire [2:0]  m_pprot;
    wire [3:0]  m_pstrb;
    wire        m_psel, m_penable, m_pwrite, m_pready, m_pslverr;
    // ---- interconnect -> slave -----------------------------------------------
    wire [31:0] sa [0:14];
    wire [31:0] sd [0:14];
    wire [31:0] sq [0:14];
    wire [3:0]  sb [0:14];
    wire [2:0]  sp [0:14];
    wire        ss [0:14];
    wire        se [0:14];
    wire        sw [0:14];
    wire        sr [0:14];
    wire        sx [0:14];

    axi_to_apb_bridge #(.ID_WIDTH(IDW)) u_bridge (
        .clk(clk), .rst_n(rst_n),
        .s_axi_awid(awid), .s_axi_awaddr(awaddr), .s_axi_awlen(awlen), .s_axi_awsize(awsize),
        .s_axi_awburst(awburst), .s_axi_awprot(awprot), .s_axi_awvalid(awvalid), .s_axi_awready(awready),
        .s_axi_wdata(wdata), .s_axi_wstrb(wstrb), .s_axi_wlast(wlast), .s_axi_wvalid(wvalid), .s_axi_wready(wready),
        .s_axi_bid(bid), .s_axi_bresp(bresp), .s_axi_bvalid(bvalid), .s_axi_bready(bready),
        .s_axi_arid(arid), .s_axi_araddr(araddr), .s_axi_arlen(arlen), .s_axi_arsize(arsize),
        .s_axi_arburst(arburst), .s_axi_arprot(arprot), .s_axi_arvalid(arvalid), .s_axi_arready(arready),
        .s_axi_rid(rid), .s_axi_rdata(rdata), .s_axi_rresp(rresp), .s_axi_rlast(rlast),
        .s_axi_rvalid(rvalid), .s_axi_rready(rready),
        .m_apb_paddr(m_paddr), .m_apb_pprot(m_pprot), .m_apb_psel(m_psel), .m_apb_penable(m_penable),
        .m_apb_pwrite(m_pwrite), .m_apb_pwdata(m_pwdata), .m_apb_pstrb(m_pstrb),
        .m_apb_pready(m_pready), .m_apb_prdata(m_prdata), .m_apb_pslverr(m_pslverr));

    apb_interconnect u_ic (
        .clk(clk), .rst_n(rst_n),
        .m_paddr(m_paddr), .m_psel(m_psel), .m_penable(m_penable), .m_pwrite(m_pwrite),
        .m_pwdata(m_pwdata), .m_pstrb(m_pstrb), .m_pprot(m_pprot),
        .m_pready(m_pready), .m_prdata(m_prdata), .m_pslverr(m_pslverr),
        `SPORT(0),  `SSTRB(0),  `SPROT(0),
        `SPORT(1),  `SSTRB(1),  `SPROT(1),
        `SPORT(2),  `SSTRB(2),  `SPROT(2),
        `SPORT(3),  `SSTRB(3),  `SPROT(3),
        `SPORT(4),  `SSTRB(4),  `SPROT(4),
        `SPORT(5),  `SSTRB(5),  `SPROT(5),
        `SPORT(6),  `SSTRB(6),  `SPROT(6),
        `SPORT(7),  `SSTRB(7),  `SPROT(7),
        `SPORT(8),  `SSTRB(8),
        `SPORT(9),
        `SPORT(10),
        `SPORT(11), `SSTRB(11),
        `SPORT(12), `SSTRB(12),
        `SPORT(13), `SSTRB(13),
        `SPORT(14), `SSTRB(14));

    // cong khong co tren interconnect: buoc hang so cho slave mo hinh
    genvar g;
    generate
        for (g = 8; g < 15; g++) begin : g_noprot
            assign sp[g] = 3'b000;
        end
        assign sb[9] = 4'hF;
        assign sb[10] = 4'hF;
        for (g = 0; g < 15; g++) begin : g_slv
            ap_slave #(.IDX(g), .MODE(g == 10 ? 2 : (g % 2))) u_s (
                .clk(clk), .paddr(sa[g]), .psel(ss[g]), .penable(se[g]), .pwrite(sw[g]),
                .pwdata(sd[g]), .pstrb(sb[g]), .pprot(sp[g]),
                .pready(sr[g]), .prdata(sq[g]), .pslverr(sx[g]));
        end
    endgenerate

    // ---- Ban do dia chi (giong apb_interconnect / top_soc) ----------------------
    function automatic integer slv_of(input [31:0] a);
        if ((a & 32'hFFFF_F000) == 32'h4000_0000) return 0;
        if ((a & 32'hFFFF_F000) == 32'h4000_1000) return 1;
        if ((a & 32'hFFFF_F000) == 32'h4000_2000) return 2;
        if ((a & 32'hFFFF_F000) == 32'h4000_3000) return 3;
        if ((a & 32'hFFFF_F000) == 32'h4000_4000) return 4;
        if ((a & 32'hFFFF_F000) == 32'h4000_5000) return 5;
        if ((a & 32'hFFFF_F000) == 32'h4000_6000) return 6;
        if ((a & 32'hFFFF_F000) == 32'h4000_7000) return 7;
        if ((a & 32'hFC00_0000) == 32'h4400_0000) return 8;
        if ((a & 32'hFFFF_C000) == 32'h4000_8000) return 9;
        if ((a & 32'hFFFF_F000) == 32'h4000_C000) return 10;
        if ((a & 32'hFFFF_F000) == 32'h4000_D000) return 11;
        if ((a & 32'hFFFF_F000) == 32'h4000_E000) return 12;
        if ((a & 32'hFFFF_F000) == 32'h4000_F000) return 13;
        if ((a & 32'hFFFF_F000) == 32'h4002_0000) return 14;
        return -1;
    endfunction
    reg [31:0] BASE [0:14];
    initial begin
        BASE[0]  = 32'h4000_0000; BASE[1]  = 32'h4000_1000; BASE[2]  = 32'h4000_2000;
        BASE[3]  = 32'h4000_3000; BASE[4]  = 32'h4000_4000; BASE[5]  = 32'h4000_5000;
        BASE[6]  = 32'h4000_6000; BASE[7]  = 32'h4000_7000; BASE[8]  = 32'h4400_0000;
        BASE[9]  = 32'h4000_8000; BASE[10] = 32'h4000_C000; BASE[11] = 32'h4000_D000;
        BASE[12] = 32'h4000_E000; BASE[13] = 32'h4000_F000; BASE[14] = 32'h4002_0000;
    end

    // mo hinh: gia tri tung tu, so lan ghi mong doi moi slave
    reg [31:0] ref_mem [0:14][0:15];
    integer    exp_wr  [0:14];
    initial for (int s = 0; s < 15; s++) begin
        exp_wr[s] = 0;
        for (int i = 0; i < 16; i++) ref_mem[s][i] = 0;
    end
    function automatic bit is_err(input [31:0] a);
        return slv_of(a) < 0 || a[11:8] == 4'hE;
    endfunction

    // ---- Kiem tra giao thuc ----------------------------------------------------
    reg        m_psel_q = 0;
    reg [31:0] m_addr_q;
    always @(posedge clk) if (rst_n) begin
        integer nsel;
        if (m_penable && !m_psel) check(0, "APB: penable khi psel=0");
        if (m_psel && !m_psel_q && m_penable) check(0, "APB: penable o pha setup");
        if (m_psel && m_psel_q && m_paddr !== m_addr_q) check(0, "APB: paddr doi giua giao dich");
        m_psel_q <= m_psel && !(m_penable && m_pready);
        m_addr_q <= m_paddr;
        nsel = 0;
        for (int s = 0; s < 15; s++) nsel += ss[s];
        if (nsel > 1) check(0, "nhieu psel slave cung luc");
        if (m_psel && slv_of(m_paddr) >= 0 && !ss[slv_of(m_paddr)]) check(0, $sformatf("psel slave %0d khong len cho %h", slv_of(m_paddr), m_paddr));
        if (m_psel && slv_of(m_paddr) < 0 && nsel != 0) check(0, $sformatf("dia chi trong %h van psel slave", m_paddr));
    end
    // AXI: bvalid / rvalid va payload on dinh khi !ready
    reg bv_q = 0, br_q = 0, rv_q = 0, rr_q = 0;
    reg [IDW+1:0] b_q; reg [IDW+34:0] r_q;
    always @(posedge clk) if (rst_n) begin
        if (bv_q && !br_q && !(bvalid && {bid, bresp} == b_q)) check(0, "AXI B doi khi !bready");
        if (rv_q && !rr_q && !(rvalid && {rid, rdata, rresp, rlast} == r_q)) check(0, "AXI R doi khi !rready");
        bv_q <= bvalid; br_q <= bready; b_q <= {bid, bresp};
        rv_q <= rvalid; rr_q <= rready; r_q <= {rid, rdata, rresp, rlast};
    end

    // ---- AXI master tasks ------------------------------------------------------
    integer bp_max = 0;     // tre ngau nhien toi da cho bready / rready

    task automatic axi_wr(input [IDW-1:0] id, input [31:0] addr, input [7:0] len, input [2:0] size,
                          input reg [31:0] d [], input [3:0] strb, input [2:0] prot);
        reg [1:0] exp_resp;
        exp_resp = 2'b00;
        fork
            begin
                @(posedge clk); #1;
                awid = id; awaddr = addr; awlen = len; awsize = size; awprot = prot; awvalid = 1;
                awburst = $urandom_range(1);  // bridge bo qua awburst
                do @(posedge clk); while (!awready);
                #1 awvalid = 0; awaddr = ~addr;
            end
            begin
                for (int k = 0; k <= len; k++) begin
                    @(posedge clk); #1;
                    wdata = d[k]; wstrb = strb; wlast = (k == len); wvalid = 1;
                    do @(posedge clk); while (!wready);
                    #1 wvalid = 0; wlast = 0;
                end
            end
        join
        for (int k = 0; k <= len; k++) begin
            reg [31:0] a;
            a = addr + k * (1 << size);
            if (is_err(a)) exp_resp = 2'b10;
            else begin
                ref_mem[slv_of(a)][a[5:2]] = d[k];
                exp_wr[slv_of(a)]++;
            end
        end
        repeat ($urandom_range(bp_max)) @(posedge clk);
        #1 bready = 1;
        do @(posedge clk); while (!bvalid);
        check(bid == id && bresp == exp_resp, $sformatf("B id=%h resp=%b (can %h %b) addr %h len %0d", bid, bresp, id, exp_resp, addr, len));
        #1 bready = 0;
    endtask

    task automatic axi_rd(input [IDW-1:0] id, input [31:0] addr, input [7:0] len, input [2:0] size,
                          input [2:0] prot);
        @(posedge clk); #1;
        arid = id; araddr = addr; arlen = len; arsize = size; arprot = prot; arvalid = 1;
        arburst = $urandom_range(1);
        do @(posedge clk); while (!arready);
        #1 arvalid = 0; araddr = ~addr;
        for (int k = 0; k <= len; k++) begin
            reg [31:0] a, ed;
            reg [1:0]  er;
            bit        dc;
            a  = addr + k * (1 << size);
            er = is_err(a) ? 2'b10 : 2'b00;
            dc = 0;
            if (slv_of(a) < 0)                              ed = 32'h0;
            else if (slv_of(a) == 10 && a[11:8] == 4'hE)    ed = 32'hDEAD_0000;
            else if (a[11:8] == 4'hE)                       dc = 1;   // slave loi: du lieu tuy y
            else                                            ed = ref_mem[slv_of(a)][a[5:2]];
            repeat ($urandom_range(bp_max)) @(posedge clk);
            #1 rready = 1;
            do @(posedge clk); while (!rvalid);
            check(rid == id && rresp == er && rlast == (k == len) && (dc || rdata == ed),
                  $sformatf("R beat %0d addr %h: id=%h data=%h resp=%b last=%b (can %h %h %b)", k, a, rid, rdata, rresp, rlast, id, ed, er));
            #1 rready = 0;
        end
    endtask

    // kiem tra slave dich nhan dung pstrb / pprot / addr o lan truy cap cuoi
    task automatic chk_side(input integer s, input [31:0] a, input [3:0] strb, input [2:0] prot);
        case (s)
            0:  check(g_slv[0].u_s.last_addr == a && g_slv[0].u_s.last_strb == strb && g_slv[0].u_s.last_prot == prot, "S0 addr/strb/prot");
            1:  check(g_slv[1].u_s.last_addr == a && g_slv[1].u_s.last_strb == strb && g_slv[1].u_s.last_prot == prot, "S1 addr/strb/prot");
            2:  check(g_slv[2].u_s.last_addr == a && g_slv[2].u_s.last_strb == strb && g_slv[2].u_s.last_prot == prot, "S2 addr/strb/prot");
            3:  check(g_slv[3].u_s.last_addr == a && g_slv[3].u_s.last_strb == strb && g_slv[3].u_s.last_prot == prot, "S3 addr/strb/prot");
            4:  check(g_slv[4].u_s.last_addr == a && g_slv[4].u_s.last_strb == strb && g_slv[4].u_s.last_prot == prot, "S4 addr/strb/prot");
            5:  check(g_slv[5].u_s.last_addr == a && g_slv[5].u_s.last_strb == strb && g_slv[5].u_s.last_prot == prot, "S5 addr/strb/prot");
            6:  check(g_slv[6].u_s.last_addr == a && g_slv[6].u_s.last_strb == strb && g_slv[6].u_s.last_prot == prot, "S6 addr/strb/prot");
            7:  check(g_slv[7].u_s.last_addr == a && g_slv[7].u_s.last_strb == strb && g_slv[7].u_s.last_prot == prot, "S7 addr/strb/prot");
            8:  check(g_slv[8].u_s.last_addr == a && g_slv[8].u_s.last_strb == strb, "S8 addr/strb");
            9:  check(g_slv[9].u_s.last_addr == a, "S9 addr");
            10: check(g_slv[10].u_s.last_addr == a, "S10 addr");
            11: check(g_slv[11].u_s.last_addr == a && g_slv[11].u_s.last_strb == strb, "S11 addr/strb");
            12: check(g_slv[12].u_s.last_addr == a && g_slv[12].u_s.last_strb == strb, "S12 addr/strb");
            13: check(g_slv[13].u_s.last_addr == a && g_slv[13].u_s.last_strb == strb, "S13 addr/strb");
            14: check(g_slv[14].u_s.last_addr == a && g_slv[14].u_s.last_strb == strb, "S14 addr/strb");
        endcase
    endtask

    function automatic integer nwr_of(input integer s);
        case (s)
            0: return g_slv[0].u_s.nwr;   1: return g_slv[1].u_s.nwr;   2: return g_slv[2].u_s.nwr;
            3: return g_slv[3].u_s.nwr;   4: return g_slv[4].u_s.nwr;   5: return g_slv[5].u_s.nwr;
            6: return g_slv[6].u_s.nwr;   7: return g_slv[7].u_s.nwr;   8: return g_slv[8].u_s.nwr;
            9: return g_slv[9].u_s.nwr;   10: return g_slv[10].u_s.nwr; 11: return g_slv[11].u_s.nwr;
            12: return g_slv[12].u_s.nwr; 13: return g_slv[13].u_s.nwr; default: return g_slv[14].u_s.nwr;
        endcase
    endfunction

    // ---- Chuoi test ------------------------------------------------------------
    initial begin
        reg [31:0] d [];
        reg [31:0] a;
        integer s, i, ln;

        // T1 reset
        #(3 * T) rst_n = 1;
        @(negedge clk);
        check(!bvalid && !rvalid && !m_psel && !m_penable, "reset: bvalid/rvalid/psel = 0");
        @(negedge clk);
        check(awready && arready && !wready, "sau reset: awready = arready = 1, wready = 0");

        // T2 don nhip tung slave
        d = new[1];
        for (s = 0; s < 15; s++) begin
            a = BASE[s] + 4 * s;
            if (s == 8) a = 32'h47FF_F03C;          // dau cuoi cua so 64 MB cua CLIC
            if (s == 9) a = 32'h4000_BF3C;          // dau cuoi cua so 16 KB cua DMA
            d[0] = (s == 0) ? 32'hFFFF_FFFF : (s == 1) ? 32'h0 : $urandom;
            axi_wr(s, a, 0, 2, d, 4'hF ^ s[3:0], s[2:0]);
            chk_side(s, a, 4'hF ^ s[3:0], s[2:0]);
            axi_rd(7'h7F - s, a, 0, 2, 3'h7 - s[2:0]);
        end

        // T3 burst
        bp_max = 2;
        for (ln = 1; ln <= 7; ln++) begin
            s = $urandom_range(14);
            d = new[ln + 1];
            foreach (d[k]) d[k] = $urandom;
            a = BASE[s] + 32'h10;
            axi_wr($urandom, a, ln, 2, d, $urandom, $urandom);
            axi_rd($urandom, a, ln, 2, $urandom);
        end
        // size 1 (2 byte / nhip): addr tang 2
        d = new[4]; foreach (d[k]) d[k] = $urandom;
        axi_wr(7'h15, BASE[3] + 32'h20, 3, 1, d, 4'h3, 0);
        axi_rd(7'h16, BASE[3] + 32'h20, 3, 1, 0);
        // size 0 (1 byte / nhip)
        d = new[3]; foreach (d[k]) d[k] = $urandom;
        axi_wr(7'h17, BASE[5] + 32'h31, 2, 0, d, 4'h2, 0);
        axi_rd(7'h18, BASE[5] + 32'h31, 2, 0, 0);

        // T4 loi: slave bao loi, default slave, burst co nhip loi
        d = new[1]; d[0] = 32'h1234_5678;
        axi_wr(1, 32'h4000_1E00, 0, 2, d, 4'hF, 0);
        axi_rd(2, 32'h4000_1E04, 0, 2, 0);
        axi_wr(3, 32'h4001_0000, 0, 2, d, 4'hF, 0);
        axi_rd(4, 32'h4001_0000, 0, 2, 0);
        axi_rd(5, 32'h5000_0000, 0, 2, 0);
        axi_rd(6, 32'h4000_CE00, 0, 2, 0);          // S10 to hop bao loi
        d = new[4]; foreach (d[k]) d[k] = $urandom;
        axi_wr(7, 32'h4000_2DF8, 3, 2, d, 4'hF, 0); // 2 nhip dung + 2 nhip vao vung loi 0xE00
        axi_rd(8, 32'h4000_2DF8, 3, 2, 0);

        // T5 AW/W va AR dong thoi, backpressure
        bp_max = 5;
        for (i = 0; i < 20; i++) begin
            reg [31:0] aw_a, ar_a;
            s = $urandom_range(14);
            aw_a = BASE[s] + {$urandom_range(14), 2'b00};
            ar_a = BASE[(s + 1) % 15] + {$urandom_range(15), 2'b00};
            d = new[2]; foreach (d[k]) d[k] = $urandom;
            fork
                axi_wr($urandom, aw_a, $urandom_range(1), 2, d, $urandom, $urandom);
                begin
                    if (i % 2) @(posedge clk);
                    axi_rd($urandom, ar_a, 0, 2, $urandom);
                end
            join
        end

        // T6 ngau nhien
        bp_max = 3;
        for (i = 0; i < 200; i++) begin
            integer lnr;
            s = $urandom_range(15);
            if (s == 15) begin
                a = $urandom_range(1) ? (32'h4001_0000 + $urandom_range(255) * 4) : $urandom;
                if (slv_of(a) >= 0) a = 32'h4001_0000;
            end else begin
                a = BASE[s] + $urandom_range(15) * 4;
                if ($urandom_range(9) == 0) a[11:8] = 4'hE;
            end
            lnr = (a[5:2] <= 12) ? $urandom_range(3) : 0;
            d = new[lnr + 1]; foreach (d[k]) d[k] = $urandom;
            if ($urandom_range(1)) axi_wr($urandom, a, lnr, 2, d, $urandom, $urandom);
            else                   axi_rd($urandom, a, lnr, 2, $urandom);
        end

        // T8 burst dai len = 255 (lat moi bit awlen / beat_cnt)
        bp_max = 0;
        d = new[256]; foreach (d[k]) d[k] = $urandom;
        axi_wr(7'h55, BASE[4], 255, 2, d, 4'hF, 3'h5);
        axi_rd(7'h2A, BASE[4], 255, 2, 3'h2);

        // T9 ghi thu hai xong truoc khi master nhan B cua ghi thu nhat:
        // W_RESP phai cho bvalid cu ha roi moi dat B moi
        begin
            reg [6:0] id1, id2;
            id1 = 7'h31; id2 = 7'h4E;
            for (int w = 0; w < 2; w++) begin
                @(posedge clk); #1;
                awid = w ? id2 : id1; awaddr = BASE[6] + 4 * w; awlen = 0; awsize = 2; awvalid = 1;
                do @(posedge clk); while (!awready);
                #1 awvalid = 0;
                wdata = 32'hC0DE_0000 + w; wstrb = 4'hF; wlast = 1; wvalid = 1;
                do @(posedge clk); while (!wready);
                #1 wvalid = 0; wlast = 0;
                ref_mem[6][w] = 32'hC0DE_0000 + w; exp_wr[6]++;
            end
            repeat (20) @(posedge clk);
            check(bvalid && bid == id1 && u_bridge.w_state == 3, "T9: B dau con cho, FSM ghi dung o W_RESP");
            #1 bready = 1;
            do @(posedge clk); while (!bvalid);
            check(bid == id1 && bresp == 0, "T9: B thu nhat");
            @(posedge clk);
            while (!bvalid) @(posedge clk);
            check(bid == id2 && bresp == 0, "T9: B thu hai");
            #1 bready = 0;
            axi_rd(7'h01, BASE[6], 1, 2, 0);
        end

        // T7 so lan ghi moi slave
        repeat (5) @(posedge clk);
        for (s = 0; s < 15; s++)
            check(nwr_of(s) == exp_wr[s], $sformatf("slave %0d ghi %0d lan, can %0d", s, nwr_of(s), exp_wr[s]));

        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        $display("RESULT: %s", (n_fail == 0 && n_pass > 0) ? "PASS" : "FAIL");
        $finish;
    end

    initial begin
        #3_000_000;
        $display("[TB][FAIL] timeout");
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail + 1);
        $display("RESULT: FAIL");
        $finish;
    end
endmodule
