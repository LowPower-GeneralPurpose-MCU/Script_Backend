`timescale 1ns / 1ps
// =============================================================================
// tb_pmp_unit_blk.sv - test block-level cho core/block_unit/pmp_unit.v
//     COV=1 ./run_block_sim.sh pmp_unit_blk
// (tb_pmp_unit.sv cu dung cho run_soc_sim.sh - giu nguyen.)
//
// Mo hinh tham chieu viet theo dac ta RISC-V priv 1.12 muc 3.7, giu trang thai
// BONG rieng (s_cfg/s_addr) cap nhat theo luat WARL + khoa, KHONG doc trang
// thai noi cua DUT. Moi lenh ghi so wr_result; moi lan kiem so ca rd_data_a/b,
// d_fault, i_fault.
//
//   T1  reset
//   T2  CSR: WARL, entry >= 8 RO 0, dia chi la, csr_we=0, wr_result
//   T3  khoa: cfg L, pmpaddr L, TOR L khoa pmpaddr[i-1], entry cuoi, reset mo khoa
//   T4  khop: TOR (bien, entry 0, lo>=hi), NA4, NAPOT moi k, vung tren 4 GB
//   T5  quyen: R/W/X, entry khong khoa, uu tien entry thap
//   T6  ngau nhien: cau hinh + dia chi gan bien
// =============================================================================
module tb_pmp_unit_blk;
    localparam integer N = 8;

    reg         clk = 0;
    reg         reset_n = 0;
    reg         csr_we = 0;
    reg  [11:0] csr_waddr = 0;
    reg  [31:0] csr_wdata = 0;
    reg  [11:0] ra = 0, rb = 0;
    reg  [31:0] d_addr = 0, i_addr = 0;
    reg         d_read = 0, d_write = 0;
    wire        d_fault, i_fault;
    wire [31:0] rd_a, rd_b, wr_res;

    always #5 clk = ~clk;

    pmp_unit #(.PMP_ENTRIES(N)) dut (
        .clk(clk), .reset_n(reset_n),
        .csr_we(csr_we), .csr_waddr(csr_waddr), .csr_wdata(csr_wdata),
        .rd_addr_a(ra), .rd_data_a(rd_a),
        .rd_addr_b(rb), .rd_data_b(rd_b),
        .wr_result(wr_res),
        .d_addr(d_addr), .d_read(d_read), .d_write(d_write), .d_fault(d_fault),
        .i_addr(i_addr), .i_fault(i_fault));

    initial begin
        #20_000_000;
        $display("[TB][FAIL] watchdog timeout");
        $display("RESULT: FAIL");
        $finish;
    end

    integer n_pass = 0, n_fail = 0;
    task automatic check(input bit ok, input string what);
        if (ok) n_pass++;
        else begin n_fail++; if (n_fail < 30) $display("[TB][FAIL] t=%0t %s", $time, what); end
    endtask

    // ---- trang thai bong + mo hinh ----------------------------------------------
    reg [7:0]  s_cfg  [0:N-1];
    reg [31:0] s_addr [0:N-1];

    function automatic [7:0] m_legal(input [7:0] v);
        return {v[7], 2'b00, v[4:3], v[2], v[1] & v[0], v[0]};
    endfunction

    function automatic bit m_addr_locked(input integer j);
        if (s_cfg[j][7]) return 1;
        if (j + 1 < N && s_cfg[j+1][7] && s_cfg[j+1][4:3] == 2'd1) return 1;
        return 0;
    endfunction

    function automatic [31:0] m_read(input [11:0] a);
        reg [31:0] r;
        integer b, e;
        r = 0;
        if (a >= 12'h3A0 && a <= 12'h3A3) begin
            for (b = 0; b < 4; b++) begin
                e = (a - 12'h3A0) * 4 + b;
                if (e < N) r[8*b +: 8] = s_cfg[e];
            end
        end else if (a >= 12'h3B0 && a <= 12'h3BF) begin
            if (a - 12'h3B0 < N) r = s_addr[a - 12'h3B0];
        end
        return r;
    endfunction

    function automatic [31:0] m_after(input [11:0] a, input [31:0] v);
        reg [31:0] r;
        integer b, e;
        r = m_read(a);
        if (a >= 12'h3A0 && a <= 12'h3A3) begin
            for (b = 0; b < 4; b++) begin
                e = (a - 12'h3A0) * 4 + b;
                if (e < N && !s_cfg[e][7]) r[8*b +: 8] = m_legal(v[8*b +: 8]);
            end
        end else if (a >= 12'h3B0 && a <= 12'h3BF) begin
            if (a - 12'h3B0 < N && !m_addr_locked(a - 12'h3B0)) r = v;
        end
        return r;
    endfunction

    task automatic m_apply(input [11:0] a, input [31:0] v);
        reg [31:0] r;
        integer b;
        r = m_after(a, v);
        if (a >= 12'h3A0 && a <= 12'h3A3) begin
            for (b = 0; b < 4; b++)
                if ((a - 12'h3A0) * 4 + b < N) s_cfg[(a - 12'h3A0) * 4 + b] = r[8*b +: 8];
        end else if (a >= 12'h3B0 && a <= 12'h3BF && a - 12'h3B0 < N)
            s_addr[a - 12'h3B0] = r;
    endtask

    // match theo dac ta: TOR bang toan tu so sanh, NAPOT bang dem so bit 1 cuoi
    function automatic bit m_match(input integer e, input [31:0] a);
        reg [33:0] aw, pa, lo;
        integer k;
        aw = {2'b00, a} >> 2;          // dia chi word (34 bit vat ly / 4)
        pa = {2'b00, s_addr[e]};
        case (s_cfg[e][4:3])
            2'd1: begin
                lo = (e == 0) ? 0 : {2'b00, s_addr[e-1]};
                return (aw >= lo) && (aw < pa);
            end
            2'd2: return aw == pa;
            2'd3: begin
                k = 0;
                while (k < 32 && s_addr[e][k]) k++;
                // bo qua k+1 bit thap (vung 2^(k+3) byte)
                if (k + 1 >= 34) return 1;
                return (aw >> (k + 1)) == (pa >> (k + 1));
            end
            default: return 0;
        endcase
    endfunction

    // {locked, X, W, R}
    function automatic [3:0] m_perm(input [31:0] a);
        integer e;
        for (e = 0; e < N; e++)
            if (m_match(e, a))
                return s_cfg[e][7] ? {1'b1, s_cfg[e][2:0]} : 4'b0111;
        return 4'b0111;
    endfunction

    // ---- thao tac ---------------------------------------------------------------
    task automatic do_reset();
        integer e;
        reset_n = 0; csr_we = 0;
        #3;
        for (e = 0; e < N; e++) begin s_cfg[e] = 0; s_addr[e] = 0; end
        @(negedge clk); reset_n = 1;
    endtask

    // ghi 1 CSR: so wr_result truoc canh, cap nhat mo hinh sau canh
    task automatic csr_wr(input [11:0] a, input [31:0] v, input bit we = 1);
        reg [31:0] exp_r;
        @(negedge clk);
        csr_we = we; csr_waddr = a; csr_wdata = v;
        #1;
        exp_r = m_after(a, v);
        check(wr_res === exp_r, $sformatf("wr_result a=%h v=%h -> %h mong %h", a, v, wr_res, exp_r));
        @(posedge clk); #1;
        if (we) m_apply(a, v);
        csr_we = 0;
    endtask

    task automatic chk_rd(input [11:0] a1, input [11:0] a2);
        ra = a1; rb = a2; #1;
        check(rd_a === m_read(a1), $sformatf("rd_a %h = %h mong %h", a1, rd_a, m_read(a1)));
        check(rd_b === m_read(a2), $sformatf("rd_b %h = %h mong %h", a2, rd_b, m_read(a2)));
    endtask

    task automatic chk_all_csr();
        integer q;
        for (q = 0; q < 4; q++) chk_rd(12'h3A0 + q, 12'h3B0 + 15 - q);
        for (q = 0; q < 16; q++) chk_rd(12'h3B0 + q, 12'h3B0 + ((q + 5) % 16));
        for (q = 0; q < 4; q++) chk_rd(12'h3B0 + ((q + 7) % 16), 12'h3A3 - q);
    endtask

    // kiem tra quyen tai dia chi a (d va i dung cung a hoac khac)
    task automatic chk_acc(input [31:0] da, input [31:0] ia, input bit rd, input bit wr, input string tag);
        reg [3:0] pd, pi;
        reg ed, ei;
        d_addr = da; i_addr = ia; d_read = rd; d_write = wr; #1;
        pd = m_perm(da); pi = m_perm(ia);
        ed = (rd & ~pd[0]) | (wr & ~pd[1]);
        ei = ~pi[2];
        check(d_fault === ed, $sformatf("%s d_fault a=%h r=%0d w=%0d = %b mong %b", tag, da, rd, wr, d_fault, ed));
        check(i_fault === ei, $sformatf("%s i_fault a=%h = %b mong %b", tag, ia, i_fault, ei));
    endtask

    task automatic chk_addr(input [31:0] a, input string tag);
        chk_acc(a, a, 1, 0, tag);
        chk_acc(a, a ^ 32'h4, 0, 1, tag);
        chk_acc(a | ($urandom & 3), a, 1, 1, tag);
        chk_acc(a, a, 0, 0, tag);
    endtask

    // ghi cfg cho entry e (giu cac byte khac cua word)
    task automatic set_cfg(input integer e, input [7:0] v);
        reg [31:0] w;
        w = m_read(12'h3A0 + e / 4);
        w[8 * (e % 4) +: 8] = v;
        csr_wr(12'h3A0 + e / 4, w);
    endtask

    // dia chi gan bien cua entry e
    function automatic [31:0] near_bound(input integer e);
        reg [31:0] base, sz, pa;
        integer k, sel;
        pa = s_addr[e];
        sel = $urandom % 6;
        case (s_cfg[e][4:3])
            2'd1: base = ($urandom % 2 || e == 0) ? (pa << 2) : (s_addr[e-1] << 2);
            2'd3: begin
                k = 0; while (k < 32 && pa[k]) k++;
                sz = (k >= 29) ? 32'h0 : (32'h8 << k);
                base = (pa & ~((k >= 31) ? 32'hFFFF_FFFF : ((32'h1 << (k + 1)) - 1))) << 2;
                if ($urandom % 2) base = base + sz;
            end
            default: base = pa << 2;
        endcase
        case (sel)
            0: return base - 4;
            1: return base;
            2: return base + 4;
            3: return base - 8;
            4: return base + ($urandom % 4);
            default: return base - 1;
        endcase
    endfunction

    function automatic [31:0] rnd_napot();
        integer k;
        reg [31:0] v;
        k = $urandom % 33;
        v = $urandom;
        if (k == 32) return 32'hFFFF_FFFF;
        v = v & ~((k == 31) ? 32'hFFFF_FFFF : (32'h1 << (k + 1)) - 1);
        v = v | ((k == 0) ? 0 : ((k == 32) ? 32'hFFFF_FFFF : (32'h1 << k) - 1));
        if ($urandom % 3) v[31:30] = 0;
        return v;
    endfunction

    // ---- chuong trinh -----------------------------------------------------------
    integer r, q, e, j, nw;
    reg [31:0] v, base;
    reg [11:0] a;

    initial begin
        $display("=== tb_pmp_unit_blk ===");
        // ---------------- T1 reset ---------------------------------------------
        do_reset();
        chk_all_csr();
        for (q = 0; q < 50; q++) chk_acc($urandom, $urandom, $urandom, $urandom, "T1");

        // ---------------- T2 CSR ----------------------------------------------
        for (q = 0; q < 4; q++) csr_wr(12'h3A0 + q, 32'hFFFF_FFFF & ~32'h8080_8080); // khong khoa
        chk_all_csr();
        ra = 12'h3A0; #1; check(rd_a === 32'h1F1F_1F1F, $sformatf("T2 WARL 0x7F -> %h", rd_a));
        csr_wr(12'h3A0, 32'h0E0A_0602);   // R=0 W=1 o moi byte
        ra = 12'h3A0; #1; check(rd_a === 32'h0C08_0400, $sformatf("T2 R0W1 -> %h", rd_a));
        csr_wr(12'h3A1, 32'h0302_0100);
        for (q = 0; q < 8; q++) csr_wr(12'h3B0 + q, 32'h5555_5555);
        for (q = 0; q < 8; q++) csr_wr(12'h3B0 + q, 32'hAAAA_AAAA);
        for (q = 0; q < 8; q++) csr_wr(12'h3B0 + q, 32'hFFFF_FFFF);
        for (q = 0; q < 8; q++) csr_wr(12'h3B0 + q, 32'h0);
        chk_all_csr();
        // entry >= 8 RO
        csr_wr(12'h3A2, 32'hFFFF_FFFF); csr_wr(12'h3A3, 32'h9F9F_9F9F);
        for (q = 8; q < 16; q++) csr_wr(12'h3B0 + q, 32'hFFFF_FFFF);
        chk_all_csr();
        // dia chi la
        csr_wr(12'h300, 32'hFFFF_FFFF); csr_wr(12'h3A4, 32'hFFFF_FFFF);
        csr_wr(12'h3C0, 32'hFFFF_FFFF); csr_wr(12'h7A0, 32'hFFFF_FFFF);
        csr_wr(12'h3AF, 32'h1234_5678); csr_wr(12'hFB0, 32'h1234_5678);
        csr_wr(12'h2A0, 32'hFFFF_FFFF); csr_wr(12'h3B0 ^ 12'h800, 32'h1);
        chk_all_csr();
        for (q = 0; q < 40; q++) chk_rd($urandom, $urandom);
        // csr_we = 0
        csr_wr(12'h3B3, 32'hDEAD_BEEF, 0);
        csr_wr(12'h3A0, 32'h9F9F_9F9F, 0);
        chk_all_csr();

        // ---------------- T3 khoa ----------------------------------------------
        do_reset();
        // pmpcfg L tren entry 1, cac byte con lai cua word van ghi duoc
        csr_wr(12'h3A0, 32'h0000_8100);
        csr_wr(12'h3A0, 32'h1F1F_1F1F);
        ra = 12'h3A0; #1; check(rd_a === 32'h1F1F_811F, $sformatf("T3 cfg khoa byte 1 -> %h", rd_a));
        // pmpaddr[1] khoa (L cua chinh no, A=OFF nen pmpaddr0 KHONG khoa)
        csr_wr(12'h3B1, 32'h1234_5678);
        csr_wr(12'h3B0, 32'h0000_0100);
        chk_all_csr();
        // entry 3 TOR + L -> khoa pmpaddr2 va pmpaddr3
        csr_wr(12'h3B2, 32'h0000_1000);
        csr_wr(12'h3B3, 32'h0000_2000);
        set_cfg(3, 8'h89);
        csr_wr(12'h3B2, 32'hFFFF_0000);
        csr_wr(12'h3B3, 32'hFFFF_0000);
        set_cfg(3, 8'h0F);
        chk_all_csr();
        // entry 5 NA4 + L -> pmpaddr4 KHONG khoa; entry 6 NAPOT + L -> pmpaddr5 KHONG
        set_cfg(5, 8'h91); set_cfg(6, 8'h99);
        csr_wr(12'h3B4, 32'h0000_4444);
        csr_wr(12'h3B5, 32'h0000_5555);
        csr_wr(12'h3B6, 32'h0000_6666);
        // entry 7 (cuoi) khong khoa -> ghi duoc
        csr_wr(12'h3B7, 32'h7777_7777);
        set_cfg(7, 8'h88);    // TOR + L entry cuoi: khoa pmpaddr6, pmpaddr7
        csr_wr(12'h3B6, 32'h1);
        csr_wr(12'h3B7, 32'h1);
        chk_all_csr();
        // reset mo khoa
        do_reset();
        csr_wr(12'h3A0, 32'h0F0F_0F0F); csr_wr(12'h3B1, 32'hCAFE_0000);
        chk_all_csr();

        // ---------------- T4 khop ----------------------------------------------
        // TOR entry 0, can duoi = 0
        do_reset();
        csr_wr(12'h3B0, 32'h0000_0400);           // < 0x1000
        set_cfg(0, 8'h88);                        // TOR L, khong quyen
        chk_addr(32'h0, "T4 TOR0 lo");
        chk_addr(32'hFFC, "T4 TOR0 hi-4");
        chk_addr(32'h1000, "T4 TOR0 hi");
        // TOR entry 2 [0x2000, 0x3000); entry 1 OFF
        csr_wr(12'h3B1, 32'h0000_0800); csr_wr(12'h3B2, 32'h0000_0C00);
        set_cfg(2, 8'h8D);                        // TOR L R X
        for (q = -2; q <= 2; q++) begin
            chk_addr(32'h2000 + 4 * q, "T4 TOR2 lo");
            chk_addr(32'h3000 + 4 * q, "T4 TOR2 hi");
        end
        // TOR lo >= hi
        csr_wr(12'h3B3, 32'h0000_0C00); set_cfg(4, 8'h88); csr_wr(12'h3B4, 32'h0000_0C00);
        csr_wr(12'h3B5, 32'h0000_2000); csr_wr(12'h3B6, 32'h0000_1000); set_cfg(6, 8'h88);
        for (q = 0; q < 20; q++) chk_addr(32'h2F00 + 4 * q, "T4 TOR lo>=hi");
        chk_addr(32'h4000, "T4 TOR lo>=hi"); chk_addr(32'h7FFC, "T4 TOR lo>=hi");
        // NA4
        do_reset();
        csr_wr(12'h3B1, 32'h0000_1234); set_cfg(1, 8'h91);   // NA4 L R
        for (q = -2; q <= 2; q++) chk_addr(32'h48D0 + 4 * q, "T4 NA4");
        chk_addr(32'h48D3, "T4 NA4 byte");
        csr_wr(12'h3B2, 32'h3FFF_FFFF); set_cfg(2, 8'h90);
        chk_addr(32'hFFFF_FFFC, "T4 NA4 top"); chk_addr(32'hFFFF_FFF8, "T4 NA4 top-4");
        // NAPOT moi k (entry 0..7 khac k)
        for (j = 0; j < 33; j++) begin
            do_reset();
            if (j == 32) v = 32'hFFFF_FFFF;
            else begin
                v = 32'h1357_9BDF & ~((j == 31) ? 32'hFFFF_FFFF : ((32'h1 << (j + 1)) - 1));
                v = v | ((j == 0) ? 0 : (32'h1 << j) - 1);
            end
            csr_wr(12'h3B3, v); set_cfg(3, 8'h9C);       // NAPOT L X
            for (q = 0; q < 6; q++) chk_addr(near_bound(3), $sformatf("T4 NAPOT k=%0d", j));
            chk_addr(32'h0, "T4 NAPOT 0"); chk_addr(32'hFFFF_FFFC, "T4 NAPOT top");
        end
        // NAPOT tren 4 GB
        do_reset();
        csr_wr(12'h3B0, 32'hC000_0001); set_cfg(0, 8'h98);
        csr_wr(12'h3B1, 32'h4000_00FF); set_cfg(1, 8'h98);
        for (q = 0; q < 30; q++) chk_addr($urandom, "T4 NAPOT>4G");
        chk_addr(32'h0, "T4 NAPOT>4G"); chk_addr(32'h4, "T4 NAPOT>4G");

        // ---------------- T5 quyen + uu tien ----------------------------------------
        for (j = 0; j < 8; j++) begin
            do_reset();
            csr_wr(12'h3B0, 32'h0000_0400);   // NA4 0x1000
            set_cfg(0, 8'h90 | j[2:0]);
            for (q = 0; q < 4; q++) chk_acc(32'h1000, 32'h1000, q[0], q[1], $sformatf("T5 RWX=%0d", j));
            // khong khoa: duoc phep
            set_cfg(1, 8'h10 | j[2:0]); csr_wr(12'h3B1, 32'h0000_0500);
            for (q = 0; q < 4; q++) chk_acc(32'h1400, 32'h1400, q[0], q[1], "T5 unlocked");
        end
        // uu tien: entry 1 khoa deny, entry 2 khoa allow, entry 0 khong khoa che vung khac
        do_reset();
        csr_wr(12'h3B0, 32'h0000_01FF);       // NAPOT 0..0x7FF (entry 0 khong khoa, deny)
        set_cfg(0, 8'h18);
        csr_wr(12'h3B1, 32'h0000_03FF);       // NAPOT 0..0xFFF khoa deny
        set_cfg(1, 8'h98);
        csr_wr(12'h3B2, 32'h0000_07FF);       // NAPOT 0..0x1FFF khoa allow
        set_cfg(2, 8'h9F);
        csr_wr(12'h3B3, 32'h0000_0FFF);       // NAPOT 0..0x3FFF khoa deny
        set_cfg(3, 8'h98);
        for (q = 0; q < 64; q++) chk_addr(q * 32'h100, "T5 uu tien");
        // entry cao khoa allow, thap khoa deny (nguoc lai)
        csr_wr(12'h3B4, 32'h0000_2000); set_cfg(4, 8'h97);   // NA4 0x8000 khoa RWX
        csr_wr(12'h3B5, 32'h0000_2000); set_cfg(5, 8'h90);   // NA4 trung -> khong toi duoc
        chk_addr(32'h8000, "T5 uu tien NA4");

        // ---------------- T6 ngau nhien ----------------------------------------------
        for (r = 0; r < 300; r++) begin
            do_reset();
            nw = 4 + $urandom % 21;
            for (q = 0; q < nw; q++) begin
                e = $urandom % N;
                case ($urandom % 10)
                    0, 1, 2: begin              // cfg: A ngau nhien, L ~25%
                        v = $urandom;
                        v[7] = ($urandom % 4 == 0);
                        set_cfg(e, v[7:0]);
                    end
                    3, 4: csr_wr(12'h3B0 + e, rnd_napot());
                    5, 6: begin                 // TOR tang dan
                        v = (e == 0) ? 0 : s_addr[e-1];
                        csr_wr(12'h3B0 + e, v + ($urandom % 4096));
                    end
                    7: csr_wr(12'h3B0 + e, $urandom);
                    8: csr_wr(12'h3A0 + $urandom % 4, $urandom);
                    default: begin
                        a = ($urandom % 2) ? (12'h3A0 + $urandom % 32) : $urandom;
                        csr_wr(a, $urandom, $urandom % 4 != 0);
                    end
                endcase
            end
            chk_all_csr();
            for (q = 0; q < 150; q++) begin
                e = $urandom % N;
                if ($urandom % 4 == 0) v = $urandom; else v = near_bound(e);
                if ($urandom % 2) begin j = $urandom % N; base = near_bound(j); end
                else base = v;
                chk_acc(v, base, $urandom, $urandom, "T6");
            end
            // sau khi cau hinh: thu ghi de tat ca (kiem khoa) roi so lai
            for (q = 0; q < 4; q++) csr_wr(12'h3A0 + q, $urandom);
            for (q = 0; q < N; q++) csr_wr(12'h3B0 + q, $urandom);
            chk_all_csr();
            for (q = 0; q < 30; q++) chk_acc(near_bound($urandom % N), $urandom, $urandom, $urandom, "T6b");
        end

        $display("PASS COUNT = %0d  FAIL COUNT = %0d", n_pass, n_fail);
        if (n_fail == 0) $display("RESULT: PASS"); else $display("RESULT: FAIL");
        $finish;
    end
endmodule
