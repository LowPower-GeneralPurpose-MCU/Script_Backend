`timescale 1ns / 1ps
// =============================================================================
// tb_jtag_dtm.sv - test block-level cho debug/rv_jtag_dtm.v (ABITS = 7 nhu
// top_soc.u_jtag_dtm).
//     COV=1 ./run_block_sim.sh jtag_dtm
//
// Testbench bit-bang TAP THAT (tck 10 MHz, TDI/TMS doi khi tck thap, TDO lay mau
// truoc canh len).  Phia DMI la mo hinh Debug Module chay clk_sys 250 MHz: dong
// bo dmi_req_valid qua 3FF, tre co the chinh, giu resp_valid toi khi req ha -
// cung kieu handshake 4 pha voi rv_debug_module_sba trong SoC.
//
//   T1  reset trst_n / TMS=1 x5, IDCODE mac dinh
//   T2  IR capture 00001, IR qua pause
//   T3  IDCODE + du lieu TDI tre 32 bit
//   T4  DTMCS gia tri
//   T5  DMI ghi/doc, toggle addr/data, op reserved 3
//   T6  busy: capture op=3, sticky, nop khi ban, dmireset, TLR
//   T7  dmi_resp_op = 2 (failed), dmihardreset (khong hien thuc)
//   T8  BYPASS 0x1F va IR khong hop le
//   T9  canh chuyen TAP con lai (pause, E2->U, scan 0 bit, SDS->SIS->TLR)
//   T10 trst_n giua lenh DMI
//   T11 tra loi dung chu ky UDR; ngau nhien tre tra loi
//   T12 tiem loi busy_captured (nhanh phong ve)
// =============================================================================
module tb_jtag_dtm;
    localparam real TCK_P = 100.0;
    localparam real SYS_P = 4.0;
    localparam integer AB = 7;
    localparam integer DW = AB + 34;            // 41 bit DMI
    localparam [31:0] IDCODE = 32'h10e31913;

    localparam [3:0] TLR=4'h0, RTI=4'h1, SDS=4'h2, CDR=4'h3, SDR=4'h4, E1D=4'h5, PDR=4'h6, E2D=4'h7,
                     UDR=4'h8, SIS=4'h9, CIR=4'hA, SIR=4'hB, E1I=4'hC, PIR=4'hD, E2I=4'hE, UIR=4'hF;

    reg tck = 0, trst_n = 0, tms = 1, tdi = 0;
    wire tdo;
    wire          dmi_req_valid;
    wire [AB-1:0] dmi_req_addr;
    wire [31:0]   dmi_req_data;
    wire [1:0]    dmi_req_op;
    reg           dmi_resp_valid = 0;
    reg  [31:0]   dmi_resp_data = 0;
    reg  [1:0]    dmi_resp_op = 0;

    rv_jtag_dtm #(.ABITS(AB)) dut (
        .tck(tck), .trst_n(trst_n), .tms(tms), .tdi(tdi), .tdo(tdo),
        .dmi_req_valid(dmi_req_valid), .dmi_req_addr(dmi_req_addr), .dmi_req_data(dmi_req_data),
        .dmi_req_op(dmi_req_op), .dmi_resp_ready(1'b1), .dmi_resp_valid(dmi_resp_valid),
        .dmi_resp_data(dmi_resp_data), .dmi_resp_op(dmi_resp_op)
    );

    integer n_pass = 0, n_fail = 0;
    task automatic check(input bit ok, input string what);
        if (ok) n_pass++;
        else begin
            n_fail++;
            $display("[TB][FAIL] t=%0t %s", $time, what);
        end
    endtask

    // ---- Mo hinh Debug Module (mien clk_sys) ---------------------------------
    reg clk_sys = 0;
    always #(SYS_P / 2) clk_sys = ~clk_sys;

    reg  [31:0] regs [0:127];
    reg  [2:0]  rq_sync = 0;
    integer     resp_delay = 2;        // so chu ky clk_sys truoc khi tra loi
    bit         hold_resp = 0;         // giu tra loi toi khi tb tha
    reg  [1:0]  force_op = 2'd0;       // op tra ve
    integer     n_req = 0;             // so lenh DMI mo hinh nhan duoc
    reg  [AB-1:0] last_addr;
    reg  [31:0]   last_data;
    reg  [1:0]    last_op;
    integer     m_st = 0, m_cnt = 0;

    initial for (int i = 0; i < 128; i++) regs[i] = 32'h0;

    always @(posedge clk_sys) begin
        rq_sync <= {rq_sync[1:0], dmi_req_valid};
        case (m_st)
            0: if (rq_sync[2]) begin
                   n_req     <= n_req + 1;
                   last_addr <= dmi_req_addr; last_data <= dmi_req_data; last_op <= dmi_req_op;
                   if (dmi_req_op == 2'd2) regs[dmi_req_addr] <= dmi_req_data;
                   dmi_resp_data <= (dmi_req_op == 2'd1) ? regs[dmi_req_addr] : ~dmi_req_data;
                   m_cnt <= resp_delay; m_st <= 1;
               end
            1: if (!hold_resp) begin
                   if (m_cnt > 0) m_cnt <= m_cnt - 1;
                   else begin dmi_resp_valid <= 1; dmi_resp_op <= force_op; m_st <= 2; end
               end
            2: if (!rq_sync[2]) begin dmi_resp_valid <= 0; dmi_resp_op <= 2'd0; m_st <= 0; end
        endcase
    end

    // Dac ta TDO: chi doi o canh xuong tck
    always @(tdo) if (tck === 1'b1 && trst_n === 1'b1) check(0, "tdo doi khi tck = 1");

    // xcrg khong dem toggle dr_shift[31:9] (bit chi gan qua part-select): tb tu
    // dem canh 0->1 / 1->0 cua moi bit dr_shift de chung minh chung co lat.
    reg [AB+33:0] dr_prev, dr_rise = 0, dr_fall = 0;
    always @(posedge tck) begin
        #1;
        dr_rise |= ~dr_prev & dut.dr_shift;
        dr_fall |= dr_prev & ~dut.dr_shift;
        dr_prev = dut.dr_shift;
    end

    // ---- Bit-bang JTAG ---------------------------------------------------------
    task automatic tclk(input bit tms_v, input bit tdi_v, output bit tdo_v);
        tms = tms_v; tdi = tdi_v;
        #(TCK_P / 4); tdo_v = tdo;
        #(TCK_P / 4); tck = 1;
        #(TCK_P / 2); tck = 0;
    endtask
    task automatic t0(input bit tms_v);
        bit d;
        tclk(tms_v, 1'b0, d);
    endtask

    task automatic expect_state(input [3:0] s, input string what);
        check(dut.state === s, $sformatf("%s: TAP state = %h, mong %h", what, dut.state, s));
    endtask

    task automatic tap_reset();
        repeat (5) t0(1);
        expect_state(TLR, "TMS=1 x5");
        t0(0);   // RTI
    endtask

    // Shift IR tu RTI.  pause_at >= 0: sau bit do di E1I->PIR->PIR->E2I->SIR.
    // end_sds = 1: ket thuc o SDS (scan lien tiep), nguoc lai ve RTI.
    task automatic shift_ir(input [4:0] v, output [4:0] cap, input integer pause_at = -1, input bit end_sds = 0);
        bit o;
        t0(1); t0(1); t0(0); t0(0);           // SDS SIS CIR SIR
        for (int i = 0; i < 5; i++) begin
            if (i == pause_at && i != 4) begin
                tclk(1, v[i], o); cap[i] = o;  // -> E1I
                t0(0); t0(0);                  // PIR PIR
                expect_state(PIR, "IR pause");
                check(tdo === 1'b0, "tdo = 0 o PIR");
                t0(1); t0(0);                  // E2I SIR
            end else begin
                tclk(i == 4, v[i], o); cap[i] = o;
            end
        end
        t0(1);                                 // UIR
        if (end_sds) t0(1); else t0(0);
    endtask

    // Shift DR n bit (n <= 64).  from_sds = 1: dang o SDS.
    task automatic shift_dr(input integer n, input [63:0] din, output [63:0] dout,
                            input integer pause_at = -1, input bit end_sds = 0, input bit from_sds = 0);
        bit o;
        dout = 0;
        if (!from_sds) t0(1);                  // SDS
        t0(0); t0(0);                          // CDR SDR
        for (int i = 0; i < n; i++) begin
            if (i == pause_at && i != n - 1) begin
                tclk(1, din[i], o); dout[i] = o;
                t0(0); t0(0);
                expect_state(PDR, "DR pause");
                check(tdo === 1'b0, "tdo = 0 o PDR");
                t0(1); t0(0);                  // E2D SDR
            end else begin
                tclk(i == n - 1, din[i], o); dout[i] = o;
            end
        end
        t0(1);                                 // UDR
        if (end_sds) t0(1); else t0(0);
    endtask

    reg [4:0] cur_ir;
    task automatic set_ir(input [4:0] v);
        reg [4:0] c;
        shift_ir(v, c);
        check(c === 5'b00001, $sformatf("IR capture = %b", c));
        cur_ir = v;
    endtask

    // Scan DMI: tra ve {addr, data, op} capture
    task automatic dmi_scan(input [AB-1:0] a, input [31:0] d, input [1:0] op,
                            output [AB-1:0] ra, output [31:0] rd, output [1:0] rop,
                            input integer pause_at = -1, input bit end_sds = 0, input bit from_sds = 0);
        reg [63:0] o;
        shift_dr(DW, {23'b0, a, d, op}, o, pause_at, end_sds, from_sds);
        rop = o[1:0]; rd = o[33:2]; ra = o[DW-1:34];
    endtask

    // Cho lenh DMI ket thuc ca hai phia: chay tck o RTI (nhu debugger chen idle)
    task automatic wait_idle();
        int k = 0;
        check(dut.state === RTI, "wait_idle phai o RTI");
        while ((dmi_req_valid || dmi_resp_valid || m_st != 0) && k < 500) begin t0(0); k++; end
        check(k < 500, "wait_idle het gio");
        t0(0); t0(0);
    endtask

    task automatic read_dtmcs(output [31:0] v);
        reg [63:0] o;
        if (cur_ir !== 5'h10) set_ir(5'h10);
        shift_dr(32, 64'h0, o);
        v = o[31:0];
    endtask
    task automatic write_dtmcs(input [31:0] v);
        reg [63:0] o;
        if (cur_ir !== 5'h10) set_ir(5'h10);
        shift_dr(32, {32'h0, v}, o);
    endtask

    // Ghi + doc qua DMI, tra ve ket qua doc
    task automatic dmi_write(input [AB-1:0] a, input [31:0] d);
        reg [AB-1:0] ra; reg [31:0] rd; reg [1:0] rop;
        if (cur_ir !== 5'h11) set_ir(5'h11);
        dmi_scan(a, d, 2'd2, ra, rd, rop);
        check(rop === 2'd0, $sformatf("dmi_write %h: op capture = %0d", a, rop));
        wait_idle();
    endtask
    task automatic dmi_read(input [AB-1:0] a, output [31:0] d, output [1:0] op_o);
        reg [AB-1:0] ra; reg [31:0] rd; reg [1:0] rop;
        if (cur_ir !== 5'h11) set_ir(5'h11);
        dmi_scan(a, 32'h0, 2'd1, ra, rd, rop);
        wait_idle();
        dmi_scan(0, 32'h0, 2'd0, ra, d, op_o);
        check(ra === a, $sformatf("dmi_read: addr capture = %h, mong %h", ra, a));
    endtask

    // =========================================================================
    reg [63:0] o64;
    reg [31:0] v, d;
    reg [4:0]  c5;
    reg [1:0]  op;
    reg [AB-1:0] ra;
    integer n0;
    bit b;

    initial begin
        $display("=== tb_jtag_dtm ===");
        // ---------------- T1 reset --------------------------------------------
        $display("--- T1 reset");
        #(TCK_P * 2);
        check(tdo === 1'b0 && dmi_req_valid === 1'b0, "T1 trong reset: tdo = 0, dmi_req_valid = 0");
        expect_state(TLR, "T1 trst_n");
        trst_n = 1;
        t0(1); t0(0);                                       // TLR dung yen, RTI
        t0(0); expect_state(RTI, "T1 RTI dung yen");
        shift_dr(32, 64'h0, o64);
        check(o64[31:0] === IDCODE, $sformatf("T1 IR mac dinh IDCODE: %h", o64[31:0]));
        cur_ir = 5'h01;

        // ---------------- T2 IR capture / pause ---------------------------------
        $display("--- T2 IR");
        shift_ir(5'h10, c5, 2);
        check(c5 === 5'b00001, $sformatf("T2 IR capture qua pause = %b", c5));
        cur_ir = 5'h10;
        check(dut.ir === 5'h10, "T2 IR = DTMCS sau UIR");
        // TMS=1 x5 tu PIR: IR ve IDCODE
        t0(1); t0(1); t0(0); t0(0); t0(1); t0(0); t0(0);    // SDS SIS CIR SIR E1I PIR PIR
        expect_state(PIR, "T2 vao PIR");
        tap_reset(); cur_ir = 5'h01;
        check(dut.ir === 5'h01, "T2 TLR dua IR ve IDCODE");

        // ---------------- T3 IDCODE ---------------------------------------------
        $display("--- T3 IDCODE");
        set_ir(5'h01);
        shift_dr(64, 64'hA5C3_0F96_0000_0000, o64);
        check(o64[31:0] === IDCODE, $sformatf("T3 IDCODE = %h", o64[31:0]));
        check(o64[63:32] === 32'h0, $sformatf("T3 du lieu sau 32 bit = %h (TDI tre 32)", o64[63:32]));
        shift_dr(64, 64'h0000_0000_DEAD_BEEF, o64);
        check(o64[31:0] === IDCODE && o64[63:32] === 32'hDEAD_BEEF,
              $sformatf("T3 TDI xuat hien sau 32 bit: %h", o64));

        // ---------------- T4 DTMCS ----------------------------------------------
        $display("--- T4 DTMCS");
        read_dtmcs(v);
        check(v === 32'h0000_0071, $sformatf("T4 DTMCS = %h (version 1, abits 7, idle 0, dmistat 0)", v));
        write_dtmcs(32'hFFFE_FFFF);   // moi bit tru dmireset: khong anh huong
        read_dtmcs(v);
        check(v === 32'h0000_0071, $sformatf("T4 DTMCS sau ghi rac = %h", v));

        // ---------------- T5 DMI ghi/doc ----------------------------------------
        $display("--- T5 DMI");
        begin
            reg [AB-1:0] adr [0:3];
            reg [31:0]   pat [0:3];
            adr[0] = 7'h7F; adr[1] = 7'h00; adr[2] = 7'h55; adr[3] = 7'h2A;
            pat[0] = 32'hFFFF_FFFF; pat[1] = 32'h0000_0000; pat[2] = 32'hAAAA_AAAA; pat[3] = 32'h5555_5555;
            for (int i = 0; i < 4; i++) begin
                n0 = n_req;
                dmi_write(adr[i], pat[i]);
                check(n_req == n0 + 1 && last_addr === adr[i] && last_data === pat[i] && last_op === 2'd2,
                      $sformatf("T5 ghi %h = %h: DM thay addr %h data %h op %0d (%0d lenh)",
                                adr[i], pat[i], last_addr, last_data, last_op, n_req - n0));
            end
            for (int i = 0; i < 4; i++) begin
                dmi_read(adr[i], d, op);
                check(d === pat[i] && op === 2'd0, $sformatf("T5 doc %h = %h op %0d", adr[i], d, op));
                check(last_op === 2'd1, "T5 DM thay op = 1");
            end
            // doi chieu: dao mau
            for (int i = 0; i < 4; i++) begin
                dmi_write(adr[i], ~pat[i]);
                dmi_read(adr[i], d, op);
                check(d === ~pat[i], $sformatf("T5 doc dao %h = %h", adr[i], d));
            end
        end
        // op reserved 3: DTM chuyen thang xuong DM
        n0 = n_req;
        dmi_scan(7'h12, 32'h1234_5678, 2'd3, ra, d, op);
        wait_idle();
        check(n_req == n0 + 1 && last_op === 2'd3, "T5 op 3 duoc chuyen xuong DM");
        // nop khong phat lenh
        n0 = n_req;
        dmi_scan(7'h12, 32'h0, 2'd0, ra, d, op);
        wait_idle();
        check(n_req == n0, "T5 nop khong phat lenh");
        check(ra === 7'h12 && d === ~32'h1234_5678 && op === 2'd0, $sformatf("T5 capture sau op 3: %h %h %0d", ra, d, op));

        // ---------------- T6 busy ---------------------------------------------------
        $display("--- T6 busy");
        dmi_write(7'h04, 32'hCAFE_0004);
        hold_resp = 1;
        n0 = n_req;
        dmi_scan(7'h04, 32'h0, 2'd1, ra, d, op);              // read, giu tra loi
        check(op === 2'd0, "T6 scan dau khong ban");
        // nop khi ban: capture 3, khong dat sticky
        dmi_scan(7'h05, 32'h0, 2'd0, ra, d, op);
        check(op === 2'd3, $sformatf("T6 nop khi ban: op = %0d", op));
        check(dut.sticky_busy === 1'b0, "T6 nop khi ban khong dat sticky");
        // ghi khi ban: bi bo qua, sticky
        dmi_scan(7'h06, 32'h6666_6666, 2'd2, ra, d, op);
        check(op === 2'd3, $sformatf("T6 ghi khi ban: op = %0d", op));
        check(dut.sticky_busy === 1'b1, "T6 sticky busy dat");
        read_dtmcs(v);
        check(v[11:10] === 2'd3, $sformatf("T6 DTMCS dmistat = %0d", v[11:10]));
        hold_resp = 0;
        wait_idle();
        check(n_req == n0 + 1, $sformatf("T6 chi 1 lenh toi DM (%0d)", n_req - n0));
        check(regs[6] !== 32'h6666_6666, "T6 lenh ghi luc ban khong toi DM");
        read_dtmcs(v);
        check(v[11:10] === 2'd3, "T6 sticky giu dmistat = 3 sau khi lenh xong");
        set_ir(5'h11);
        dmi_scan(7'h00, 32'h0, 2'd1, ra, d, op);              // sticky: van bo qua
        check(op === 2'd3, "T6 sticky: scan read tra op 3");
        wait_idle();
        check(n_req == n0 + 1, "T6 sticky: lenh read bi bo qua");
        write_dtmcs(32'h0001_0000);                            // dmireset
        read_dtmcs(v);
        check(v[11:10] === 2'd0, $sformatf("T6 dmireset: dmistat = %0d", v[11:10]));
        set_ir(5'h11);
        dmi_scan(0, 0, 2'd0, ra, d, op);
        check(op === 2'd0 && d === 32'hCAFE_0004, $sformatf("T6 ket qua read cu sau dmireset: %h op %0d", d, op));
        // sticky xoa bang TLR
        hold_resp = 1;
        dmi_scan(7'h04, 32'h0, 2'd1, ra, d, op);
        dmi_scan(7'h04, 32'h0, 2'd1, ra, d, op, -1, 0);
        check(dut.sticky_busy === 1'b1, "T6 sticky lan 2");
        hold_resp = 0; wait_idle();
        tap_reset(); cur_ir = 5'h01;
        check(dut.sticky_busy === 1'b0, "T6 TLR xoa sticky");
        read_dtmcs(v);
        check(v[11:10] === 2'd0, "T6 dmistat = 0 sau TLR");

        // ---------------- T7 op = 2, dmihardreset --------------------------------
        $display("--- T7 op loi");
        force_op = 2'd2;
        dmi_write(7'h04, 32'h1);   // check op capture 0 trong task la truoc khi xong
        force_op = 2'd0;
        read_dtmcs(v);
        check(v[11:10] === 2'd2, $sformatf("T7 dmistat = %0d (failed)", v[11:10]));
        set_ir(5'h11);
        dmi_scan(0, 0, 2'd0, ra, d, op);
        check(op === 2'd2, "T7 DMI capture op = 2");
        write_dtmcs(32'h0001_0000);
        read_dtmcs(v);
        check(v[11:10] === 2'd0, "T7 dmireset xoa op 2");
        force_op = 2'd1;  // op 1 (khong dung trong dac ta) - phu toggle
        dmi_write(7'h04, 32'h2);
        write_dtmcs(32'h0001_0000);
        force_op = 2'd3;
        dmi_write(7'h04, 32'h3);
        force_op = 2'd0;
        write_dtmcs(32'h0001_0000);
        // dmihardreset khong hien thuc
        hold_resp = 1;
        set_ir(5'h11);
        dmi_scan(7'h04, 32'h0, 2'd1, ra, d, op);
        dmi_scan(7'h04, 32'h0, 2'd1, ra, d, op);
        write_dtmcs(32'h0002_0000);
        read_dtmcs(v);
        check(v[17] === 1'b0 && v[11:10] === 2'd3, $sformatf("T7 dmihardreset bi bo qua: DTMCS = %h", v));
        hold_resp = 0; wait_idle();
        write_dtmcs(32'h0001_0000);

        // ---------------- T8 BYPASS -------------------------------------------------
        $display("--- T8 BYPASS");
        begin
            reg [4:0] irs [0:4];
            irs[0] = 5'h1F; irs[1] = 5'h00; irs[2] = 5'h0A; irs[3] = 5'h12; irs[4] = 5'h1E;
            for (int i = 0; i < 5; i++) begin
                set_ir(irs[i]);
                shift_dr(16, 64'hB38F, o64);
                check(o64[15:0] === 16'h671E, $sformatf("T8 IR %h: ra %h, mong 671E (0 + TDI tre 1 bit)", irs[i], o64[15:0]));
                shift_dr(8, 64'hFF, o64, 3);
                check(o64[7:0] === 8'hFE, $sformatf("T8 IR %h qua pause: %h", irs[i], o64[7:0]));
            end
        end

        // ---------------- T9 canh chuyen TAP con lai -----------------------------
        $display("--- T9 TAP");
        set_ir(5'h01);
        // CDR -> E1D -> UDR (scan 0 bit)
        t0(1); t0(0); t0(1); expect_state(E1D, "T9 CDR->E1D");
        t0(1); expect_state(UDR, "T9 E1D->UDR");
        check(tdo === 1'b0, "T9 tdo = 0 o UDR");
        t0(0); expect_state(RTI, "T9 UDR->RTI");
        // E2D -> UDR
        t0(1); t0(0); t0(0); t0(1); t0(0); t0(1); expect_state(E2D, "T9 PDR->E2D");
        t0(1); expect_state(UDR, "T9 E2D->UDR");
        t0(1); expect_state(SDS, "T9 UDR->SDS");
        t0(1); t0(0); t0(1); t0(0); t0(1); expect_state(E2I, "T9 PIR->E2I");
        t0(1); expect_state(UIR, "T9 E2I->UIR");
        t0(1); expect_state(SDS, "T9 UIR->SDS");
        t0(1); t0(0); t0(1); expect_state(E1I, "T9 CIR->E1I");
        t0(1); t0(0);
        t0(1); t0(1); t0(1); expect_state(TLR, "T9 SDS->SIS->TLR");
        t0(0); cur_ir = 5'h01;
        // IDCODE qua pause o DR
        shift_dr(32, 64'h0, o64, 10);
        check(o64[31:0] === IDCODE, "T9 IDCODE qua pause");
        // DMI qua pause va scan lien tiep (UDR -> SDS): scan ngay sau co the ban
        set_ir(5'h11);
        dmi_scan(7'h33, 32'h3333_3333, 2'd2, ra, d, op, 20, 1);
        dmi_scan(7'h00, 32'h0, 2'd0, ra, d, op, -1, 0, 1);   // nop, ban hay khong deu duoc
        wait_idle();
        dmi_scan(7'h33, 32'h0, 2'd1, ra, d, op);
        wait_idle();
        dmi_scan(7'h00, 32'h0, 2'd0, ra, d, op);
        check(d === 32'h3333_3333 && op === 2'd0, $sformatf("T9 doc sau scan lien tiep: %h", d));
        // IR -> SDS truc tiep roi DR
        shift_ir(5'h10, c5, -1, 1); cur_ir = 5'h10;
        shift_dr(32, 64'h0, o64, -1, 0, 1);
        check(o64[31:0] === 32'h71, "T9 DTMCS sau UIR->SDS");

        // ---------------- T10 trst_n giua lenh DMI --------------------------------
        $display("--- T10 trst_n");
        set_ir(5'h11);
        hold_resp = 1;
        dmi_scan(7'h04, 32'h0, 2'd1, ra, d, op);
        check(dmi_req_valid === 1'b1, "T10 lenh dang cho");
        #(TCK_P / 3); trst_n = 0; #(TCK_P);
        check(dmi_req_valid === 1'b0 && dut.state === TLR && tdo === 1'b0, "T10 trst_n xoa lenh va TAP");
        trst_n = 1;
        hold_resp = 0;
        #(SYS_P * 40);
        t0(0); cur_ir = 5'h01;
        shift_dr(32, 64'h0, o64);
        check(o64[31:0] === IDCODE, "T10 IDCODE sau trst_n");

        // ---------------- T11 tra loi dung chu ky UDR + ngau nhien ---------------
        $display("--- T11 CDC");
        set_ir(5'h11);
        dmi_write(7'h09, 32'h0909_0909);
        hold_resp = 1;
        dmi_scan(7'h09, 32'h0, 2'd1, ra, d, op, -1, 1);       // read, dung o SDS
        hold_resp = 0;
        #(SYS_P * 20);                                          // resp_valid = 1, tck dung
        check(dmi_resp_valid === 1'b1 && dmi_req_valid === 1'b1, "T11 tra loi da len, DTM chua thay");
        t0(0); t0(1); t0(1);                                    // CDR E1D UDR (scan 0 bit)
        expect_state(UDR, "T11 o UDR");
        check(dmi_req_valid === 1'b1 && dut.resp_valid_tck === 1'b1, "T11 resp_valid_tck = 1 dung chu ky UDR");
        t0(0);                                                  // canh UDR: nhan bi hoan
        check(dmi_req_valid === 1'b1, "T11 khong nhan tra loi o UDR");
        t0(0);
        check(dmi_req_valid === 1'b0 && dut.dmi_read_data === 32'h0909_0909, "T11 nhan tra loi o chu ky sau UDR");
        check(dut.sticky_busy === 1'b1, "T11 scan 0 bit luc ban (op capture 3) dat sticky");
        wait_idle();
        write_dtmcs(32'h0001_0000);
        set_ir(5'h11);
        begin
            reg [31:0] exp_v;
            int bad = 0, busy_n = 0;
            for (int i = 0; i < 40; i++) begin
                resp_delay = $urandom_range(0, 40);
                exp_v = $urandom;
                dmi_scan(7'h08, exp_v, 2'd2, ra, d, op);
                repeat ($urandom_range(0, 3)) t0(0);
                dmi_scan(7'h08, 32'h0, 2'd1, ra, d, op);       // co the con ban
                if (op === 2'd3) begin
                    busy_n++;
                    wait_idle();
                    write_dtmcs(32'h0001_0000);
                    set_ir(5'h11);
                    dmi_scan(7'h08, 32'h0, 2'd1, ra, d, op);
                end
                wait_idle();
                dmi_scan(7'h00, 32'h0, 2'd0, ra, d, op);
                if (d !== exp_v || op !== 2'd0) begin
                    bad++;
                    $display("[TB][FAIL] T11 lan %0d: doc %h op %0d, mong %h", i, d, op, exp_v);
                end
            end
            check(bad == 0, $sformatf("T11 %0d lan sai", bad));
            $display("T11: %0d lan gap busy", busy_n);
        end
        resp_delay = 2;

        // ---------------- T12 tiem loi: busy_captured mat khi lenh con cho -------------
        // Nhanh phong ve "else if (!dmi_req_valid)" chi den duoc khi co busy_captured
        // sai (binh thuong CDR luon dat no).  Lenh moi KHONG duoc ghi de lenh dang cho.
        $display("--- T12 tiem loi busy_captured");
        set_ir(5'h11);
        hold_resp = 1;
        dmi_scan(7'h21, 32'h0, 2'd1, ra, d, op);
        n0 = n_req;
        begin
            reg [DW-1:0] din; bit o;
            din = {7'h22, 32'h2222_2222, 2'd2};
            t0(1); t0(0); t0(0);                                // SDS CDR SDR
            for (int i = 0; i < DW; i++) tclk(i == DW - 1, din[i], o);
            force dut.busy_captured = 1'b0;
            t0(1);                                              // UDR
            t0(0);                                              // canh UDR
            release dut.busy_captured;
        end
        check(dmi_req_addr === 7'h21 && dmi_req_op === 2'd1 && dut.sticky_busy === 1'b0,
              $sformatf("T12 lenh dang cho giu nguyen: addr %h op %0d", dmi_req_addr, dmi_req_op));
        hold_resp = 0;
        wait_idle();
        check(n_req == n0, "T12 khong phat them lenh");
        check(regs[7'h22] !== 32'h2222_2222, "T12 lenh ghi bi bo");

        check(&dr_rise && &dr_fall, $sformatf("moi bit dr_shift lat 2 chieu: rise %h fall %h", dr_rise, dr_fall));
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        $display("RESULT: %s", n_fail == 0 ? "PASS" : "FAIL");
        $finish;
    end

    initial begin
        #200_000_000;
        $display("[TB][FAIL] het gio");
        $display("RESULT: FAIL");
        $finish;
    end
endmodule
