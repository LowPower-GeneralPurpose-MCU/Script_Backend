// chip_top.v - sinh boi gen_chip_top.py tu io_assign.csv + Asap7/run_workspace/mcu_v2/genus/rtl/top_soc.v;
// khong sua tay.  Pad ring asap7_iolib + core top_soc (mcu_v2).
// SDRAM khong ra pad: output sdram_* de ho, sdram_dq_i buoc 0 bang TIELO.
// Filler khong co trong netlist (Innovus addIoFiller).
module chip_top (
    RTC_CLK,
    RST_N,
    TCK,
    TRST_N,
    CLK,
    TMS,
    TDI,
    TDO,
    PA0,
    PA1,
    PA2,
    PA3,
    PA4,
    PA5,
    PA6,
    PA7,
    PA8,
    PA9,
    PA10,
    PA11,
    PA12,
    PA13,
    PA14,
    PA25,
    PA24,
    PA23,
    PA22,
    PA21,
    PA20,
    PA19,
    PA18,
    PA17,
    PA16,
    PA15,
    FLASH_IO3,
    FLASH_IO2,
    FLASH_IO1,
    FLASH_IO0,
    FLASH_CS_N,
    FLASH_SCK,
    PA31,
    PA30,
    PA29,
    PA28,
    PA27,
    PA26,
    VDD,
    VDDIO,
    VSS
);
    input  RTC_CLK;
    input  RST_N;
    input  TCK;
    input  TRST_N;
    input  CLK;
    input  TMS;
    input  TDI;
    output TDO;
    inout  PA0;
    inout  PA1;
    inout  PA2;
    inout  PA3;
    inout  PA4;
    inout  PA5;
    inout  PA6;
    inout  PA7;
    inout  PA8;
    inout  PA9;
    inout  PA10;
    inout  PA11;
    inout  PA12;
    inout  PA13;
    inout  PA14;
    inout  PA25;
    inout  PA24;
    inout  PA23;
    inout  PA22;
    inout  PA21;
    inout  PA20;
    inout  PA19;
    inout  PA18;
    inout  PA17;
    inout  PA16;
    inout  PA15;
    inout  FLASH_IO3;
    inout  FLASH_IO2;
    inout  FLASH_IO1;
    inout  FLASH_IO0;
    output FLASH_CS_N;
    output FLASH_SCK;
    inout  PA31;
    inout  PA30;
    inout  PA29;
    inout  PA28;
    inout  PA27;
    inout  PA26;
    inout  VDD;
    inout  VDDIO;
    inout  VSS;

    // Net phia core: trung ten / do rong voi port cua top_soc.
    wire   clk;
    wire   rtc_clk;
    wire   rst_n;
    wire   tck;
    wire   trst_n;
    wire   tms;
    wire   tdi;
    wire   tdo;
    wire   [31:0] pad_in;
    wire   [31:0] pad_out;
    wire   [31:0] pad_oe;
    wire   flash_sck;
    wire   flash_cs_n;
    wire   [3:0] flash_io_i;
    wire   [3:0] flash_io_o;
    wire   [3:0] flash_io_oe;
    wire   sdram_tie_lo;

    IO_VDDIO u_pad_VDDIO_S0 (
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_VSS u_pad_VSS_S0 (
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_IN u_pad_RTC_CLK (
        .PAD(RTC_CLK),
        .Y(rtc_clk),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_IN u_pad_RST_N (
        .PAD(RST_N),
        .Y(rst_n),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_IN u_pad_TCK (
        .PAD(TCK),
        .Y(tck),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_IN u_pad_TRST_N (
        .PAD(TRST_N),
        .Y(trst_n),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_VDD u_pad_VDD_S (
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_VSS u_pad_VSS_S1 (
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_IN u_pad_CLK (
        .PAD(CLK),
        .Y(clk),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_IN u_pad_TMS (
        .PAD(TMS),
        .Y(tms),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_IN u_pad_TDI (
        .PAD(TDI),
        .Y(tdi),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_OUT u_pad_TDO (
        .PAD(TDO),
        .A(tdo),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_VDDIO u_pad_VDDIO_S1 (
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_VSS u_pad_VSS_S2 (
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA0 (
        .PAD(PA0),
        .A(pad_out[0]),
        .OE(pad_oe[0]),
        .Y(pad_in[0]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA1 (
        .PAD(PA1),
        .A(pad_out[1]),
        .OE(pad_oe[1]),
        .Y(pad_in[1]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA2 (
        .PAD(PA2),
        .A(pad_out[2]),
        .OE(pad_oe[2]),
        .Y(pad_in[2]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA3 (
        .PAD(PA3),
        .A(pad_out[3]),
        .OE(pad_oe[3]),
        .Y(pad_in[3]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA4 (
        .PAD(PA4),
        .A(pad_out[4]),
        .OE(pad_oe[4]),
        .Y(pad_in[4]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA5 (
        .PAD(PA5),
        .A(pad_out[5]),
        .OE(pad_oe[5]),
        .Y(pad_in[5]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA6 (
        .PAD(PA6),
        .A(pad_out[6]),
        .OE(pad_oe[6]),
        .Y(pad_in[6]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_VDDIO u_pad_VDDIO_E0 (
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_VSS u_pad_VSS_E0 (
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA7 (
        .PAD(PA7),
        .A(pad_out[7]),
        .OE(pad_oe[7]),
        .Y(pad_in[7]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA8 (
        .PAD(PA8),
        .A(pad_out[8]),
        .OE(pad_oe[8]),
        .Y(pad_in[8]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA9 (
        .PAD(PA9),
        .A(pad_out[9]),
        .OE(pad_oe[9]),
        .Y(pad_in[9]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA10 (
        .PAD(PA10),
        .A(pad_out[10]),
        .OE(pad_oe[10]),
        .Y(pad_in[10]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_VDD u_pad_VDD_E (
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_VSS u_pad_VSS_E1 (
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA11 (
        .PAD(PA11),
        .A(pad_out[11]),
        .OE(pad_oe[11]),
        .Y(pad_in[11]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA12 (
        .PAD(PA12),
        .A(pad_out[12]),
        .OE(pad_oe[12]),
        .Y(pad_in[12]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA13 (
        .PAD(PA13),
        .A(pad_out[13]),
        .OE(pad_oe[13]),
        .Y(pad_in[13]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA14 (
        .PAD(PA14),
        .A(pad_out[14]),
        .OE(pad_oe[14]),
        .Y(pad_in[14]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA25 (
        .PAD(PA25),
        .A(pad_out[25]),
        .OE(pad_oe[25]),
        .Y(pad_in[25]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA24 (
        .PAD(PA24),
        .A(pad_out[24]),
        .OE(pad_oe[24]),
        .Y(pad_in[24]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA23 (
        .PAD(PA23),
        .A(pad_out[23]),
        .OE(pad_oe[23]),
        .Y(pad_in[23]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_VDDIO u_pad_VDDIO_N1 (
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_VSS u_pad_VSS_N2 (
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA22 (
        .PAD(PA22),
        .A(pad_out[22]),
        .OE(pad_oe[22]),
        .Y(pad_in[22]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA21 (
        .PAD(PA21),
        .A(pad_out[21]),
        .OE(pad_oe[21]),
        .Y(pad_in[21]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA20 (
        .PAD(PA20),
        .A(pad_out[20]),
        .OE(pad_oe[20]),
        .Y(pad_in[20]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA19 (
        .PAD(PA19),
        .A(pad_out[19]),
        .OE(pad_oe[19]),
        .Y(pad_in[19]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_VDD u_pad_VDD_N (
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_VSS u_pad_VSS_N1 (
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA18 (
        .PAD(PA18),
        .A(pad_out[18]),
        .OE(pad_oe[18]),
        .Y(pad_in[18]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA17 (
        .PAD(PA17),
        .A(pad_out[17]),
        .OE(pad_oe[17]),
        .Y(pad_in[17]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA16 (
        .PAD(PA16),
        .A(pad_out[16]),
        .OE(pad_oe[16]),
        .Y(pad_in[16]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_VDDIO u_pad_VDDIO_N0 (
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_VSS u_pad_VSS_N0 (
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA15 (
        .PAD(PA15),
        .A(pad_out[15]),
        .OE(pad_oe[15]),
        .Y(pad_in[15]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_FLASH_IO3 (
        .PAD(FLASH_IO3),
        .A(flash_io_o[3]),
        .OE(flash_io_oe[3]),
        .Y(flash_io_i[3]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_FLASH_IO2 (
        .PAD(FLASH_IO2),
        .A(flash_io_o[2]),
        .OE(flash_io_oe[2]),
        .Y(flash_io_i[2]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_FLASH_IO1 (
        .PAD(FLASH_IO1),
        .A(flash_io_o[1]),
        .OE(flash_io_oe[1]),
        .Y(flash_io_i[1]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_FLASH_IO0 (
        .PAD(FLASH_IO0),
        .A(flash_io_o[0]),
        .OE(flash_io_oe[0]),
        .Y(flash_io_i[0]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_OUT u_pad_FLASH_CS_N (
        .PAD(FLASH_CS_N),
        .A(flash_cs_n),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_OUT u_pad_FLASH_SCK (
        .PAD(FLASH_SCK),
        .A(flash_sck),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_VSS u_pad_VSS_W1 (
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_VDD u_pad_VDD_W (
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA31 (
        .PAD(PA31),
        .A(pad_out[31]),
        .OE(pad_oe[31]),
        .Y(pad_in[31]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA30 (
        .PAD(PA30),
        .A(pad_out[30]),
        .OE(pad_oe[30]),
        .Y(pad_in[30]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA29 (
        .PAD(PA29),
        .A(pad_out[29]),
        .OE(pad_oe[29]),
        .Y(pad_in[29]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_VSS u_pad_VSS_W0 (
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_VDDIO u_pad_VDDIO_W0 (
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA28 (
        .PAD(PA28),
        .A(pad_out[28]),
        .OE(pad_oe[28]),
        .Y(pad_in[28]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA27 (
        .PAD(PA27),
        .A(pad_out[27]),
        .OE(pad_oe[27]),
        .Y(pad_in[27]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_BIDIR u_pad_PA26 (
        .PAD(PA26),
        .A(pad_out[26]),
        .OE(pad_oe[26]),
        .Y(pad_in[26]),
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_CORNER u_corner_SW (
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_CORNER u_corner_SE (
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_CORNER u_corner_NE (
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );
    IO_CORNER u_corner_NW (
        .VDD(VDD),
        .VDDIO(VDDIO),
        .VSS(VSS)
    );

    TIELOx1_ASAP7_75t_R u_tie_sdram_dq (.L(sdram_tie_lo));

    top_soc u_core (
        .clk(clk),
        .rtc_clk(rtc_clk),
        .rst_n(rst_n),
        .tck(tck),
        .trst_n(trst_n),
        .tms(tms),
        .tdi(tdi),
        .tdo(tdo),
        .pad_in(pad_in),
        .pad_out(pad_out),
        .pad_oe(pad_oe),
        .flash_sck(flash_sck),
        .flash_cs_n(flash_cs_n),
        .flash_io_i(flash_io_i),
        .flash_io_o(flash_io_o),
        .flash_io_oe(flash_io_oe),
        .sdram_clk(),
        .sdram_cke(),
        .sdram_cs_n(),
        .sdram_ras_n(),
        .sdram_cas_n(),
        .sdram_we_n(),
        .sdram_ba(),
        .sdram_addr(),
        .sdram_dq_i({sdram_tie_lo, sdram_tie_lo, sdram_tie_lo, sdram_tie_lo, sdram_tie_lo, sdram_tie_lo, sdram_tie_lo, sdram_tie_lo, sdram_tie_lo, sdram_tie_lo, sdram_tie_lo, sdram_tie_lo, sdram_tie_lo, sdram_tie_lo, sdram_tie_lo, sdram_tie_lo}),
        .sdram_dq_o(),
        .sdram_dq_oe(),
        .sdram_dqm()
    );
endmodule
