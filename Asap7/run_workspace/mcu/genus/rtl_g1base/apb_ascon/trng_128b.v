`timescale 1ns/1ps
// =============================================================================
// TRNG 128-bit Chuan Rajski et al. (IEEE TCAD 2023, Table I - G128)
//
// Kien truc:
//   1. RingOscillator (ro): 11 tang dao (1 NAND2 + 10 NOT) - phat jitter pha
//      vat ly. Xuat 7 tap phan bo deu quanh vong (#IN = 7 dung Table I G128).
//      Ho tro 3 nhanh compile:
//        - `ifdef XILINX : LUT6 nguyen thuy cua Xilinx UltraScale+ (KV260)
//        - `elsif ASAP7  : Standard cell NAND2x1_ASAP7_75t_R / INVx1_ASAP7_75t_R
//        - `else         : Mo hinh hanh vi co tre 50 ps/tang cho mo phong XSim
//                          (co tuy chon `TRNG_SIM_JITTER de bom nhieu Gaussian)
//   2. RingGenerator (rg): True 128-bit Ring Generator (2 hang FF vong tron,
//      KHONG phai Galois LFSR). 3 day phan hoi long nhau khong cat nhau:
//        - stateReg[15]  <- stateReg[14]  ^ stateReg[113]  (bao 99 FF)
//        - stateReg[33]  <- stateReg[32]  ^ stateReg[94]   (bao 62 FF)
//        - stateReg[48]  <- stateReg[47]  ^ stateReg[80]   (bao 33 FF)
//      Da thuc dac trung da kiem chung tren GF(2):
//        G128(x) = x^128 + x^95 + x^66 + x^29 + 1 (Primitive, chu ky 2^128 - 1)
//      7 diem tiem jitter RO vao hang tren (64..127), khong trung nguon feedback:
//        stateReg[69, 78, 87, 96, 105, 114, 123]
//   3. Bo dem & chot ket qua (trng_128b):
//      - Tich luy du WAIT_CYCLES = 2048 chu ky (2^11 theo Rajski Section III).
//      - Chot cung `rand_out <= rg_state` khi dat 2048 chu ky va giu `valid=1`
//        de CPU doc 4 thanh ghi APB (0x70..0x7C) dong nhat, khong bi torn-read.
//      - Lay mau moi: phan mem nhay `reset` (TRNG_RST) hoac tat/bat `enable`.
//
// Tuong thich 100% voi apb_ascon.v, rtl_filelist.tcl va kv260_trng_impl.xdc
// (ten instance `ro` giu nguyen de khop filter "*u_trng/ro/*").
// =============================================================================

module trng_128b #(
    parameter integer WAIT_CYCLES = 2048
)(
    input  wire         clock,
    input  wire         reset,      // Active HIGH reset (~PRESETn | TRNG_RST)
    input  wire         enable,     // Active HIGH enable (TRNG_EN)
    output reg          valid,      // 1 khi da chot xong mau 128-bit moi
    output reg  [127:0] rand_out    // Mau 128-bit da chot on dinh cho APB
);

    wire [6:0]   ro_taps;
    wire [127:0] rg_state;
    reg  [11:0]  wait_cnt;

    wire trng_rst = reset | (~enable);
    wire ro_en    = enable & (~reset);

    // -------------------------------------------------------------------------
    // Bo dem tich luy 2048 chu ky (2^11) va chot an toan 128-bit rand_out
    // -------------------------------------------------------------------------
    always @(posedge clock) begin
        if (trng_rst) begin
            wait_cnt <= 12'd0;
            valid    <= 1'b0;
            rand_out <= 128'h0;
        end else if (!valid) begin
            if (wait_cnt == WAIT_CYCLES[11:0] - 12'd1) begin
                valid    <= 1'b1;
                rand_out <= rg_state;
            end else begin
                wait_cnt <= wait_cnt + 12'd1;
            end
        end
    end

    // -------------------------------------------------------------------------
    // Ring Oscillator 11 tang (instance name `ro` khop XDC *u_trng/ro/*)
    // -------------------------------------------------------------------------
    RingOscillator ro (
        .io_i_en  (ro_en),
        .io_o_out (ro_taps)
    );

    // -------------------------------------------------------------------------
    // True 128-bit Ring Generator chuan Rajski G128
    // -------------------------------------------------------------------------
    RingGenerator rg (
        .clock       (clock),
        .reset       (reset),
        .io_i_rst    (~enable),
        .io_i_inject (ro_taps),
        .io_o_state  (rg_state)
    );

endmodule


// =============================================================================
// NATIVE 128-BIT TRUE RING GENERATOR (RAJSKI G128)
// Polynomial: G128(x) = x^128 + x^95 + x^66 + x^29 + 1 (Primitive over GF(2))
//
// Cau truc 2 hang vong tron (racetrack):
//   - Hang duoi (0..63): chua 3 day phan hoi long nhau khong cat nhau tu hang tren:
//       15 <- 113, 33 <- 94, 48 <- 80 (moi day fan-out = 1, khong cat nhau)
//   - Hang tren (64..127): chua 7 diem tiem jitter RO cach deu:
//       69, 78, 87, 96, 105, 114, 123
// =============================================================================
(* KEEP_HIERARCHY = "yes", DONT_TOUCH = "yes" *)
module RingGenerator (
    input  wire         clock,
    input  wire         reset,
    input  wire         io_i_rst,
    input  wire [6:0]   io_i_inject,
    output wire [127:0] io_o_state
);

    (* DONT_TOUCH = "yes", KEEP = "true" *) reg [127:0] stateReg;
    wire [127:0] next_state;
    wire         rg_clr = reset | io_i_rst;

    // -------------------------------------------------------------------------
    // Mang noi vong tron (k nhan tu k-1 mod 128) + 3 day phan hoi + 7 tap RO
    // -------------------------------------------------------------------------
    genvar i;
    generate
        for (i = 0; i < 128; i = i + 1) begin : gen_ring
            wire prev_bit = (i == 0) ? stateReg[127] : stateReg[i - 1];

            // 3 day phan hoi long nhau (hang duoi 0..63 nhan tu hang tren 64..127)
            if (i == 15) begin : gen_fb_99
                assign next_state[i] = prev_bit ^ stateReg[113];
            end else if (i == 33) begin : gen_fb_62
                assign next_state[i] = prev_bit ^ stateReg[94];
            end else if (i == 48) begin : gen_fb_33
                assign next_state[i] = prev_bit ^ stateReg[80];
            // 7 diem tiem jitter RO vao hang tren (64..127), #IN = 7 chuan Table I
            end else if (i == 69) begin : gen_inj_0
                assign next_state[i] = prev_bit ^ io_i_inject[0];
            end else if (i == 78) begin : gen_inj_1
                assign next_state[i] = prev_bit ^ io_i_inject[1];
            end else if (i == 87) begin : gen_inj_2
                assign next_state[i] = prev_bit ^ io_i_inject[2];
            end else if (i == 96) begin : gen_inj_3
                assign next_state[i] = prev_bit ^ io_i_inject[3];
            end else if (i == 105) begin : gen_inj_4
                assign next_state[i] = prev_bit ^ io_i_inject[4];
            end else if (i == 114) begin : gen_inj_5
                assign next_state[i] = prev_bit ^ io_i_inject[5];
            end else if (i == 123) begin : gen_inj_6
                assign next_state[i] = prev_bit ^ io_i_inject[6];
            end else begin : gen_shift
                assign next_state[i] = prev_bit;
            end
        end
    endgenerate

    always @(posedge clock) begin
        if (rg_clr) begin
            stateReg <= 128'h0;
        end else begin
            stateReg <= next_state;
        end
    end

    assign io_o_state = stateReg;

endmodule


// =============================================================================
// 11-STAGE GATED RING OSCILLATOR (1 NAND2 + 10 NOT)
// Rajski et al. 2023 Table I: 11-inverter RO, trich 7 tap (#IN = 7) deu quanh vong
// =============================================================================
(* KEEP_HIERARCHY = "yes", DONT_TOUCH = "yes" *)
module RingOscillator (
    input  wire       io_i_en,
    output wire [6:0] io_o_out
);

    (* ALLOW_COMBINATORIAL_LOOPS = "true", DONT_TOUCH = "yes", KEEP = "true" *)
    wire [10:0] ro_w;

    // Tang 0: Cong NAND2 dieu khien bat/tat vong dao dong
    xilinx_nand ro_nand_gate_0 (
        .io_i0  (io_i_en),
        .io_i1  (ro_w[10]),
        .io_out (ro_w[0])
    );

    // Tang 1..10: 10 cong dao NOT mac noi tiep -> tong 11 tang dao (so le)
    genvar s;
    generate
        for (s = 0; s < 10; s = s + 1) begin : gen_inv
            xilinx_not ro_not_gate (
                .io_i0  (ro_w[s]),
                .io_out (ro_w[s + 1])
            );
        end
    endgenerate

    // Trich 7 tap pha trai deu quanh vong 11 tang (0, 2, 3, 5, 7, 8, 10)
    assign io_o_out = {
        ro_w[10],
        ro_w[8],
        ro_w[7],
        ro_w[5],
        ro_w[3],
        ro_w[2],
        ro_w[0]
    };

endmodule


(* KEEP_HIERARCHY = "yes", DONT_TOUCH = "yes" *)
module xilinx_nand (
    input  wire io_i0,
    input  wire io_i1,
    output wire io_out
);
    xilinx_primitive_nand inst (
        .i0  (io_i0),
        .i1  (io_i1),
        .out (io_out)
    );
endmodule


(* KEEP_HIERARCHY = "yes", DONT_TOUCH = "yes" *)
module xilinx_not (
    input  wire io_i0,
    output wire io_out
);
    xilinx_primitive_not inst (
        .i0  (io_i0),
        .out (io_out)
    );
endmodule


// =============================================================================
// LEAF CELL PRIMITIVES - chon bang `define luc doc RTL:
//   XILINX : LUT6 (Vivado UltraScale+ KV260) kem DONT_TOUCH chong cat got
//   ASAP7  : Standard cell ASAP7 (Genus/Innovus kem set_db .preserve)
//   else   : Mo hinh co tre 50 ps/tang cho mo phong XSim/ModelSim (khong treo)
// =============================================================================
(* KEEP_HIERARCHY = "yes", DONT_TOUCH = "yes" *)
module xilinx_primitive_nand (
    input  wire i0,
    input  wire i1,
    output wire out
);
`ifdef XILINX
    (* DONT_TOUCH = "yes", KEEP = "true" *) wire w0;
    (* DONT_TOUCH = "yes", KEEP = "true" *) wire w1;
    (* DONT_TOUCH = "yes", KEEP = "true" *) wire w2;
    (* DONT_TOUCH = "yes" *)
    LUT6 #(
        .INIT(64'h0000000000000007)  // O = ~(I0 & I1)
    ) LUT6_inst (
        .O  (w2),
        .I0 (w0),
        .I1 (w1),
        .I2 (1'b0),
        .I3 (1'b0),
        .I4 (1'b0),
        .I5 (1'b0)
    );
    assign w0  = i0;
    assign w1  = i1;
    assign out = w2;
`elsif ASAP7
    NAND2x1_ASAP7_75t_R u_cell (.A(i0), .B(i1), .Y(out));
`elsif TRNG_SIM_JITTER
    reg out_r = 1'b1;
    integer seed = 32'h13579BDF;
    real dly_ns;
    always @(i0 or i1) begin
        // Tre trung binh 50 ps +/- jitter ngau nhien (chi dung trong testbench)
        dly_ns = 0.050 + ($dist_normal(seed, 0, 8) / 1000.0);
        if (dly_ns < 0.015) dly_ns = 0.015;
        #(dly_ns) out_r = ~(i0 & i1);
    end
    assign out = out_r;
`else
    assign #0.05 out = ~(i0 & i1);
`endif
endmodule


(* KEEP_HIERARCHY = "yes", DONT_TOUCH = "yes" *)
module xilinx_primitive_not (
    input  wire i0,
    output wire out
);
`ifdef XILINX
    (* DONT_TOUCH = "yes", KEEP = "true" *) wire w0;
    (* DONT_TOUCH = "yes", KEEP = "true" *) wire w1;
    (* DONT_TOUCH = "yes" *)
    LUT6 #(
        .INIT(64'h0000000000000001)  // O = ~I0
    ) LUT6_inst (
        .O  (w1),
        .I0 (w0),
        .I1 (1'b0),
        .I2 (1'b0),
        .I3 (1'b0),
        .I4 (1'b0),
        .I5 (1'b0)
    );
    assign w0  = i0;
    assign out = w1;
`elsif ASAP7
    INVx1_ASAP7_75t_R u_cell (.A(i0), .Y(out));
`elsif TRNG_SIM_JITTER
    reg out_r = 1'b0;
    integer seed = 32'h2468ACE1;
    real dly_ns;
    always @(i0) begin
        dly_ns = 0.050 + ($dist_normal(seed, 0, 8) / 1000.0);
        if (dly_ns < 0.015) dly_ns = 0.015;
        #(dly_ns) out_r = ~i0;
    end
    assign out = out_r;
`else
    assign #0.05 out = ~i0;
`endif
endmodule
