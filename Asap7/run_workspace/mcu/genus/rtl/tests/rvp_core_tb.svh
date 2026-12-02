// =============================================================================
// rvp_core_tb.svh - harness block-level cho core/riscv_pipeline.v, dung chung
// boi tb_riscv_pipeline.sv va tb_pipeline_stage.sv (`include trong than module).
//
// DUT chinh: riscv_pipeline #(ENABLE_F=1) + defparam bat A (CHI trong tb).
// Bo nho lenh/du lieu HANH VI (64 KiB tai 0x0001_0000), nap tests/riscv_pipeline.mem
// sinh boi gen_riscv_pipeline_mem.py.  Chuong trinh tu ghi chu ky vao 0x0001_C000;
// tb so voi tests/riscv_pipeline_sig.mem.
//
//   I-cache mo hinh: doc to hop word can le chua icache_addr; stall ngau nhien
//                    (pha 1); vung 0xE000_0000 -> icache_error.
//   D-cache mo hinh: stall >= 1 chu ky / truy cap (nhu dcache.v: IDLE luon stall),
//                    them ngau nhien o pha 1; trich byte/half theo mem_size_top;
//                    AMO bat tay 3 chu ky (dcache_amo_capture); fence stall;
//                    dcache_block -> stall toi khi request rut; 0xE000_0000 -> loi.
//   Hop thu 0xF000_0000: xem gen_riscv_pipeline_mem.py.
//   DUT phu dut2: HALT_ON_ECALL=1, ENABLE_F=0 -> riscv_done, nhanh no_fregfile.
// =============================================================================
    localparam [31:0] RV_BASE = 32'h0001_0000;
    localparam [31:0] RV_SIG  = 32'h0001_C000;
    localparam integer RV_WORDS = 16384;

    reg clk = 0;
    reg reset_n = 0;
    reg riscv_start = 0;
    always #5 clk = ~clk;

    integer n_pass = 0, n_fail = 0;
    task automatic check(input bit ok, input string what);
        if (ok) n_pass++;
        else begin
            n_fail++;
            if (n_fail < 60) $display("[TB][FAIL] t=%0t %s", $time, what);
        end
    endtask

    // ---------------------------------------------------------------- DUT
    reg  [2:0]  irq_lines;          // {mtip, msip, meip}
    reg         clic_valid, clic_shv;
    reg  [7:0]  clic_level;
    reg  [4:0]  clic_id;
    wire        clic_ack;
    wire [4:0]  clic_ack_id;
    wire        riscv_done;
    wire        ic_req;
    wire [31:0] ic_addr;
    reg  [31:0] ic_data;
    reg         ic_stall, ic_err;
    wire        dc_rd, dc_wr, dc_fence, dc_amo_req, dc_block;
    wire [31:0] dc_addr, dc_wdata;
    reg  [31:0] dc_rdata;
    wire        dc_amo_cap;
    reg         dc_stall, dc_err;
    wire [1:0]  dc_size;
    wire        dc_uns;
    wire        wfi_sleep;
    reg         dbg_halt_req = 0, dbg_resume_req = 0;
    wire        dbg_halted;
    reg  [15:0] dbg_raddr = 0;
    wire [31:0] dbg_rdata;
    reg         dbg_we = 0;
    reg  [15:0] dbg_waddr = 0;
    reg  [31:0] dbg_wdata = 0;
    wire        ic_req1;
    wire [31:0] ic_addr1;

    riscv_pipeline #(.ENABLE_F(1)) dut (
        .clk(clk), .reset_n(reset_n), .riscv_start(riscv_start),
        .meip_i(irq_lines[0]), .msip_i(irq_lines[1]), .mtip_i(irq_lines[2]),
        .clic_irq_valid_i(clic_valid), .clic_irq_id_i(clic_id),
        .clic_irq_level_i(clic_level), .clic_irq_shv_i(clic_shv),
        .clic_ack_o(clic_ack), .clic_ack_id_o(clic_ack_id),
        .reset_vector_in(RV_BASE), .riscv_done(riscv_done),
        .icache_read_req(ic_req), .icache_addr(ic_addr), .icache_read_data(ic_data),
        .icache_hit(!ic_stall), .icache_stall(ic_stall), .icache_error(ic_err),
        .icache_read_req_lane1(ic_req1), .icache_addr_lane1(ic_addr1),
        .icache_read_data_lane1(32'h0), .icache_hit_lane1(1'b0), .icache_stall_lane1(1'b0),
        .dcache_read_req(dc_rd), .dcache_write_req(dc_wr), .dcache_fence(dc_fence),
        .dcache_addr(dc_addr), .dcache_write_data(dc_wdata), .dcache_read_data(dc_rdata),
        .dcache_amo_req(dc_amo_req), .dcache_amo_capture(dc_amo_cap),
        .dcache_hit(!dc_stall), .dcache_stall(dc_stall), .dcache_error(dc_err),
        .dcache_block(dc_block), .mem_size_top(dc_size), .mem_unsigned_top(dc_uns),
        .wfi_sleep_out(wfi_sleep),
        .dbg_halt_req(dbg_halt_req), .dbg_resume_req(dbg_resume_req), .dbg_halted(dbg_halted),
        .dbg_reg_read_addr(dbg_raddr), .dbg_reg_read_data(dbg_rdata),
        .dbg_reg_write_en(dbg_we), .dbg_reg_write_addr(dbg_waddr), .dbg_reg_write_data(dbg_wdata));

    // A chi bat trong mo phong (nhu tb_amo_core.sv)
    defparam dut.ID.MCU.ENABLE_A_EXTENSION = 1;
    defparam dut.MEM.ENABLE_A_EXTENSION    = 1;

    // ---------------------------------------------------------------- bo nho
    reg [31:0] mem [0:RV_WORDS-1];
    reg [31:0] img [0:RV_WORDS-1];
    reg [31:0] sig_exp [0:1023];

    function automatic bit in_mem(input [31:0] a);
        return (a >= RV_BASE) && (a < RV_BASE + 4 * RV_WORDS);
    endfunction
    function automatic [31:0] mrd(input [31:0] a);
        return in_mem(a) ? mem[(a - RV_BASE) >> 2] : 32'h0;
    endfunction
    function automatic bit is_err(input [31:0] a);
        return a[31:28] == 4'hE;
    endfunction

    // ---------------------------------------------------------------- I-cache
    integer stall_mode = 0;          // 0: khong ngau nhien, 1: stall ngau nhien
    reg ic_rnd = 0;
    // Giao thuc nhu icache.v / tcm.v: MOI yeu cau ton it nhat 1 chu ky stall
    // (IDLE phat doc mang, LOOKUP tra hit).  ic_lk = dang o LOOKUP cho ic_lk_a.
    // Luu y: core GIA DINH dieu nay - voi bo nho lenh 0 chu ky cho, lenh dich
    // ngay sau flush (flush_temp giu pc them 1 nhip) bi lay va chay HAI lan.
    reg        ic_lk = 0;
    reg [31:0] ic_lk_a = 0;
    always @(posedge clk) begin
        ic_rnd <= (stall_mode != 0) && ($urandom_range(3) == 0);
        if (ic_req && !ic_lk) begin ic_lk <= 1; ic_lk_a <= ic_addr; end
        else if (!ic_req || !ic_stall || ic_lk_a != ic_addr) ic_lk <= 0;
    end
    always @(*) begin
        ic_stall = ic_req && (!(ic_lk && ic_lk_a == ic_addr) || ic_rnd);
        ic_data  = mrd({ic_addr[31:2], 2'b00});
        ic_err   = ic_req && !ic_stall && is_err(ic_addr);
    end

    // ---------------------------------------------------------------- D-cache
    reg        dc_busy = 0;
    reg  [2:0] dc_cnt = 0, dc_pre = 1;
    reg  [1:0] amo_cnt = 0;
    wire       dc_req  = dc_rd | dc_wr | dc_fence;
    wire       base_stall = dc_req && (dc_block || (dc_busy ? (dc_cnt != 0) : (dc_pre != 0)));
    assign     dc_amo_cap = dc_amo_req && (amo_cnt == 2'd0) && !base_stall;
    wire       amo_hold = dc_amo_req && (amo_cnt != 2'd2);

    function automatic [31:0] rd_size(input [31:0] d, input [1:0] sz, input [1:0] off, input u);
        reg [7:0] b;
        case (sz)
            2'b10: return d;
            2'b01: return off[1] ? (u ? {16'b0, d[31:16]} : {{16{d[31]}}, d[31:16]})
                                 : (u ? {16'b0, d[15:0]}  : {{16{d[15]}}, d[15:0]});
            default: begin
                b = d[8*off +: 8];
                return u ? {24'b0, b} : {{24{b[7]}}, b};
            end
        endcase
    endfunction

    // Loi bus lay tu FLOP (nhu bus_err_r cua dcache.v): neu tinh to hop tu
    // dc_req thi dc_err -> trap_enter -> commit_kill -> dc_req = 0 -> dc_err = 0
    // tao vong delta dao dong.  err_q chot khi truy cap vung loi dang stall;
    // chu ky hoan tat (stall ha) moi bao dc_err.
    reg err_q = 0;
    always @(posedge clk) err_q <= dc_req && base_stall && (dc_rd | dc_wr) && is_err(dc_addr);
    always @(*) begin
        dc_stall = base_stall || amo_hold;
        dc_err   = err_q && !base_stall;
        dc_rdata = (dc_rd && in_mem(dc_addr)) ? rd_size(mrd({dc_addr[31:2], 2'b00}), dc_size, dc_addr[1:0], dc_uns) : 32'h0;
    end

    // dem su kien (kiem tra la da di qua tung nhanh cua mo hinh)
    integer n_amo = 0, n_fence = 0, n_block = 0, n_dstall = 0, n_istall = 0;

    // ---------------------------------------------------------------- hop thu
    reg        done_seen = 0;
    reg [31:0] done_gp;
    integer    dbg_req = 0, wake_req = 0;
    reg        irq_on_load = 0;

    task automatic mbox_write(input [7:0] off, input [31:0] d);
        case (off)
            8'h00: begin done_seen = 1; done_gp = d; end
            8'h04: irq_lines = d[2:0];
            8'h08: begin clic_valid = d[31]; clic_shv = d[30]; clic_level = d[15:8]; clic_id = d[4:0]; end
            8'h0C: dbg_req = d;
            8'h10: wake_req = d;
            8'h14: irq_on_load = d[0];
            default: ;
        endcase
    endtask

    reg [31:0] wr_word;
    always @(posedge clk) begin
        dc_pre <= (stall_mode != 0) ? $urandom_range(1, 4) : 3'd1;
        if (!dc_req || !dc_stall) amo_cnt <= 0;
        else if (dc_amo_cap) amo_cnt <= 1;
        else if (amo_cnt == 1) amo_cnt <= 2;
        if (!dc_req) begin
            dc_busy <= 0;
        end else if (base_stall) begin
            if (!dc_busy) begin dc_busy <= 1; dc_cnt <= dc_pre - 1; end
            else if (dc_cnt != 0) dc_cnt <= dc_cnt - 1;
        end else begin
            dc_busy <= amo_hold;   // AMO: giu busy (cnt = 0) cho toi khi xong
        end
        if (dc_stall) n_dstall++;
        if (ic_stall) n_istall++;
        if (dc_block) n_block++;
        if (dc_fence && !dc_stall) n_fence++;
        if (dc_amo_cap) n_amo++;
        if (reset_n && dc_wr && !dc_stall && !is_err(dc_addr)) begin
            if (in_mem(dc_addr)) begin
                wr_word = mrd({dc_addr[31:2], 2'b00});
                case (dc_size)
                    2'b10: wr_word = dc_wdata;
                    2'b01: if (dc_addr[1]) wr_word[31:16] = dc_wdata[15:0]; else wr_word[15:0] = dc_wdata[15:0];
                    default: wr_word[8*dc_addr[1:0] +: 8] = dc_wdata[7:0];
                endcase
                mem[(dc_addr - RV_BASE) >> 2] <= wr_word;
            end else if (dc_addr[31:28] == 4'hF) begin
                mbox_write(dc_addr[7:0], dc_wdata);
            end
        end
    end

    // CLIC: ha valid khi core nhan
    always @(posedge clk) if (clic_ack) begin
        check(clic_ack_id === clic_id, "clic_ack_id");
        clic_valid <= 0;
    end
    // Ngat ngay luc load dang stall o MEM
    always @(posedge clk) if (irq_on_load && dut.ex_mem_mem_read && dc_stall) begin
        irq_lines[0] <= 1'b1;
        irq_on_load  <= 1'b0;
    end

    // ---------------------------------------------------------------- debugger
    task automatic dbg_read(input [15:0] a, output [31:0] d);
        @(negedge clk); dbg_raddr = a; #1; d = dbg_rdata;
    endtask
    task automatic dbg_write(input [15:0] a, input [31:0] d);
        @(negedge clk); dbg_waddr = a; dbg_wdata = d; dbg_we = 1;
        @(negedge clk); dbg_we = 0;
    endtask
    task automatic dbg_halt();
        integer k;
        @(negedge clk); dbg_halt_req = 1;
        k = 0;
        while (!dbg_halted && k < 2000) begin @(negedge clk); k++; end
        check(dbg_halted === 1'b1, "debug: halt trong 2000 chu ky");
        repeat (4) @(negedge clk);   // DM that giu haltreq toi khi doc thay halted (dcsr.cause = 3)
        dbg_halt_req = 0;
    endtask
    task automatic dbg_resume_wait(input bit expect_halt_again);
        integer k;
        @(negedge clk); dbg_resume_req = 1;
        @(negedge clk); dbg_resume_req = 0;
        if (expect_halt_again) begin
            k = 0;
            while (!dbg_halted && k < 2000) begin @(negedge clk); k++; end
            check(dbg_halted === 1'b1, "debug: step dung lai");
        end else begin
            repeat (2) @(negedge clk);
            check(dbg_halted === 1'b0, "debug: resume chay tiep");
        end
    endtask

    reg [31:0] dv, dpc0, dcsr0;
    task automatic dbg_scenario(input integer n);
        dbg_halt();
        if (n == 1) begin
            dbg_read(16'h100A, dv); check(dv === 32'h1234_5678, $sformatf("debug doc a0 = %h", dv));
            dbg_read(16'h1000, dv); check(dv === 32'h0, "debug doc x0 = 0");
            dbg_read(16'h0301, dv); check(dv === 32'h4000_1124, $sformatf("debug doc misa = %h", dv));
            dbg_read(16'h03A0, dv); check(dv === 32'h0, "debug doc pmpcfg0 (duong PMP) = 0");
            dbg_read(16'h1034, dv); check(dv === 32'h3FC0_0000, $sformatf("debug doc f20 = %h", dv));
            dbg_read(16'h2000, dv); check(dv === 32'h0, "debug doc dia chi khong ton tai = 0");
            dbg_read(16'h07B0, dcsr0); check(dcsr0[8:6] === 3'd3, $sformatf("dcsr.cause = 3 (haltreq) %h", dcsr0));
            dbg_read(16'h07B1, dpc0); check(dpc0 >= RV_BASE && dpc0 < RV_SIG, $sformatf("dpc hop le %h", dpc0));
            dbg_write(16'h101A, 32'hCAFE);              // s10
            dbg_write(16'h1000, 32'hFFFF);              // x0: bo qua
            dbg_write(16'h07B2, 32'hD00D);              // dscratch0: cong ghi debug CSR chi
            dbg_read(16'h07B2, dv);                     // nhan dpc/dcsr -> ghi bi bo (ghi nhan, khong FAIL)
            if (dv !== 32'hD00D)
                $display("[TB][NOTE] debug ghi dscratch0 bi bo qua (doc %h) - cong ghi CSR debug chi ho tro dpc/dcsr", dv);
            dbg_write(16'h1035, 32'h4040_0000);         // f21 = 3.0
            dbg_write(16'h07B1, dpc0);                  // ghi dpc (cung gia tri)
            dbg_read(16'h101A, dv); check(dv === 32'hCAFE, "debug ghi s10");
            dbg_read(16'h1000, dv); check(dv === 32'h0, "debug ghi x0 bi bo");
            dbg_read(16'h1035, dv); check(dv === 32'h4040_0000, "debug ghi f21");
            dbg_write(16'h07B0, dcsr0 | 32'h4);         // single-step
            dbg_resume_wait(1);
            dbg_read(16'h07B0, dv); check(dv[8:6] === 3'd4, $sformatf("dcsr.cause = 4 (step) %h", dv));
            dbg_read(16'h07B1, dv); check(dv !== dpc0, $sformatf("step: dpc doi %h -> %h", dpc0, dv));
            dbg_write(16'h07B0, dcsr0 & ~32'h4);
            dbg_resume_wait(0);
        end else begin
            dbg_read(16'h1002, dv); check(dv === 32'h0001_FFF0, $sformatf("debug doc sp = %h", dv));
            dbg_resume_wait(0);
        end
    endtask

    integer dbg_n, wake_n;
    always @(posedge clk) if (dbg_req != 0) begin
        dbg_n = dbg_req;
        dbg_req = 0;
        fork dbg_scenario(dbg_n); join_none
    end

    // WFI: tb danh thuc
    reg slept = 0;
    always @(posedge clk) if (wake_req != 0 && wfi_sleep) begin
        wake_n = wake_req;
        wake_req = 0;
        slept = 1;
        fork begin
            repeat (20) @(posedge clk);
            check(wfi_sleep === 1'b1 && ic_req === 1'b0, "WFI: core ngu, khong lay lenh");
            if (wake_n == 1) irq_lines[2] = 1'b1;
            else begin
                dbg_halt();
                check(wfi_sleep === 1'b0, "WFI: haltreq danh thuc");
                dbg_resume_wait(0);
            end
        end join_none
    end

    // ---------------------------------------------------------------- DUT phu
    reg  [31:0] mem2 [0:3];
    wire        ic2_req, d2_rd, d2_wr, d2_f, d2_amo, d2_blk, d2_done, d2_sleep, d2_halted, d2_ack;
    wire [31:0] ic2_addr, d2_addr, d2_wd, d2_dbg;
    wire [4:0]  d2_ackid;
    wire [1:0]  d2_sz;
    wire        d2_u, d2_r1;
    wire [31:0] d2_a1;
    wire [31:0] ic2_off = ic2_addr - RV_BASE;
    wire [31:0] ic2_data = (ic2_off < 16) ? mem2[ic2_off[3:2]] : 32'h0000006F;
    reg  [15:0] d2_raddr = 16'h100A;
    riscv_pipeline #(.HALT_ON_ECALL(1)) dut2 (
        .clk(clk), .reset_n(reset_n), .riscv_start(1'b1),
        .meip_i(1'b0), .msip_i(1'b0), .mtip_i(1'b0),
        .clic_irq_valid_i(1'b0), .clic_irq_id_i(5'd0), .clic_irq_level_i(8'd0), .clic_irq_shv_i(1'b0),
        .clic_ack_o(d2_ack), .clic_ack_id_o(d2_ackid),
        .reset_vector_in(RV_BASE), .riscv_done(d2_done),
        .icache_read_req(ic2_req), .icache_addr(ic2_addr), .icache_read_data(ic2_data),
        .icache_hit(1'b1), .icache_stall(1'b0), .icache_error(1'b0),
        .icache_read_req_lane1(d2_r1), .icache_addr_lane1(d2_a1),
        .icache_read_data_lane1(32'h0), .icache_hit_lane1(1'b0), .icache_stall_lane1(1'b0),
        .dcache_read_req(d2_rd), .dcache_write_req(d2_wr), .dcache_fence(d2_f),
        .dcache_addr(d2_addr), .dcache_write_data(d2_wd), .dcache_read_data(32'h0),
        .dcache_amo_req(d2_amo), .dcache_amo_capture(1'b0),
        .dcache_hit(1'b1), .dcache_stall(1'b0), .dcache_error(1'b0),
        .dcache_block(d2_blk), .mem_size_top(d2_sz), .mem_unsigned_top(d2_u),
        .wfi_sleep_out(d2_sleep),
        .dbg_halt_req(1'b0), .dbg_resume_req(1'b0), .dbg_halted(d2_halted),
        .dbg_reg_read_addr(d2_raddr), .dbg_reg_read_data(d2_dbg),
        .dbg_reg_write_en(1'b0), .dbg_reg_write_addr(16'h0), .dbg_reg_write_data(32'h0));

    // ---------------------------------------------------------------- mot pha
    task automatic run_pass(input integer mode, input integer start_delay);
        integer k, nsig;
        stall_mode = mode;
        for (k = 0; k < RV_WORDS; k++) mem[k] = img[k];
        irq_lines = 0; clic_valid = 0; clic_shv = 0; clic_level = 0; clic_id = 0;
        done_seen = 0; dbg_req = 0; wake_req = 0; irq_on_load = 0; slept = 0;
        reset_n = 0; riscv_start = 0;
        repeat (5) @(posedge clk);
        #1 reset_n = 1;
        repeat (start_delay) @(posedge clk);
        if (start_delay > 0)
            check(dut.pc_reg === 32'h0001_0000, "riscv_start = 0: pc_reg dung yen");
        #1 riscv_start = 1;
        k = 0;
        while (!done_seen && k < 400000) begin @(posedge clk); k++; end
        check(done_seen, $sformatf("pha %0d: toi `done` (pc = %h)", mode, dut.pc_reg));
        repeat (5) @(posedge clk);
        nsig = sig_exp[0];
        check(done_gp === RV_SIG + 4 * nsig,
              $sformatf("pha %0d: so o chu ky gp = %h, mong %h", mode, done_gp, RV_SIG + 4 * nsig));
        for (int i = 0; i < nsig; i++)
            check(mem[(RV_SIG - RV_BASE) / 4 + i] === sig_exp[i + 1],
                  $sformatf("pha %0d: chu ky[%0d] = %h, mong %h", mode, i,
                            mem[(RV_SIG - RV_BASE) / 4 + i], sig_exp[i + 1]));
        check(slept, $sformatf("pha %0d: WFI da ngu", mode));
        $display("[TB] pha %0d xong sau %0d chu ky: dstall %0d istall %0d amo %0d fence %0d block %0d",
                 mode, k, n_dstall, n_istall, n_amo, n_fence, n_block);
    endtask

    task automatic run_core_suite();
        for (int i = 0; i < RV_WORDS; i++) img[i] = 32'h0;
        $readmemh("../../../riscv_pipeline.mem", img);
        $readmemh("../../../riscv_pipeline_sig.mem", sig_exp);
        mem2[0] = 32'h0050_0513;   // addi a0, zero, 5
        mem2[1] = 32'h0000_0073;   // ecall -> riscv_done (HALT_ON_ECALL)
        mem2[2] = 32'h0000_006F;   // j .
        mem2[3] = 32'h0000_006F;
        run_pass(0, 10);
        check(d2_done === 1'b1, "dut2 HALT_ON_ECALL: riscv_done = 1");
        check(d2_dbg === 32'd5, $sformatf("dut2 a0 = %0d", d2_dbg));
        d2_raddr = 16'h1021;
        #1 check(d2_dbg === 32'd0, "dut2 ENABLE_F=0: doc FPR qua debug = 0");
        run_pass(1, 0);
        check(n_amo > 0 && n_fence > 0 && n_block > 0 && n_istall > 0,
              "da di qua AMO/fence/PMP block/icache stall");
    endtask

    task automatic report();
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        $display("RESULT: %s", n_fail == 0 ? "PASS" : "FAIL");
        $finish;
    endtask

    initial begin
        #50_000_000;
        $display("[TB][FAIL] het gio");
        $display("RESULT: FAIL");
        $finish;
    end
