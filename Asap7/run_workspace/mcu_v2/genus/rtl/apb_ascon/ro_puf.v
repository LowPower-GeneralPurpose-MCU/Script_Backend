`timescale 1ns/1ps
// =============================================================================
// RO-PUF 128-bit (Ring-Oscillator Physically Unclonable Function)
//
// Y tuong (Suh & Devadas, DAC 2007): N_PAIRS cap RO GIONG HET nhau ve cau truc.
// Tan so cua moi RO chi khac nhau do sai lech che tao (process variation) ->
// so sanh tan so tung cap cho ra 1 bit co dinh cho tung con chip.
//   resp[i] = (dem_canh(RO_A[i]) > dem_canh(RO_B[i]))   trong cung 1 cua so
//
// Khac TRNG (trng_128b.v): TRNG lay mau jitter (ngau nhien theo thoi gian);
// PUF dem canh trong cua so DAI (2^WIN chu ky clock) de jitter bi trung binh
// mat, chi con lai chenh lech tan so co dinh do che tao.
//
// Cau truc:
//   - 2*N_PAIRS puf_ro_cell (1 NAND2 + (N_STAGES-1) NOT). Cung kieu LUT6 voi
//     RO cua TRNG / ring_osc.v cua project mau Arty. RO A[i] va B[i] dat canh
//     nhau (kv260_puf_place.tcl) de triet tieu gradient nhiet/ap.
//   - Moi lan do CHI bat dung 1 cap (2 RO) -> khong khoa pha giua cac RO, it
//     cong suat. RO bi tat co nut 0 (dau ra NAND) = 1 -> AND cua tat ca dau ra
//     = dau ra cua RO dang chay: khong can mux, khong glitch.
//   - 2 bo dem CNT_W bit chay bang chinh clock RO. Doc gia tri SAU khi da tat
//     RO va cho S_STOP_CYC chu ky -> bo dem dung yen, CDC an toan.
//
// Giao dien (do apb_ascon.v dieu khien):
//   start      : xung 1 chu ky
//   scan       : 1 = quet ca N_PAIRS cap -> resp[N_PAIRS-1:0]
//                0 = chi do cap `chal`   -> cnt_a/cnt_b/last_bit
//   win_log2   : cua so = 2^win_log2 chu ky clock (4..20, 0 -> 16)
//   cnt_a/cnt_b: so canh dem duoc cua cap vua do (de tinh tan so RO va
//                do tin cay |cnt_a - cnt_b| cho masking o phan mem)
// =============================================================================
module ro_puf #(
    parameter integer N_PAIRS    = 128,
    parameter integer N_STAGES   = 7,      // so tang dao, PHAI le
    parameter integer CNT_W      = 24,
    parameter integer CHIP_SEED  = 0       // chi dung trong mo phong (sai lech gia lap)
)(
    input  wire                 clk,
    input  wire                 rst_n,
    input  wire                 start,
    input  wire                 scan,
    input  wire [7:0]           chal,
    input  wire [4:0]           win_log2,
    output wire                 busy,
    output reg                  done,       // giu 1 tu khi xong den lan start tiep theo
    output reg                  last_bit,
    output reg  [CNT_W-1:0]     cnt_a,
    output reg  [CNT_W-1:0]     cnt_b,
    output reg  [N_PAIRS-1:0]   resp
);

    localparam integer IDX_W      = (N_PAIRS <= 2) ? 1 : $clog2(N_PAIRS);
    localparam integer S_CLR_CYC  = 4;
    localparam integer S_STOP_CYC = 16;

    localparam [2:0] S_IDLE = 3'd0,
                     S_CLR  = 3'd1,
                     S_RUN  = 3'd2,
                     S_STOP = 3'd3,
                     S_CAP  = 3'd4;

    reg  [2:0]         st;
    reg  [IDX_W-1:0]   idx;
    reg                scan_q;
    reg  [4:0]         win_q;
    reg  [20:0]        tmr;
    reg                cnt_clr;
    reg  [N_PAIRS-1:0] en_vec;

    wire [N_PAIRS-1:0] ro_a_out, ro_b_out;
    wire [CNT_W-1:0]   q_a, q_b;

    assign busy = (st != S_IDLE);

    wire [4:0]  win_eff  = (win_q == 5'd0) ? 5'd16 :
                           (win_q < 5'd4)  ? 5'd4  :
                           (win_q > 5'd20) ? 5'd20 : win_q;
    wire [20:0] win_last = (21'd1 << win_eff) - 21'd1;

    // ------------------------------------------------------------------ FSM
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st       <= S_IDLE;
            idx      <= {IDX_W{1'b0}};
            scan_q   <= 1'b0;
            win_q    <= 5'd0;
            tmr      <= 21'd0;
            cnt_clr  <= 1'b1;
            en_vec   <= {N_PAIRS{1'b0}};
            done     <= 1'b0;
            last_bit <= 1'b0;
            cnt_a    <= {CNT_W{1'b0}};
            cnt_b    <= {CNT_W{1'b0}};
            resp     <= {N_PAIRS{1'b0}};
        end else begin
            case (st)
                S_IDLE: begin
                    en_vec  <= {N_PAIRS{1'b0}};
                    cnt_clr <= 1'b1;
                    if (start) begin
                        done   <= 1'b0;
                        scan_q <= scan;
                        win_q  <= win_log2;
                        idx    <= scan ? {IDX_W{1'b0}} : chal[IDX_W-1:0];
                        tmr    <= 21'd0;
                        st     <= S_CLR;
                    end
                end
                // RO dang tat -> xoa bo dem an toan (khong co canh clock RO)
                S_CLR: begin
                    cnt_clr <= 1'b1;
                    if (tmr == S_CLR_CYC - 1) begin
                        tmr     <= 21'd0;
                        cnt_clr <= 1'b0;
                        en_vec  <= {{(N_PAIRS-1){1'b0}}, 1'b1} << idx;
                        st      <= S_RUN;
                    end else begin
                        tmr <= tmr + 21'd1;
                    end
                end
                S_RUN: begin
                    if (tmr == win_last) begin
                        tmr    <= 21'd0;
                        en_vec <= {N_PAIRS{1'b0}};
                        st     <= S_STOP;
                    end else begin
                        tmr <= tmr + 21'd1;
                    end
                end
                // cho RO dung han va bo dem dung yen truoc khi doc sang mien clk
                S_STOP: begin
                    if (tmr == S_STOP_CYC - 1) begin
                        tmr <= 21'd0;
                        st  <= S_CAP;
                    end else begin
                        tmr <= tmr + 21'd1;
                    end
                end
                S_CAP: begin
                    cnt_a     <= q_a;
                    cnt_b     <= q_b;
                    last_bit  <= (q_a > q_b);
                    resp[idx] <= (q_a > q_b);
                    cnt_clr   <= 1'b1;
                    if (scan_q && (idx != N_PAIRS - 1)) begin
                        idx <= idx + 1'b1;
                        st  <= S_CLR;
                    end else begin
                        done <= 1'b1;
                        st   <= S_IDLE;
                    end
                end
                default: st <= S_IDLE;
            endcase
        end
    end

    // ------------------------------------------------------------- mang RO
    genvar i;
    generate
        for (i = 0; i < N_PAIRS; i = i + 1) begin : g_pair
            puf_ro_cell #(.N_STAGES(N_STAGES), .SEED(CHIP_SEED * 4096 + 2 * i + 1)) u_ro_a (
                .en  (en_vec[i]),
                .out (ro_a_out[i])
            );
            puf_ro_cell #(.N_STAGES(N_STAGES), .SEED(CHIP_SEED * 4096 + 2 * i + 2)) u_ro_b (
                .en  (en_vec[i]),
                .out (ro_b_out[i])
            );
        end
    endgenerate

    // RO tat -> dau ra = 1, nen AND toan bo = RO dang chay
    (* DONT_TOUCH = "yes", KEEP = "true" *) wire ro_a_clk = &ro_a_out;
    (* DONT_TOUCH = "yes", KEEP = "true" *) wire ro_b_clk = &ro_b_out;

    puf_counter #(.W(CNT_W)) u_cnt_a (.ro(ro_a_clk), .clr(cnt_clr), .q(q_a));
    puf_counter #(.W(CNT_W)) u_cnt_b (.ro(ro_b_clk), .clr(cnt_clr), .q(q_b));

endmodule


// =============================================================================
// Bo dem canh chay bang clock RO. clr bat dong bo, chi nha khi RO dang tat.
// =============================================================================
(* KEEP_HIERARCHY = "yes", DONT_TOUCH = "yes" *)
module puf_counter #(
    parameter integer W = 24
)(
    input  wire         ro,
    input  wire         clr,
    output reg [W-1:0]  q
);
`ifdef ASAP7
    // ASIC 7 nm: RO 7 tang dao dong ~5-7 GHz, bo cong dong bo 24 bit khong chay
    // kip. Dung bo dem RIPPLE: bit 0 lat theo canh len cua RO, bit k lat theo
    // canh XUONG cua bit k-1. Chi bit 0 phai theo kip RO; doc gia tri sau khi
    // RO da tat (S_STOP) nen tre lan truyen ripple khong anh huong ket qua.
    genvar k;
    generate
        for (k = 0; k < W; k = k + 1) begin : g_bit
            if (k == 0) begin : g_first
                always @(posedge ro or posedge clr) begin
                    if (clr) q[0] <= 1'b0;
                    else     q[0] <= ~q[0];
                end
            end else begin : g_next
                always @(negedge q[k-1] or posedge clr) begin
                    if (clr) q[k] <= 1'b0;
                    else     q[k] <= ~q[k];
                end
            end
        end
    endgenerate
`else
    always @(posedge ro or posedge clr) begin
        if (clr) q <= {W{1'b0}};
        else     q <= q + 1'b1;
    end
`endif
endmodule


// =============================================================================
// 1 RO cua PUF: tang 0 = NAND2(en, w[N-1]), tang 1..N-1 = NOT.
// Ten instance (u_nand, g_st[s].u_not) duoc kv260_puf_place.tcl dung de LOC/BEL.
// =============================================================================
(* KEEP_HIERARCHY = "yes", DONT_TOUCH = "yes" *)
module puf_ro_cell #(
    parameter integer N_STAGES = 7,
    parameter integer SEED     = 1
)(
    input  wire en,
    output wire out
);
    (* ALLOW_COMBINATORIAL_LOOPS = "true", DONT_TOUCH = "yes", KEEP = "true" *)
    wire [N_STAGES-1:0] w;

    puf_nand #(.SEED(SEED * 16)) u_nand (
        .a (en),
        .b (w[N_STAGES-1]),
        .y (w[0])
    );

    genvar s;
    generate
        for (s = 1; s < N_STAGES; s = s + 1) begin : g_st
            puf_not #(.SEED(SEED * 16 + s)) u_not (
                .a (w[s-1]),
                .y (w[s])
            );
        end
    endgenerate

    assign out = w[0];
endmodule


// =============================================================================
// Leaf cell. XILINX: LUT6 (giong trng_128b.v / ring_osc.v). ASAP7: cell chuan.
// Con lai: mo hinh mo phong co tre + SAI LECH CHE TAO gia lap theo SEED:
//   tre = PUF_T_STAGE * (1 + PUF_SIGMA * N(0,1))   (co dinh cho moi instance)
//   + PUF_SIM_JITTER: them jitter N(0, PUF_JIT) moi lan doi muc (ngau nhien).
// =============================================================================
`ifndef PUF_T_STAGE
  `define PUF_T_STAGE 0.300      // ns / tang  (~238 MHz voi 7 tang)
`endif
`ifndef PUF_SIGMA
  `define PUF_SIGMA   0.015      // 1.5 % sai lech tre giua cac cell
`endif
`ifndef PUF_JIT
  `define PUF_JIT     0.002      // ns, jitter moi lan doi muc
`endif

(* KEEP_HIERARCHY = "yes", DONT_TOUCH = "yes" *)
module puf_nand #(
    parameter integer SEED = 0
)(
    input  wire a,
    input  wire b,
    output wire y
);
`ifdef XILINX
    (* DONT_TOUCH = "yes" *)
    LUT6 #(.INIT(64'h0000000000000007)) LUT6_inst (   // O = ~(I0 & I1)
        .O(y), .I0(a), .I1(b), .I2(1'b0), .I3(1'b0), .I4(1'b0), .I5(1'b0)
    );
`elsif ASAP7
    NAND2x1_ASAP7_75t_R u_cell (.A(a), .B(b), .Y(y));
`else
    // Hash 32 bit kieu murmur3-fmix (chi dung trong mo phong)
    function automatic integer puf_seed_hash(input integer x);
        reg [31:0] h;
        begin
            h = x;
            h = h ^ (h >> 16); h = h * 32'h85EBCA6B;
            h = h ^ (h >> 13); h = h * 32'hC2B2AE35;
            h = h ^ (h >> 16);
            puf_seed_hash = {1'b0, h[30:0]};
        end
    endfunction
    real    dly;
    integer s_mm, s_j;
    reg     y_r;
    initial begin
        // seed phai duoc "tron" (hash): seed tang tuyen tinh lam $dist_normal ra
        // gia tri tuong quan -> response lap chu ky gia (loi mo hinh, khong phai PUF)
        s_mm = puf_seed_hash(SEED);
        s_j  = puf_seed_hash(SEED ^ 32'h5A5A5A5A);
        dly  = $dist_normal(s_mm, 0, 10000);   // bo 2 gia tri dau
        dly  = $dist_normal(s_mm, 0, 10000);
        dly  = `PUF_T_STAGE * (1.0 + `PUF_SIGMA * ($dist_normal(s_mm, 0, 10000) / 10000.0));
    end
    always @(a or b) begin
`ifdef PUF_SIM_JITTER
        y_r <= #(dly + `PUF_JIT * ($dist_normal(s_j, 0, 1000) / 1000.0)) ~(a & b);
`else
        y_r <= #(dly) ~(a & b);
`endif
    end
    assign y = y_r;
`endif
endmodule


(* KEEP_HIERARCHY = "yes", DONT_TOUCH = "yes" *)
module puf_not #(
    parameter integer SEED = 0
)(
    input  wire a,
    output wire y
);
`ifdef XILINX
    (* DONT_TOUCH = "yes" *)
    LUT6 #(.INIT(64'h0000000000000001)) LUT6_inst (   // O = ~I0
        .O(y), .I0(a), .I1(1'b0), .I2(1'b0), .I3(1'b0), .I4(1'b0), .I5(1'b0)
    );
`elsif ASAP7
    INVx1_ASAP7_75t_R u_cell (.A(a), .Y(y));
`else
    // Hash 32 bit kieu murmur3-fmix (chi dung trong mo phong)
    function automatic integer puf_seed_hash(input integer x);
        reg [31:0] h;
        begin
            h = x;
            h = h ^ (h >> 16); h = h * 32'h85EBCA6B;
            h = h ^ (h >> 13); h = h * 32'hC2B2AE35;
            h = h ^ (h >> 16);
            puf_seed_hash = {1'b0, h[30:0]};
        end
    endfunction
    real    dly;
    integer s_mm, s_j;
    reg     y_r;
    initial begin
        // seed phai duoc "tron" (hash): seed tang tuyen tinh lam $dist_normal ra
        // gia tri tuong quan -> response lap chu ky gia (loi mo hinh, khong phai PUF)
        s_mm = puf_seed_hash(SEED);
        s_j  = puf_seed_hash(SEED ^ 32'h5A5A5A5A);
        dly  = $dist_normal(s_mm, 0, 10000);   // bo 2 gia tri dau
        dly  = $dist_normal(s_mm, 0, 10000);
        dly  = `PUF_T_STAGE * (1.0 + `PUF_SIGMA * ($dist_normal(s_mm, 0, 10000) / 10000.0));
    end
    always @(a) begin
`ifdef PUF_SIM_JITTER
        y_r <= #(dly + `PUF_JIT * ($dist_normal(s_j, 0, 1000) / 1000.0)) ~a;
`else
        y_r <= #(dly) ~a;
`endif
    end
    assign y = y_r;
`endif
endmodule
