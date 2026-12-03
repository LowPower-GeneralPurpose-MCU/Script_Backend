`timescale 1ns / 1ps

// =============================================================================
// MODULE: pd_iso_cell
// Cell isolation (clamp) dat o phia MIEN SONG, tren moi tin hieu di RA khoi mot
// mien nguon co the tat.
//
//   iso = 1 : q = CLAMP (bat ke d la gi, ke ca X khi mien mat nguon)
//   iso = 0 : q = d
//
// Mo phong / FPGA (khong co MCU_UPF): clamp bang logic ngay o day.
//
// MCU_UPF (giai doan 2, chi Genus dinh nghia - genus.tcl khi MCU_POWER_INTENT=1):
//   module thanh day noi THANG (q = d). Clamp that do Genus chen tu UPF
//   (mcu_v2/upf/top_soc.upf: set_isolation ISO_ACC_LO / ISO_ACC_HI -location
//   parent) bang cell tu lam ISOLO/ISOHIx1_ASAP7_75t_R (upf/cells/). Giu ca hai
//   thi moi bit bi clamp HAI lan va check_power_structure / verifyPowerDomain
//   khong nhan ra cell AND/OR o day la isolation. Gia tri clamp trong UPF PHAI
//   khop tham so CLAMP o top_soc.v (pready/pslverr = 1, con lai = 0).
// =============================================================================
module pd_iso_cell #(
    parameter         W     = 1,
    parameter [W-1:0] CLAMP = {W{1'b0}}
)(
    input  wire [W-1:0] d,
    input  wire         iso,
    output wire [W-1:0] q
);
`ifdef MCU_UPF
    assign q = d;
`else
    assign q = iso ? CLAMP : d;
`endif
endmodule
