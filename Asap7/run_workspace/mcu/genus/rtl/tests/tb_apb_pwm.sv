`timescale 1ns / 1ps
// =============================================================================
// tb_apb_pwm.sv - test chuc nang block-level cho peripheral/apb_pwm.v
//     ./run_block_sim.sh apb_pwm          (COV=1 de lay code coverage)
// vplan: tests/vplan/apb_pwm.csv
//
// Tu kiem tra.  Nhip APB bam axi_to_apb_bridge.  Ngoai cac check truc tiep, mot
// mo hinh chu-ky-chinh-xac (m_val / m_out) chay song song va so voi DUT moi
// chu ky; so chu ky lech duoc check o cuoi.
//
//   T1  reset            T2  doc/ghi            T3  loi APB + pstrb
//   T4  dang song (chu ky = PERIOD+1, muc cao = min(DUTY, PERIOD+1))
//   T5  tat giua chung, giam PERIOD duoi VAL, doi DUTY khi chay
//   T6  VAL gan 0xFFFF_FFFF (nap backdoor) -> quay ve 0
// =============================================================================
module tb_apb_pwm;
    localparam real T = 10.0;
    localparam [11:0] A_CTRL = 12'h000, A_PER = 12'h004, A_DUTY = 12'h008, A_VAL = 12'h00C;

    reg         pclk = 0, presetn = 0;
    reg  [11:0] paddr = 0;
    reg         psel = 0, penable = 0, pwrite = 0;
    reg  [31:0] pwdata = 0;
    reg  [3:0]  pstrb = 4'hF;
    wire        pready, pslverr, pwm_out;
    wire [31:0] prdata;

    apb_pwm dut (
        .pclk(pclk), .presetn(presetn), .paddr(paddr), .psel(psel), .penable(penable),
        .pwrite(pwrite), .pwdata(pwdata), .pstrb(pstrb), .pready(pready), .prdata(prdata),
        .pslverr(pslverr), .pwm_out(pwm_out)
    );

    always #(T / 2) pclk = ~pclk;

    reg [31:0] pat [0:3];
    initial begin
        pat[0] = 32'hFFFF_FFFF; pat[1] = 32'h0000_0000;
        pat[2] = 32'hAAAA_AAAA; pat[3] = 32'h5555_5555;
    end

    integer n_pass = 0, n_fail = 0;
    task automatic check(input bit ok, input string what);
        if (ok) n_pass++;
        else begin
            n_fail++;
            $display("[TB][FAIL] t=%0t %s", $time, what);
        end
    endtask

    // ---- APB master (nhip cua axi_to_apb_bridge) ----------------------------
    reg last_err;
    task automatic apb(input bit wr, input [11:0] addr, input [31:0] wdata, output [31:0] rdata);
        @(posedge pclk); #1;
        psel = 1; penable = 0; pwrite = wr; paddr = addr; pwdata = wdata;
        @(posedge pclk); #1;
        penable = 1;
        do @(negedge pclk); while (!pready);
        rdata = prdata;
        last_err = pslverr;
        @(posedge pclk); #1;
        psel = 0; penable = 0; pwrite = 0;
    endtask
    task automatic wr(input [11:0] addr, input [31:0] d);
        reg [31:0] dummy;
        apb(1, addr, d, dummy);
    endtask
    task automatic rd(input [11:0] addr, output [31:0] d);
        apb(0, addr, 32'h0, d);
    endtask
    task automatic expect_rd(input [11:0] addr, input [31:0] exp, input string what);
        reg [31:0] d;
        rd(addr, d);
        check(d === exp && last_err === 1'b0,
              $sformatf("%s: doc 0x%03h = 0x%08h (loi %b), mong 0x%08h", what, addr, d, last_err, exp));
    endtask
    task automatic cycles(input integer k);
        repeat (k) @(posedge pclk);
    endtask

    // ---- mo hinh chu-ky-chinh-xac (doc cau hinh da chot trong DUT) ---------
    reg [31:0] m_val = 0;
    reg        m_out = 0;
    integer    n_mism = 0;
    reg        bd = 0;          // dang nap backdoor: tam dung so sanh
    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            m_val <= 0; m_out <= 0;
        end else if (dut.reg_ctrl[0]) begin
            m_val <= (m_val >= dut.reg_period) ? 32'd0 : m_val + 32'd1;
            m_out <= (m_val < dut.reg_duty);
        end else begin
            m_val <= 0; m_out <= 0;
        end
    end
    always @(negedge pclk) if (presetn && !bd) begin
        if (dut.reg_val !== m_val || pwm_out !== m_out) begin
            if (n_mism < 10)
                $display("[TB] lech mo hinh t=%0t val %h/%h out %b/%b", $time, dut.reg_val, m_val, pwm_out, m_out);
            n_mism++;
        end
    end

    // Bat PWM, dem muc cao va so canh trong 3 chu ky PWM (bat dau o VAL = 1)
    task automatic measure(input [31:0] per, input [31:0] duty);
        integer hi, len, exp_hi, edges;
        reg prev;
        wr(A_CTRL, 0); wr(A_PER, per); wr(A_DUTY, duty); wr(A_CTRL, 1);
        cycles(per + 3);
        do @(negedge pclk); while (dut.reg_val !== ((per == 0) ? 32'd0 : 32'd1));
        len = 3 * (per + 1);
        hi = 0; edges = 0; prev = pwm_out;
        repeat (len) begin
            if (pwm_out === 1'b1) hi++;
            @(negedge pclk);
            if (pwm_out !== prev) edges++;
            prev = pwm_out;
        end
        exp_hi = 3 * ((duty >= per + 1 || duty == 32'hFFFF_FFFF) ? per + 1 : duty);
        check(hi == exp_hi, $sformatf("T4 P=%0d D=%0d: %0d/%0d chu ky cao, mong %0d", per, duty, hi, len, exp_hi));
        if (duty != 0 && duty < per + 1)
            check(edges == 6, $sformatf("T4 P=%0d D=%0d: %0d canh / 3 chu ky, mong 6", per, duty, edges));
        else
            check(edges == 0, $sformatf("T4 P=%0d D=%0d: muc ra co dinh (%0d canh)", per, duty, edges));
        wr(A_CTRL, 0);
    endtask

    // =========================================================================
    reg [31:0] d;
    initial begin
        $display("=== tb_apb_pwm ===");
        cycles(3);
        presetn = 1;
        cycles(2);

        // ---------------- T1 reset ------------------------------------------
        $display("--- T1 reset");
        expect_rd(A_CTRL, 32'h0,    "T1 CTRL");
        expect_rd(A_PER,  32'd1000, "T1 PERIOD");
        expect_rd(A_DUTY, 32'd500,  "T1 DUTY");
        expect_rd(A_VAL,  32'h0,    "T1 VAL");
        check(pwm_out === 1'b0, "T1 pwm_out = 0");
        cycles(20);
        check(pwm_out === 1'b0 && dut.reg_val === 0, "T1 CTRL = 0 -> khong dem");

        // ---------------- T2 doc/ghi ----------------------------------------
        $display("--- T2 doc/ghi");
        for (int i = 0; i < 10; i++) begin
            reg [31:0] v;
            v = (i < 4) ? pat[i] : $urandom;
            wr(A_PER, v);  expect_rd(A_PER, v, "T2 PERIOD");
            wr(A_DUTY, v); expect_rd(A_DUTY, v, "T2 DUTY");
            wr(A_CTRL, v); expect_rd(A_CTRL, v, "T2 CTRL");
        end
        wr(A_CTRL, 0); wr(A_PER, 1000); wr(A_DUTY, 500);
        cycles(2);

        // ---------------- T3 loi APB ----------------------------------------
        $display("--- T3 loi APB");
        wr(A_PER, 50); wr(A_DUTY, 10); wr(A_CTRL, 1); cycles(5);
        wr(A_VAL, 32'hFFFF_FFFF); check(last_err === 1'b1, "T3 ghi VAL (chi doc) -> PSLVERR");
        rd(A_VAL, d); check(d <= 50 && last_err === 1'b0, $sformatf("T3 VAL van dem binh thuong (%0d)", d));
        wr(A_CTRL, 0);
        wr(12'h010, 32'hFFFF_FFFF); check(last_err === 1'b1, "T3 ghi 0x010 -> PSLVERR");
        wr(12'h001, 32'hFFFF_FFFF); check(last_err === 1'b1, "T3 ghi 0x001 -> PSLVERR");
        wr(12'h002, 32'hFFFF_FFFF); check(last_err === 1'b1, "T3 ghi 0x002 -> PSLVERR");
        wr(12'h800, 32'hFFFF_FFFF); check(last_err === 1'b1, "T3 ghi 0x800 -> PSLVERR");
        wr(12'hFFC, 32'hFFFF_FFFF); check(last_err === 1'b1, "T3 ghi 0xFFC -> PSLVERR");
        wr(12'hFFF, 32'hFFFF_FFFF); check(last_err === 1'b1, "T3 ghi 0xFFF -> PSLVERR");
        rd(12'h010, d); check(last_err === 1'b1 && d === 0, "T3 doc 0x010 -> PSLVERR, 0");
        rd(12'h003, d); check(last_err === 1'b1 && d === 0, "T3 doc 0x003 -> PSLVERR, 0");
        rd(12'h800, d); check(last_err === 1'b1 && d === 0, "T3 doc 0x800 -> PSLVERR, 0");
        rd(12'hFFC, d); check(last_err === 1'b1 && d === 0, "T3 doc 0xFFC -> PSLVERR, 0");
        expect_rd(A_CTRL, 32'h0, "T3 CTRL khong doi");
        expect_rd(A_PER,  32'd50, "T3 PERIOD khong doi");
        expect_rd(A_DUTY, 32'd10, "T3 DUTY khong doi");
        pstrb = 4'h0; wr(A_PER, 32'h1234_5678); expect_rd(A_PER, 32'h1234_5678, "T3 pstrb = 0 bi bo qua");
        pstrb = 4'h5; wr(A_PER, 32'h8765_4321); expect_rd(A_PER, 32'h8765_4321, "T3 pstrb = 5 bi bo qua");
        pstrb = 4'hA; wr(A_PER, 32'd50); pstrb = 4'hF;

        // ---------------- T4 dang song --------------------------------------
        $display("--- T4 dang song");
        measure(9, 3);
        measure(9, 0);
        measure(9, 9);
        measure(9, 10);                 // DUTY = PERIOD + 1: cao ca chu ky
        measure(9, 32'hFFFF_FFFF);
        measure(0, 0);
        measure(0, 1);
        measure(1, 1);
        measure(4, 2);
        measure(31, 17);

        // ---------------- T5 thay doi khi dang chay -------------------------
        $display("--- T5 thay doi khi chay");
        wr(A_PER, 100); wr(A_DUTY, 80); wr(A_CTRL, 1);
        cycles(30);
        check(pwm_out === 1'b1 && dut.reg_val > 0, "T5 dang cao truoc khi tat");
        wr(A_CTRL, 0);
        check(pwm_out === 1'b0 && dut.reg_val === 0, "T5 tat -> pwm_out = 0, VAL = 0");
        expect_rd(A_VAL, 0, "T5 doc VAL sau tat");
        wr(A_CTRL, 1); cycles(60);
        rd(A_VAL, d); check(d > 50, $sformatf("T5 VAL = %0d > 50 truoc khi giam PERIOD", d));
        wr(A_PER, 20);
        rd(A_VAL, d); check(d <= 20, $sformatf("T5 giam PERIOD -> VAL ve 0 ngay (%0d)", d));
        wr(A_DUTY, 5); cycles(50); wr(A_DUTY, 15); cycles(50);
        wr(A_CTRL, 0);

        // ---------------- T6 VAL gan 0xFFFF_FFFF -----------------------------
        $display("--- T6 VAL gan 0xFFFF_FFFF (nap backdoor)");
        wr(A_PER, 32'hFFFF_FFFF); wr(A_DUTY, 32'hFFFF_FFFF); wr(A_CTRL, 1);
        @(negedge pclk);
        bd = 1; force dut.reg_val = 32'hFFFF_FFF8; m_val = 32'hFFFF_FFF8;
        @(negedge pclk);
        release dut.reg_val; m_val = dut.reg_val;   // force giu DUT 1 chu ky
        @(posedge pclk); #1 bd = 0;
        begin
            integer lo_cyc, wrapped;
            lo_cyc = 0; wrapped = 0;
            repeat (14) begin
                @(negedge pclk);
                if (dut.reg_val === 0) wrapped = 1;
                if (pwm_out === 1'b0) lo_cyc++;
            end
            check(wrapped == 1, "T6 VAL tran tu FFFF_FFFF ve 0");
            check(lo_cyc == 1, $sformatf("T6 pwm_out thap dung 1 chu ky (VAL = DUTY): %0d", lo_cyc));
        end
        @(negedge pclk);
        bd = 1; force dut.reg_val = 32'hFFFF_FF00; m_val = 32'hFFFF_FF00;
        @(negedge pclk); release dut.reg_val; m_val = dut.reg_val;
        @(posedge pclk); #1 bd = 0;
        rd(A_VAL, d); check(d >= 32'hFFFF_FF00 && d < 32'hFFFF_FF10, $sformatf("T6 doc VAL = %h", d));
        wr(A_CTRL, 0);
        expect_rd(A_VAL, 0, "T6 tat -> VAL = 0");

        check(n_mism == 0, $sformatf("Mo hinh chu-ky-chinh-xac: %0d chu ky lech", n_mism));
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        $display("RESULT: %s", n_fail == 0 ? "PASS" : "FAIL");
        $finish;
    end

    initial begin
        #20_000_000;
        $display("[TB][FAIL] het gio");
        $display("RESULT: FAIL");
        $finish;
    end
endmodule
