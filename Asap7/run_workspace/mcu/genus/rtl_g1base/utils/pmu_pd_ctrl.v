`timescale 1ns / 1ps

// =============================================================================
// MODULE: pmu_pd_ctrl
// Bo dieu khien nguon cho MOT mien nguon co the tat (power domain).
// Nam trong mien LUON SONG (AON), chay bang clk KHONG gate.
//
// Thu tu bat / tat (chuan cho power gating khong retention):
//
//   TAT : iso_en=1 -> clk_en=0 -> rst_n=0 -> pwr_en=0, cho pwr_ack=0 -> OFF
//   BAT : pwr_en=1, cho pwr_ack=1 -> clk_en=1 (van giu reset CLK_ON_CYC chu ky)
//         -> rst_n=1 -> iso_en=0 -> ON
//
// Bat bien (assert o cuoi file): khi mien CHUA co nguon on dinh
// (pwr_en & pwr_ack = 0) thi mien PHAI dang bi isolate, khong co clock va dang
// bi giu reset.
//
// Moi dau ra la FLOP (giai ma tu trang thai ke tiep roi chot), khong co glitch -
// chung lai truc tiep cell switch, cell isolation va clock gate.
//
// Reset (warm reset): trang thai PWRUP voi pwr_en=1, iso=1, rst=0, clk=0. Tuc
// la sau moi reset mien duoc BAT lai theo dung thu tu (neu i_req_on = 1), ke ca
// khi truoc do no dang tat - switch bat len trong luc mien con bi isolate va giu
// reset, nen khong co X nao lot ra.
//
// Yeu cau chi duoc xet o hai trang thai on dinh ON va OFF: mot chuoi bat/tat
// da bat dau thi chay het roi moi xet yeu cau tiep.
// =============================================================================
module pmu_pd_ctrl #(
    parameter CLK_ON_CYC = 2     // so chu ky clock chay trong khi van giu reset
)(
    input  wire       clk,
    input  wire       rst_n,
    input  wire       i_req_on,   // 1: muon mien BAT (tu SYSCON PWR_CTRL)
    input  wire       i_pwr_ack,  // ack cua chuoi power switch

    output reg        o_pwr_en,   // dieu khien power switch
    output reg        o_iso_en,   // 1: kep (clamp) dau ra cua mien
    output reg        o_rst_n,    // reset rieng cua mien (muc thap)
    output reg        o_clk_en,   // cho phep clock vao mien
    output wire       o_is_on,    // trang thai ON on dinh
    output wire       o_is_off,   // trang thai OFF on dinh
    output wire [3:0] o_state
);

    localparam [3:0] ST_OFF    = 4'd0,
                     ST_PWRUP  = 4'd1,   // pwr_en=1, cho ack
                     ST_CLKON  = 4'd2,   // clock chay, van giu reset
                     ST_RSTREL = 4'd3,   // nha reset, van isolate
                     ST_ON     = 4'd4,
                     ST_ISO    = 4'd5,   // bat isolation
                     ST_CLKOFF = 4'd6,   // tat clock
                     ST_RSTON  = 4'd7,   // giu reset
                     ST_PWRDN  = 4'd8;   // pwr_en=0, cho ack ve 0

    reg [3:0] state, state_nx;
    reg [3:0] cnt;

    always @(*) begin
        state_nx = state;
        case (state)
            ST_OFF:    if (i_req_on)              state_nx = ST_PWRUP;
            ST_PWRUP:  if (i_pwr_ack)             state_nx = ST_CLKON;
            ST_CLKON:  if (cnt == CLK_ON_CYC - 1) state_nx = ST_RSTREL;
            ST_RSTREL:                            state_nx = ST_ON;
            ST_ON:     if (!i_req_on)             state_nx = ST_ISO;
            ST_ISO:                               state_nx = ST_CLKOFF;
            ST_CLKOFF:                            state_nx = ST_RSTON;
            ST_RSTON:                             state_nx = ST_PWRDN;
            ST_PWRDN:  if (!i_pwr_ack)            state_nx = ST_OFF;
            default:                              state_nx = ST_PWRUP;
        endcase
    end

    // Dau ra theo trang thai KE TIEP, chot cung canh voi state.
    reg pwr_en_nx, iso_en_nx, rst_n_nx, clk_en_nx;
    always @(*) begin
        case (state_nx)
            ST_OFF:    {pwr_en_nx, iso_en_nx, rst_n_nx, clk_en_nx} = 4'b0100;
            ST_PWRUP:  {pwr_en_nx, iso_en_nx, rst_n_nx, clk_en_nx} = 4'b1100;
            ST_CLKON:  {pwr_en_nx, iso_en_nx, rst_n_nx, clk_en_nx} = 4'b1101;
            ST_RSTREL: {pwr_en_nx, iso_en_nx, rst_n_nx, clk_en_nx} = 4'b1111;
            ST_ON:     {pwr_en_nx, iso_en_nx, rst_n_nx, clk_en_nx} = 4'b1011;
            ST_ISO:    {pwr_en_nx, iso_en_nx, rst_n_nx, clk_en_nx} = 4'b1111;
            ST_CLKOFF: {pwr_en_nx, iso_en_nx, rst_n_nx, clk_en_nx} = 4'b1110;
            ST_RSTON:  {pwr_en_nx, iso_en_nx, rst_n_nx, clk_en_nx} = 4'b1100;
            ST_PWRDN:  {pwr_en_nx, iso_en_nx, rst_n_nx, clk_en_nx} = 4'b0100;
            default:   {pwr_en_nx, iso_en_nx, rst_n_nx, clk_en_nx} = 4'b1100;
        endcase
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state    <= ST_PWRUP;
            cnt      <= 4'd0;
            o_pwr_en <= 1'b1;
            o_iso_en <= 1'b1;
            o_rst_n  <= 1'b0;
            o_clk_en <= 1'b0;
        end else begin
            state    <= state_nx;
            cnt      <= (state_nx == ST_CLKON && state == ST_CLKON) ? cnt + 1'b1 : 4'd0;
            o_pwr_en <= pwr_en_nx;
            o_iso_en <= iso_en_nx;
            o_rst_n  <= rst_n_nx;
            o_clk_en <= clk_en_nx;
        end
    end

    assign o_is_on  = (state == ST_ON);
    assign o_is_off = (state == ST_OFF);
    assign o_state  = state;

`ifndef SYNTHESIS
    // =========================================================================
    // SVA - kiem tra THU TU bat/tat. Chay trong moi mo phong XSim co top_soc.
    // =========================================================================
    wire pwr_good = o_pwr_en & i_pwr_ack;

    // P1: bat bien - chua co nguon on dinh thi phai isolate, tat clock, giu reset
    a_unpowered_safe: assert property (@(posedge clk) disable iff (!rst_n)
        !pwr_good |-> (o_iso_en && !o_clk_en && !o_rst_n))
        else $error("[PMU][SVA] mien chua co nguon nhung iso=%b clk_en=%b rst_n=%b",
                    o_iso_en, o_clk_en, o_rst_n);

    // P2: chi cat nguon khi da isolate, tat clock va giu reset
    a_pwr_off_order: assert property (@(posedge clk) disable iff (!rst_n)
        $fell(o_pwr_en) |-> (o_iso_en && !o_clk_en && !o_rst_n))
        else $error("[PMU][SVA] cat nguon sai thu tu");

    // P3: chi bo isolation khi nguon on dinh, clock chay va da nha reset
    a_iso_release: assert property (@(posedge clk) disable iff (!rst_n)
        $fell(o_iso_en) |-> (pwr_good && o_clk_en && o_rst_n))
        else $error("[PMU][SVA] bo isolation khi mien chua san sang");

    // P4: clock chi bat lai sau khi nguon on dinh
    a_clk_after_pwr: assert property (@(posedge clk) disable iff (!rst_n)
        $rose(o_clk_en) |-> pwr_good)
        else $error("[PMU][SVA] bat clock truoc khi nguon on dinh");

    // P5: nha reset chi khi clock dang chay va mien van con isolate
    a_rst_release: assert property (@(posedge clk) disable iff (!rst_n)
        $rose(o_rst_n) |-> (pwr_good && o_clk_en && o_iso_en))
        else $error("[PMU][SVA] nha reset sai thu tu");

    // P6: o trang thai ON thi mien phai hoat dong day du
    a_on_state: assert property (@(posedge clk) disable iff (!rst_n)
        o_is_on |-> (pwr_good && !o_iso_en && o_clk_en && o_rst_n))
        else $error("[PMU][SVA] trang thai ON nhung tin hieu dieu khien sai");
`endif

endmodule
