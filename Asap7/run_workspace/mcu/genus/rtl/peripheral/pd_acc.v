`timescale 1ns / 1ps

// =============================================================================
// MODULE: pd_acc
// RANH GIOI cua mien nguon PD_ACC (power gating giai doan 1): gom hai khoi tang
// toc khong can giu trang thai - CORDIC (S6) va ASCON/TRNG (S10).
//
// Mot hierarchy rieng cho ca mien de giai doan 2 viet UPF gon:
//   create_power_domain PD_ACC -elements {u_pd_acc}
//
// Moi tin hieu di RA khoi module nay deu phai qua pd_iso_cell o top_soc. Tin
// hieu di VAO (APB, clock, reset) khong can isolation.
//
// MO HINH MAT NGUON (chi trong mo phong):
//   i_supply_on = 0 -> MOI dau ra bi ep thanh X. Neu isolation thieu hay bo som
//   thi X nay lan vao bus APB / CLIC / clock gate va test (cung assertion o
//   top_soc) bat duoc ngay. Trang thai ben trong khong can ep X: PMU giu reset
//   suot luc tat, nen sau khi bat lai moi flop deu ve gia tri reset - dung voi
//   chip that (khong co retention).
//   Khi tong hop (SYNTHESIS) i_supply_on khong dung, dau ra noi thang.
// =============================================================================
module pd_acc (
    input  wire        i_supply_on,   // chi dung trong mo phong

    // ---- CORDIC (S6) --------------------------------------------------------
    input  wire        clk_cordic,
    input  wire        rst_cordic_n,
    input  wire [11:0] cordic_paddr,
    input  wire        cordic_psel,
    input  wire        cordic_penable,
    input  wire        cordic_pwrite,
    input  wire [31:0] cordic_pwdata,
    input  wire [3:0]  cordic_pstrb,
    output wire        cordic_pready,
    output wire [31:0] cordic_prdata,
    output wire        cordic_pslverr,
    output wire        cordic_active,

    // ---- ASCON + TRNG (S10) -------------------------------------------------
    input  wire        clk_ascon,
    input  wire        rst_ascon_n,
    input  wire [11:0] ascon_paddr,
    input  wire        ascon_psel,
    input  wire        ascon_penable,
    input  wire        ascon_pwrite,
    input  wire [31:0] ascon_pwdata,
    output wire        ascon_pready,
    output wire [31:0] ascon_prdata,
    output wire        ascon_pslverr,
    output wire        ascon_irq,
    output wire        ascon_active
);

    wire        cordic_pready_i, cordic_pslverr_i, cordic_active_i;
    wire [31:0] cordic_prdata_i;
    wire        ascon_pready_i, ascon_pslverr_i, ascon_irq_i, ascon_active_i;
    wire [31:0] ascon_prdata_i;

    apb_cordic u_apb_cordic (
        .pclk(clk_cordic), .presetn(rst_cordic_n),
        .psel(cordic_psel), .penable(cordic_penable), .pwrite(cordic_pwrite),
        .paddr(cordic_paddr), .pwdata(cordic_pwdata), .pstrb(cordic_pstrb),
        .prdata(cordic_prdata_i), .pready(cordic_pready_i), .pslverr(cordic_pslverr_i),
        .o_active(cordic_active_i)
    );

    apb_ascon u_apb_ascon (
        .PCLK(clk_ascon), .PRESETn(rst_ascon_n),
        .PSEL(ascon_psel), .PENABLE(ascon_penable), .PWRITE(ascon_pwrite),
        .PADDR(ascon_paddr), .PWDATA(ascon_pwdata),
        .PRDATA(ascon_prdata_i), .PREADY(ascon_pready_i), .PSLVERR(ascon_pslverr_i),
        .ascon_irq(ascon_irq_i),
        .o_active(ascon_active_i)
    );

    localparam OUT_W = 32 + 3 + 32 + 4;
    wire [OUT_W-1:0] out_int = {cordic_prdata_i, cordic_pready_i, cordic_pslverr_i, cordic_active_i,
                                ascon_prdata_i, ascon_pready_i, ascon_pslverr_i, ascon_irq_i, ascon_active_i};
    wire [OUT_W-1:0] out_pd;

`ifdef SYNTHESIS
    assign out_pd = out_int;
`else
    assign out_pd = (i_supply_on === 1'b1) ? out_int : {OUT_W{1'bx}};
`endif

    assign {cordic_prdata, cordic_pready, cordic_pslverr, cordic_active,
            ascon_prdata, ascon_pready, ascon_pslverr, ascon_irq, ascon_active} = out_pd;

endmodule
