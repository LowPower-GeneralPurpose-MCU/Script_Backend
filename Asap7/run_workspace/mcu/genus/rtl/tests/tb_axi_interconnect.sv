`timescale 1ns / 1ps
// =============================================================================
// tb_axi_interconnect.sv - test chuc nang block-level cho bus/axi_interconnect
// (axi_interconnect + axi_dispatcher_channel + axi_slave_arbitration +
//  utils_axi_interconnect + fifo_sync).
//     ./run_block_sim.sh axi_interconnect      (COV=1 de lay code coverage)
//
// Cau hinh GIONG HET top_soc.v: 4 master, 7 slave, OUTSTANDING 4, ID 5 -> 7 bit,
// DSP_RDATA_DEPTH 2, MST_WEIGHT 5/4/3/1, ban do dia chi + do sau W FIFO cua SoC,
// AXI_SIDEBAND_EN = 0.
//
// Master hanh vi: hang doi AW/W/AR, VALID co khoang trong ngau nhien, BREADY/
// RREADY ngau nhien; scoreboard ky vong B va tung beat R THEO THU TU PHAT (thiet
// ke tra R/B dung thu tu AR/AW cua moi master).
// Slave hanh vi: bo nho (dung chung mot mang theo dia chi), AWREADY/WREADY/
// ARREADY ngau nhien, do tre B/R ngau nhien, tra loi theo thu tu nhan; kiem
// routing (dia chi thuoc cua so, s_AxID[6:5] = master), PROT = ID[2:0],
// sideband hang so, WLAST.  Trang loi: offset 0x1F00-0x1FFF cua vung master ->
// slave tra SLVERR va khong ghi.
// Vung dia chi: master m dung base_slave + m*0x2000 (8 KB, 2 trang 4 KB) - nen
// slave suy ra master tu addr[14:13].
//
// Dieu kien khong be tac (ghi chu dsp_read_channel): chi master 0 co nhieu
// giao dich toi nhieu slave cung luc; master 1..3 doi het outstanding moi doi dich.
//
//   T1  reset            T2  routing 4x7 + sideband   T3  burst len 0..15, narrow
//   T4  DECERR doc/ghi   T5  SLVERR                   T6  tach 4 KB doc/ghi
//   T7  stress ngau nhien 4 master                    T8  trong so arbiter
//   T9  outstanding doc  T10 B treo + ghi thu 5 (hop le / DECERR) + timeout
//   T11 skid_buffer type 0/2 (khong dung trong interconnect)
// =============================================================================
module tb_axi_interconnect;
    localparam NM = 4, NS = 7, IDW = 5, SIDW = 7;
    localparam [NS*32-1:0] SBASE = 224'h2002_0000_0200_0000_4000_0000_8000_0000_3000_0000_2000_0000_0001_0000;
    localparam [NS*32-1:0] SMASK = 224'hFFFE_0000_FFFF_0000_F800_0000_FC00_0000_FF00_0000_FFFE_0000_FFFF_8000;
    localparam [NS*32-1:0] SWDEP = 224'h0000_0008_0000_0002_0000_0002_0000_0008_0000_0002_0000_0008_0000_0002;

    reg clk = 0, rst_n = 0;
    always #5 clk = ~clk;

    integer n_pass = 0, n_fail = 0, n_proto = 0;
    task automatic check(input bit ok, input string what);
        if (ok) n_pass++;
        else begin
            n_fail++;
            if (n_fail < 60) $display("[TB][FAIL] t=%0t %s", $time, what);
        end
    endtask

    // ---------------------------------------------------------------- types
    typedef struct { logic [4:0] id; logic [31:0] addr; logic [7:0] len; logic [2:0] size; } ax_t;
    typedef struct { logic [31:0] d; logic [3:0] s; logic l; } wb_t;
    typedef struct { logic [4:0] id; logic [1:0] resp; } bx_t;
    typedef struct { logic [4:0] id; logic [31:0] d; logic [1:0] resp; logic l; } rx_t;
    typedef struct { logic [6:0] id; logic [31:0] addr; logic [7:0] len; logic [2:0] size; } sax_t;
    typedef struct { logic [6:0] id; logic [1:0] resp; } sb_t;

    // ---------------------------------------------------------- master side
    logic [4:0]  mAWID [NM];  logic [31:0] mAWADDR [NM]; logic [7:0] mAWLEN [NM]; logic [2:0] mAWSIZE [NM];
    logic [1:0]  mAWBURST [NM]; logic mAWLOCK [NM]; logic [3:0] mAWCACHE [NM]; logic [2:0] mAWPROT [NM];
    logic [3:0]  mAWQOS [NM], mAWREGION [NM]; logic mAWVALID [NM];
    logic [31:0] mWDATA [NM]; logic [3:0] mWSTRB [NM]; logic mWLAST [NM]; logic mWVALID [NM];
    logic        mBREADY [NM];
    logic [4:0]  mARID [NM];  logic [31:0] mARADDR [NM]; logic [7:0] mARLEN [NM]; logic [2:0] mARSIZE [NM];
    logic [1:0]  mARBURST [NM]; logic mARLOCK [NM]; logic [3:0] mARCACHE [NM]; logic [2:0] mARPROT [NM];
    logic [3:0]  mARQOS [NM], mARREGION [NM]; logic mARVALID [NM];
    logic        mRREADY [NM];

    wire [NM*5-1:0]  m_AWID_i, m_ARID_i;  wire [NM*32-1:0] m_AWADDR_i, m_ARADDR_i, m_WDATA_i;
    wire [NM*2-1:0]  m_AWBURST_i, m_ARBURST_i; wire [NM*8-1:0] m_AWLEN_i, m_ARLEN_i;
    wire [NM*3-1:0]  m_AWSIZE_i, m_ARSIZE_i, m_AWPROT_i, m_ARPROT_i;
    wire [NM-1:0]    m_AWLOCK_i, m_ARLOCK_i, m_AWVALID_i, m_ARVALID_i, m_WLAST_i, m_WVALID_i, m_BREADY_i, m_RREADY_i;
    wire [NM*4-1:0]  m_AWCACHE_i, m_ARCACHE_i, m_AWQOS_i, m_ARQOS_i, m_AWREGION_i, m_ARREGION_i, m_WSTRB_i;
    wire [NM-1:0]    m_AWREADY_o, m_WREADY_o, m_BVALID_o, m_ARREADY_o, m_RLAST_o, m_RVALID_o;
    wire [NM*5-1:0]  m_BID_o, m_RID_o; wire [NM*2-1:0] m_BRESP_o, m_RRESP_o; wire [NM*32-1:0] m_RDATA_o;

    // ----------------------------------------------------------- slave side
    logic sAWREADY [NS], sWREADY [NS], sARREADY [NS];
    logic [6:0] sBID [NS]; logic [1:0] sBRESP [NS]; logic sBVALID [NS];
    logic [6:0] sRID [NS]; logic [31:0] sRDATA [NS]; logic [1:0] sRRESP [NS]; logic sRLAST [NS], sRVALID [NS];

    wire [NS-1:0]    s_AWREADY_i, s_WREADY_i, s_BVALID_i, s_ARREADY_i, s_RLAST_i, s_RVALID_i;
    wire [NS*7-1:0]  s_BID_i, s_RID_i; wire [NS*2-1:0] s_BRESP_i, s_RRESP_i; wire [NS*32-1:0] s_RDATA_i;
    wire [NS*7-1:0]  s_AWID_o, s_ARID_o; wire [NS*32-1:0] s_AWADDR_o, s_ARADDR_o, s_WDATA_o;
    wire [NS*2-1:0]  s_AWBURST_o, s_ARBURST_o; wire [NS*8-1:0] s_AWLEN_o, s_ARLEN_o;
    wire [NS*3-1:0]  s_AWSIZE_o, s_ARSIZE_o, s_AWPROT_o, s_ARPROT_o;
    wire [NS-1:0]    s_AWLOCK_o, s_ARLOCK_o, s_AWVALID_o, s_ARVALID_o, s_WLAST_o, s_WVALID_o, s_BREADY_o, s_RREADY_o;
    wire [NS*4-1:0]  s_AWCACHE_o, s_ARCACHE_o, s_AWQOS_o, s_ARQOS_o, s_AWREGION_o, s_ARREGION_o, s_WSTRB_o;

    genvar gi, gj;
    generate
        for (gi = 0; gi < NM; gi = gi + 1) begin : G_MFLAT
            assign m_AWID_i[gi*5+:5] = mAWID[gi];       assign m_AWADDR_i[gi*32+:32] = mAWADDR[gi];
            assign m_AWLEN_i[gi*8+:8] = mAWLEN[gi];     assign m_AWSIZE_i[gi*3+:3] = mAWSIZE[gi];
            assign m_AWBURST_i[gi*2+:2] = mAWBURST[gi]; assign m_AWLOCK_i[gi] = mAWLOCK[gi];
            assign m_AWCACHE_i[gi*4+:4] = mAWCACHE[gi]; assign m_AWPROT_i[gi*3+:3] = mAWPROT[gi];
            assign m_AWQOS_i[gi*4+:4] = mAWQOS[gi];     assign m_AWREGION_i[gi*4+:4] = mAWREGION[gi];
            assign m_AWVALID_i[gi] = mAWVALID[gi];
            assign m_WDATA_i[gi*32+:32] = mWDATA[gi];   assign m_WSTRB_i[gi*4+:4] = mWSTRB[gi];
            assign m_WLAST_i[gi] = mWLAST[gi];          assign m_WVALID_i[gi] = mWVALID[gi];
            assign m_BREADY_i[gi] = mBREADY[gi];
            assign m_ARID_i[gi*5+:5] = mARID[gi];       assign m_ARADDR_i[gi*32+:32] = mARADDR[gi];
            assign m_ARLEN_i[gi*8+:8] = mARLEN[gi];     assign m_ARSIZE_i[gi*3+:3] = mARSIZE[gi];
            assign m_ARBURST_i[gi*2+:2] = mARBURST[gi]; assign m_ARLOCK_i[gi] = mARLOCK[gi];
            assign m_ARCACHE_i[gi*4+:4] = mARCACHE[gi]; assign m_ARPROT_i[gi*3+:3] = mARPROT[gi];
            assign m_ARQOS_i[gi*4+:4] = mARQOS[gi];     assign m_ARREGION_i[gi*4+:4] = mARREGION[gi];
            assign m_ARVALID_i[gi] = mARVALID[gi];
            assign m_RREADY_i[gi] = mRREADY[gi];
        end
        for (gj = 0; gj < NS; gj = gj + 1) begin : G_SFLAT
            assign s_AWREADY_i[gj] = sAWREADY[gj]; assign s_WREADY_i[gj] = sWREADY[gj]; assign s_ARREADY_i[gj] = sARREADY[gj];
            assign s_BID_i[gj*7+:7] = sBID[gj];    assign s_BRESP_i[gj*2+:2] = sBRESP[gj]; assign s_BVALID_i[gj] = sBVALID[gj];
            assign s_RID_i[gj*7+:7] = sRID[gj];    assign s_RDATA_i[gj*32+:32] = sRDATA[gj];
            assign s_RRESP_i[gj*2+:2] = sRRESP[gj]; assign s_RLAST_i[gj] = sRLAST[gj]; assign s_RVALID_i[gj] = sRVALID[gj];
        end
    endgenerate

    // --------------------------------------------------------------- DUT
    axi_interconnect #(
        .MST_AMT(NM), .SLV_AMT(NS), .OUTSTANDING_AMT(4),
        .TRANS_MST_ID_W(5), .TRANS_SLV_ID_W(7), .DSP_RDATA_DEPTH(2),
        .MST_WEIGHT(128'h00000005_00000004_00000003_00000001),
        .SLV_BASE_ADDR(SBASE), .SLV_ADDR_MASK(SMASK), .SLV_W_FIFO_DEPTH(SWDEP),
        .AXI_SIDEBAND_EN(0), .AXI_LOCK_CONST(1'b0), .AXI_CACHE_CONST(4'b0011),
        .AXI_QOS_CONST(4'b0000), .AXI_REGION_CONST(4'b0000)
    ) dut (
        .ACLK_i(clk), .ARESETn_i(rst_n),
        .m_AWID_i(m_AWID_i), .m_AWADDR_i(m_AWADDR_i), .m_AWBURST_i(m_AWBURST_i), .m_AWLEN_i(m_AWLEN_i),
        .m_AWSIZE_i(m_AWSIZE_i), .m_AWLOCK_i(m_AWLOCK_i), .m_AWCACHE_i(m_AWCACHE_i), .m_AWPROT_i(m_AWPROT_i),
        .m_AWQOS_i(m_AWQOS_i), .m_AWREGION_i(m_AWREGION_i), .m_AWVALID_i(m_AWVALID_i), .m_AWREADY_o(m_AWREADY_o),
        .m_WDATA_i(m_WDATA_i), .m_WSTRB_i(m_WSTRB_i), .m_WLAST_i(m_WLAST_i), .m_WVALID_i(m_WVALID_i), .m_WREADY_o(m_WREADY_o),
        .m_BID_o(m_BID_o), .m_BRESP_o(m_BRESP_o), .m_BVALID_o(m_BVALID_o), .m_BREADY_i(m_BREADY_i),
        .m_ARID_i(m_ARID_i), .m_ARADDR_i(m_ARADDR_i), .m_ARBURST_i(m_ARBURST_i), .m_ARLEN_i(m_ARLEN_i),
        .m_ARSIZE_i(m_ARSIZE_i), .m_ARLOCK_i(m_ARLOCK_i), .m_ARCACHE_i(m_ARCACHE_i), .m_ARPROT_i(m_ARPROT_i),
        .m_ARQOS_i(m_ARQOS_i), .m_ARREGION_i(m_ARREGION_i), .m_ARVALID_i(m_ARVALID_i), .m_ARREADY_o(m_ARREADY_o),
        .m_RID_o(m_RID_o), .m_RDATA_o(m_RDATA_o), .m_RRESP_o(m_RRESP_o), .m_RLAST_o(m_RLAST_o), .m_RVALID_o(m_RVALID_o), .m_RREADY_i(m_RREADY_i),
        .s_AWID_o(s_AWID_o), .s_AWADDR_o(s_AWADDR_o), .s_AWBURST_o(s_AWBURST_o), .s_AWLEN_o(s_AWLEN_o),
        .s_AWSIZE_o(s_AWSIZE_o), .s_AWLOCK_o(s_AWLOCK_o), .s_AWCACHE_o(s_AWCACHE_o), .s_AWPROT_o(s_AWPROT_o),
        .s_AWQOS_o(s_AWQOS_o), .s_AWREGION_o(s_AWREGION_o), .s_AWVALID_o(s_AWVALID_o), .s_AWREADY_i(s_AWREADY_i),
        .s_WDATA_o(s_WDATA_o), .s_WSTRB_o(s_WSTRB_o), .s_WLAST_o(s_WLAST_o), .s_WVALID_o(s_WVALID_o), .s_WREADY_i(s_WREADY_i),
        .s_BID_i(s_BID_i), .s_BRESP_i(s_BRESP_i), .s_BVALID_i(s_BVALID_i), .s_BREADY_o(s_BREADY_o),
        .s_ARID_o(s_ARID_o), .s_ARADDR_o(s_ARADDR_o), .s_ARBURST_o(s_ARBURST_o), .s_ARLEN_o(s_ARLEN_o),
        .s_ARSIZE_o(s_ARSIZE_o), .s_ARLOCK_o(s_ARLOCK_o), .s_ARCACHE_o(s_ARCACHE_o), .s_ARPROT_o(s_ARPROT_o),
        .s_ARQOS_o(s_ARQOS_o), .s_ARREGION_o(s_ARREGION_o), .s_ARVALID_o(s_ARVALID_o), .s_ARREADY_i(s_ARREADY_i),
        .s_RID_i(s_RID_i), .s_RDATA_i(s_RDATA_i), .s_RRESP_i(s_RRESP_i), .s_RLAST_i(s_RLAST_i), .s_RVALID_i(s_RVALID_i), .s_RREADY_o(s_RREADY_o)
    );

    // ------------------------------------------------------- memory models
    logic [31:0] mem_m  [bit [31:0]];   // noi dung that trong cac slave
    logic [31:0] shadow [bit [31:0]];   // ky vong cua tb

    function automatic [31:0] init_word(input [31:0] a);
        init_word = (a * 32'h9E37_79B1) ^ 32'hA5C3_0F1E;
    endfunction
    function automatic [31:0] mem_rd(input [31:0] w);
        mem_rd = mem_m.exists(w) ? mem_m[w] : init_word(w);
    endfunction
    function automatic [31:0] exp_rd(input [31:0] w);
        exp_rd = shadow.exists(w) ? shadow[w] : init_word(w);
    endfunction
    function automatic [31:0] merge(input [31:0] old, input [31:0] d, input [3:0] s);
        merge = old;
        for (int b = 0; b < 4; b++) if (s[b]) merge[b*8+:8] = d[b*8+:8];
    endfunction

    // Bang base/mask dang mang (XSim tinh sai part-select bien tren localparam trong function)
    wire [31:0] sb_tab [NS];
    wire [31:0] sm_tab [NS];
    generate
        for (gj = 0; gj < NS; gj = gj + 1) begin : G_TAB
            assign sb_tab[gj] = SBASE[gj*32+:32];
            assign sm_tab[gj] = SMASK[gj*32+:32];
        end
    endgenerate
    function automatic [31:0] sbase(input int si); sbase = sb_tab[si]; endfunction
    function automatic [31:0] smask(input int si); smask = sm_tab[si]; endfunction
    // Giai ma doc lap voi DUT: -1 = khong slave nao (DECERR)
    function automatic int tb_decode(input [31:0] a);
        int hit, n;
        hit = -1; n = 0;
        for (int si = 0; si < NS; si++) if ((a & sm_tab[si]) == sb_tab[si]) begin hit = si; n++; end
        tb_decode = (n == 1) ? hit : -1;
    endfunction
    function automatic bit is_errpage(input [31:0] a);
        is_errpage = (a[12:8] == 5'h1F);   // offset 0x1F00..0x1FFF trong vung 8 KB cua master
    endfunction
    function automatic [31:0] maddr(input int mi, input int si, input int off);
        maddr = sb_tab[si] + mi * 32'h2000 + off;
    endfunction

    // --------------------------------------------------- master queues/knobs
    ax_t aw_q [NM][$];  wb_t w_q [NM][$];  bx_t bexp_q [NM][$];
    ax_t ar_q [NM][$];  rx_t rexp_q [NM][$];
    int  m_vpct [NM];   // xac suat VALID moi chu ky
    int  m_bpct [NM], m_rpct [NM];
    bit  m_bhold [NM];
    int  m_aw_acc [NM], m_ar_acc [NM], m_b_cnt [NM], m_r_cnt [NM];

    // ---------------------------------------------------- slave queues/knobs
    sax_t s_aw_q [NS][$]; wb_t s_w_q [NS][$]; sb_t s_b_q [NS][$]; sax_t s_ar_q [NS][$];
    int  s_awpct [NS], s_wpct [NS], s_arpct [NS], s_bpct [NS], s_rpct [NS];
    int  s_aw_seen [NS], s_ar_seen [NS];
    bit  glog_en = 0; int glog [$];   // log master cua moi AR tai slave 1 (T8)

    // ============================================================ masters
    generate
        for (gi = 0; gi < NM; gi = gi + 1) begin : G_MST
            ax_t a, r; wb_t w; bx_t be; rx_t re;
            // ---- AW
            initial begin
                mAWVALID[gi] = 0; mAWID[gi] = 0; mAWADDR[gi] = 0; mAWLEN[gi] = 0; mAWSIZE[gi] = 0;
                mAWBURST[gi] = 0; mAWLOCK[gi] = 0; mAWCACHE[gi] = 0; mAWPROT[gi] = 0; mAWQOS[gi] = 0; mAWREGION[gi] = 0;
                @(posedge clk); #1;
                forever begin
                    if (aw_q[gi].size() > 0 && $urandom_range(0, 99) < m_vpct[gi]) begin
                        a = aw_q[gi].pop_front();
                        mAWID[gi] = a.id; mAWADDR[gi] = a.addr; mAWLEN[gi] = a.len; mAWSIZE[gi] = a.size;
                        mAWBURST[gi] = 2'b01; mAWPROT[gi] = a.id[2:0];
                        mAWLOCK[gi] = $urandom; mAWCACHE[gi] = $urandom; mAWQOS[gi] = $urandom; mAWREGION[gi] = $urandom;
                        mAWVALID[gi] = 1;
                        @(posedge clk);
                        while (!m_AWREADY_o[gi]) @(posedge clk);
                        m_aw_acc[gi]++;
                        #1 mAWVALID[gi] = 0; mAWADDR[gi] = $urandom; mAWID[gi] = $urandom; mAWLEN[gi] = $urandom;
                    end else begin
                        @(posedge clk); #1;
                    end
                end
            end
            // ---- W
            initial begin
                mWVALID[gi] = 0; mWDATA[gi] = 0; mWSTRB[gi] = 0; mWLAST[gi] = 0;
                @(posedge clk); #1;
                forever begin
                    if (w_q[gi].size() > 0 && $urandom_range(0, 99) < m_vpct[gi]) begin
                        w = w_q[gi].pop_front();
                        mWDATA[gi] = w.d; mWSTRB[gi] = w.s; mWLAST[gi] = w.l; mWVALID[gi] = 1;
                        @(posedge clk);
                        while (!m_WREADY_o[gi]) @(posedge clk);
                        #1 mWVALID[gi] = 0; mWDATA[gi] = $urandom; mWLAST[gi] = 0;
                    end else begin
                        @(posedge clk); #1;
                    end
                end
            end
            // ---- B
            initial begin
                mBREADY[gi] = 0;
                forever begin
                    @(posedge clk);
                    if (rst_n && m_BVALID_o[gi] && mBREADY[gi]) begin
                        m_b_cnt[gi]++;
                        if (bexp_q[gi].size() == 0)
                            check(0, $sformatf("M%0d B khong mong doi id=%h resp=%b", gi, m_BID_o[gi*5+:5], m_BRESP_o[gi*2+:2]));
                        else begin
                            be = bexp_q[gi].pop_front();
                            check(m_BID_o[gi*5+:5] == be.id && m_BRESP_o[gi*2+:2] == be.resp,
                                  $sformatf("M%0d B id=%h resp=%b (mong %h/%b)", gi, m_BID_o[gi*5+:5], m_BRESP_o[gi*2+:2], be.id, be.resp));
                        end
                    end
                    #1 mBREADY[gi] = m_bhold[gi] ? 1'b0 : ($urandom_range(0, 99) < m_bpct[gi]);
                end
            end
            // ---- AR
            initial begin
                mARVALID[gi] = 0; mARID[gi] = 0; mARADDR[gi] = 0; mARLEN[gi] = 0; mARSIZE[gi] = 0;
                mARBURST[gi] = 0; mARLOCK[gi] = 0; mARCACHE[gi] = 0; mARPROT[gi] = 0; mARQOS[gi] = 0; mARREGION[gi] = 0;
                @(posedge clk); #1;
                forever begin
                    if (ar_q[gi].size() > 0 && $urandom_range(0, 99) < m_vpct[gi]) begin
                        r = ar_q[gi].pop_front();
                        mARID[gi] = r.id; mARADDR[gi] = r.addr; mARLEN[gi] = r.len; mARSIZE[gi] = r.size;
                        mARBURST[gi] = 2'b01; mARPROT[gi] = r.id[2:0];
                        mARLOCK[gi] = $urandom; mARCACHE[gi] = $urandom; mARQOS[gi] = $urandom; mARREGION[gi] = $urandom;
                        mARVALID[gi] = 1;
                        @(posedge clk);
                        while (!m_ARREADY_o[gi]) @(posedge clk);
                        m_ar_acc[gi]++;
                        #1 mARVALID[gi] = 0; mARADDR[gi] = $urandom; mARID[gi] = $urandom; mARLEN[gi] = $urandom;
                    end else begin
                        @(posedge clk); #1;
                    end
                end
            end
            // ---- R
            initial begin
                mRREADY[gi] = 0;
                forever begin
                    @(posedge clk);
                    if (rst_n && m_RVALID_o[gi] && mRREADY[gi]) begin
                        m_r_cnt[gi]++;
                        if (rexp_q[gi].size() == 0)
                            check(0, $sformatf("M%0d R khong mong doi id=%h", gi, m_RID_o[gi*5+:5]));
                        else begin
                            re = rexp_q[gi].pop_front();
                            check(m_RID_o[gi*5+:5] == re.id && m_RDATA_o[gi*32+:32] == re.d &&
                                  m_RRESP_o[gi*2+:2] == re.resp && m_RLAST_o[gi] == re.l,
                                  $sformatf("M%0d R id=%h d=%h resp=%b last=%b (mong %h/%h/%b/%b)", gi,
                                            m_RID_o[gi*5+:5], m_RDATA_o[gi*32+:32], m_RRESP_o[gi*2+:2], m_RLAST_o[gi],
                                            re.id, re.d, re.resp, re.l));
                        end
                    end
                    #1 mRREADY[gi] = ($urandom_range(0, 99) < m_rpct[gi]);
                end
            end
        end
    endgenerate

    // ============================================================= slaves
    // Kiem tra chung cho AW/AR nhan tai slave j
    task automatic slv_ax_chk(input int j, input string ch, input [6:0] id, input [31:0] addr, input [1:0] burst,
                              input [2:0] prot, input lock, input [3:0] cache, input [3:0] qos, input [3:0] region);
        check((addr & smask(j)) == sbase(j), $sformatf("S%0d %s addr %h ngoai cua so", j, ch, addr));
        check(id[6:5] == addr[14:13], $sformatf("S%0d %s id %h khong khop master cua addr %h", j, ch, id, addr));
        check(prot == id[2:0] && burst == 2'b01, $sformatf("S%0d %s prot/burst %b/%b sai (id %h)", j, ch, prot, burst, id));
        check(lock == 1'b0 && cache == 4'b0011 && qos == 4'h0 && region == 4'h0,
              $sformatf("S%0d %s sideband lock/cache/qos/region = %b/%b/%h/%h", j, ch, lock, cache, qos, region));
    endtask

    generate
        for (gj = 0; gj < NS; gj = gj + 1) begin : G_SLV
            sax_t sa, sq, sw, sr; wb_t wb; sb_t sb;
            bit any_err;
            // ---- AW accept
            initial begin
                sAWREADY[gj] = 0;
                forever begin
                    @(posedge clk);
                    if (rst_n && s_AWVALID_o[gj] && sAWREADY[gj]) begin
                        sa.id = s_AWID_o[gj*7+:7]; sa.addr = s_AWADDR_o[gj*32+:32];
                        sa.len = s_AWLEN_o[gj*8+:8]; sa.size = s_AWSIZE_o[gj*3+:3];
                        s_aw_q[gj].push_back(sa); s_aw_seen[gj]++;
                        slv_ax_chk(gj, "AW", sa.id, sa.addr, s_AWBURST_o[gj*2+:2], s_AWPROT_o[gj*3+:3], s_AWLOCK_o[gj],
                                   s_AWCACHE_o[gj*4+:4], s_AWQOS_o[gj*4+:4], s_AWREGION_o[gj*4+:4]);
                    end
                    #1 sAWREADY[gj] = ($urandom_range(0, 99) < s_awpct[gj]);
                end
            end
            // ---- W accept
            initial begin
                sWREADY[gj] = 0;
                forever begin
                    @(posedge clk);
                    if (rst_n && s_WVALID_o[gj] && sWREADY[gj]) begin
                        wb.d = s_WDATA_o[gj*32+:32]; wb.s = s_WSTRB_o[gj*4+:4]; wb.l = s_WLAST_o[gj];
                        s_w_q[gj].push_back(wb);
                    end
                    #1 sWREADY[gj] = ($urandom_range(0, 99) < s_wpct[gj]);
                end
            end
            // ---- write engine: ghep AW voi beat W theo thu tu, ghi bo nho, xep B
            initial begin
                forever begin
                    @(posedge clk);
                    if (s_aw_q[gj].size() > 0) begin
                        sw = s_aw_q[gj].pop_front();
                        any_err = is_errpage(sw.addr);
                        for (int k = 0; k <= sw.len; k++) begin
                            while (s_w_q[gj].size() == 0) @(posedge clk);
                            wb = s_w_q[gj].pop_front();
                            check(wb.l == (k == sw.len), $sformatf("S%0d WLAST sai o beat %0d/%0d (id %h)", gj, k, sw.len, sw.id));
                            if (!any_err) begin
                                automatic bit [31:0] wa = (sw.addr + (k << sw.size)) & ~32'h3;
                                mem_m[wa] = merge(mem_rd(wa), wb.d, wb.s);
                            end
                        end
                        sb.id = sw.id; sb.resp = any_err ? 2'b10 : 2'b00;
                        s_b_q[gj].push_back(sb);
                    end
                end
            end
            // ---- B
            initial begin
                sBVALID[gj] = 0; sBID[gj] = 0; sBRESP[gj] = 0;
                @(posedge clk); #1;
                forever begin
                    if (s_b_q[gj].size() > 0 && $urandom_range(0, 99) < s_bpct[gj]) begin
                        sb = s_b_q[gj].pop_front();
                        sBID[gj] = sb.id; sBRESP[gj] = sb.resp; sBVALID[gj] = 1;
                        @(posedge clk);
                        while (!s_BREADY_o[gj]) @(posedge clk);
                        #1 sBVALID[gj] = 0; sBID[gj] = $urandom; sBRESP[gj] = $urandom;
                    end else begin
                        @(posedge clk); #1;
                    end
                end
            end
            // ---- AR accept
            initial begin
                sARREADY[gj] = 0;
                forever begin
                    @(posedge clk);
                    if (rst_n && s_ARVALID_o[gj] && sARREADY[gj]) begin
                        sq.id = s_ARID_o[gj*7+:7]; sq.addr = s_ARADDR_o[gj*32+:32];
                        sq.len = s_ARLEN_o[gj*8+:8]; sq.size = s_ARSIZE_o[gj*3+:3];
                        s_ar_q[gj].push_back(sq); s_ar_seen[gj]++;
                        if (glog_en && gj == 1) glog.push_back(sq.id[6:5]);
                        slv_ax_chk(gj, "AR", sq.id, sq.addr, s_ARBURST_o[gj*2+:2], s_ARPROT_o[gj*3+:3], s_ARLOCK_o[gj],
                                   s_ARCACHE_o[gj*4+:4], s_ARQOS_o[gj*4+:4], s_ARREGION_o[gj*4+:4]);
                    end
                    #1 sARREADY[gj] = ($urandom_range(0, 99) < s_arpct[gj]);
                end
            end
            // ---- R engine: tra tung burst theo thu tu AR
            initial begin
                sRVALID[gj] = 0; sRID[gj] = 0; sRDATA[gj] = 0; sRRESP[gj] = 0; sRLAST[gj] = 0;
                @(posedge clk); #1;
                forever begin
                    if (s_ar_q[gj].size() > 0) begin
                        sr = s_ar_q[gj].pop_front();
                        for (int k = 0; k <= sr.len; k++) begin
                            while ($urandom_range(0, 99) >= s_rpct[gj]) begin @(posedge clk); #1; end
                            sRID[gj] = sr.id; sRDATA[gj] = mem_rd((sr.addr + (k << sr.size)) & ~32'h3);
                            sRRESP[gj] = is_errpage(sr.addr) ? 2'b10 : 2'b00; sRLAST[gj] = (k == sr.len); sRVALID[gj] = 1;
                            @(posedge clk);
                            while (!s_RREADY_o[gj]) @(posedge clk);
                            #1 sRVALID[gj] = 0; sRLAST[gj] = 0; sRDATA[gj] = $urandom;
                        end
                    end else begin
                        @(posedge clk); #1;
                    end
                end
            end
        end
    endgenerate

    // ===================================================== protocol checks
    // VALID & !READY -> chu ky sau VALID van 1 va payload khong doi (cong DUT phat)
    `define STABLE_CHK(nm, vld, rdy, pay) \
        begin : nm \
            logic pv = 0, pr = 0; logic [$bits(pay)-1:0] pp; \
            always @(posedge clk) begin \
                if (!rst_n) pv <= 0; \
                else begin \
                    if (pv && !pr) begin \
                        if (!(vld) || (pay) !== pp) begin \
                            n_fail++; $display("[TB][FAIL] t=%0t %s: VALID/payload doi khi chua READY", $time, `"nm`"); \
                        end else n_proto++; \
                    end \
                    pv <= vld; pr <= rdy; pp <= pay; \
                end \
            end \
        end
    generate
        for (gi = 0; gi < NM; gi = gi + 1) begin : G_MCHK
            `STABLE_CHK(mB, m_BVALID_o[gi], mBREADY[gi], {m_BID_o[gi*5+:5], m_BRESP_o[gi*2+:2]})
            `STABLE_CHK(mR, m_RVALID_o[gi], mRREADY[gi], {m_RID_o[gi*5+:5], m_RDATA_o[gi*32+:32], m_RRESP_o[gi*2+:2], m_RLAST_o[gi]})
        end
        for (gj = 0; gj < NS; gj = gj + 1) begin : G_SCHK
            `STABLE_CHK(sAW, s_AWVALID_o[gj], sAWREADY[gj], {s_AWID_o[gj*7+:7], s_AWADDR_o[gj*32+:32], s_AWLEN_o[gj*8+:8], s_AWSIZE_o[gj*3+:3], s_AWBURST_o[gj*2+:2], s_AWPROT_o[gj*3+:3]})
            `STABLE_CHK(sW, s_WVALID_o[gj], sWREADY[gj], {s_WDATA_o[gj*32+:32], s_WSTRB_o[gj*4+:4], s_WLAST_o[gj]})
            `STABLE_CHK(sAR, s_ARVALID_o[gj], sARREADY[gj], {s_ARID_o[gj*7+:7], s_ARADDR_o[gj*32+:32], s_ARLEN_o[gj*8+:8], s_ARSIZE_o[gj*3+:3], s_ARBURST_o[gj*2+:2], s_ARPROT_o[gj*3+:3]})
        end
    endgenerate

    // ============================================== transaction generators
    int n_wr = 0, n_rd = 0;
    task automatic wr(input int m, input [4:0] id, input [31:0] addr, input int len, input int size = 2, input bit rstrb = 0);
        ax_t a; wb_t w; bx_t b; int tgt; bit errp; bit [31:0] ba, wa; logic [3:0] st;
        tgt = tb_decode(addr); errp = (tgt >= 0) && is_errpage(addr);
        a.id = id; a.addr = addr; a.len = len; a.size = size;
        aw_q[m].push_back(a);
        for (int k = 0; k <= len; k++) begin
            ba = addr + (k << size); wa = ba & ~32'h3;
            if (size == 2)      st = rstrb ? 4'($urandom) : 4'hF;
            else if (size == 1) st = 4'b0011 << {ba[1], 1'b0};
            else                st = 4'b0001 << ba[1:0];
            w.d = $urandom; w.s = st; w.l = (k == len);
            w_q[m].push_back(w);
            if (tgt >= 0 && !errp) shadow[wa] = merge(exp_rd(wa), w.d, st);
        end
        b.id = id; b.resp = (tgt < 0) ? 2'b11 : (errp ? 2'b10 : 2'b00);
        bexp_q[m].push_back(b);
        n_wr++;
    endtask

    task automatic rd(input int m, input [4:0] id, input [31:0] addr, input int len, input int size = 2);
        ax_t a; rx_t r; int tgt; bit errp; bit [31:0] wa;
        tgt = tb_decode(addr); errp = (tgt >= 0) && is_errpage(addr);
        a.id = id; a.addr = addr; a.len = len; a.size = size;
        ar_q[m].push_back(a);
        for (int k = 0; k <= len; k++) begin
            wa = (addr + (k << size)) & ~32'h3;
            r.id = id; r.d = (tgt < 0) ? 32'h0 : exp_rd(wa);
            r.resp = (tgt < 0) ? 2'b11 : (errp ? 2'b10 : 2'b00); r.l = (k == len);
            rexp_q[m].push_back(r);
        end
        n_rd++;
    endtask

    function automatic bit m_idle(input int m);
        m_idle = (bexp_q[m].size() == 0 && rexp_q[m].size() == 0 && aw_q[m].size() == 0 && ar_q[m].size() == 0 && w_q[m].size() == 0);
    endfunction
    // Cho master m xong het; qua han -> FAIL + xoa hang doi de test sau chay tiep
    task automatic wait_idle(input int m, input int lim = 20000, input string tag = "");
        int c = 0;
        while (!m_idle(m) && c < lim) begin @(posedge clk); c++; end
        if (!m_idle(m)) begin
            check(0, $sformatf("%s M%0d treo: con %0d B, %0d R beat, %0d AW, %0d W, %0d AR chua xong", tag, m,
                               bexp_q[m].size(), rexp_q[m].size(), aw_q[m].size(), w_q[m].size(), ar_q[m].size()));
            bexp_q[m].delete(); rexp_q[m].delete(); aw_q[m].delete(); w_q[m].delete(); ar_q[m].delete();
        end
    endtask
    task automatic wait_all(input string tag = "");
        for (int m = 0; m < NM; m++) wait_idle(m, 40000, tag);
        repeat (10) @(posedge clk);
    endtask

    task automatic knobs(input int mv, input int mb, input int mr, input int saw, input int sw, input int sar, input int sb, input int sr);
        for (int m = 0; m < NM; m++) begin m_vpct[m] = mv; m_bpct[m] = mb; m_rpct[m] = mr; m_bhold[m] = 0; end
        for (int s = 0; s < NS; s++) begin s_awpct[s] = saw; s_wpct[s] = sw; s_arpct[s] = sar; s_bpct[s] = sb; s_rpct[s] = sr; end
    endtask

    // dia chi DECERR: lo ROM 32 KB, ngoai CLINT, ngoai RAM hi, vung trong
    bit [31:0] bad_addr [6] = '{32'h0001_8000, 32'h5000_0000, 32'h1000_0000, 32'hF000_0000, 32'h0201_0000, 32'h2004_0000};

    // Stress: vong = ghi lo -> cho B -> doc lai (+ doc ngau nhien) -> cho R
    task automatic stress(input int m, input int rounds);
        int tgt, n, len, size, off; bit [31:0] adr [$]; int lens [$]; int sizes [$];
        for (int rr = 0; rr < rounds; rr++) begin
            adr.delete(); lens.delete(); sizes.delete();
            tgt = $urandom_range(0, NS);          // NS = DECERR
            n = $urandom_range(1, 6);
            for (int t = 0; t < n; t++) begin
                if (m == 0) tgt = $urandom_range(0, NS);
                size = ($urandom_range(0, 9) < 8) ? 2 : $urandom_range(0, 1);
                len  = (size == 2) ? $urandom_range(0, 15) : $urandom_range(0, 3);
                case ($urandom_range(0, 9))
                    0:       off = 32'h1F00 + $urandom_range(0, 15) * 4;                    // SLVERR
                    1:       off = 32'h1000 - (($urandom_range(1, 8)) << size);           // vuot 4 KB
                    default: off = $urandom_range(0, 32'h1D00 >> size) << size;
                endcase
                adr.push_back(tgt == NS ? (bad_addr[$urandom_range(0, 5)] + off) : maddr(m, tgt, off));
                lens.push_back(len); sizes.push_back(size);
            end
            for (int t = 0; t < n; t++) wr(m, $urandom, adr[t], lens[t], sizes[t], $urandom_range(0, 3) == 0);
            wait_idle(m, 40000, $sformatf("stress ghi r%0d", rr));
            for (int t = 0; t < n; t++) rd(m, $urandom, adr[t], lens[t], sizes[t]);
            wait_idle(m, 40000, $sformatf("stress doc r%0d", rr));
        end
    endtask

    // ================================================== T11 skid buffers
    // Type 0 va 2 cua skid_buffer khong duoc axi_interconnect dung (no dung 1, 3)
    logic [7:0] sk_in [2]; logic sk_bv [2], sk_fr [2];
    wire  [7:0] sk_out [2]; wire sk_br [2], sk_fv [2];
    bit sk_run = 0;
    skid_buffer #(.SBUF_TYPE(0), .DATA_WIDTH(8)) u_sk0 (.clk(clk), .rst_n(rst_n), .bwd_data_i(sk_in[0]), .bwd_valid_i(sk_bv[0]),
        .fwd_ready_i(sk_fr[0]), .fwd_data_o(sk_out[0]), .bwd_ready_o(sk_br[0]), .fwd_valid_o(sk_fv[0]));
    skid_buffer #(.SBUF_TYPE(2), .DATA_WIDTH(8)) u_sk2 (.clk(clk), .rst_n(rst_n), .bwd_data_i(sk_in[1]), .bwd_valid_i(sk_bv[1]),
        .fwd_ready_i(sk_fr[1]), .fwd_data_o(sk_out[1]), .bwd_ready_o(sk_br[1]), .fwd_valid_o(sk_fv[1]));
    generate
        for (gi = 0; gi < 2; gi = gi + 1) begin : G_SK
            logic [7:0] nxt_out;
            int sent, got;
            initial begin
                sk_in[gi] = 0; sk_bv[gi] = 0; sk_fr[gi] = 0; nxt_out = 0; sent = 0; got = 0;
                forever begin
                    @(posedge clk);
                    if (rst_n && sk_run) begin
                        if (sk_bv[gi] && sk_br[gi]) begin sk_in[gi] <= sk_in[gi] + 1; sent++; end
                        if (sk_fv[gi] && sk_fr[gi]) begin
                            check(sk_out[gi] == nxt_out, $sformatf("skid type %0d ra %h mong %h", gi * 2, sk_out[gi], nxt_out));
                            nxt_out = nxt_out + 1; got++;
                        end
                    end
                    #1;
                    sk_bv[gi] = sk_run && ($urandom_range(0, 99) < 60);
                    sk_fr[gi] = sk_run && ($urandom_range(0, 99) < 55);
                end
            end
        end
    endgenerate

    // ============================================================== main
    int cnt [NM];
    initial begin
        knobs(100, 100, 100, 100, 100, 100, 100, 100);
        for (int m = 0; m < NM; m++) begin m_aw_acc[m] = 0; m_ar_acc[m] = 0; m_b_cnt[m] = 0; m_r_cnt[m] = 0; end
        for (int s = 0; s < NS; s++) begin s_aw_seen[s] = 0; s_ar_seen[s] = 0; end
        rst_n = 0;
        repeat (5) @(posedge clk);
        // ---------------- T1 reset
        begin
            bit z = 1;
            for (int m = 0; m < NM; m++) z &= !m_BVALID_o[m] && !m_RVALID_o[m];
            for (int s = 0; s < NS; s++) z &= !s_AWVALID_o[s] && !s_WVALID_o[s] && !s_ARVALID_o[s];
            check(z, "T1 VALID khac 0 trong reset");
        end
        #1 rst_n = 1;
        repeat (3) @(posedge clk);
        $display("[TB] T1 reset xong");

        // ---------------- T2 routing: moi master x moi slave, 1 beat
        for (int m = 0; m < NM; m++)
            for (int s = 0; s < NS; s++) begin
                wr(m, 5'(m * 7 + s), maddr(m, s, 32'h100 + s * 4), 0);
                wait_idle(m, 2000, "T2 ghi");
                rd(m, 5'(m * 7 + s + 1), maddr(m, s, 32'h100 + s * 4), 0);
                wait_idle(m, 2000, "T2 doc");
            end
        for (int s = 0; s < NS; s++) check(s_aw_seen[s] == NM && s_ar_seen[s] == NM,
            $sformatf("T2 S%0d thay %0d AW / %0d AR (mong %0d)", s, s_aw_seen[s], s_ar_seen[s], NM));
        $display("[TB] T2 routing xong");

        // ---------------- T3 burst len 0..15 moi slave, narrow
        for (int s = 0; s < NS; s++) begin
            for (int len = 0; len < 16; len++) wr(0, 5'(len), maddr(0, s, 32'h400 + len * 64), len, 2, len[0]);
            wait_idle(0, 20000, "T3 ghi");
            for (int len = 0; len < 16; len++) rd(0, 5'(len + 16), maddr(0, s, 32'h400 + len * 64), len);
            wait_idle(0, 20000, "T3 doc");
        end
        for (int b = 0; b < 8; b++) begin
            wr(1, 5'(b), maddr(1, 1, 32'h800 + b), 0, 0);
            wr(1, 5'(b + 8), maddr(1, 1, 32'h810 + (b & 3) * 2), (b & 1), 1);
        end
        wait_idle(1, 4000, "T3 narrow ghi");
        for (int b = 0; b < 8; b++) rd(1, 5'(b), maddr(1, 1, 32'h800 + b), 0, 0);
        rd(1, 5'd30, maddr(1, 1, 32'h810), 3);
        wait_idle(1, 4000, "T3 narrow doc");
        $display("[TB] T3 burst xong");

        // ---------------- T4 DECERR xen giao dich hop le
        for (int k = 0; k < 6; k++) begin
            wr(2, 5'(k), maddr(2, 3, 32'h40 * k), k);
            wr(2, 5'(k + 8), bad_addr[k] + 32'h40 * k, k);
            wr(2, 5'(k + 16), maddr(2, 3, 32'h200 + 32'h40 * k), 1);
        end
        wait_idle(2, 8000, "T4 ghi");
        for (int k = 0; k < 6; k++) begin
            rd(2, 5'(k), maddr(2, 3, 32'h40 * k), k);
            rd(2, 5'(k + 8), bad_addr[k] + 32'h80, 7 - k);
            rd(2, 5'(k + 16), maddr(2, 3, 32'h200 + 32'h40 * k), 1);
        end
        wait_idle(2, 8000, "T4 doc");
        $display("[TB] T4 DECERR xong");

        // ---------------- T5 SLVERR
        for (int s = 0; s < NS; s++) begin
            wr(3, 5'(s), maddr(3, s, 32'h1F40), 3);
            rd(3, 5'(s), maddr(3, s, 32'h1F40), 3);
            wait_idle(3, 4000, "T5");
        end
        $display("[TB] T5 SLVERR xong");

        // ---------------- T6 tach 4 KB
        for (int s = 1; s < NS; s += 2) begin
            begin
                int aw0 = s_aw_seen[s], ar0 = s_ar_seen[s];
                wr(0, 5'd1, maddr(0, s, 32'hFF0), 7);
                wr(0, 5'd2, maddr(0, s, 32'hFE0), 15);
                wr(0, 5'd3, maddr(0, s, 32'hFF8), 3, 2, 1);
                wait_idle(0, 8000, "T6 ghi");
                rd(0, 5'd4, maddr(0, s, 32'hFF0), 7);
                rd(0, 5'd5, maddr(0, s, 32'hFE0), 15);
                rd(0, 5'd6, maddr(0, s, 32'hFFC), 1);
                wait_idle(0, 8000, "T6 doc");
                check(s_aw_seen[s] - aw0 == 6 && s_ar_seen[s] - ar0 == 6,
                      $sformatf("T6 S%0d: %0d AW / %0d AR o slave (mong 6/6 - moi giao dich tach doi)", s, s_aw_seen[s] - aw0, s_ar_seen[s] - ar0));
            end
        end
        $display("[TB] T6 4KB xong");

        // ---------------- T7 stress ngau nhien, backpressure ngau nhien
        knobs(70, 60, 60, 60, 60, 60, 60, 70);
        fork
            stress(0, 60);
            stress(1, 40);
            stress(2, 40);
            stress(3, 40);
        join
        wait_all("T7");
        knobs(40, 30, 35, 30, 30, 30, 30, 40);
        for (int s = 0; s < NS; s++) begin s_awpct[s] = 20 + s * 10; s_rpct[s] = 100 - s * 10; end
        fork
            stress(0, 30);
            stress(1, 20);
            stress(2, 20);
            stress(3, 20);
        join
        wait_all("T7b");
        $display("[TB] T7 stress xong (%0d ghi, %0d doc)", n_wr, n_rd);

        // ---------------- T8 trong so arbiter (MST_WEIGHT 5/4/3/1)
        knobs(100, 100, 100, 100, 100, 100, 100, 100);
        glog.delete();
        for (int m = 0; m < NM; m++)
            for (int k = 0; k < 40; k++) rd(m, 5'(k), maddr(m, 1, k * 4), 0);
        glog_en = 1;
        wait_all("T8");
        glog_en = 0;
        for (int m = 0; m < NM; m++) cnt[m] = 0;
        for (int k = 0; k < 52 && k < glog.size(); k++) cnt[glog[k]]++;
        $display("[TB] T8 grant 52 AR dau o slave 1: m0=%0d m1=%0d m2=%0d m3=%0d (trong so 5/4/3/1 -> 20/16/12/4)",
                 cnt[0], cnt[1], cnt[2], cnt[3]);
        check(cnt[0] >= 16 && cnt[0] <= 24 && cnt[1] >= 12 && cnt[1] <= 20 && cnt[2] >= 8 && cnt[2] <= 16 && cnt[3] >= 2 && cnt[3] <= 7,
              $sformatf("T8 ty le grant %0d/%0d/%0d/%0d khong theo trong so 5/4/3/1", cnt[0], cnt[1], cnt[2], cnt[3]));

        // ---------------- T9 outstanding doc
        begin
            int acc0 = m_ar_acc[0], seen0 = s_ar_seen[2];
            s_arpct[2] = 0;
            for (int k = 0; k < 8; k++) rd(0, 5'(k), maddr(0, 2, k * 16), 1);
            repeat (60) @(posedge clk);
            $display("[TB] T9 AR duoc nhan khi slave chan: %0d", m_ar_acc[0] - acc0);
            check(m_ar_acc[0] - acc0 >= 4 && m_ar_acc[0] - acc0 <= 6 && !m_ARREADY_o[0] && s_ar_seen[2] == seen0,
                  $sformatf("T9 nhan %0d AR khi slave chan (mong 4..6 = FIFO thu tu 4 + skid 2), ARREADY=%b", m_ar_acc[0] - acc0, m_ARREADY_o[0]));
            s_arpct[2] = 100;
            wait_idle(0, 4000, "T9");
            check(s_ar_seen[2] - seen0 == 8, "T9 slave khong nhan du 8 AR");
        end
        $display("[TB] T9 outstanding xong");

        // ---------------- T10 B treo: ghi them hop le / DECERR khi da du outstanding; timeout
        // Mot B nam trong skid dau ra cua dispatcher nen kenh chua toi 5 ghi
        // (4 trong FIFO thu tu B + 1 skid) truoc khi chan AW.
        begin
            int seen1 = s_aw_seen[1];
            m_bhold[2] = 1;
            for (int k = 0; k < 5; k++) wr(2, 5'(k), maddr(2, 1, 32'h300 + k * 4), 0);
            repeat (60) @(posedge clk);
            check(s_aw_seen[1] - seen1 == 5, $sformatf("T10a slave thay %0d AW (mong 5)", s_aw_seen[1] - seen1));
            wr(2, 5'd9, maddr(2, 1, 32'h340), 0);        // ghi thu 6 hop le: phai CHO
            repeat (1200) @(posedge clk);                // > 2^10 chu ky timeout
            check(s_aw_seen[1] - seen1 == 5, $sformatf("T10a slave thay %0d AW khi B treo (mong 5)", s_aw_seen[1] - seen1));
            m_bhold[2] = 0;
            wait_idle(2, 3000, "T10a ghi thu 6 hop le");
            check(s_aw_seen[1] - seen1 == 6, $sformatf("T10a slave thay %0d AW (mong 6)", s_aw_seen[1] - seen1));
            rd(2, 5'd1, maddr(2, 1, 32'h340), 0);
            wait_idle(2, 3000, "T10a doc lai");

            m_bhold[3] = 1;
            for (int k = 0; k < 5; k++) wr(3, 5'(k), maddr(3, 6, 32'h300 + k * 4), 0);
            repeat (60) @(posedge clk);
            wr(3, 5'd9, 32'h5000_0040, 1);               // ghi DECERR khi da du outstanding
            repeat (100) @(posedge clk);
            m_bhold[3] = 0;
            wait_idle(3, 3000, "T10b ghi DECERR khi du outstanding");
        end
        $display("[TB] T10 B treo xong");

        // ---------------- T12 bo loc RLAST day: 4 master x 4 AR toi slave 2, R bi giu
        begin
            int seen2 = s_ar_seen[2];
            knobs(100, 100, 100, 100, 100, 100, 100, 100);
            s_rpct[2] = 0;
            for (int m = 0; m < NM; m++)
                for (int k = 0; k < 4; k++) rd(m, 5'(k + 4 * m), maddr(m, 2, 32'h600 + k * 8), 1);
            repeat (150) @(posedge clk);
            check(s_ar_seen[2] - seen2 == 16, $sformatf("T12 slave 2 nhan %0d AR (mong 16 = OUTSTANDING x MST)", s_ar_seen[2] - seen2));
            check(dut.SA_GEN[2].genblk1.slave_arbitration.R_channel.filter_full === 1'b1, "T12 filter_full khong len khi 16 AR treo");
            s_rpct[2] = 100;
            wait_all("T12");
        end
        $display("[TB] T12 bo loc day xong");

        // ---------------- T13 burst dai (len 255/128/64), ID day du, DECERR dai
        knobs(90, 80, 80, 80, 80, 80, 80, 90);
        for (int s = 1; s < NS; s += 2) begin
            wr(0, 5'h1F, maddr(0, s, 32'h0), 255);          // 1 KB
            wr(0, 5'h15, maddr(0, s, 32'h400), 128, 2, 1);
            wr(0, 5'h0A, maddr(0, s, 32'hC00), 64);         // vuot 4 KB? 0xC00+260 < 0x1000: khong
            wr(0, 5'h11, maddr(0, s, 32'hF00), 127);        // vuot 4 KB
            wait_idle(0, 40000, "T13 ghi");
            rd(0, 5'h0E, maddr(0, s, 32'h0), 255);
            rd(0, 5'h1B, maddr(0, s, 32'h400), 128);
            rd(0, 5'h04, maddr(0, s, 32'hC00), 64);
            rd(0, 5'h13, maddr(0, s, 32'hF00), 127);
            wait_idle(0, 40000, "T13 doc");
        end
        wr(1, 5'h1F, 32'hFFFF_F000, 255);
        rd(1, 5'h1F, 32'hFFFF_F000, 255);
        rd(1, 5'h00, 32'h7FFF_0000, 200);
        wait_idle(1, 40000, "T13 DECERR dai");
        $display("[TB] T13 burst dai xong");

        // ---------------- T11 skid_buffer type 0/2
        sk_run = 1;
        repeat (400) @(posedge clk);
        sk_run = 0;
        repeat (5) @(posedge clk);
        check(G_SK[0].got > 100 && G_SK[1].got > 100, $sformatf("T11 skid chuyen qua it: %0d / %0d", G_SK[0].got, G_SK[1].got));

        // ---------------- tong ket
        wait_all("cuoi");
        $display("[TB] giao dich: %0d ghi, %0d doc; kiem giao thuc VALID on dinh: %0d lan", n_wr, n_rd, n_proto);
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        if (n_fail == 0) $display("RESULT: PASS"); else $display("RESULT: FAIL");
        $finish;
    end

    initial begin
        #(20_000_000);
        $display("[TB][FAIL] watchdog: mo phong qua lau");
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail + 1);
        $display("RESULT: FAIL");
        $finish;
    end
endmodule
