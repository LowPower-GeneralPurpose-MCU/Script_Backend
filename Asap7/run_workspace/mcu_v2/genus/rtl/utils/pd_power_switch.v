`timescale 1ns / 1ps

// =============================================================================
// MODULE: pd_power_switch
// Mo hinh chuoi power switch (header PMOS) cua mot mien nguon.
//
// Trong chip that day la mot chuoi cell switch noi daisy-chain: `en` di vao cell
// dau, `ack` lay o cell cuoi, nen ack len / xuong TRE so voi en - do la thoi
// gian de VDD ao cua mien sac / xa xong.
//
//   Mo phong : ack = en tre ACK_DELAY chu ky clk (ca khi bat lan khi tat).
//              Khong co reset: switch la phan cung vat ly, warm reset khong
//              lam no doi trang thai. Dau mo phong chuoi = 0 (mien chua co
//              nguon), nen ngay ca sau POR mien cung phai di qua chuoi bat.
//              o_supply_on = en & ack: nguon cua mien CHI coi la on dinh khi
//              switch dang dong VA chuoi da bao xong. Luc dang sac (en=1,
//              ack=0) hay dang xa (en=0) deu coi la KHONG co nguon -> wrapper
//              cua mien ep dau ra thanh X (pd_acc.v).
//
//   SYNTHESIS: ack = en, khong co flop nao (Vivado / Genus khong UPF).
//
//   MCU_UPF  : giai doan 2 (chi Genus dinh nghia khi MCU_POWER_INTENT=1).
//              Chuoi switch that do Innovus chen (addPowerSwitch +
//              rechainPowerSwitch, KHOI 8B): en = acc_pwr_en vao cell dau,
//              ack = acc_pwr_ack ra tu cell cuoi. Truoc do net ack phai co
//              MOT driver rieng de Genus khong gop acc_pwr_ack vao acc_pwr_en
//              (assign o_ack = i_en se lam hai net thanh mot, Innovus khong
//              tach ra duoc). Driver do la BUFx2 giu cho u_ack_ph - genus.tcl
//              dat .preserve, Innovus KHOI 8B xoa no roi noi chuoi switch vao.
//              Hierarchy u_sw_acc duoc giu (genus.tcl PRESERVE_MODULES) de ten
//              u_sw_acc/u_ack_ph va hai net top acc_pwr_en / acc_pwr_ack co
//              dinh. o_supply_on chi dung trong mo phong -> hang 1.
// =============================================================================
module pd_power_switch #(
    parameter ACK_DELAY = 8
)(
    input  wire clk,
    input  wire i_en,
    output wire o_ack,
    output wire o_supply_on
);

`ifdef MCU_UPF
    BUFx2_ASAP7_75t_R u_ack_ph (.A(i_en), .Y(o_ack));
    assign o_supply_on = 1'b1;
`elsif SYNTHESIS
    assign o_ack       = i_en;
    assign o_supply_on = i_en;
`else
    reg [ACK_DELAY-1:0] chain = {ACK_DELAY{1'b0}};
    always @(posedge clk)
        chain <= {chain[ACK_DELAY-2:0], i_en};

    assign o_ack       = chain[ACK_DELAY-1];
    assign o_supply_on = i_en & o_ack;
`endif

endmodule
