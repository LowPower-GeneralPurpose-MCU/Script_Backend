`timescale 1ns / 1ps
// =============================================================================
// tb_dbg_axi_slave.sv - mo hinh AXI4 slave bo nho (1 giao dich mot luc) cho
// cac test block khoi debug (dtm_axi_master, debug_module_sba).
//
//   * bo nho thua (assoc array theo word); word chua ghi doc ra addr ^ A5A55A5A
//   * vung loi: addr[31:28] = E -> SLVERR, F -> DECERR (khong ghi bo nho)
//   * backpressure: tre AWREADY/WREADY/ARREADY va BVALID/RVALID - co dinh
//     (*_dly >= 0) hoac ngau nhien 0..rnd_max (*_dly = -1)
//   * kiem tra giao thuc: VALID + payload giu on dinh toi READY, hang so AXI
//     cua dtm_axi_master, AxADDR can word, AxSIZE = 2 -> proto_err
// =============================================================================
module tb_dbg_axi_slave #(parameter ID_W = 5, parameter [ID_W-1:0] EXP_ID = 2) (
    input  wire            clk, rst_n,
    input  wire [ID_W-1:0] awid,   input wire [31:0] awaddr, input wire [7:0] awlen,
    input  wire [2:0]      awsize, input wire [1:0]  awburst, input wire awlock,
    input  wire [3:0]      awcache, input wire [2:0] awprot, input wire [3:0] awqos,
    input  wire [3:0]      awregion, input wire awvalid, output wire awready,
    input  wire [31:0]     wdata,  input wire [3:0]  wstrb, input wire wlast,
    input  wire            wvalid, output wire wready,
    output reg  [ID_W-1:0] bid,    output reg [1:0] bresp, output reg bvalid, input wire bready,
    input  wire [ID_W-1:0] arid,   input wire [31:0] araddr, input wire [7:0] arlen,
    input  wire [2:0]      arsize, input wire [1:0]  arburst, input wire arlock,
    input  wire [3:0]      arcache, input wire [2:0] arprot, input wire [3:0] arqos,
    input  wire [3:0]      arregion, input wire arvalid, output wire arready,
    output reg  [ID_W-1:0] rid,    output reg [31:0] rdata, output reg [1:0] rresp,
    output reg             rlast,  output reg rvalid, input wire rready
);
    integer aw_dly = 0, w_dly = 0, ar_dly = 0, b_dly = 0, r_dly = 0, rnd_max = 6;
    integer proto_err = 0, n_wr = 0, n_rd = 0;
    bit     chk_en = 1;   // tat khi tb co y reset master giua giao dich
    reg [31:0] mem [bit [29:0]];

    function automatic [31:0] peek(input [31:0] a);
        peek = mem.exists(a[31:2]) ? mem[a[31:2]] : (a & 32'hFFFF_FFFC) ^ 32'hA5A5_5A5A;
    endfunction
    function automatic [1:0] err_of(input [31:0] a);
        err_of = (a[31:28] == 4'hE) ? 2'd2 : (a[31:28] == 4'hF) ? 2'd3 : 2'd0;
    endfunction
    function automatic integer pick(input integer d);
        pick = (d < 0) ? $urandom_range(0, rnd_max) : d;
    endfunction

    task automatic perr(input string s);
        proto_err++;
        $display("[TB][FAIL] t=%0t AXI slave: %s", $time, s);
    endtask

    // ---- READY co tre ------------------------------------------------------------
    reg aw_got, w_got, ar_got;
    integer aw_cnt, w_cnt, ar_cnt, aw_cur, w_cur, ar_cur;
    assign awready = !aw_got && awvalid && (aw_cnt >= aw_cur);
    assign wready  = !w_got  && wvalid  && (w_cnt  >= w_cur);
    assign arready = !ar_got && arvalid && (ar_cnt >= ar_cur);

    reg [31:0] aw_a, w_d, ar_a;
    reg [3:0]  w_s;
    reg [ID_W-1:0] aw_i, ar_i;
    integer bcnt, rcnt;
    reg b_pend, r_pend;

    // giu payload de kiem on dinh
    reg        awv_q, wv_q, arv_q, bv_q, rv_q;
    reg [31:0] awa_q, wd_q, ara_q;
    reg [3:0]  ws_q;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            aw_got <= 0; w_got <= 0; ar_got <= 0; aw_cnt <= 0; w_cnt <= 0; ar_cnt <= 0;
            aw_cur <= 0; w_cur <= 0; ar_cur <= 0;
            bvalid <= 0; rvalid <= 0; rlast <= 0; bresp <= 0; rresp <= 0; bid <= 0; rid <= 0; rdata <= 0;
            b_pend <= 0; r_pend <= 0; bcnt <= 0; rcnt <= 0;
            awv_q <= 0; wv_q <= 0; arv_q <= 0;
        end else begin
            // on dinh VALID/payload
            if (chk_en && awv_q && !awvalid) perr("AWVALID ha truoc AWREADY");
            if (awv_q && awvalid && awaddr !== awa_q) perr("AWADDR doi khi cho READY");
            if (chk_en && wv_q && !wvalid) perr("WVALID ha truoc WREADY");
            if (wv_q && wvalid && (wdata !== wd_q || wstrb !== ws_q)) perr("WDATA/WSTRB doi khi cho READY");
            if (chk_en && arv_q && !arvalid) perr("ARVALID ha truoc ARREADY");
            if (arv_q && arvalid && araddr !== ara_q) perr("ARADDR doi khi cho READY");
            awv_q <= awvalid && !awready; awa_q <= awaddr;
            wv_q  <= wvalid && !wready;   wd_q <= wdata; ws_q <= wstrb;
            arv_q <= arvalid && !arready; ara_q <= araddr;

            if (awvalid && (awid !== EXP_ID || awlen !== 0 || awsize !== 3'd2 || awburst !== 2'b01 || awlock !== 0 ||
                            awcache !== 0 || awprot !== 3'b010 || awqos !== 0 || awregion !== 0 || awaddr[1:0] !== 2'b00))
                perr($sformatf("AW thuoc tinh sai: id %h len %h size %h burst %h addr %h", awid, awlen, awsize, awburst, awaddr));
            if (wvalid && wlast !== 1'b1) perr("WLAST != 1");
            if (arvalid && (arid !== EXP_ID || arlen !== 0 || arsize !== 3'd2 || arburst !== 2'b01 || arlock !== 0 ||
                            arcache !== 0 || arprot !== 3'b010 || arqos !== 0 || arregion !== 0 || araddr[1:0] !== 2'b00))
                perr($sformatf("AR thuoc tinh sai: id %h size %h addr %h", arid, arsize, araddr));

            // AW
            if (awvalid && awready) begin aw_got <= 1; aw_a <= awaddr; aw_i <= awid; aw_cnt <= 0; end
            else if (awvalid && !aw_got) aw_cnt <= aw_cnt + 1;
            // W
            if (wvalid && wready) begin w_got <= 1; w_d <= wdata; w_s <= wstrb; w_cnt <= 0; end
            else if (wvalid && !w_got) w_cnt <= w_cnt + 1;
            // ghi xong ca hai kenh
            if (aw_got && w_got && !b_pend && !bvalid) begin
                if (err_of(aw_a) == 0) begin
                    reg [31:0] o;
                    o = peek(aw_a);
                    for (int b = 0; b < 4; b++) if (w_s[b]) o[8*b +: 8] = w_d[8*b +: 8];
                    mem[aw_a[31:2]] = o;
                end
                n_wr++;
                b_pend <= 1; bcnt <= pick(b_dly);
            end
            if (b_pend) begin
                if (bcnt > 0) bcnt <= bcnt - 1;
                else begin bvalid <= 1; bresp <= err_of(aw_a); bid <= aw_i; b_pend <= 0; end
            end
            if (bvalid && bready) begin
                bvalid <= 0; bresp <= 0; aw_got <= 0; w_got <= 0;
                aw_cur <= pick(aw_dly); w_cur <= pick(w_dly);
            end
            // AR / R
            if (arvalid && arready) begin
                ar_got <= 1; ar_a <= araddr; ar_i <= arid; ar_cnt <= 0;
                r_pend <= 1; rcnt <= pick(r_dly);
            end else if (arvalid && !ar_got) ar_cnt <= ar_cnt + 1;
            if (r_pend) begin
                if (rcnt > 0) rcnt <= rcnt - 1;
                else begin
                    rvalid <= 1; rlast <= 1; rid <= ar_i; rresp <= err_of(ar_a);
                    rdata <= err_of(ar_a) ? 32'hDEAD_BEEF : peek(ar_a);
                    r_pend <= 0; n_rd++;
                end
            end
            if (rvalid && rready) begin
                rvalid <= 0; rlast <= 0; rresp <= 0; ar_got <= 0; ar_cur <= pick(ar_dly);
            end
        end
    end
    // RVALID/BVALID giu toi READY
    always @(posedge clk) begin
        if (rst_n) begin
            if (bv_q && !bvalid) perr("BVALID ha truoc BREADY");
            if (rv_q && !rvalid) perr("RVALID ha truoc RREADY");
        end
        bv_q <= bvalid && !bready;
        rv_q <= rvalid && !rready;
    end
endmodule
