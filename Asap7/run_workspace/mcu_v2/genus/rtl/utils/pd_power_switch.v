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
//   SYNTHESIS: ack = en, khong co flop nao. Giai doan 2 (UPF + Innovus) thay
//              module nay bang chuoi cell switch that, ack lay tu cuoi chuoi.
// =============================================================================
module pd_power_switch #(
    parameter ACK_DELAY = 8
)(
    input  wire clk,
    input  wire i_en,
    output wire o_ack,
    output wire o_supply_on
);

`ifdef SYNTHESIS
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
