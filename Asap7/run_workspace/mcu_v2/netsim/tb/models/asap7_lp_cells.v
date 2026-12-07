// =============================================================================
// Model Verilog CHI CHO NETSIM cua 3 cell low-power tu lam (mcu_v2/upf/cells,
// MCU_POWER_INTENT=1).  ASAP7 khong co cell nay nen $STDCELL_ROOT/Verilog khong
// co model; chuc nang chep tu function cua asap7_lp_cells_RVT_TT_ccs_hand.lib.
// Khong mo hinh nguon: switch luon "dong" (VDD_ACC song), isolation chi la cong
// logic - netsim khong kiem chuoi tat/bat mien PD_ACC (do la viec cua RTL sim).
// Tre lay tu SDF (IOPATH), mac dinh 0 khi khong annotate.
// =============================================================================
`timescale 1ns / 1ps
`celldefine
module ISOLOx1_ASAP7_75t_R (input A, input ISO, output Y);
    assign Y = A & ~ISO;
    specify
        (A *> Y) = (0, 0);
        (ISO *> Y) = (0, 0);
    endspecify
endmodule
`endcelldefine

`celldefine
module ISOHIx1_ASAP7_75t_R (input A, input ISO, output Y);
    assign Y = A | ISO;
    specify
        (A *> Y) = (0, 0);
        (ISO *> Y) = (0, 0);
    endspecify
endmodule
`endcelldefine

`celldefine
module HDRSWx1_ASAP7_75t_R (input NSLEEPIN, output NSLEEPOUT);
    assign NSLEEPOUT = NSLEEPIN;
    specify
        (NSLEEPIN *> NSLEEPOUT) = (0, 0);
    endspecify
endmodule
`endcelldefine
