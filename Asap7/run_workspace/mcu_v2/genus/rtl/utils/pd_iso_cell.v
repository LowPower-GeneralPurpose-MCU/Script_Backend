`timescale 1ns / 1ps

// =============================================================================
// MODULE: pd_iso_cell
// Cell isolation (clamp) dat o phia MIEN SONG, tren moi tin hieu di RA khoi mot
// mien nguon co the tat.
//
//   iso = 1 : q = CLAMP (bat ke d la gi, ke ca X khi mien mat nguon)
//   iso = 0 : q = d
//
// ASAP7 khong co cell isolation rieng, nen ve mat logic day la AND (clamp 0)
// hoac OR (clamp 1). Giai doan 2 se khai bao instance nay trong UPF
// (set_isolation ... -location parent) va dat dont_touch de Genus khong toi uu
// no lan vao logic xung quanh.
// =============================================================================
module pd_iso_cell #(
    parameter         W     = 1,
    parameter [W-1:0] CLAMP = {W{1'b0}}
)(
    input  wire [W-1:0] d,
    input  wire         iso,
    output wire [W-1:0] q
);
    assign q = iso ? CLAMP : d;
endmodule
