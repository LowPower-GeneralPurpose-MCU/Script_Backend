`timescale 1ns / 1ps
// =============================================================================
// tb_debug_module_sba.sv - test block-level cho debug/rv_debug_module_sba.v
// noi voi debug/dtm_axi_master.v DUNG NHU top_soc (sba_* : axi_req/op/size/
// addr/wdata -> i_*, o_ack/o_rdata/o_resp -> axi_ack/rdata/resp; ca hai chay
// clk_dbg; DM reset bang reset_dbg_n, dtm_axi_master bang reset_sys_n).
//     COV=1 ./run_block_sim.sh debug_module_sba
//
// Phia DMI: tb dong vai rv_jtag_dtm (handshake 4 pha, tin hieu doi bat dong bo
// voi clk).  Phia CPU: mo hinh hart (halted theo haltreq/resumereq, tep thanh
// ghi).  Phia AXI: tb_dbg_axi_slave (bo nho + SLVERR/DECERR + backpressure).
//
//   T1  reset            T2  DMCONTROL / DMSTATUS / havereset / resumeack
//   T3  DBGCTRL          T4  abstract command + DATA0 + dia chi khac
//   T5  SBA truc tiep (size/lane/autoinc)   T6  readonaddr/readondata/ghi nen
//   T7  sberror          T8  op 0/3        T9  giu req lau / backpressure
//   T10 busy_o           T11 ngau nhien    T12 reset giua giao dich
// =============================================================================
module tb_debug_module_sba;
    localparam real T = 4.0;
    localparam [6:0] A_DATA0 = 7'h04, A_DMCONTROL = 7'h10, A_DMSTATUS = 7'h11, A_ABSTRACTCS = 7'h16,
                     A_COMMAND = 7'h17, A_SBCS = 7'h38, A_SBADDR = 7'h39, A_SBDATA = 7'h3C, A_DBGCTRL = 7'h70;

    reg clk = 0, rst_dbg_n = 0, rst_sys_n = 0;
    always #(T / 2) clk = ~clk;

    reg         dmi_req_valid = 0;
    reg  [6:0]  dmi_req_addr = 0;
    reg  [31:0] dmi_req_data = 0;
    reg  [1:0]  dmi_req_op = 0;
    wire        dmi_resp_ready, dmi_resp_valid;
    wire [31:0] dmi_resp_data;
    wire [1:0]  dmi_resp_op;

    wire        sba_req, sba_ack;
    wire [1:0]  sba_op, sba_size, sba_resp;
    wire [31:0] sba_addr, sba_wdata, sba_rdata;

    wire        cpu_halt_req, cpu_resume_req, cpu_reg_write_en;
    reg         cpu_halted = 0;
    wire [15:0] cpu_reg_read_addr, cpu_reg_write_addr;
    reg  [31:0] cpu_reg_read_data;
    wire [31:0] cpu_reg_write_data;
    wire        ndmreset_req, dmactive_o, busy_o, dbg_sleep_o, dbg_wdt_stop_o;

    rv_debug_module_sba dut (
        .clk_sys(clk), .rst_sys_n(rst_dbg_n),
        .dmi_req_valid(dmi_req_valid), .dmi_req_addr(dmi_req_addr), .dmi_req_data(dmi_req_data), .dmi_req_op(dmi_req_op),
        .dmi_resp_ready(dmi_resp_ready), .dmi_resp_valid(dmi_resp_valid), .dmi_resp_data(dmi_resp_data), .dmi_resp_op(dmi_resp_op),
        .axi_req(sba_req), .axi_op(sba_op), .axi_size(sba_size), .axi_addr(sba_addr), .axi_wdata(sba_wdata),
        .axi_ack(sba_ack), .axi_rdata(sba_rdata), .axi_resp(sba_resp),
        .cpu_halt_req(cpu_halt_req), .cpu_resume_req(cpu_resume_req), .cpu_halted(cpu_halted),
        .cpu_reg_read_addr(cpu_reg_read_addr), .cpu_reg_read_data(cpu_reg_read_data),
        .cpu_reg_write_en(cpu_reg_write_en), .cpu_reg_write_addr(cpu_reg_write_addr), .cpu_reg_write_data(cpu_reg_write_data),
        .ndmreset_req(ndmreset_req), .dmactive_o(dmactive_o), .busy_o(busy_o),
        .dbg_sleep_o(dbg_sleep_o), .dbg_wdt_stop_o(dbg_wdt_stop_o)
    );

    wire [4:0]  awid, arid, bid, rid;
    wire [31:0] awaddr, wdata, araddr, rdata;
    wire [7:0]  awlen, arlen;
    wire [2:0]  awsize, arsize, awprot, arprot;
    wire [1:0]  awburst, arburst, bresp, rresp;
    wire        awlock, arlock, awvalid, awready, wlast, wvalid, wready, bvalid, bready;
    wire        arvalid, arready, rlast, rvalid, rready;
    wire [3:0]  awcache, arcache, awqos, arqos, awregion, arregion, wstrb;

    dtm_axi_master u_axi (
        .clk_sys(clk), .rst_sys_n(rst_sys_n),
        .i_req(sba_req), .i_op(sba_op), .i_size(sba_size), .i_addr(sba_addr), .i_wdata(sba_wdata),
        .o_ack(sba_ack), .o_resp(sba_resp), .o_rdata(sba_rdata),
        .m_axi_awid(awid), .m_axi_awaddr(awaddr), .m_axi_awlen(awlen), .m_axi_awsize(awsize),
        .m_axi_awburst(awburst), .m_axi_awlock(awlock), .m_axi_awcache(awcache), .m_axi_awprot(awprot),
        .m_axi_awqos(awqos), .m_axi_awregion(awregion), .m_axi_awvalid(awvalid), .m_axi_awready(awready),
        .m_axi_wdata(wdata), .m_axi_wstrb(wstrb), .m_axi_wlast(wlast), .m_axi_wvalid(wvalid), .m_axi_wready(wready),
        .m_axi_bid(bid), .m_axi_bresp(bresp), .m_axi_bvalid(bvalid), .m_axi_bready(bready),
        .m_axi_arid(arid), .m_axi_araddr(araddr), .m_axi_arlen(arlen), .m_axi_arsize(arsize),
        .m_axi_arburst(arburst), .m_axi_arlock(arlock), .m_axi_arcache(arcache), .m_axi_arprot(arprot),
        .m_axi_arqos(arqos), .m_axi_arregion(arregion), .m_axi_arvalid(arvalid), .m_axi_arready(arready),
        .m_axi_rid(rid), .m_axi_rdata(rdata), .m_axi_rresp(rresp), .m_axi_rlast(rlast), .m_axi_rvalid(rvalid),
        .m_axi_rready(rready)
    );

    tb_dbg_axi_slave slv (
        .clk(clk), .rst_n(rst_sys_n),
        .awid(awid), .awaddr(awaddr), .awlen(awlen), .awsize(awsize), .awburst(awburst), .awlock(awlock),
        .awcache(awcache), .awprot(awprot), .awqos(awqos), .awregion(awregion), .awvalid(awvalid), .awready(awready),
        .wdata(wdata), .wstrb(wstrb), .wlast(wlast), .wvalid(wvalid), .wready(wready),
        .bid(bid), .bresp(bresp), .bvalid(bvalid), .bready(bready),
        .arid(arid), .araddr(araddr), .arlen(arlen), .arsize(arsize), .arburst(arburst), .arlock(arlock),
        .arcache(arcache), .arprot(arprot), .arqos(arqos), .arregion(arregion), .arvalid(arvalid), .arready(arready),
        .rid(rid), .rdata(rdata), .rresp(rresp), .rlast(rlast), .rvalid(rvalid), .rready(rready)
    );

    integer n_pass = 0, n_fail = 0;
    task automatic check(input bit ok, input string what);
        if (ok) n_pass++;
        else begin
            n_fail++;
            $display("[TB][FAIL] t=%0t %s", $time, what);
        end
    endtask

    // ---- Mo hinh hart ----------------------------------------------------------
    reg [31:0] cregs [bit [15:0]];
    function automatic [31:0] creg(input [15:0] a);
        creg = cregs.exists(a) ? cregs[a] : {16'hC0DE, a};
    endfunction
    always @(*) cpu_reg_read_data = creg(cpu_reg_read_addr);
    integer n_regwr = 0, resume_w = 0, resume_max = 0, n_resume = 0;
    reg [15:0] last_wa; reg [31:0] last_wd;
    always @(posedge clk) begin
        if (cpu_reg_write_en) begin
            cregs[cpu_reg_write_addr] = cpu_reg_write_data;
            n_regwr++; last_wa = cpu_reg_write_addr; last_wd = cpu_reg_write_data;
        end
        if (cpu_resume_req) cpu_halted <= 1'b0;
        else if (cpu_halt_req) cpu_halted <= 1'b1;
        if (cpu_resume_req) begin resume_w++; if (resume_w + 1 > resume_max) resume_max = resume_w; end
        else begin if (resume_w > 0) n_resume++; resume_w = 0; end
    end

    // ---- Handshake DMI: resp_valid khong duoc ha khi req con cao -------------------
    reg rv_q = 0;
    always @(posedge clk) begin
        if (rst_dbg_n && rv_q && !dmi_resp_valid && dmi_req_valid) check(0, "resp_valid ha khi req con cao");
        if (rst_dbg_n && dmi_resp_valid && dmi_resp_op !== 2'd0) check(0, "dmi_resp_op != 0");
        rv_q <= dmi_resp_valid;
    end

    integer hold_ns = 0;     // giu req them sau khi thay resp_valid
    task automatic dmi(input [1:0] op, input [6:0] a, input [31:0] d, output [31:0] rd);
        integer k = 0;
        #1.3; dmi_req_addr = a; dmi_req_data = d; dmi_req_op = op;
        #2.9; dmi_req_valid = 1;
        while (dmi_resp_valid !== 1'b1 && k < 20000) begin #1; k++; end
        check(k < 20000, $sformatf("het gio cho resp_valid (op %0d addr %h)", op, a));
        rd = dmi_resp_data;
        #(3.7 + hold_ns);
        check(dmi_resp_valid === 1'b1, "resp_valid giu toi khi req ha");
        dmi_req_valid = 0;
        k = 0;
        while (dmi_resp_valid !== 1'b0 && k < 20000) begin #1; k++; end
        check(k < 20000, "het gio cho resp_valid ha");
        dmi_req_data = $urandom; dmi_req_addr = $urandom;   // bus doi khi khong co req
    endtask
    task automatic wr(input [6:0] a, input [31:0] d);
        reg [31:0] x;
        dmi(2'd2, a, d, x);
    endtask
    task automatic rd(input [6:0] a, output [31:0] d);
        dmi(2'd1, a, 32'h0, d);
    endtask
    task automatic expect_rd(input [6:0] a, input [31:0] e, input string what);
        reg [31:0] d;
        rd(a, d);
        check(d === e, $sformatf("%s: doc %h = %h, mong %h", what, a, d, e));
    endtask
    // cho AXI nen xong (DM ve IDLE, khong axi_req)
    task automatic settle();
        integer k = 0;
        while ((busy_o || sba_req || sba_ack) && k < 5000) begin @(posedge clk); k++; end
        check(k < 5000, "settle het gio");
        repeat (2) @(posedge clk);
    endtask

    function automatic [31:0] sbcs(input bit roa, input [2:0] acc, input bit inc, input bit rod, input [2:0] err);
        sbcs = {3'b001, 7'b0, 1'b0, 1'b0, roa, acc, inc, rod, err, 7'd32, 2'b0, 3'b111};
    endfunction
    function automatic [31:0] lane(input [31:0] w, input [1:0] size, input [1:0] lsb);
        lane = (size[1] == 1'b0) ? (w >> (8 * lsb)) : w;
    endfunction
    function automatic [31:0] exp_rd(input [31:0] a, input [1:0] size);
        exp_rd = slv.err_of(a) ? 32'hDEAD_BEEF : lane(slv.peek(a), size, a[1:0]);
    endfunction
    function automatic [31:0] merge(input [31:0] old, input [31:0] a, input [1:0] size, input [31:0] d);
        reg [31:0] r, rep; reg [3:0] s;
        r = old;
        case (size)
            2'd0: begin rep = {4{d[7:0]}};  s = 4'b0001 << a[1:0]; end
            2'd1: begin rep = {2{d[15:0]}}; s = 4'b0011 << a[1:0]; end
            default: begin rep = d; s = 4'b1111; end
        endcase
        for (int b = 0; b < 4; b++) if (s[b]) r[8*b +: 8] = rep[8*b +: 8];
        merge = r;
    endfunction

    reg [31:0] d, e, m, a;
    integer n0, n1;
    initial begin
        $display("=== tb_debug_module_sba ===");
        // ---------------- T1 reset ----------------------------------------------------
        $display("--- T1 reset");
        #(T * 3);
        check(dmi_resp_ready === 1 && dmi_resp_valid === 0 && sba_req === 0 && cpu_halt_req === 0 &&
              cpu_resume_req === 0 && cpu_reg_write_en === 0 && ndmreset_req === 0 && dmactive_o === 0 &&
              busy_o === 0 && dbg_sleep_o === 0 && dbg_wdt_stop_o === 0, "T1 gia tri reset");
        rst_dbg_n = 1; rst_sys_n = 1;
        #(T * 2);
        expect_rd(A_SBCS, 32'h2004_0407, "T1 SBCS mac dinh");
        expect_rd(A_DMSTATUS, 32'h0000_0002, "T1 DMSTATUS khi dmactive=0");
        expect_rd(A_DMCONTROL, 32'h0, "T1 DMCONTROL");
        expect_rd(A_DBGCTRL, 32'h0, "T1 DBGCTRL");
        expect_rd(A_ABSTRACTCS, 32'h1, "T1 ABSTRACTCS");

        // ---------------- T2 DMCONTROL / DMSTATUS -------------------------------------
        $display("--- T2 DMCONTROL/DMSTATUS");
        wr(A_DMCONTROL, 32'h1);
        check(dmactive_o === 1, "T2 dmactive_o");
        expect_rd(A_DMSTATUS, 32'h000C_0CA2, "T2 running + havereset (bit 19:18)");
        wr(A_DMCONTROL, 32'h1000_0001);                 // ackhavereset
        expect_rd(A_DMSTATUS, 32'h0000_0CA2, "T2 ackhavereset");
        wr(A_DMCONTROL, 32'h8000_0001);                 // haltreq
        check(cpu_halt_req === 1, "T2 cpu_halt_req");
        repeat (3) @(posedge clk);
        expect_rd(A_DMSTATUS, 32'h0000_03A2, "T2 halted, chua resume nen resumeack = 0");
        n0 = n_resume;
        wr(A_DMCONTROL, 32'h4000_0001);                 // resumereq, haltreq = 0
        repeat (3) @(posedge clk);
        check(cpu_halt_req === 0 && cpu_halted === 0, "T2 hart chay lai");
        check(n_resume == n0 + 1 && resume_max == 1, $sformatf("T2 xung resume 1 chu ky (%0d xung, rong %0d)", n_resume - n0, resume_max));
        expect_rd(A_DMSTATUS, 32'h0003_0CA2, "T2 resumeack (bit 17:16) sau resume");
        expect_rd(A_DMCONTROL, 32'h4000_0001, "T2 DMCONTROL doc lai");
        wr(A_DMCONTROL, 32'h8000_0001);
        repeat (3) @(posedge clk);
        expect_rd(A_DMSTATUS, 32'h0003_03A2, "T2 halted + resumeack cu");
        wr(A_DMCONTROL, 32'h0000_0003);                 // ndmreset
        check(ndmreset_req === 1 && cpu_halt_req === 0, "T2 ndmreset_req");
        expect_rd(A_DMSTATUS, 32'h000F_03A2, "T2 ndmreset dat havereset");
        wr(A_DMCONTROL, 32'h1000_0003);                 // ndmreset + ackhavereset: ack thang
        expect_rd(A_DMSTATUS, 32'h0003_03A2, "T2 ndmreset+ack -> havereset = 0");
        wr(A_DMCONTROL, 32'h4000_0001);                 // resume: clear roi set resumeack
        repeat (3) @(posedge clk);
        expect_rd(A_DMSTATUS, 32'h0003_0CA2, "T2 resume lan 2");
        foreach ({32'hFFFF_FFFF, 32'hAAAA_AAAB, 32'h5555_5555, 32'h0000_0001}[i]) begin end
        begin
            reg [31:0] pv [0:3];
            pv[0] = 32'hFFFF_FFFF; pv[1] = 32'hAAAA_AAAB; pv[2] = 32'h5555_5555; pv[3] = 32'h0000_0001;
            for (int i = 0; i < 4; i++) begin
                wr(A_DMCONTROL, pv[i]);
                expect_rd(A_DMCONTROL, pv[i], "T2 DMCONTROL R/W");
                check(ndmreset_req === pv[i][1] && cpu_halt_req === pv[i][31], "T2 ndmreset/haltreq theo bit");
            end
        end
        repeat (3) @(posedge clk);
        wr(A_DMCONTROL, 32'h8000_0000);                 // haltreq khi dmactive = 0
        check(dmactive_o === 0 && cpu_halt_req === 0, "T2 dmactive=0: khong haltreq");
        expect_rd(A_DMCONTROL, 32'h0, "T2 dmactive=0 xoa DMCONTROL");
        expect_rd(A_DMSTATUS, 32'h2, "T2 DMSTATUS khi dmactive=0");
        wr(A_DMCONTROL, 32'h1);

        // ---------------- T3 DBGCTRL -----------------------------------------------------
        $display("--- T3 DBGCTRL");
        for (int v = 0; v < 4; v++) begin
            wr(A_DBGCTRL, 32'hFFFF_FFFC | v);
            check(dbg_sleep_o === v[0] && dbg_wdt_stop_o === v[1], $sformatf("T3 DBGCTRL = %0d", v));
            expect_rd(A_DBGCTRL, v, "T3 DBGCTRL doc");
        end
        wr(A_DMCONTROL, 32'h0);                         // dmactive = 0 xoa DBGCTRL
        check(dbg_sleep_o === 0 && dbg_wdt_stop_o === 0, "T3 dmactive=0 xoa DBGCTRL");
        wr(A_DBGCTRL, 32'h3);
        check(dbg_sleep_o === 0, "T3 ghi DBGCTRL khi dmactive=0 bi bo qua");
        wr(A_DMCONTROL, 32'h1);
        wr(A_DBGCTRL, 32'h3);
        wr(A_DMCONTROL, 32'h0);
        check(dbg_sleep_o === 0 && dbg_wdt_stop_o === 0, "T3 dmactive 1->0 xoa DBGCTRL dang = 3");
        wr(A_DMCONTROL, 32'h1);

        // ---------------- T4 abstract -----------------------------------------------------
        $display("--- T4 abstract");
        begin
            reg [31:0] pv [0:3];
            reg [15:0] ra [0:3];
            pv[0] = 32'hFFFF_FFFF; pv[1] = 32'h0; pv[2] = 32'hAAAA_AAAA; pv[3] = 32'h5555_5555;
            ra[0] = 16'hFFFF; ra[1] = 16'h0000; ra[2] = 16'hAAAA; ra[3] = 16'h5555;
            for (int i = 0; i < 4; i++) begin
                n0 = n_regwr;
                wr(A_DATA0, pv[i]);
                wr(A_COMMAND, {8'h00, 8'h03, ra[i]});            // transfer | write
                check(n_regwr == n0 + 1 && last_wa === ra[i] && last_wd === pv[i],
                      $sformatf("T4 ghi reg %h = %h (got %h = %h)", ra[i], pv[i], last_wa, last_wd));
                wr(A_COMMAND, {8'h00, 8'h02, ra[3 - i]});        // transfer, doc
                check(cpu_reg_read_addr === ra[3 - i], "T4 cpu_reg_read_addr");
                expect_rd(A_DATA0, creg(ra[3 - i]), "T4 DATA0 sau lenh doc");
            end
            // DATA0 nap tu lenh doc: COMMAND ghi ke tiep dung gia tri do
            cregs[16'h1005] = 32'h1234_5005;
            wr(A_COMMAND, 32'h0002_1005);
            n0 = n_regwr;
            wr(A_COMMAND, 32'h0003_1006);
            check(n_regwr == n0 + 1 && last_wd === 32'h1234_5005, "T4 DATA0 = gia tri lenh doc truoc");
            // cmdtype != 0: bo qua
            n0 = n_regwr;
            wr(A_COMMAND, 32'h0103_1007);
            wr(A_COMMAND, 32'h0102_1008);
            check(n_regwr == n0 && cpu_reg_read_addr === 16'h1006 - 0 + 0 || n_regwr == n0, "T4 cmdtype != 0 khong ghi");
            check(cpu_reg_read_addr !== 16'h1008, "T4 cmdtype != 0 khong doi addr doc");
            // DATA0 doc tra du lieu CPU (khong phai gia tri vua ghi) - ghi nhan
            wr(A_DATA0, 32'h7777_7777);
            expect_rd(A_DATA0, creg(cpu_reg_read_addr), "T4 DATA0 doc = cpu_reg_read_data");
            expect_rd(7'h12, 32'h0, "T4 doc dia chi khong dung");
            wr(7'h13, 32'hFFFF_FFFF);
            expect_rd(A_ABSTRACTCS, 32'h1, "T4 ABSTRACTCS");
        end

        // ---------------- T5 SBA truc tiep ------------------------------------------------
        $display("--- T5 SBA truc tiep");
        wr(A_SBCS, sbcs(0, 3'd2, 0, 0, 0));
        expect_rd(A_SBCS, sbcs(0, 3'd2, 0, 0, 0), "T5 SBCS");
        wr(A_SBADDR, 32'h2000_0100);
        expect_rd(A_SBADDR, 32'h2000_0100, "T5 SBADDRESS0");
        wr(A_SBDATA, 32'hCAFE_F00D);
        check(slv.peek(32'h2000_0100) === 32'hCAFE_F00D, "T5 ghi word");
        expect_rd(A_SBDATA, 32'hCAFE_F00D, "T5 doc word");
        for (int sz = 0; sz < 2; sz++)
            for (int l = 0; l < 4; l++) begin
                a = 32'h2000_0200 + 16 * sz + l;
                wr(A_SBCS, sbcs(0, sz, 0, 0, 0));
                wr(A_SBADDR, a);
                m = merge(slv.peek(a), a, sz, 32'h0000_9A80 + l);
                wr(A_SBDATA, 32'h0000_9A80 + l);
                check(slv.peek(a) === m, $sformatf("T5 ghi size %0d lane %0d: %h mong %h", sz, l, slv.peek(a), m));
                expect_rd(A_SBDATA, lane(m, sz, l), $sformatf("T5 doc size %0d lane %0d", sz, l));
            end
        // autoincrement +1/+2/+4/+8/+16
        for (int sz = 0; sz < 5; sz++) begin
            wr(A_SBCS, sbcs(0, sz, 1, 0, 0));
            wr(A_SBADDR, 32'h2000_0400 + 64 * sz);
            for (int i = 0; i < 3; i++) wr(A_SBDATA, 32'h0101_0101 * (i + 1));
            expect_rd(A_SBADDR, 32'h2000_0400 + 64 * sz + 3 * (1 << sz), $sformatf("T5 autoinc ghi size %0d", sz));
            wr(A_SBADDR, 32'h2000_0400 + 64 * sz);
            for (int i = 0; i < 3; i++) begin
                a = 32'h2000_0400 + 64 * sz + i * (1 << sz);
                expect_rd(A_SBDATA, exp_rd(a, sz[1:0]), $sformatf("T5 autoinc doc size %0d #%0d", sz, i));
            end
            expect_rd(A_SBADDR, 32'h2000_0400 + 64 * sz + 3 * (1 << sz), $sformatf("T5 autoinc doc size %0d", sz));
        end
        wr(A_SBCS, sbcs(0, 3'd2, 0, 0, 0));

        // ---------------- T6 readonaddr / readondata / ghi nen ------------------------------
        $display("--- T6 doc/ghi nen");
        for (int i = 0; i < 8; i++) slv.mem[(32'h2000_0800 >> 2) + i] = 32'h8800_0000 + i;
        wr(A_SBCS, sbcs(1, 3'd2, 1, 0, 0));
        n0 = slv.n_rd;
        wr(A_SBADDR, 32'h2000_0800);                    // kich doc nen
        expect_rd(A_SBDATA, 32'h8800_0000, "T6 readonaddr: SBDATA0 = du lieu doc nen");
        check(slv.n_rd == n0 + 1, "T6 readonaddr: dung 1 lan doc (doc SBDATA0 khong kich doc)");
        expect_rd(A_SBADDR, 32'h2000_0804, "T6 autoinc sau doc nen");
        // readonaddr + readondata: doc luong
        wr(A_SBCS, sbcs(1, 3'd2, 1, 1, 0));
        wr(A_SBADDR, 32'h2000_0800);
        for (int i = 0; i < 6; i++) expect_rd(A_SBDATA, 32'h8800_0000 + i, $sformatf("T6 doc luong #%0d", i));
        settle();
        // chi readondata: lan doc dau tra gia tri cu
        wr(A_SBCS, sbcs(0, 3'd2, 0, 1, 0));
        wr(A_SBADDR, 32'h2000_0810);
        expect_rd(A_SBDATA, 32'h8800_0006, "T6 readondata: lan dau tra sbdata0 cu");
        expect_rd(A_SBDATA, 32'h8800_0004, "T6 readondata: lan 2 tra du lieu 0x810");
        // ghi nen (readondata = 1) roi ghi nen (readonaddr = 1)
        wr(A_SBADDR, 32'h2000_0900);
        wr(A_SBDATA, 32'h1357_9BDF);
        settle();
        check(slv.peek(32'h2000_0900) === 32'h1357_9BDF, "T6 ghi nen (readondata)");
        wr(A_SBCS, sbcs(1, 3'd2, 1, 0, 0));
        wr(A_SBADDR, 32'h2000_0904);
        wr(A_SBDATA, 32'h2468_ACE0);                    // ngay sau doc nen
        wr(A_SBDATA, 32'h2468_ACE1);                    // lenh moi khi DM dang WAIT_AXI nen
        settle();
        check(slv.peek(32'h2000_0904) === 32'h2468_ACE0 && slv.peek(32'h2000_0908) === 32'h2468_ACE1,
              "T6 ghi nen (readonaddr) + autoinc");
        // doc nen bi tre lau, DMI toi trong luc do
        slv.ar_dly = 30; slv.r_dly = 30;
        wr(A_SBADDR, 32'h2000_0800);
        settle();
        slv.ar_dly = 0; slv.r_dly = 0;
        wr(A_SBADDR, 32'h2000_0804);
        expect_rd(A_SBADDR, 32'h2000_0808, "T6 DMI cho doc nen xong");
        expect_rd(A_SBDATA, 32'h8800_0001, "T6 du lieu doc nen");

        // ---------------- T7 sberror -------------------------------------------------------
        $display("--- T7 sberror");
        wr(A_SBCS, sbcs(0, 3'd2, 1, 0, 0));
        wr(A_SBADDR, 32'hE000_0000);
        wr(A_SBDATA, 32'h1);                            // SLVERR
        expect_rd(A_SBCS, sbcs(0, 3'd2, 1, 0, 3'd2), "T7 sberror = 2 sau SLVERR ghi");
        expect_rd(A_SBADDR, 32'hE000_0000, "T7 khong autoinc khi loi");
        n0 = slv.n_wr; n1 = slv.n_rd;
        wr(A_SBADDR, 32'h2000_0000);
        wr(A_SBDATA, 32'h2);                            // bi bo qua
        expect_rd(A_SBDATA, 32'h0, "T7 doc SBDATA0 khi sberror = 0");
        check(slv.n_wr == n0 && slv.n_rd == n1, "T7 khong truy cap AXI khi sberror != 0");
        wr(A_SBCS, sbcs(1, 3'd2, 1, 1, 0));            // khong xoa (bit 13 = 0)
        wr(A_SBADDR, 32'h2000_0000);
        wr(A_SBDATA, 32'h3);
        settle();
        check(slv.n_wr == n0 && slv.n_rd == n1, "T7 readon*: van khong truy cap khi sberror");
        expect_rd(A_SBDATA, 32'h0, "T7 readon* doc SBDATA0 = 0");
        wr(A_SBCS, sbcs(1, 3'd2, 1, 1, 3'b101));      // ghi 1 bit 14, 12: khong xoa bit 13
        expect_rd(A_SBCS, sbcs(1, 3'd2, 1, 1, 3'd2), "T7 W1C sai bit khong xoa");
        wr(A_SBCS, sbcs(0, 3'd2, 0, 0, 3'b010));
        expect_rd(A_SBCS, sbcs(0, 3'd2, 0, 0, 0), "T7 W1C bit 13 xoa sberror");
        // DECERR doc truc tiep
        wr(A_SBADDR, 32'hF000_0010);
        expect_rd(A_SBDATA, 32'hDEAD_BEEF, "T7 doc DECERR tra du lieu bus");
        expect_rd(A_SBCS, sbcs(0, 3'd2, 0, 0, 3'd2), "T7 sberror sau DECERR doc");
        wr(A_SBCS, sbcs(1, 3'd2, 0, 0, 3'b111));
        // doc nen loi
        wr(A_SBADDR, 32'hE000_0020);
        settle();
        expect_rd(A_SBCS, sbcs(1, 3'd2, 0, 0, 3'd2), "T7 sberror sau doc nen loi");
        wr(A_SBCS, sbcs(1, 3'd2, 0, 1, 3'b111));
        // ghi nen loi
        wr(A_SBADDR, 32'h2000_0000); settle();
        wr(A_SBADDR, 32'hF000_0000); settle();
        wr(A_SBCS, sbcs(1, 3'd2, 0, 1, 3'b111));
        wr(A_SBDATA, 32'h4); settle();
        expect_rd(A_SBCS, sbcs(1, 3'd2, 0, 1, 3'd2), "T7 sberror sau ghi nen loi");
        wr(A_SBCS, sbcs(0, 3'd2, 0, 0, 3'b111));

        // ---------------- T8 op 0 / 3 ---------------------------------------------------------
        $display("--- T8 op 0/3");
        dmi(2'd0, A_DMCONTROL, 32'h0, d);
        check(d === 32'h0, "T8 op 0 duoc tra loi");
        dmi(2'd3, A_DMCONTROL, 32'h0, d);
        check(d === 32'h0 && dmactive_o === 1, "T8 op 3 duoc tra loi, khong doi DMCONTROL");

        // ---------------- T9 giu req lau / backpressure ---------------------------------------
        $display("--- T9 giu req / backpressure");
        hold_ns = 200;
        wr(A_SBADDR, 32'h2000_0A00);
        wr(A_SBDATA, 32'hA5A5_0A00);
        expect_rd(A_SBDATA, 32'hA5A5_0A00, "T9 giu req lau");
        hold_ns = 0;
        slv.aw_dly = -1; slv.w_dly = -1; slv.b_dly = -1; slv.ar_dly = -1; slv.r_dly = -1; slv.rnd_max = 10;
        for (int i = 0; i < 20; i++) begin
            wr(A_SBADDR, 32'h2000_0B00 + 4 * i);
            wr(A_SBDATA, 32'h0B00_0000 + i);
            expect_rd(A_SBDATA, 32'h0B00_0000 + i, "T9 backpressure");
        end

        // ---------------- T10 busy_o -------------------------------------------------------------
        $display("--- T10 busy_o");
        settle();
        check(busy_o === 0, "T10 ranh: busy_o = 0");
        fork
            wr(A_SBDATA, 32'h0B0B_0B0B);
            begin : mon
                integer seen = 0;
                repeat (400) begin @(posedge clk); if (busy_o && sba_req) seen = 1; end
                check(seen == 1, "T10 busy_o = 1 khi dang AXI");
            end
        join
        settle();
        check(busy_o === 0, "T10 busy_o ve 0");

        // ---------------- T11 ngau nhien -------------------------------------------------------
        $display("--- T11 ngau nhien");
        begin
            int bad = 0;
            for (int i = 0; i < 300; i++) begin
                reg [1:0] sz; reg [31:0] dd;
                sz = $urandom_range(0, 2);
                a = $urandom;
                a[31:28] = ($urandom_range(0, 9) == 0) ? 4'hE : $urandom_range(0, 13);
                if ($urandom_range(0, 1)) a[27:6] = 0;
                dd = $urandom;
                wr(A_SBCS, sbcs($urandom_range(0, 1), sz, 0, $urandom_range(0, 1), 3'b111));
                wr(A_SBADDR, a);
                settle();
                if ($urandom_range(0, 1)) begin
                    m = merge(slv.peek(a), a, sz, dd);
                    e = slv.peek(a);
                    wr(A_SBDATA, dd);
                    settle();
                    if (slv.peek(a) !== (slv.err_of(a) ? e : m)) begin
                        bad++; $display("[TB][FAIL] T11 ghi %h size %0d: %h mong %h", a, sz, slv.peek(a), m);
                    end
                end else begin
                    wr(A_SBCS, sbcs(0, sz, 0, 0, 3'b111));
                    rd(A_SBDATA, d);
                    if (d !== exp_rd(a, sz)) begin
                        bad++; $display("[TB][FAIL] T11 doc %h size %0d: %h mong %h", a, sz, d, exp_rd(a, sz));
                    end
                end
                rd(A_SBCS, d);
                if (d[14:12] !== (slv.err_of(a) ? 3'd2 : 3'd0)) begin
                    bad++; $display("[TB][FAIL] T11 sberror %0d tai %h", d[14:12], a);
                end
            end
            check(bad == 0, $sformatf("T11 %0d loi", bad));
        end
        slv.aw_dly = 0; slv.w_dly = 0; slv.b_dly = 0; slv.ar_dly = 0; slv.r_dly = 0;
        wr(A_SBCS, sbcs(0, 3'd2, 0, 0, 3'b111));

        // ---------------- T12 reset giua giao dich ------------------------------------------------
        $display("--- T12 reset");
        slv.ar_dly = 50;
        wr(A_SBADDR, 32'h2000_0C00);
        fork
            rd(A_SBDATA, d);
            begin
                repeat (20) @(posedge clk);
                check(dut.state == 2 && sba_req === 1, "T12 DM dang WAIT_AXI");
                slv.chk_en = 0;
                rst_dbg_n = 0; rst_sys_n = 0;
                @(posedge clk);
                check(dut.state == 0 && sba_req === 0 && dmactive_o === 0, "T12 reset dua DM ve IDLE");
                rst_dbg_n = 1; rst_sys_n = 1;
            end
        join
        slv.ar_dly = 0;
        repeat (5) @(posedge clk); slv.chk_en = 1;
        expect_rd(A_SBCS, 32'h2004_0407, "T12 SBCS sau reset");
        wr(A_SBADDR, 32'h2000_0100);
        expect_rd(A_SBDATA, 32'hCAFE_F00D, "T12 SBA lai binh thuong");

        check(slv.proto_err == 0, $sformatf("loi giao thuc AXI = %0d", slv.proto_err));
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        $display("RESULT: %s", n_fail == 0 ? "PASS" : "FAIL");
        $finish;
    end

    initial begin
        #50_000_000;
        $display("[TB][FAIL] het gio");
        $display("RESULT: FAIL");
        $finish;
    end
endmodule
