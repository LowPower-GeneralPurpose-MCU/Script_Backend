`timescale 1ns / 1ps
// =============================================================================
// tb_register_file.sv - test block-level cho core/register_file/register_file.v
//     COV=1 ./run_block_sim.sh register_file
//
// Ba module trong cung mot file, ba DUT chay song song tren cung clk:
//   register_file      (x0..x31, x2 = thanh ghi rieng co reset)
//   f_register_file    (f0..f31, reset dong bo chi chan ghi)
//   csr_register_file  x2 instance: ENABLE_F_EXTENSION = 0 (c0) va = 1 (c1)
//
// Moi chu ky: dat input sau negedge -> #1 so moi output to hop voi mo hinh
// tham chieu (trang thai TRUOC canh) -> tinh trang thai ke tiep cua mo hinh ->
// canh posedge.  Nho vay "doc cung chu ky voi ghi" tu dong duoc kiem: doc ra
// gia tri CU (khong co bypass write->read).
//
//   X1..X4  register_file co huong        F1..F2  f_register_file co huong
//   C1..C11 csr_register_file co huong    R       ngau nhien 20000 chu ky
// =============================================================================
module tb_register_file;
    reg clk = 1'b0;
    always #5 clk = ~clk;
    reg reset_n;

    integer n_pass = 0, n_fail = 0, n_spec = 0;
    task automatic check(input bit ok, input string what);
        if (ok) n_pass++;
        else begin n_fail++; if (n_fail < 40) $display("[TB][FAIL] t=%0t %s", $time, what); end
    endtask
    // lech dac ta muc do thap - ghi nhan, KHONG tinh FAIL (xem vplan muc 29/30)
    task automatic spec_note(input bit ok, input string what);
        if (!ok) begin n_spec++; $display("[TB][SPEC] t=%0t %s", $time, what); end
    endtask

    initial begin
        #5_000_000;
        $display("[TB][FAIL] watchdog timeout");
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail + 1);
        $display("RESULT: FAIL");
        $finish;
    end

    // =========================================================================
    // DUT 1 - register_file
    // =========================================================================
    reg  [4:0]  xr1, xr2, xr1l, xr2l;
    reg         xw0, xw1, xo0, xo1;
    reg  [4:0]  xa0, xa1, xoa0, xoa1;
    reg  [31:0] xd0, xd1, xod0, xod1;
    reg         xdm, xdwe;
    reg  [4:0]  xdra, xdwa;
    reg  [31:0] xdwd;
    wire [31:0] xq1, xq2, xq1l, xq2l, xqd;

    register_file u_xrf (
        .clk(clk), .reset_n(reset_n),
        .read_reg1(xr1), .read_reg2(xr2), .read_reg1_lane1(xr1l), .read_reg2_lane1(xr2l),
        .mem_wb_reg_write(xw0), .mem_wb_rd(xa0), .mem_wb_write_data(xd0),
        .mem_wb_reg_write_lane1(xw1), .mem_wb_rd_lane1(xa1), .mem_wb_write_data_lane1(xd1),
        .ooo_commit_valid0(xo0), .ooo_commit_rd0(xoa0), .ooo_commit_data0(xod0),
        .ooo_commit_valid1(xo1), .ooo_commit_rd1(xoa1), .ooo_commit_data1(xod1),
        .read_data1(xq1), .read_data2(xq2), .read_data1_lane1(xq1l), .read_data2_lane1(xq2l),
        .dbg_mode(xdm), .dbg_read_addr(xdra), .dbg_read_data(xqd),
        .dbg_write_en(xdwe), .dbg_write_addr(xdwa), .dbg_write_data(xdwd));

    reg [31:0] mx [0:31];
    function automatic [31:0] mx_rd(input [4:0] a);
        return (a == 5'd0) ? 32'd0 : mx[a];
    endfunction

    // =========================================================================
    // DUT 2 - f_register_file
    // =========================================================================
    reg  [4:0]  fr1, fr2, fr3, fr1l, fr2l;
    reg         fw0, fw1;
    reg  [4:0]  fa0, fa1;
    reg  [31:0] fd0, fd1;
    reg         fdm, fdwe;
    reg  [4:0]  fdra, fdwa;
    reg  [31:0] fdwd;
    wire [31:0] fq1, fq2, fq3, fq1l, fq2l, fqd;

    f_register_file u_frf (
        .clk(clk), .reset_n(reset_n),
        .read_reg1(fr1), .read_reg2(fr2), .read_reg3(fr3),
        .read_reg1_lane1(fr1l), .read_reg2_lane1(fr2l),
        .read_data1(fq1), .read_data2(fq2), .read_data3(fq3),
        .read_data1_lane1(fq1l), .read_data2_lane1(fq2l),
        .reg_write_en(fw0), .write_reg(fa0), .write_data(fd0),
        .reg_write_en_lane1(fw1), .write_reg_lane1(fa1), .write_data_lane1(fd1),
        .dbg_mode(fdm), .dbg_read_addr(fdra), .dbg_read_data(fqd),
        .dbg_write_en(fdwe), .dbg_write_addr(fdwa), .dbg_write_data(fdwd));

    reg [31:0] mf [0:31];

    // =========================================================================
    // DUT 3 - csr_register_file x2 (F = 0 / F = 1), cung input
    // =========================================================================
    reg  [4:0]  c_fset;
    reg         c_fwe, c_fsd;
    reg         c_meip, c_msip, c_mtip;
    reg  [11:0] c_ra, c_ral, c_wa;
    reg  [31:0] c_wd;
    reg  [1:0]  c_op;
    reg         c_we, c_cnt, c_ist;
    reg         c_te, c_tc, c_me, c_mc;
    reg  [31:0] c_tcause, c_tpc, c_tval;
    reg         c_clicirq;
    reg  [7:0]  c_lvl;
    reg         c_hreq, c_halted;
    reg  [31:0] c_dpcin;
    reg  [11:0] c_dra, c_dwa;
    reg         c_dwe;
    reg  [31:0] c_dwd;

    wire [2:0]  o_frm   [0:1];
    wire        o_fsoff [0:1];
    wire [31:0] o_rd    [0:1];
    wire [31:0] o_rdl   [0:1];
    wire [31:0] o_mtvec [0:1];
    wire [31:0] o_mepc  [0:1];
    wire [31:0] o_mie   [0:1];
    wire        o_smie  [0:1];
    wire        o_clic  [0:1];
    wire [7:0]  o_mil   [0:1];
    wire [7:0]  o_mth   [0:1];
    wire [31:0] o_dpc   [0:1];
    wire [31:0] o_dcsr  [0:1];
    wire [31:0] o_drd   [0:1];
    wire        o_illw  [0:1];
    wire        o_illa  [0:1];

    genvar gi;
    generate for (gi = 0; gi < 2; gi++) begin : g_csr
        csr_register_file #(.ENABLE_F_EXTENSION(gi)) u_csr (
            .clk(clk), .reset_n(reset_n),
            .fflags_set(c_fset), .fflags_we(c_fwe), .fs_dirty(c_fsd),
            .frm_out(o_frm[gi]), .fs_off_out(o_fsoff[gi]),
            .meip_i(c_meip), .msip_i(c_msip), .mtip_i(c_mtip),
            .csr_addr(c_ra), .csr_read_data(o_rd[gi]),
            .csr_addr_lane1(c_ral), .csr_read_data_lane1(o_rdl[gi]),
            .csr_write_addr(c_wa), .csr_write_data(c_wd), .csr_op(c_op), .csr_write_en(c_we),
            .count_en(c_cnt), .instret_en(c_ist),
            .trap_enter(c_te), .trap_commit(c_tc), .mret_exec(c_me), .mret_commit(c_mc),
            .trap_cause(c_tcause), .trap_pc(c_tpc), .trap_val(c_tval),
            .mtvec_out(o_mtvec[gi]), .mepc_out(o_mepc[gi]), .mie_out(o_mie[gi]),
            .mstatus_mie(o_smie[gi]),
            .trap_clic_irq(c_clicirq), .clic_level(c_lvl), .clic_mode(o_clic[gi]),
            .mil_out(o_mil[gi]), .mintthresh_out(o_mth[gi]),
            .dbg_halt_req(c_hreq), .dbg_halted(c_halted), .debug_pc_in(c_dpcin),
            .dpc_out(o_dpc[gi]), .dcsr_out(o_dcsr[gi]),
            .dbg_reg_read_addr(c_dra), .dbg_read_data(o_drd[gi]),
            .dbg_reg_write_en(c_dwe), .dbg_reg_write_addr(c_dwa), .dbg_reg_write_data(c_dwd),
            .csr_illegal_write(o_illw[gi]), .csr_illegal_addr(o_illa[gi]));
    end endgenerate

    // ---- mo hinh CSR (dung chung cho 2 instance: trang thai khong phu thuoc F)
    typedef struct {
        logic [31:0] mstatus, mie, mtvec, mscratch, mepc, mcause, mtval;
        logic [31:0] dcsr, dpc, dscratch0;
        logic [4:0]  fflags;
        logic [2:0]  frm;
        logic [7:0]  mil, mpil, mth;
        logic [63:0] mcycle, minstret;
        logic        hq;
    } csr_t;
    csr_t S;

    function automatic bit m_clic();
        return S.mtvec[1:0] == 2'b11;
    endfunction

    function automatic [31:0] m_misa(input integer F);
        return 32'h4000_1104 | (F != 0 ? 32'h20 : 32'h0);
    endfunction

    function automatic [31:0] m_csr_rd(input [11:0] a, input integer F);
        case (a)
            12'hF11, 12'hF12, 12'hF14: return 32'h0;
            12'hF13: return 32'h0100_0000;
            12'h301: return m_misa(F);
            12'h300: return {S.mstatus[14:13] == 2'b11, S.mstatus[30:0]};
            12'h001: return {27'd0, S.fflags};
            12'h002: return {29'd0, S.frm};
            12'h003: return {24'd0, S.frm, S.fflags};
            12'h304: return m_clic() ? 32'd0 : S.mie;
            12'h305: return S.mtvec;
            12'h340: return S.mscratch;
            12'h341: return S.mepc;
            12'h342: return m_clic() ? {S.mcause[31], 1'b0, 2'b11, S.mstatus[7], 3'b000,
                                         S.mpil, 4'b0000, S.mcause[11:0]} : S.mcause;
            12'h343: return S.mtval;
            12'h344: return m_clic() ? 32'd0 :
                            ({31'd0, c_meip} << 11) | ({31'd0, c_mtip} << 7) | ({31'd0, c_msip} << 3);
            12'h347: return {24'd0, S.mth};
            12'hFB1: return {S.mil, 24'd0};
            12'hB00, 12'hC00: return S.mcycle[31:0];
            12'hB80, 12'hC80: return S.mcycle[63:32];
            12'hB02, 12'hC02: return S.minstret[31:0];
            12'hB82, 12'hC82: return S.minstret[63:32];
            12'h7B0: return S.dcsr;
            12'h7B1: return S.dpc;
            12'h7B2: return S.dscratch0;
            default: return 32'h0;
        endcase
    endfunction

    function automatic bit m_exists(input [11:0] a, input integer F, input bit halted);
        if (a inside {12'hF11, 12'hF12, 12'hF13, 12'hF14, 12'h300, 12'h301, 12'h304, 12'h305,
                      12'h340, 12'h341, 12'h342, 12'h343, 12'h344, 12'h347, 12'hFB1,
                      12'hB00, 12'hB80, 12'hB02, 12'hB82, 12'hC00, 12'hC80, 12'hC02, 12'hC82})
            return 1;
        if (a >= 12'h3A0 && a <= 12'h3A3) return 1;
        if (a >= 12'h3B0 && a <= 12'h3BF) return 1;
        if (a inside {12'h001, 12'h002, 12'h003}) return F != 0;
        if (a inside {12'h7B0, 12'h7B1, 12'h7B2}) return halted;
        return 0;
    endfunction

    task automatic m_csr_reset();
        S.mstatus = 32'h3800; S.fflags = 0; S.frm = 3'b000; S.mie = 0; S.mtvec = 0;
        S.mscratch = 0; S.mepc = 0; S.mcause = 0; S.mtval = 0; S.mil = 0; S.mpil = 0;
        S.mth = 0; S.mcycle = 0; S.minstret = 0; S.dcsr = 32'h3; S.dpc = 0; S.dscratch0 = 0;
        S.hq = 0;
    endtask

    task automatic m_csr_next();
        csr_t N;
        bit wr;
        N = S;
        N.hq = c_halted;
        if (c_halted && !S.hq) begin
            N.dpc = c_dpcin;
            N.dcsr[8:6] = c_hreq ? 3'd3 : 3'd4;
        end else if (c_dwe && c_dwa == 12'h7B1) N.dpc = c_dwd;
        else if (c_dwe && c_dwa == 12'h7B0) N.dcsr = c_dwd;
        else if (c_we && c_op != 0 && !c_te && c_wa == 12'h7B1) N.dpc = c_wd;

        if (c_cnt) N.mcycle = S.mcycle + 64'd1;
        if (c_ist) N.minstret = S.minstret + 64'd1;
        if (c_fwe) N.fflags = S.fflags | c_fset;
        if ((c_fwe || c_fsd) && S.mstatus[14:13] != 2'b00) N.mstatus[14:13] = 2'b11;

        wr = c_we && c_op != 0 && !c_te && !c_me;
        if (c_tc) begin
            N.mepc = c_tpc; N.mcause = c_tcause; N.mtval = c_tval;
            N.mstatus[7] = S.mstatus[3]; N.mstatus[3] = 1'b0; N.mstatus[12:11] = 2'b11;
            N.mpil = S.mil;
            if (c_clicirq) N.mil = c_lvl;
        end else if (c_mc) begin
            N.mstatus[3] = S.mstatus[7]; N.mstatus[7] = 1'b1; N.mstatus[12:11] = 2'b11;
            N.mil = m_clic() ? S.mpil : 8'd0;
        end else if (wr) begin
            case (c_wa)
                12'h300: begin
                    N.mstatus[3] = c_wd[3]; N.mstatus[7] = c_wd[7];
                    N.mstatus[12:11] = c_wd[12:11]; N.mstatus[14:13] = c_wd[14:13];
                end
                12'h001: N.fflags = c_wd[4:0];
                12'h002: N.frm = c_wd[2:0];
                12'h003: begin N.fflags = c_wd[4:0]; N.frm = c_wd[7:5]; end
                12'h304: N.mie = c_wd & 32'h888;
                12'h347: N.mth = c_wd[7:0];
                12'h305: N.mtvec = (c_wd[1:0] == 2'b11) ? {c_wd[31:6], 6'b000011}
                                                         : {c_wd[31:2], 1'b0, c_wd[0]};
                12'h340: N.mscratch = c_wd;
                12'h341: N.mepc = c_wd;
                12'h342: if (m_clic()) begin
                             N.mcause = {c_wd[31], 19'd0, c_wd[11:0]};
                             N.mpil = c_wd[23:16]; N.mstatus[7] = c_wd[27];
                         end else N.mcause = c_wd;
                12'h343: N.mtval = c_wd;
                12'hB00: N.mcycle[31:0] = c_wd;
                12'hB80: N.mcycle[63:32] = c_wd;
                12'hB02: N.minstret[31:0] = c_wd;
                12'hB82: N.minstret[63:32] = c_wd;
                12'h7B0: N.dcsr = c_wd;
                12'h7B2: N.dscratch0 = c_wd;
                default: ;
            endcase
        end
        S = N;
    endtask

    // =========================================================================
    // So sanh to hop + cap nhat mo hinh
    // =========================================================================
    string tag = "";

    task automatic comb_check();
        integer i;
        check(xq1  === mx_rd(xr1),  $sformatf("%s x read1 x%0d=%h mong %h", tag, xr1, xq1, mx_rd(xr1)));
        check(xq2  === mx_rd(xr2),  $sformatf("%s x read2 x%0d=%h mong %h", tag, xr2, xq2, mx_rd(xr2)));
        check(xq1l === mx_rd(xr1l), $sformatf("%s x read1_l1 x%0d=%h mong %h", tag, xr1l, xq1l, mx_rd(xr1l)));
        check(xq2l === mx_rd(xr2l), $sformatf("%s x read2_l1 x%0d=%h mong %h", tag, xr2l, xq2l, mx_rd(xr2l)));
        check(xqd  === mx_rd(xdra), $sformatf("%s x dbg x%0d=%h mong %h", tag, xdra, xqd, mx_rd(xdra)));
        check(fq1  === mf[fr1],  $sformatf("%s f read1 f%0d=%h mong %h", tag, fr1, fq1, mf[fr1]));
        check(fq2  === mf[fr2],  $sformatf("%s f read2 f%0d=%h mong %h", tag, fr2, fq2, mf[fr2]));
        check(fq3  === mf[fr3],  $sformatf("%s f read3 f%0d=%h mong %h", tag, fr3, fq3, mf[fr3]));
        check(fq1l === mf[fr1l], $sformatf("%s f read1_l1 f%0d=%h mong %h", tag, fr1l, fq1l, mf[fr1l]));
        check(fq2l === mf[fr2l], $sformatf("%s f read2_l1 f%0d=%h mong %h", tag, fr2l, fq2l, mf[fr2l]));
        check(fqd  === mf[fdra], $sformatf("%s f dbg f%0d=%h mong %h", tag, fdra, fqd, mf[fdra]));
        for (i = 0; i < 2; i++) begin
            check(o_rd[i]  === m_csr_rd(c_ra, i),  $sformatf("%s c%0d csr_read[%h]=%h mong %h", tag, i, c_ra, o_rd[i], m_csr_rd(c_ra, i)));
            check(o_rdl[i] === m_csr_rd(c_ral, i), $sformatf("%s c%0d csr_read_l1[%h]=%h mong %h", tag, i, c_ral, o_rdl[i], m_csr_rd(c_ral, i)));
            check(o_drd[i] === m_csr_rd(c_dra, i), $sformatf("%s c%0d dbg_read[%h]=%h mong %h", tag, i, c_dra, o_drd[i], m_csr_rd(c_dra, i)));
            check(o_mtvec[i] === S.mtvec, $sformatf("%s c%0d mtvec_out=%h mong %h", tag, i, o_mtvec[i], S.mtvec));
            check(o_mepc[i]  === S.mepc,  $sformatf("%s c%0d mepc_out=%h mong %h", tag, i, o_mepc[i], S.mepc));
            check(o_mie[i]   === S.mie,   $sformatf("%s c%0d mie_out=%h mong %h", tag, i, o_mie[i], S.mie));
            check(o_smie[i]  === S.mstatus[3], $sformatf("%s c%0d mstatus_mie=%b", tag, i, o_smie[i]));
            check(o_clic[i]  === m_clic(), $sformatf("%s c%0d clic_mode=%b", tag, i, o_clic[i]));
            check(o_mil[i]   === S.mil,   $sformatf("%s c%0d mil=%h mong %h", tag, i, o_mil[i], S.mil));
            check(o_mth[i]   === S.mth,   $sformatf("%s c%0d mintthresh=%h mong %h", tag, i, o_mth[i], S.mth));
            check(o_dpc[i]   === S.dpc,   $sformatf("%s c%0d dpc=%h mong %h", tag, i, o_dpc[i], S.dpc));
            check(o_dcsr[i]  === S.dcsr,  $sformatf("%s c%0d dcsr=%h mong %h", tag, i, o_dcsr[i], S.dcsr));
            check(o_frm[i]   === S.frm,   $sformatf("%s c%0d frm_out=%h mong %h", tag, i, o_frm[i], S.frm));
            check(o_fsoff[i] === ((S.mstatus[14:13] == 2'b00) || i == 0),
                  $sformatf("%s c%0d fs_off_out=%b", tag, i, o_fsoff[i]));
            check(o_illw[i] === (c_we && c_op != 0 && c_wa[11:10] == 2'b11),
                  $sformatf("%s c%0d csr_illegal_write=%b (we=%b op=%0d a=%h)", tag, i, o_illw[i], c_we, c_op, c_wa));
            check(o_illa[i] === (c_we && !m_exists(c_wa, i, c_halted)),
                  $sformatf("%s c%0d csr_illegal_addr=%b (we=%b a=%h halted=%b)", tag, i, o_illa[i], c_we, c_wa, c_halted));
        end
    endtask

    task automatic m_next();
        if (!reset_n) return;               // async reset (x, csr) / sync chan ghi (f)
        // ---- register_file
        if (xdm && xdwe) begin
            if (xdwa != 0) mx[xdwa] = xdwd;
        end else begin
            if (xw0 && xa0  != 0) mx[xa0]  = xd0;
            if (xw1 && xa1  != 0) mx[xa1]  = xd1;
            if (xo0 && xoa0 != 0) mx[xoa0] = xod0;
            if (xo1 && xoa1 != 0) mx[xoa1] = xod1;
        end
        // ---- f_register_file
        if (fdm && fdwe) mf[fdwa] = fdwd;
        else begin
            if (fw0) mf[fa0] = fd0;
            if (fw1) mf[fa1] = fd1;
        end
        // ---- csr
        m_csr_next();
    endtask

    task automatic step();
        #1;
        comb_check();
        m_next();
        @(negedge clk);
    endtask

    task automatic do_reset();
        reset_n = 1'b0;
        mx[2] = 32'h8001_0000;
        m_csr_reset();
        #1 comb_check();
        @(negedge clk);           // mot canh posedge voi reset_n = 0
        step();                   // them mot canh nua van trong reset
        reset_n = 1'b1;
    endtask

    task automatic idle();
        xw0 = 0; xw1 = 0; xo0 = 0; xo1 = 0; xdm = 0; xdwe = 0;
        fw0 = 0; fw1 = 0; fdm = 0; fdwe = 0;
        c_fwe = 0; c_fsd = 0; c_we = 0; c_op = 0; c_cnt = 0; c_ist = 0;
        c_te = 0; c_tc = 0; c_me = 0; c_mc = 0; c_clicirq = 0; c_dwe = 0;
        c_hreq = 0;
    endtask

    // ---- tien ich CSR ---------------------------------------------------------
    task automatic csr_w(input [11:0] a, input [31:0] d, input [1:0] op = 2'b01);
        c_we = 1; c_op = op; c_wa = a; c_wd = d;
        step();
        c_we = 0; c_op = 0;
    endtask
    // doc qua cong csr_addr cua ca hai instance (khong ton thoi gian mo phong)
    task automatic csr_r(input [11:0] a, output [31:0] v0, output [31:0] v1);
        c_ra = a; #0.01; v0 = o_rd[0]; v1 = o_rd[1];
    endtask
    task automatic expect_csr(input [11:0] a, input [31:0] e, input string what);
        reg [31:0] v0, v1;
        csr_r(a, v0, v1);
        check(v0 === e && v1 === e, $sformatf("%s: csr[%h] = %h/%h mong %h", what, a, v0, v1, e));

    endtask

    // =========================================================================
    reg [31:0] v0, v1;
    integer i, k, cyc;

    initial begin
        $display("=== tb_register_file ===");
        for (i = 0; i < 32; i++) begin mx[i] = 'x; mf[i] = 'x; end
        mx[0] = 0;
        xr1 = 0; xr2 = 0; xr1l = 0; xr2l = 0; xdra = 0; xa0 = 0; xa1 = 0; xoa0 = 0; xoa1 = 0;
        xd0 = 0; xd1 = 0; xod0 = 0; xod1 = 0; xdwa = 0; xdwd = 0;
        fr1 = 0; fr2 = 0; fr3 = 0; fr1l = 0; fr2l = 0; fdra = 0; fa0 = 0; fa1 = 0; fd0 = 0; fd1 = 0;
        fdwa = 0; fdwd = 0;
        c_fset = 0; c_meip = 0; c_msip = 0; c_mtip = 0; c_ra = 0; c_ral = 0; c_wa = 0; c_wd = 0;
        c_tcause = 0; c_tpc = 0; c_tval = 0; c_lvl = 0; c_halted = 0; c_dpcin = 0;
        c_dra = 0; c_dwa = 0; c_dwd = 0;
        idle();
        m_csr_reset();
        reset_n = 1'b0;
        mx[2] = 32'h8001_0000;
        @(negedge clk); @(negedge clk);
        tag = "C1";
        #1 comb_check();
        reset_n = 1'b1;
        @(negedge clk);

        // ---------------- C1 gia tri reset (hang so dac ta, doc lap mo hinh) --
        expect_csr(12'h300, 32'h0000_3800, "C1 mstatus reset");
        csr_r(12'h301, v0, v1);
        check(v0 === 32'h4000_1104, $sformatf("C1 misa F=0 %h", v0));
        check(v1 === 32'h4000_1124, $sformatf("C1 misa F=1 %h", v1));
        expect_csr(12'hF13, 32'h0100_0000, "C1 mimpid");
        expect_csr(12'hF11, 0, "C1 mvendorid"); expect_csr(12'hF12, 0, "C1 marchid");
        expect_csr(12'hF14, 0, "C1 mhartid");
        expect_csr(12'h7B0, 32'h3, "C1 dcsr reset");
        expect_csr(12'h003, 0, "C1 fcsr reset (frm RNE)");
        for (i = 0; i < 12; i++) begin
            reg [11:0] a;
            a = (i == 0) ? 12'h304 : (i == 1) ? 12'h305 : (i == 2) ? 12'h340 : (i == 3) ? 12'h341 :
                (i == 4) ? 12'h342 : (i == 5) ? 12'h343 : (i == 6) ? 12'h347 : (i == 7) ? 12'hFB1 :
                (i == 8) ? 12'hB00 : (i == 9) ? 12'hB82 : (i == 10) ? 12'h7B1 : 12'h7B2;
            expect_csr(a, 0, "C1 reset = 0");
        end
        check(o_fsoff[0] === 1 && o_fsoff[1] === 0, "C1 fs_off_out F0=1 F1=0 (FS=Initial)");
        check(o_frm[0] === 3'b000, "C1 frm_out RNE");

        // ---------------- X1 reset x2 + X2 ghi/doc ---------------------------
        tag = "X1";
        xr1 = 2; #0.01; check(xq1 === 32'h8001_0000, "X1 x2 reset = 0x80010000");
        tag = "X2";
        // ghi 31 thanh ghi qua lan luot 4 cong, roi doc qua moi cong
        for (i = 0; i < 32; i++) begin
            xw0 = (i % 4 == 0); xa0  = i; xd0  = $urandom;
            xw1 = (i % 4 == 1); xa1  = i; xd1  = $urandom;
            xo0 = (i % 4 == 2); xoa0 = i; xod0 = $urandom;
            xo1 = (i % 4 == 3); xoa1 = i; xod1 = $urandom;
            fw0 = (i % 2 == 0); fa0 = i; fd0 = $urandom;
            fw1 = (i % 2 == 1); fa1 = i; fd1 = $urandom;
            step();
        end
        idle();
        for (i = 0; i < 32; i++) begin
            xr1 = i; xr2 = 31 - i; xr1l = (i + 7) % 32; xr2l = (i + 13) % 32; xdra = i;
            fr1 = i; fr2 = 31 - i; fr3 = (i + 3) % 32; fr1l = (i + 7) % 32; fr2l = (i + 13) % 32; fdra = i;
            step();
        end
        xr1 = 0; #0.01; check(xq1 === 0, "X2 x0 = 0 sau khi ghi x0");
        // F1: f0 la thanh ghi that
        tag = "F1";
        fw0 = 1; fa0 = 0; fd0 = 32'hDEAD_BEEF; step(); idle();
        fr1 = 0; #0.01; check(fq1 === 32'hDEAD_BEEF, "F1 f0 doc lai 0xDEADBEEF");

        // ---------------- X3 uu tien + khong bypass ---------------------------
        tag = "X3";
        xw0 = 1; xw1 = 1; xo0 = 1; xo1 = 1; xa0 = 5; xa1 = 5; xoa0 = 5; xoa1 = 5;
        xd0 = 32'h1111_1111; xd1 = 32'h2222_2222; xod0 = 32'h3333_3333; xod1 = 32'h4444_4444;
        xr1 = 5; v0 = mx[5];
        #0.01; check(xq1 === v0, "X3 doc cung chu ky ghi = gia tri CU (khong bypass)");
        step(); idle();
        #0.01; check(xq1 === 32'h4444_4444, "X3 ooo1 thang khi 4 cong cung rd");
        xw0 = 1; xw1 = 1; xa0 = 2; xa1 = 2; xd0 = 32'hA; xd1 = 32'hB; xr1 = 2; step(); idle();
        #0.01; check(xq1 === 32'hB, "X3 x2: lane1 thang lane0");
        xw1 = 1; xo0 = 1; xa1 = 2; xoa0 = 2; xd1 = 32'hC; xod0 = 32'hD; step(); idle();
        xo0 = 1; xo1 = 1; xoa0 = 2; xoa1 = 2; xod0 = 32'hE; xod1 = 32'hF; step(); idle();
        #0.01; check(xq1 === 32'hF, "X3 x2: ooo1 thang ooo0");
        xw0 = 1; xa0 = 2; xd0 = 32'h1234; step(); idle();
        tag = "F1";
        fw0 = 1; fw1 = 1; fa0 = 9; fa1 = 9; fd0 = 32'h5; fd1 = 32'h6; fr1 = 9; step(); idle();
        #0.01; check(fq1 === 32'h6, "F1 lane1 thang lane0");

        // ---------------- X4 debug --------------------------------------------
        tag = "X4";
        xdm = 1; xdwe = 1; xdwa = 7; xdwd = 32'hD0D0_0007; xw0 = 1; xa0 = 8; xd0 = 32'h8888;
        fdm = 1; fdwe = 1; fdwa = 7; fdwd = 32'hF0F0_0007; fw0 = 1; fa0 = 8; fd0 = 32'h8888;
        step(); idle();
        xdm = 1; xdwe = 1; xdwa = 0; xdwd = 32'hFFFF_FFFF; step(); idle();   // x0 qua debug
        xdm = 1; xdwe = 1; xdwa = 2; xdwd = 32'h8000_4000; step(); idle();   // x2 qua debug
        xdm = 1; xw0 = 1; xa0 = 9; xd0 = 32'h9999; fdm = 1; fw0 = 1; fa0 = 9; fd0 = 32'h9999;
        step(); idle();                                                       // dbg_mode, khong dbg_we
        xdwe = 1; xdwa = 10; xdwd = 32'hBAD; fdwe = 1; fdwa = 10; fdwd = 32'hBAD; step(); idle();
        xdra = 7; fdra = 7; #0.01;
        check(xqd === 32'hD0D0_0007 && fqd === 32'hF0F0_0007, "X4 dbg ghi/doc");
        xdra = 8; fdra = 8; #0.01;
        check(xqd === mx[8] && xqd !== 32'h8888, "X4 ghi pipeline bi chan khi debug ghi");

        // ---------------- F2 reset dong bo chan ghi -------------------------
        tag = "F2";
        xw0 = 1; xa0 = 3; xd0 = 32'h3333_0000; fw0 = 1; fa0 = 3; fd0 = 32'h3333_0000;
        fdm = 1; fdwe = 1; fdwa = 4; fdwd = 32'h4444;
        do_reset(); idle();
        fr1 = 3; fr2 = 4; xr1 = 3; xr2 = 2; #0.01;
        check(fq1 === mf[3] && fq2 === mf[4], "F2 khong ghi khi reset_n=0");
        check(xq2 === 32'h8001_0000, "X1 reset lai x2");
        check(xq1 === mx[3], "X1 x3 KHONG bi reset");

        // ---------------- C2 lenh CSR / WARL mstatus / mie ------------------
        tag = "C2";
        csr_w(12'h340, 32'hCAFE_0001, 2'b00);
        expect_csr(12'h340, 0, "C2 csr_op=00 khong ghi");
        csr_w(12'h340, 32'hCAFE_0001, 2'b01); expect_csr(12'h340, 32'hCAFE_0001, "C2 op=01");
        csr_w(12'h340, 32'hCAFE_0002, 2'b10); expect_csr(12'h340, 32'hCAFE_0002, "C2 op=10");
        csr_w(12'h340, 32'hCAFE_0003, 2'b11); expect_csr(12'h340, 32'hCAFE_0003, "C2 op=11");
        c_we = 0; c_op = 1; c_wa = 12'h340; c_wd = 0; step(); c_op = 0;
        expect_csr(12'h340, 32'hCAFE_0003, "C2 csr_write_en=0 khong ghi");
        csr_w(12'h300, 32'hFFFF_FFFF);
        expect_csr(12'h300, 32'h8000_7888, "C2 mstatus WARL (MIE MPIE MPP FS + SD)");
        csr_w(12'h300, 32'h0);
        expect_csr(12'h300, 32'h0, "C2 mstatus = 0");
        check(o_fsoff[1] === 1, "C2 FS=Off -> fs_off_out F1");
        tag = "C11";
        csr_r(12'h300, v0, v1);
        spec_note(v0[12:11] == 2'b11, $sformatf("mstatus.MPP ghi 00 doc ra %b (M-only: dac ta MPP chi = 11)", v0[12:11]));
       
        tag = "C2";
        csr_w(12'h300, 32'h0000_3808);
        csr_w(12'h304, 32'hFFFF_FFFF); expect_csr(12'h304, 32'h888, "C2 mie mask 0x888");
        check(o_mie[0] === 32'h888, "C2 mie_out");
        csr_w(12'h301, 32'h0); csr_r(12'h301, v0, v1); check(v0 === 32'h4000_1104 && v1 === 32'h4000_1124, "C2 misa ghi bi bo qua");

        // ---------------- C3 mtvec -----------------------------------------
        tag = "C3";
        csr_w(12'h305, 32'h8000_0101); expect_csr(12'h305, 32'h8000_0101, "C3 vectored");
        check(o_mtvec[0] === 32'h8000_0101 && o_clic[0] === 0, "C3 mtvec_out");
        csr_w(12'h305, 32'h8000_0106); expect_csr(12'h305, 32'h8000_0104, "C3 mode 10 -> 00");
        csr_w(12'h305, 32'h8000_00FF); expect_csr(12'h305, 32'h8000_00C3, "C3 CLIC can 64B");
        check(o_clic[0] === 1 && o_clic[1] === 1, "C3 clic_mode");
        csr_w(12'h305, 32'h0000_1000); expect_csr(12'h305, 32'h0000_1000, "C3 direct");

        // ---------------- C4 chi doc / khong ton tai ------------------------
        tag = "C4";
        c_we = 1; c_op = 2'b01; c_wa = 12'hF11; #0.01;
        check(o_illw[0] && o_illw[1], "C4 ghi mvendorid -> illegal_write");
        c_op = 0; #0.01; check(!o_illw[0], "C4 csrr mvendorid khong illegal");
        c_wa = 12'hC00; c_op = 2'b10; #0.01; check(o_illw[0] && !o_illa[0], "C4 ghi cycle illegal_write");
        c_wa = 12'h301; c_op = 2'b01; #0.01; check(!o_illw[0] && !o_illa[0], "C4 misa ghi duoc (WARL)");
        
        c_op = 0;
        c_wa = 12'h306; #0.01; check(o_illa[0] && o_illa[1], "C4 mcounteren khong ton tai");
        c_wa = 12'h310; #0.01; check(o_illa[0], "C4 mstatush khong ton tai");
        c_wa = 12'h320; #0.01; check(o_illa[0], "C4 mcountinhibit khong ton tai");
        c_wa = 12'hC01; #0.01; check(o_illa[0], "C4 time da bo -> illegal");
        c_wa = 12'h3A0; #0.01; check(!o_illa[0], "C4 pmpcfg0 ton tai");
        c_wa = 12'h3BF; #0.01; check(!o_illa[0], "C4 pmpaddr15 ton tai");
        c_wa = 12'h003; #0.01; check(o_illa[0] && !o_illa[1], "C4 fcsr: F0 illegal, F1 hop le");
        c_wa = 12'h7B0; #0.01; check(o_illa[0], "C4 dcsr ngoai debug -> illegal");
        c_halted = 1; #0.01; check(!o_illa[0], "C4 dcsr trong debug hop le");
        c_halted = 0; c_we = 0;
        step();

        // ---------------- C5 trap / mret ------------------------------------
        tag = "C5";
        csr_w(12'h300, 32'h0000_0008);                      // MIE=1, MPP=00
        c_te = 1; c_we = 1; c_op = 1; c_wa = 12'h340; c_wd = 32'h5555;   // freeze: enter khong commit
        step(); step(); step();
        c_we = 0; c_op = 0;
        expect_csr(12'h300, 32'h0000_0008, "C5 trap_enter khong commit: mstatus khong doi");
        expect_csr(12'h340, 32'hCAFE_0003, "C5 trap_enter chan CSR write");
        c_tc = 1; c_tcause = 32'h8000_0007; c_tpc = 32'h0000_1234; c_tval = 32'hABCD;
        c_we = 1; c_op = 1; c_wa = 12'h341; c_wd = 32'h9999;   // ghi mepc cung chu ky -> bi chan
        step(); idle();
        expect_csr(12'h341, 32'h1234, "C5 mepc");
        expect_csr(12'h342, 32'h8000_0007, "C5 mcause");
        expect_csr(12'h343, 32'hABCD, "C5 mtval");
        expect_csr(12'h300, 32'h0000_1880, "C5 MPIE=1 MIE=0 MPP=11");
        check(o_smie[0] === 0 && o_mepc[1] === 32'h1234, "C5 mstatus_mie/mepc_out");
        c_me = 1; c_we = 1; c_op = 1; c_wa = 12'h340; c_wd = 32'h7777; step();   // mret_exec chan
        c_we = 0; c_op = 0; c_mc = 1; step(); idle();
        expect_csr(12'h300, 32'h0000_1888, "C5 mret: MIE=MPIE MPIE=1");
        expect_csr(12'h340, 32'hCAFE_0003, "C5 mret_exec chan CSR write");

        // ---------------- C6 mip --------------------------------------------
        tag = "C6";
        c_meip = 1; expect_csr(12'h344, 32'h800, "C6 meip"); c_meip = 0;
        c_mtip = 1; expect_csr(12'h344, 32'h080, "C6 mtip"); c_mtip = 0;
        c_msip = 1; expect_csr(12'h344, 32'h008, "C6 msip");
        c_meip = 1; c_mtip = 1; expect_csr(12'h344, 32'h888, "C6 ca ba");

        // ---------------- C7 CLIC -------------------------------------------
        tag = "C7";
        csr_w(12'h305, 32'h0000_2003);                       // CLIC mode
        expect_csr(12'h344, 0, "C7 mip doc 0 trong CLIC");
        expect_csr(12'h304, 0, "C7 mie doc 0 trong CLIC");
        check(o_mie[0] === 32'h888, "C7 mie_out van la mie that");
        csr_w(12'h347, 32'hFFFF_FF42); expect_csr(12'h347, 32'h42, "C7 mintthresh");
        check(o_mth[0] === 8'h42, "C7 mintthresh_out");
        c_tc = 1; c_te = 1; c_clicirq = 1; c_lvl = 8'd5; c_tcause = 32'h8000_0013; step(); idle();
        expect_csr(12'hFB1, 32'h0500_0000, "C7 mil=5");
        c_tc = 1; c_te = 1; c_clicirq = 1; c_lvl = 8'd9; c_tcause = 32'h8000_0014; step(); idle();
        expect_csr(12'hFB1, 32'h0900_0000, "C7 long nhau mil=9");
        expect_csr(12'h342, 32'hB005_0014, "C7 mcause CLIC: mpil=5 mpp=11 mpie=0");
        c_tc = 1; c_te = 1; c_clicirq = 0; c_tcause = 32'h2; step(); idle();   // exception: mil giu
        expect_csr(12'hFB1, 32'h0900_0000, "C7 exception khong doi mil");
        csr_w(12'h342, 32'h8803_0011);                       // mpie=1 mpil=3
        expect_csr(12'h342, 32'hB803_0011, "C7 ghi mcause CLIC");
        csr_r(12'h300, v0, v1); check(v0[7] === 1, "C7 mcause.mpie = mstatus.MPIE");
        c_mc = 1; c_me = 1; step(); idle();
        expect_csr(12'hFB1, 32'h0300_0000, "C7 mret mil<-mpil");
        csr_w(12'h305, 32'h0000_2000);                       // ve CLINT
        expect_csr(12'h342, 32'h8000_0011, "C7 mcause ngoai CLIC");
        c_mc = 1; c_me = 1; step(); idle();
        expect_csr(12'hFB1, 0, "C7 mret ngoai CLIC mil<-0");

        // ---------------- C8 bo dem ---------------------------------------
        tag = "C8";
        c_ra = 12'hB00; c_ral = 12'hC02; c_cnt = 1; c_ist = 1;
        for (i = 0; i < 5; i++) step();                         // cong doc theo doi moi chu ky
        c_cnt = 0; c_ist = 0;
        csr_w(12'hB00, 32'hFFFF_FFFE); csr_w(12'hB80, 32'h1);
        c_cnt = 1; step(); step(); c_cnt = 0;
        expect_csr(12'hC80, 32'h2, "C8 carry vao mcycleh");
        expect_csr(12'hC00, 32'h0, "C8 mcycle thap tran");
        csr_w(12'hB80, 32'hFFFF_FFFF); csr_w(12'hB00, 32'hFFFF_FFFF);
        c_cnt = 1; step(); c_cnt = 0;
        expect_csr(12'hB80, 0, "C8 tran 64 bit"); expect_csr(12'hB00, 0, "C8 tran 64 bit thap");
        csr_w(12'hB02, 32'hFFFF_FFFF); csr_w(12'hB82, 32'h7FFF_FFFF);
        c_ist = 1; step(); c_ist = 0;
        expect_csr(12'hC82, 32'h8000_0000, "C8 minstreth carry");
        c_cnt = 1; c_ist = 1; csr_w(12'hB00, 32'h100); csr_w(12'hB02, 32'h200);   // ghi cung chu ky dem
        c_cnt = 0; c_ist = 0;
        expect_csr(12'hB00, 32'h101, "C8 ghi thang dem (+1 chu ky sau)");
        c_cnt = 1; csr_w(12'hB80, 32'h5); c_cnt = 0;

        // ---------------- C9 fcsr / FS --------------------------------------
        tag = "C9";
        csr_w(12'h003, 32'hFFFF_FFFF); expect_csr(12'h003, 32'hFF, "C9 fcsr");
        check(o_frm[1] === 3'h7, "C9 frm_out");
        csr_w(12'h001, 32'h0); expect_csr(12'h003, 32'hE0, "C9 fflags khong cham frm");
        csr_w(12'h002, 32'h2); expect_csr(12'h003, 32'h40, "C9 frm khong cham fflags");
        expect_csr(12'h002, 32'h2, "C9 doc frm");
        c_fwe = 1; c_fset = 5'b00101; step(); c_fset = 5'b10000; step(); c_fwe = 0;
        expect_csr(12'h001, 32'h15, "C9 fflags tich luy (OR)");
        csr_w(12'h300, 32'h0000_2000);                       // FS = Initial
        c_fsd = 1; step(); c_fsd = 0;
        expect_csr(12'h300, 32'h8000_6000, "C9 fs_dirty -> FS=Dirty, SD=1");
        csr_w(12'h300, 32'h0000_0000);                       // FS = Off
        c_fwe = 1; c_fset = 1; step(); c_fwe = 0;
        expect_csr(12'h300, 32'h0, "C9 FS=Off khong len Dirty");
        check(o_fsoff[1] === 1 && o_fsoff[0] === 1, "C9 fs_off_out");
        csr_w(12'h300, 32'h0000_4000);                       // FS = Clean
        check(o_fsoff[1] === 0 && o_fsoff[0] === 1, "C9 fs_off_out F0 luon 1");
        c_fwe = 1; c_fset = 2; c_we = 1; c_op = 1; c_wa = 12'h001; c_wd = 0; step(); idle();
        expect_csr(12'h001, 0, "C9 csrw fflags thang gop co cung chu ky");
        tag = "C11";
        csr_r(12'h300, v0, v1);
        spec_note(v0[14:13] == 2'b00, $sformatf("ENABLE_F=0 nhung mstatus.FS = %b ghi duoc (dac ta: chi doc 0)", v0[14:13]));
       

        // ---------------- C10 debug -----------------------------------------
        tag = "C10";
        c_dpcin = 32'h0000_4444; c_halted = 1; c_hreq = 1; step(); c_hreq = 0;
        expect_csr(12'h7B1, 32'h4444, "C10 dpc<-pc khi halt");
        csr_r(12'h7B0, v0, v1); check(v0[8:6] === 3'd3, "C10 dcsr.cause=3 (haltreq)");
        c_dpcin = 32'h5555; step();
        expect_csr(12'h7B1, 32'h4444, "C10 khong chup lai khi van halted");
        c_dwe = 1; c_dwa = 12'h7B1; c_dwd = 32'h6666; step();
        c_dwa = 12'h7B0; c_dwd = 32'h4000_0003; step();
        c_dwa = 12'h7B2; c_dwd = 32'h1; step(); c_dwe = 0;       // dscratch qua dbg port: khong co duong ghi
        expect_csr(12'h7B1, 32'h6666, "C10 dbg ghi dpc");
        expect_csr(12'h7B0, 32'h4000_0003, "C10 dbg ghi dcsr");
        csr_w(12'h7B1, 32'h7777); expect_csr(12'h7B1, 32'h7777, "C10 csrw dpc");
        c_te = 1; csr_w(12'h7B1, 32'h8888); c_te = 0;
        expect_csr(12'h7B1, 32'h7777, "C10 csrw dpc bi chan khi trap_enter");
        csr_w(12'h7B2, 32'h1234_5678); expect_csr(12'h7B2, 32'h1234_5678, "C10 dscratch0");
        csr_w(12'h7B0, 32'h0000_0013); expect_csr(12'h7B0, 32'h13, "C10 csrw dcsr");
        c_dra = 12'h341; #0.01; check(o_drd[0] === S.mepc, "C10 dbg_read mepc");
        c_halted = 0; step();
        c_halted = 1; c_hreq = 0; c_dpcin = 32'h9990; step(); idle();
        csr_r(12'h7B0, v0, v1); check(v0[8:6] === 3'd4, "C10 dcsr.cause=4 (step)");
        c_halted = 0; step();

        // ---------------- R ngau nhien --------------------------------------
        tag = "R";
        begin
            reg [11:0] pool [$];
            pool = '{12'hF11, 12'hF12, 12'hF13, 12'hF14, 12'h300, 12'h301, 12'h304, 12'h305,
                     12'h340, 12'h341, 12'h342, 12'h343, 12'h344, 12'h347, 12'hFB1,
                     12'h3A0, 12'h3A1, 12'h3A2, 12'h3A3, 12'h3B0, 12'h3B1, 12'h3B2, 12'h3B3, 12'h3B4, 12'h3B5,
                     12'h3B6, 12'h3B7, 12'h3B8, 12'h3B9, 12'h3BA, 12'h3BB, 12'h3BC, 12'h3BD, 12'h3BE, 12'h3BF,
                     12'hB00, 12'hB80, 12'hB02, 12'hB82, 12'hC00, 12'hC80, 12'hC02, 12'hC82,
                     12'h001, 12'h002, 12'h003, 12'h7B0, 12'h7B1, 12'h7B2,
                     12'h306, 12'h310, 12'h320, 12'hC01, 12'h7C0, 12'h000};
            for (cyc = 0; cyc < 20000; cyc++) begin
                tag = $sformatf("R#%0d", cyc);
                if (cyc % 4999 == 4998) begin do_reset(); idle(); continue; end
                // register_file
                {xw0, xw1, xo0, xo1} = $urandom;
                if ($urandom_range(3) == 0) begin
                    xa0 = $urandom_range(3); xa1 = $urandom_range(3); xoa0 = $urandom_range(3); xoa1 = $urandom_range(3);
                end else begin
                    xa0 = $urandom; xa1 = $urandom; xoa0 = $urandom; xoa1 = $urandom;
                end
                xd0 = $urandom; xd1 = $urandom; xod0 = $urandom; xod1 = $urandom;
                xr1 = $urandom; xr2 = $urandom; xr1l = $urandom; xr2l = $urandom; xdra = $urandom;
                xdm = ($urandom_range(9) == 0); xdwe = $urandom; xdwa = $urandom; xdwd = $urandom;
                // f_register_file
                {fw0, fw1} = $urandom;
                fa0 = $urandom; fa1 = ($urandom_range(3) == 0) ? fa0 : $urandom;
                fd0 = $urandom; fd1 = $urandom;
                fr1 = $urandom; fr2 = $urandom; fr3 = $urandom; fr1l = $urandom; fr2l = $urandom; fdra = $urandom;
                fdm = ($urandom_range(9) == 0); fdwe = $urandom; fdwa = $urandom; fdwd = $urandom;
                // csr
                c_ra  = pool[$urandom_range(pool.size() - 1)];
                c_ral = ($urandom_range(7) == 0) ? 12'($urandom) : pool[$urandom_range(pool.size() - 1)];
                c_dra = pool[$urandom_range(pool.size() - 1)];
                c_wa  = ($urandom_range(15) == 0) ? 12'($urandom) : pool[$urandom_range(pool.size() - 1)];
                c_wd  = $urandom;
                if (c_wa == 12'h300 && $urandom_range(1)) c_wd[14:13] = 2'b01;
                c_op  = $urandom; c_we = ($urandom_range(2) != 0);
                c_cnt = ($urandom_range(3) != 0); c_ist = $urandom;
                c_te  = ($urandom_range(7) == 0); c_tc = c_te & $urandom;
                c_me  = ($urandom_range(7) == 0); c_mc = c_me & $urandom;
                c_tcause = $urandom; c_tpc = $urandom; c_tval = $urandom;
                c_clicirq = $urandom; c_lvl = $urandom;
                c_fwe = ($urandom_range(3) == 0); c_fsd = ($urandom_range(3) == 0); c_fset = $urandom;
                {c_meip, c_msip, c_mtip} = $urandom;
                if ($urandom_range(15) == 0) c_halted = ~c_halted;
                c_hreq = $urandom; c_dpcin = $urandom;
                c_dwe = ($urandom_range(7) == 0);
                c_dwa = ($urandom_range(1)) ? (12'h7B0 + $urandom_range(2)) : 12'($urandom);
                c_dwd = $urandom;
                step();
            end
        end

        $display("SPEC DEVIATION COUNT = %0d (ghi nhan, khong tinh FAIL - xem vplan 29/30)", n_spec);
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        $display("RESULT: %s", n_fail == 0 ? "PASS" : "FAIL");
        $finish;
    end
endmodule
