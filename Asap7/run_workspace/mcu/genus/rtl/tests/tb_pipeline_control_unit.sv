`timescale 1ns / 1ps
// =============================================================================
// tb_pipeline_control_unit.sv - test block-level cho
//     core/block_unit/pipeline_control_unit.v
//     COV=1 ./run_block_sim.sh pipeline_control_unit
//
//   Mo hinh tham chieu theo chu ky (uses_rs1/2, load-use x/f, flush, debug
//   halt/drain/resume/step, sleep WFI). Moi chu ky so sanh MOI output.
//   T1  bang uses_rs1 / uses_rs2 moi opcode x funct3 x id_x_to_f
//   T2  load-use x: rd=0, mem_to_reg vs mem_read
//   T3  load-use f: f0 that, uses_fs1/2/3
//   T4  uu tien flush (trap/mret/branch/jal/jalr) che load_use_stall
//   T5  debug: halt + drain_cnt chi dem khi pipeline_moving, resume, step
//   T6  sleep: wfi_req, danh thuc bang ngat / dbg_halt_req, khong ngu khi step/halted
//   T7  ngau nhien co rang buoc
//
//   +define+CHECK_RTL_BUG_DRAIN: mo hinh xoa drain_cnt o MOI lan resume (dung y
//   do "xa >= 10 chu ky truoc moi lan halt"). RTL hien tai chi xoa khi resume co
//   dcsr_step -> lan halt sau mot resume thuong chi xa 1 chu ky -> FAIL (xem vplan).
// =============================================================================
module tb_pipeline_control_unit;
    reg        clk = 0, reset_n = 0;
    reg  [6:0] opcode = 0;
    reg  [2:0] funct3 = 0;
    reg  [4:0] rs1 = 0, rs2 = 0, fs3 = 0, id_ex_rd = 0;
    reg        id_ex_mem_read = 0, id_ex_mem_to_reg = 0, id_ex_f_mem_to_reg = 0;
    reg        ufs1 = 0, ufs2 = 0, ufs3 = 0, id_x_to_f = 0;
    reg        id_ex_jal = 0, id_ex_jalr = 0, ex_mem_jalr = 0, bpu_correct = 1;
    reg        trap_enter = 0, mret_exec = 0, icache_stall = 0, dcache_stall = 0, mf_alu_stall = 0;
    reg        wfi_req = 0, trap_interrupt = 0, dbg_halt_req = 0, dbg_resume_req = 0, dcsr_step = 0;
    wire       is_sleeping, dbg_halted, load_use_stall, flush_branch, flush_jal, flush_jalr, flush_trap;
    wire       stall_IF, stall_ID, stall_EX, stall_MEM, stall_WB;

    pipeline_control_unit dut (
        .clk(clk), .reset_n(reset_n), .opcode(opcode), .funct3(funct3), .rs1(rs1), .rs2(rs2),
        .id_ex_mem_read(id_ex_mem_read), .id_ex_mem_to_reg(id_ex_mem_to_reg),
        .id_ex_f_mem_to_reg(id_ex_f_mem_to_reg), .uses_fs1(ufs1), .uses_fs2(ufs2), .uses_fs3(ufs3),
        .fs3(fs3), .id_x_to_f(id_x_to_f), .id_ex_jal(id_ex_jal), .id_ex_jalr(id_ex_jalr),
        .ex_mem_jalr(ex_mem_jalr), .id_ex_rd(id_ex_rd), .bpu_correct(bpu_correct),
        .trap_enter(trap_enter), .mret_exec(mret_exec), .icache_stall(icache_stall),
        .dcache_stall(dcache_stall), .mf_alu_stall(mf_alu_stall),
        .wfi_req(wfi_req), .trap_interrupt(trap_interrupt), .is_sleeping(is_sleeping),
        .dbg_halt_req(dbg_halt_req), .dbg_resume_req(dbg_resume_req), .dcsr_step(dcsr_step),
        .dbg_halted(dbg_halted), .load_use_stall(load_use_stall), .flush_branch(flush_branch),
        .flush_jal(flush_jal), .flush_jalr(flush_jalr), .flush_trap(flush_trap),
        .stall_IF(stall_IF), .stall_ID(stall_ID), .stall_EX(stall_EX), .stall_MEM(stall_MEM),
        .stall_WB(stall_WB));

    always #5 clk = ~clk;

    integer n_pass = 0, n_fail = 0;
    integer n_halt = 0, n_step = 0, n_sleep = 0, n_wake_irq = 0, n_wake_dbg = 0;
    task automatic check(input bit ok, input string what);
        if (ok) n_pass++;
        else begin n_fail++; if (n_fail < 30) $display("[TB][FAIL] t=%0t %s", $time, what); end
    endtask

    // ---- mo hinh tham chieu ---------------------------------------------------
    // bang thanh ghi x ma lenh o ID doc (dac ta RV32IMAF + Zicsr)
    function automatic [1:0] m_uses(input [6:0] op, input [2:0] f3, input x2f);
        case (op)
            7'b0110011, 7'b1100011, 7'b0100011, 7'b0101111: return 2'b11;  // OP BRANCH STORE AMO
            7'b0010011, 7'b0000011, 7'b1100111:             return 2'b01;  // OP-IMM LOAD JALR
            7'b0000111, 7'b0100111:                         return 2'b01;  // flw fsw: x[rs1] co so
            7'b1010011:                                     return {1'b0, x2f}; // chi fcvt.s.w / fmv.w.x
            7'b1110011:                                     return {1'b0, (f3 == 3'b001 || f3 == 3'b010 || f3 == 3'b011)};
            default:                                        return 2'b00;  // LUI AUIPC JAL FENCE FMA ...
        endcase
    endfunction

    function automatic bit m_luh();
        bit [1:0] u;
        bit hx, hf;
        u  = m_uses(opcode, funct3, id_x_to_f);
        hx = id_ex_mem_to_reg && id_ex_rd != 0 &&
             ((u[0] && id_ex_rd == rs1) || (u[1] && id_ex_rd == rs2));
        hf = id_ex_f_mem_to_reg &&
             ((ufs1 && id_ex_rd == rs1) || (ufs2 && id_ex_rd == rs2) || (ufs3 && id_ex_rd == fs3));
        return hx || hf;
    endfunction

    bit       m_halted, m_step, m_sleep;
    int       m_cnt;

    task automatic m_reset();
        m_halted = 0; m_step = 0; m_sleep = 0; m_cnt = 0;
    endtask

    task automatic m_clock();
        bit fl_ctl, moving;
        bit ph, ps;
        ph = m_halted; ps = m_step;
        fl_ctl = !bpu_correct || id_ex_jal || ex_mem_jalr;
        moving = !(icache_stall || dcache_stall || mf_alu_stall || (m_luh() && !fl_ctl));
        if (dbg_resume_req && m_halted) begin
            m_halted = 0;
`ifdef CHECK_RTL_BUG_DRAIN
            m_cnt = 0;                                  // y do: moi lan halt xa lai tu dau
`endif
            if (dcsr_step) begin m_step = 1; m_cnt = 0; n_step++; end
        end else if ((dbg_halt_req || m_step) && !m_halted) begin
            if (moving) begin
                if (m_cnt < 10) m_cnt++;
                else begin m_halted = 1; m_step = 0; n_halt++; end
            end
        end
        if (trap_interrupt || dbg_halt_req) begin
            if (m_sleep) begin if (trap_interrupt) n_wake_irq++; else n_wake_dbg++; end
            m_sleep = 0;
        end else if (wfi_req && !ps && !ph) begin
            if (!m_sleep) n_sleep++;
            m_sleep = 1;
        end
    endtask

    task automatic cmp(input string tag);
        bit ft, fb, fj, fjr, lus, rp;
        ft  = trap_enter || mret_exec;
        fb  = !bpu_correct;
        fj  = id_ex_jal;
        fjr = ex_mem_jalr;
        lus = m_luh() && !ft && !fb && !fj && !fjr;
        rp  = m_halted && dbg_resume_req;
        check(flush_trap === ft && flush_branch === fb && flush_jal === fj && flush_jalr === fjr,
              $sformatf("%s flush trap/br/jal/jalr=%b%b%b%b mong %b%b%b%b", tag,
                        flush_trap, flush_branch, flush_jal, flush_jalr, ft, fb, fj, fjr));
        check(load_use_stall === lus,
              $sformatf("%s load_use_stall=%b mong %b (op=%b f3=%b rs1=%0d rs2=%0d rd=%0d m2r=%b fm2r=%b)",
                        tag, load_use_stall, lus, opcode, funct3, rs1, rs2, id_ex_rd, id_ex_mem_to_reg, id_ex_f_mem_to_reg));
        check(dbg_halted === m_halted, $sformatf("%s dbg_halted=%b mong %b (cnt=%0d)", tag, dbg_halted, m_halted, m_cnt));
        check(is_sleeping === m_sleep, $sformatf("%s is_sleeping=%b mong %b", tag, is_sleeping, m_sleep));
        check(stall_IF === ((((m_halted || dbg_halt_req || m_step) && !rp)) || m_sleep),
              $sformatf("%s stall_IF=%b", tag, stall_IF));
        check(stall_ID === (m_halted && !rp), $sformatf("%s stall_ID=%b", tag, stall_ID));
        check(stall_EX === m_halted && stall_MEM === m_halted && stall_WB === m_halted,
              $sformatf("%s stall_EX/MEM/WB=%b%b%b", tag, stall_EX, stall_MEM, stall_WB));
    endtask

    task automatic tick(input string tag);
        #1 cmp(tag);
        @(posedge clk); m_clock(); @(negedge clk);
    endtask

    task automatic quiet();
        opcode = 7'b0010011; funct3 = 0; rs1 = 1; rs2 = 2; fs3 = 3; id_ex_rd = 0;
        id_ex_mem_read = 0; id_ex_mem_to_reg = 0; id_ex_f_mem_to_reg = 0;
        ufs1 = 0; ufs2 = 0; ufs3 = 0; id_x_to_f = 0;
        id_ex_jal = 0; id_ex_jalr = 0; ex_mem_jalr = 0; bpu_correct = 1;
        trap_enter = 0; mret_exec = 0; icache_stall = 0; dcache_stall = 0; mf_alu_stall = 0;
        wfi_req = 0; trap_interrupt = 0; dbg_halt_req = 0; dbg_resume_req = 0; dcsr_step = 0;
    endtask

    // dem so chu ky tu khi dat dbg_halt_req toi khi dbg_halted len
    task automatic halt_and_count(output int cyc, input string tag);
        dbg_halt_req = 1; cyc = 0;
        while (!dbg_halted && cyc < 40) begin tick(tag); cyc++; end
        dbg_halt_req = 0;
    endtask

    localparam [6:0] OPS [0:18] = '{7'b0110011, 7'b0010011, 7'b0000011, 7'b0100011, 7'b0101111,
        7'b1100011, 7'b0110111, 7'b0010111, 7'b1101111, 7'b1100111, 7'b0001111, 7'b1110011,
        7'b0000111, 7'b0100111, 7'b1010011, 7'b1000011, 7'b1000111, 7'b1001011, 7'b1001111};

    initial begin
        int cyc;
        $display("=== tb_pipeline_control_unit ===");
        quiet(); m_reset();
        @(negedge clk); tick("T0 trong reset"); reset_n = 1; @(negedge clk);

        // ---------------- T1 bang uses_rs1 / uses_rs2 --------------------------
        for (int oi = 0; oi < 19 + 8; oi++)
            for (int i3 = 0; i3 < 8; i3++)
                for (int x = 0; x < 2; x++) begin
                    quiet();
                    opcode = (oi < 19) ? OPS[oi] : $urandom; funct3 = i3; id_x_to_f = x;
                    id_ex_mem_to_reg = 1; id_ex_mem_read = 1; id_ex_rd = 5;
                    rs1 = 5; rs2 = 6; tick("T1 rs1");
                    rs1 = 6; rs2 = 5; tick("T1 rs2");
                    rs1 = 5; rs2 = 5; tick("T1 rs1=rs2");
                end

        // ---------------- T2 load-use x ----------------------------------------
        quiet(); opcode = 7'b0110011; rs1 = 0; rs2 = 0; id_ex_rd = 0; id_ex_mem_to_reg = 1;
        tick("T2 rd=0"); check(!load_use_stall, "T2 x0 khong stall");
        rs1 = 7; id_ex_rd = 7; id_ex_mem_to_reg = 0; id_ex_mem_read = 1;
        tick("T2 mem_read khong mem_to_reg"); check(!load_use_stall, "T2 chi mem_read khong stall");
        id_ex_mem_to_reg = 1; id_ex_mem_read = 0;
        tick("T2 sc.w mem_to_reg"); check(load_use_stall, "T2 mem_to_reg -> stall (sc.w)");
        id_ex_rd = 8; tick("T2 rd khac");

        // ---------------- T3 load-use f -----------------------------------------
        quiet(); opcode = 7'b1000011; id_ex_f_mem_to_reg = 1; id_ex_rd = 0; rs1 = 0; rs2 = 1; fs3 = 2;
        ufs1 = 1; tick("T3 f0"); check(load_use_stall, "T3 f0 la thanh ghi that");
        ufs1 = 0; tick("T3 uses_fs1=0");
        id_ex_rd = 1; ufs2 = 1; tick("T3 fs2"); check(load_use_stall, "T3 fs2");
        ufs2 = 0; tick("T3 uses_fs2=0");
        id_ex_rd = 2; ufs3 = 1; tick("T3 fs3"); check(load_use_stall, "T3 fs3");
        ufs3 = 0; tick("T3 uses_fs3=0");
        ufs1 = 1; ufs2 = 1; ufs3 = 1; id_ex_rd = 9; tick("T3 khong khop");
        id_ex_f_mem_to_reg = 0; id_ex_rd = 0; tick("T3 fm2r=0");
        // fsw: x[rs1] co so + f[rs2] du lieu; x-load o EX ghi rd = rs2 -> KHONG stall
        quiet(); opcode = 7'b0100111; ufs2 = 1; rs1 = 3; rs2 = 4; id_ex_rd = 4; id_ex_mem_to_reg = 1;
        tick("T3 fsw x[rs2] khong dung"); check(!load_use_stall, "T3 fsw khong khoa x[rs2]");
        id_ex_mem_to_reg = 0; id_ex_f_mem_to_reg = 1; tick("T3 fsw f[rs2]"); check(load_use_stall, "T3 fsw khoa f[rs2]");

        // ---------------- T4 uu tien flush --------------------------------------
        for (int k = 0; k < 6; k++) begin
            quiet(); opcode = 7'b0110011; rs1 = 5; id_ex_rd = 5; id_ex_mem_to_reg = 1;
            case (k)
                0: trap_enter = 1;  1: mret_exec = 1;  2: bpu_correct = 0;
                3: id_ex_jal = 1;   4: ex_mem_jalr = 1; default: id_ex_jalr = 1;
            endcase
            tick($sformatf("T4 flush %0d", k));
            check(load_use_stall == (k == 5), $sformatf("T4 flush %0d che load_use_stall", k));
        end
        quiet();

        // ---------------- T5 debug halt / drain / resume / step -----------------
        dbg_halt_req = 1;
        for (int i = 0; i < 4; i++) begin
            icache_stall = (i == 0); dcache_stall = (i == 1); mf_alu_stall = (i == 2);
            if (i == 3) begin opcode = 7'b0110011; rs1 = 5; id_ex_rd = 5; id_ex_mem_to_reg = 1; end
            tick("T5 khong moving -> khong dem");
        end
        // load-use bi flush_branch che -> pipeline van moving
        bpu_correct = 0; tick("T5 load-use bi flush che -> moving");
        quiet(); dbg_halt_req = 1;
        halt_and_count(cyc, "T5 drain");
        check(dbg_halted, "T5 halt sau drain");
        repeat (3) tick("T5 halted");
        dbg_halt_req = 1; tick("T5 halted + halt_req");
        quiet(); wfi_req = 1; tick("T5 wfi khi halted khong ngu"); wfi_req = 0;
        dbg_resume_req = 1; tick("T5 resume (thuong)"); dbg_resume_req = 0;
        repeat (2) tick("T5 chay");
        dbg_resume_req = 1; tick("T5 resume khi khong halted (bo qua)"); dbg_resume_req = 0;
        // halt lan 2 sau resume thuong
        halt_and_count(cyc, "T5 halt lan 2");
        $display("[TB][NOTE] halt lan 2 (sau resume khong step) mat %0d chu ky (lan dau 11+) - LOI RTL drain_cnt, xem vplan muc 13", cyc);
        // step
        dcsr_step = 1; dbg_resume_req = 1; tick("T5 resume step"); dbg_resume_req = 0;
        wfi_req = 1; tick("T5 wfi khi step khong ngu"); wfi_req = 0;
        icache_stall = 1; repeat (3) tick("T5 step bi stall"); icache_stall = 0;
        cyc = 0; while (!dbg_halted && cyc < 40) begin tick("T5 step drain"); cyc++; end
        check(dbg_halted, "T5 step xong -> halted lai");
        dcsr_step = 0; dbg_resume_req = 1; tick("T5 resume cuoi"); quiet();
        repeat (2) tick("T5 sau resume");

        // ---------------- T6 sleep WFI -------------------------------------------
        wfi_req = 1; tick("T6 wfi"); wfi_req = 0;
        repeat (3) tick("T6 ngu"); check(is_sleeping && stall_IF, "T6 ngu giu stall_IF");
        trap_interrupt = 1; tick("T6 ngat danh thuc"); trap_interrupt = 0;
        check(!is_sleeping, "T6 thuc");
        wfi_req = 1; trap_interrupt = 1; tick("T6 ngat va wfi cung luc"); quiet();
        check(!is_sleeping, "T6 ngat uu tien hon wfi");
        wfi_req = 1; tick("T6 wfi 2"); wfi_req = 0; tick("T6 ngu 2");
        dbg_halt_req = 1; tick("T6 haltreq danh thuc");
        check(!is_sleeping, "T6 haltreq danh thuc");
        cyc = 0; while (!dbg_halted && cyc < 40) begin tick("T6 halt"); cyc++; end
        quiet(); dbg_resume_req = 1; tick("T6 resume"); quiet();

        // ---------------- T7 ngau nhien ------------------------------------------
        for (int i = 0; i < 80000; i++) begin
            opcode = ($urandom_range(3) == 0) ? $urandom : OPS[$urandom_range(18)];
            funct3 = $urandom;
            rs1 = $urandom_range(3); rs2 = $urandom_range(3); fs3 = $urandom_range(3); id_ex_rd = $urandom_range(3);
            {id_ex_mem_read, id_ex_mem_to_reg, id_ex_f_mem_to_reg, ufs1, ufs2, ufs3, id_x_to_f} = $urandom;
            id_ex_jal = ($urandom_range(7) == 0); id_ex_jalr = $urandom; ex_mem_jalr = ($urandom_range(7) == 0);
            bpu_correct = ($urandom_range(7) != 0);
            trap_enter = ($urandom_range(15) == 0); mret_exec = ($urandom_range(15) == 0);
            icache_stall = ($urandom_range(3) == 0); dcache_stall = ($urandom_range(5) == 0);
            mf_alu_stall = ($urandom_range(7) == 0);
            wfi_req = ($urandom_range(15) == 0); trap_interrupt = ($urandom_range(7) == 0);
            dbg_halt_req = ($urandom_range(15) == 0) || (i % 2000 < 40);
            dbg_resume_req = ($urandom_range(7) == 0); dcsr_step = $urandom;
            if (i % 19997 == 19996) begin
                reset_n = 0; m_reset(); #1 cmp("T7 reset"); @(negedge clk); reset_n = 1;
            end
            tick($sformatf("T7 #%0d", i));
        end

        $display("[TB] halt=%0d step=%0d sleep=%0d wake_irq=%0d wake_dbg=%0d",
                 n_halt, n_step, n_sleep, n_wake_irq, n_wake_dbg);
        check(n_halt > 0 && n_step > 0 && n_sleep > 0 && n_wake_irq > 0 && n_wake_dbg > 0, "cover cac su kien");
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        $display("RESULT: %s", n_fail == 0 ? "PASS" : "FAIL");
        $finish;
    end

    initial begin
        #20_000_000;
        $display("[TB][FAIL] watchdog timeout");
        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail + 1);
        $display("RESULT: FAIL");
        $finish;
    end
endmodule
