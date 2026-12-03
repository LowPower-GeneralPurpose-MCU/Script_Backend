`timescale 1ns / 1ps

// =============================================================================
// MAIN MODULE: Data Cache
// =============================================================================
//
// 16 KiB, 2-way set associative, 16-byte blocks (512 sets), write-through with
// no write allocate, and a store buffer in front of the AXI write channel.
//
// Storage is held in ASAP7 srambank_256x4x32_6t122 hard macros through
// cache_data_array / cache_tag_array:
//   data : 2 ways x 2 macros, addressed by {index[8:0], word_idx[1:0]}
//   tag  : 2 ways x 1 macro,  addressed by index[8:0]
//
// Associativity is 2, not 4.  The macro is 1024 x 32 and holds one way, so a
// 4-way cache needs four tag macros of which each stores 256 x 20 bits - 16 KiB
// of silicon for 640 bytes of tag.  Halving the ways doubles the sets, so the
// tags fit in two macros instead of four (8 -> 6 macros, 32 -> 24 KiB) while the
// data macros are unchanged.  The cost is the conflict-miss difference between
// 2-way and 4-way at 16 KiB, roughly 1-3 % on embedded workloads.
// Valid bits and the round-robin victim pointer stay in flip-flops because the
// macros have no reset.
//
// The macros read synchronously, so a cached access takes an extra cycle: IDLE
// issues the array read and LOOKUP resolves hit/miss.  A write hit merges the
// stored word with the CPU byte lanes inside LOOKUP and writes the full 32-bit
// word back, because the macro has no byte-write mask.
//
// G2 (2026-12-03) - DUONG NHANH: hit tra du lieu ngay chu ky dau o MEM.
// Core gui them dia chi cua lenh dang o EX (`cpu_pre_addr`, chinh bo cong
// rs1 + imm cua JALR) va cache DOC TRUOC mang SRAM bang dia chi do.  Khi lenh
// sang MEM, neu {index, word} cua no khop lan doc gan nhat (`rd_word_q`,
// `rd_tag_ok_q`, `rd_dat_ok_q`) thi so tag va tra du lieu / nhan store NGAY o IDLE, khong qua
// LOOKUP.  Khong khop (dia chi EX sai, cong SRAM ban, vua co ghi mang...) thi
// roi ve duong IDLE -> LOOKUP cu.  Doc truoc chi la DU DOAN: dung dan chi dua
// vao phep so o MEM.  Xem khoi "DOC TRUOC TU EX" ben duoi.
// =============================================================================
module data_cache #(
    parameter C_CACHE_SIZE       = 16384,
    parameter C_BLOCK_SIZE       = 16,
    parameter C_WAYS             = 2,
    // Store-buffer depth.  Must be a power of two and >= 2.
    parameter STORE_BUF_DEPTH    = 4,
    parameter C_M_AXI_ID_W       = 5,
    parameter C_M_AXI_ADDR_W     = 32,
    parameter C_M_AXI_DATA_W     = 32
)(
    input  wire                          clk,
    input  wire                          rst_n,

    input  wire                          cpu_read_req,
    input  wire                          cpu_write_req,
    // -------------------------------------------------------------------------
    // P2c - `fence` (opcode 0001111, funct3 000) tu tang MEM cua core.
    //
    // Khong mang dia chi, khong mang du lieu, khong bao gio bat cung luc voi
    // cpu_read_req / cpu_write_req: mot lenh o MEM chi la mot trong ba thu.
    // Tac dung duy nhat: giu `dcache_stall` cao cho toi khi `sb_drained`, tuc
    // toi khi BRESP cua entry cuoi cung trong store buffer da ve.
    //
    // Vi sao can: quy tac 2 cua store buffer chi ep xa khi CHINH CORE dung toi
    // bus.  Mot master khac - debugger qua System Bus Access - vao thang AXI ma
    // khong qua CPU, nen khong co gi ep xa cho no.  Truoc P2c, testbench phai
    // gia lam fence bang mot lenh doc uncached bat ky (xem T9 cu).
    // -------------------------------------------------------------------------
    input  wire                          cpu_fence,
    // 2026-09-14 - `cpu_block`: PMP cua lenh o MEM vi pham (to hop tu flop
    // ex_mem_*).  Chi chan CHUYEN TRANG THAI o IDLE (khong ra bus, khong vao
    // LOOKUP/store buffer); `dcache_stall` KHONG nhin tin hieu nay.  Chu ky sau
    // core trap bang ban da dang ky va rut request.  Xem riscv_pipeline.v.
    input  wire                          cpu_block,
    // -------------------------------------------------------------------------
    // G2 (2026-12-03) - doc truoc tu tang EX.
    //   cpu_pre_req  : lenh o ID/EX la load/store (flop id_ex_*).
    //   cpu_pre_addr : rs1 + imm cua lenh do (TO HOP, bo cong o EX).  Chi dung
    //                  bit {index, word} lam dia chi macro; sai cung khong sao.
    //   cpu_fast_en  : cho phep duong nhanh.  Core ha no khi co entry PMP KHOA:
    //                  duong nhanh khong cho `cpu_block` (to hop ~1.8 ns tu bo so
    //                  PMP) mot chu ky o IDLE nhu pmp_d_fault_q can.  BAT BIEN:
    //                  cpu_fast_en = 1 thi cpu_block = 0 (M-mode, khong entry
    //                  nao khoa => PMP khong the cam truy cap du lieu).
    // -------------------------------------------------------------------------
    input  wire                          cpu_pre_req,
    input  wire [C_M_AXI_ADDR_W-1:0]     cpu_pre_addr,
    input  wire                          cpu_fast_en,
    input  wire [C_M_AXI_ADDR_W-1:0]     cpu_addr,
    input  wire [C_M_AXI_DATA_W-1:0]     cpu_write_data,
    input  wire                          mem_unsigned,
    input  wire [1:0]                    mem_size,
    // Ban TO HOP tu dia chi song cua CPU. KHONG dung truc tiep trong FSM - xem
    // ghi chu ve chot uncache ben duoi; ten `uncache_en` la ban DA CHOT.
    input  wire                          uncache_en_i,

    // -------------------------------------------------------------------------
    // R1b - bat tay hai chu ky cho lenh nguyen tu doc-sua-ghi.
    //
    // `cpu_amo_req` len khi lenh o tang MEM la mot AMO that (khong phai LR/SC).
    // Cache giu no them DUNG mot chu ky trong LOOKUP: chu ky dau tra gia tri cu
    // va bao `dcache_amo_capture`, chu ky sau moi nhan ket qua ALU de day vao
    // store buffer. Nho vay chuoi
    //   state -> so tag -> mux way -> AMO ALU o u_core/MEM -> nguoc ve day
    // bi cat lam doi, moi nua bat dau hoac ket thuc o mot thanh ghi.
    // -------------------------------------------------------------------------
    input  wire                          cpu_amo_req,
    output wire                          dcache_amo_capture,

    output reg  [C_M_AXI_DATA_W-1:0]     cpu_read_data,
    output reg                           dcache_hit,
    output reg                           dcache_stall,

    // -------------------------------------------------------------------------
    // B2 - LOI BUS (mcause 5 / 7).
    //
    // Truoc day module nay CHU DONG vut bo m_axi_rresp / m_axi_bresp bang dong
    //     wire _unused_ok = &{1'b0, m_axi_bid, m_axi_bresp, ... m_axi_rresp};
    // Interconnect tra DECERR cho dia chi khong map, axi_ram tra SLVERR cho dia
    // chi lech word, APB default slave tra pslverr -> tat ca bay hoi. Toan bo ha
    // tang phat hien loi o phia bus da co, chi thieu day noi toi CPU.
    //
    // Xung dung MOT chu ky, dung chu ky dcache_stall ha, nen lenh gay loi VAN
    // con o tang MEM -> mepc/mtval tu dung.
    // -------------------------------------------------------------------------
    output wire                          dcache_error,

    // -------------------------------------------------------------------------
    // Bus error on a BUFFERED store - IMPRECISE by construction.
    //
    // A cacheable store retires as soon as it enters the store buffer, so the
    // BRESP that carries the error arrives long after the instruction left the
    // MEM stage: mepc/mtval can no longer point at it.  Reporting it through
    // `dcache_error` would therefore trap the WRONG instruction, which is worse
    // than not trapping at all.
    //
    // It is instead raised as a level on a spare PLIC line (see top_soc.v), the
    // way most MCUs route an imprecise bus fault.  The pulse is stretched so the
    // much slower clk_apb PLIC gateway cannot miss it.
    //
    // Stores that keep a PRECISE fault: every uncached store (MMIO, CLINT, the
    // DMA pool) still goes down the blocking AW/W/B path below and still reports
    // through `dcache_error`.  Only stores to normal cacheable memory become
    // imprecise.
    // -------------------------------------------------------------------------
    output wire                          dcache_sb_error,

    output wire [C_M_AXI_ID_W-1:0]       m_axi_awid,
    output wire [C_M_AXI_ADDR_W-1:0]     m_axi_awaddr,
    output wire [7:0]                    m_axi_awlen,
    output wire [2:0]                    m_axi_awsize,
    output wire [1:0]                    m_axi_awburst,
    output wire                          m_axi_awlock,
    output wire [3:0]                    m_axi_awcache,
    output wire [2:0]                    m_axi_awprot,
    output wire [3:0]                    m_axi_awqos,
    output wire [3:0]                    m_axi_awregion,
    output wire                          m_axi_awvalid,
    input  wire                          m_axi_awready,
    output wire [C_M_AXI_DATA_W-1:0]     m_axi_wdata,
    output wire [(C_M_AXI_DATA_W/8)-1:0] m_axi_wstrb,
    output wire                          m_axi_wlast,
    output wire                          m_axi_wvalid,
    input  wire                          m_axi_wready,
    input  wire [C_M_AXI_ID_W-1:0]       m_axi_bid,
    input  wire [1:0]                    m_axi_bresp,
    input  wire                          m_axi_bvalid,
    output wire                          m_axi_bready,
    output wire [C_M_AXI_ID_W-1:0]       m_axi_arid,
    output wire [C_M_AXI_ADDR_W-1:0]     m_axi_araddr,
    output wire [7:0]                    m_axi_arlen,
    output wire [2:0]                    m_axi_arsize,
    output wire [1:0]                    m_axi_arburst,
    output wire                          m_axi_arlock,
    output wire [3:0]                    m_axi_arcache,
    output wire [2:0]                    m_axi_arprot,
    output wire [3:0]                    m_axi_arqos,
    output wire [3:0]                    m_axi_arregion,
    output reg                           m_axi_arvalid,
    input  wire                          m_axi_arready,
    input  wire [C_M_AXI_ID_W-1:0]       m_axi_rid,
    input  wire [C_M_AXI_DATA_W-1:0]     m_axi_rdata,
    input  wire [1:0]                    m_axi_rresp,
    input  wire                          m_axi_rlast,
    input  wire                          m_axi_rvalid,
    output reg                           m_axi_rready
);

    localparam BLOCK_W       = C_BLOCK_SIZE * 8;
    localparam OFFSET_W      = $clog2(C_BLOCK_SIZE);
    localparam NUM_SETS      = C_CACHE_SIZE / (C_BLOCK_SIZE * C_WAYS);
    localparam INDEX_W       = $clog2(NUM_SETS);
    localparam TAG_W         = C_M_AXI_ADDR_W - INDEX_W - OFFSET_W;
    localparam WORDS_PER_BLK = BLOCK_W / C_M_AXI_DATA_W;
    localparam WORD_IDX_W    = $clog2(WORDS_PER_BLK);
    localparam DATA_ADDR_W   = INDEX_W + WORD_IDX_W;
    localparam BURST_LEN     = WORDS_PER_BLK - 1;
    localparam WAY_IDX_W     = $clog2(C_WAYS);

    function automatic [31:0] read_data_with_size;
        input [31:0] data; input [1:0] size; input [1:0] offset; input unsigned_flag;
        reg [31:0] res;
        begin
            case (size)
                2'b10: res = data;
                2'b01: res = (offset[1] == 0) ? (unsigned_flag ? {16'b0, data[15:0]} : {{16{data[15]}}, data[15:0]}) : (unsigned_flag ? {16'b0, data[31:16]} : {{16{data[31]}}, data[31:16]});
                2'b00: begin
                    case (offset)
                        2'b00: res = unsigned_flag ? {24'b0, data[7:0]}   : {{24{data[7]}}, data[7:0]};
                        2'b01: res = unsigned_flag ? {24'b0, data[15:8]}  : {{24{data[15]}}, data[15:8]};
                        2'b10: res = unsigned_flag ? {24'b0, data[23:16]} : {{24{data[23]}}, data[23:16]};
                        2'b11: res = unsigned_flag ? {24'b0, data[31:24]} : {{24{data[31]}}, data[31:24]};
                    endcase
                end
                default: res = data;
            endcase
            read_data_with_size = res;
        end
    endfunction

    function automatic [31:0] write_data_with_size;
        input [31:0] orig_data; input [31:0] w_data; input [1:0] size; input [1:0] offset;
        reg [31:0] res;
        begin
            res = orig_data;
            case (size)
                2'b10: res = w_data;
                2'b01: if (offset[1] == 0) res[15:0] = w_data[15:0]; else res[31:16] = w_data[15:0];
                2'b00: case (offset)
                        2'b00: res[7:0]   = w_data[7:0];
                        2'b01: res[15:8]  = w_data[7:0];
                        2'b10: res[23:16] = w_data[7:0];
                        2'b11: res[31:24] = w_data[7:0];
                    endcase
                // 2026-12-03 (tests/tb_dcache.sv T3) - truoc day thieu default: size
                // 11 giu word cu trong mang trong khi gen_wstrb / lane_align_wdata
                // ghi CA word ra bus -> cache va bo nho lech nhau.  RV32 khong phat
                // size 11, nhung giu ba ham nhat quan (giong merge_write_data cua tcm).
                default: res = w_data;
            endcase
            write_data_with_size = res;
        end
    endfunction

    // Bus la 32 bit va moi slave phia sau (axi_ram, cau AXI-to-APB, CLINT) deu
    // decode theo WORD.  Tren AXI, mot store duoi 32 bit duoc dien dat bang
    // WSTRB - byte nam o LANE ung voi dia chi - chu khong phai bang AWSIZE nho
    // hon hay bang mot AWADDR le.  cpu_write_data thi nguoc lai: no can phai
    // (gia tri o [7:0] hoac [15:0]), vi mang trong cache tron bang
    // write_data_with_size chu khong theo lane.
    //
    // Nhan doi gia tri ra ca bon lane la cach re nhat de bac cau hai quy uoc
    // do: WSTRB da chon dung lane roi, cac lane con lai bi bo qua.
    function automatic [31:0] lane_align_wdata;
        input [31:0] w_data; input [1:0] size;
        reg [31:0] res;
        begin
            case (size)
                2'b00:   res = {4{w_data[7:0]}};
                2'b01:   res = {2{w_data[15:0]}};
                default: res = w_data;
            endcase
            lane_align_wdata = res;
        end
    endfunction

    function automatic [3:0] gen_wstrb;
        input [1:0] size; input [1:0] offset;
        reg [3:0] strb;
        begin
            case (size)
                2'b10: strb = 4'b1111;
                2'b01: strb = (offset[1] == 0) ? 4'b0011 : 4'b1100;
                2'b00: strb = (4'b0001 << offset);
                default: strb = 4'b1111;
            endcase
            gen_wstrb = strb;
        end
    endfunction

    // =========================================================================
    // uncache_en PHAI duoc chot cung luc voi req_addr.
    //
    // `uncache_en_i` la to hop tu dia chi SONG cua CPU (xem macro
    // `SOC_IS_UNCACHED trong top_soc.v). ARADDR/AWADDR da duoc chot vao
    // req_addr, nhung truoc day ARLEN, ARCACHE va AWCACHE van lay tu tin hieu
    // song:
    //
    //     m_axi_arlen = uncache_en ? 8'd0 : BURST_LEN;
    //
    // Khi mot nhanh doan sai / trap doi dia chi tu vung CACHEABLE sang vung
    // UNCACHED trong luc ARVALID dang cho ARREADY, ARLEN nhay 3 -> 0 GIUA
    // HANDSHAKE. AXI4 yeu cau moi tin hieu cua kenh dia chi phai ON DINH tu khi
    // VALID len cho toi khi READY len. Vi pham nay lam slave va interconnect bat
    // dong y ve so beat cua burst -> ROB treo slot, bus chet.
    //
    // Rang buoc do CO THAT: chinh FSM ben duoi da xu ly ca "dia chi doi giua mot
    // lan miss" (`if (cpu_addr == req_addr)` o trang thai DONE).
    //
    // Sua bang cach chot uncache cung nhip voi req_addr, roi dat lai ten
    // `uncache_en` cho ban DA CHOT - nho vay moi cho dung ben duoi tu dong lay
    // ban dung ma khong sot cho nao.
    // =========================================================================
    localparam IDLE   = 3'd0,
               LOOKUP = 3'd1,
               AR_REQ = 3'd2,
               R_WAIT = 3'd3,
               AW_REQ = 3'd4,
               W_REQ  = 3'd5,
               B_WAIT = 3'd6,
               DONE   = 3'd7;

    reg [2:0] state, next_state;
    reg       fsm_awvalid, fsm_wvalid, fsm_bready;
    reg       uncache_r;
    reg       bus_err_r;   // B2 - da thay RRESP/BRESP loi trong giao dich nay

    wire uncache_en = (state == IDLE) ? uncache_en_i : uncache_r;

    // =========================================================================
    // STORE BUFFER (MEMORY_FIX_PLAN.md Phase 1 / P2)
    //
    // Before: every store - hit or miss - held dcache_stall high for a whole
    // AW/W/B round trip across the 400 MHz -> clk_axi CDC, so store-heavy code
    // ran at bus speed no matter how big the cache was.
    //
    // Now a CACHEABLE store retires in the same 2 cycles as a load hit: the
    // merged word goes into the SRAM array (on a hit) and the AXI write goes
    // into this FIFO, which a small independent FSM drains in the background.
    //
    // Four ordering rules keep that safe.  Each one is load-bearing:
    //
    //  1. UNCACHED stores are never buffered.  A device register write must be
    //     visible before the next register read, and its error must stay
    //     precise, so it keeps the blocking AW_REQ/W_REQ/B_WAIT path below.
    //  2. Any access that needs the bus - an uncached load or store, or a
    //     cacheable read MISS - waits for `sb_drained` first.  That is what
    //     stops a device access from passing an earlier buffered memory store,
    //     and what stops a refill from reading a line whose pending store has
    //     not landed yet.
    //  3. A cacheable load HIT needs no forwarding: a store hit already merged
    //     its bytes into the array, so the array is the newest copy.  A store
    //     MISS does not touch the array, but the line is invalid, so the next
    //     load to it misses and rule 2 drains the buffer before the refill.
    //     G2: van dung voi duong nhanh - mot store hit ghi mang thi xoa
    //     rd_dat_ok_q, nen load ngay sau no (cung word) phai doc lai mang.
    //  4. A store whose slot is unavailable (`sb_full`) simply keeps stalling
    //     in LOOKUP, which degrades to the old behaviour instead of dropping.
    //  5. P2c - `cpu_fence` waits for `sb_drained` explicitly.  Rules 1 and 2
    //     only drain when the CORE itself needs the bus; nothing forces a drain
    //     for another master reaching AXI directly (the debugger through SBA).
    //     `fence` is that force.
    //
    // Rules 1 and 2 together mean the buffer can only ever be non-empty while
    // the main FSM is in IDLE or LOOKUP, so the two never drive AW/W/B at the
    // same time and no arbiter is needed.  Rule 5 does not change that: a fence
    // waits in IDLE and touches no channel at all.
    //
    // Test T7 in tests/tb_mem_paths.sv exists specifically to catch a violation
    // of rule 1.
    // =========================================================================
    localparam SB_PTR_W = $clog2(STORE_BUF_DEPTH);

    // S1 (2026-12-03) - XA PIPELINE.  Truoc day may xa chay SB_IDLE -> SB_AW ->
    // SB_W -> SB_B, mot giao dich mot luc: CoreMark do duoc 13 chu ky / store
    // (AW, W, 3 chu ky interconnect, ~5 chu ky axi_ram, 3 chu ky B ve, 1 chu ky
    // IDLE), va 53 806 / 72 796 chu ky dcache_stall la store cho slot.
    //
    // Nay entry DAU phat AW va W CUNG chu ky (hai co sb_aw_done / sb_w_done vi
    // AXI cho hai bat tay xong o hai chu ky khac nhau), va duoc POP ngay khi ca
    // hai bat tay xong - khong doi B.  Du lieu luc do da nam trong FIFO W cua
    // interconnect.  `sb_outst` dem so B con thieu; interconnect tu chan AW khi
    // AW + B dang cho = OUTSTANDING_AMT (4), nen bo dem 3 bit la du.
    //
    // Thu tu: interconnect tra B theo dung thu tu AW cua MOT master (FIFO thu tu
    // slave trong dsp_B_channel), va moi slave RAM xu ly tuan tu, nen ghi toi
    // bo nho van theo thu tu chuong trinh.  Cac quy tac 1, 2, 5 o tren nhin
    // `sb_drained`, ma `sb_drained` gio con doi `sb_outst == 0`: uncached, load
    // miss va fence van doi MOI store da co B.  Loi bus van di qua B -> PLIC.
    reg                          sb_aw_done, sb_w_done;
    reg  [2:0]                   sb_outst;
    reg [C_M_AXI_ADDR_W-1:0]     sb_addr [0:STORE_BUF_DEPTH-1];
    reg [C_M_AXI_DATA_W-1:0]     sb_data [0:STORE_BUF_DEPTH-1];
    reg [(C_M_AXI_DATA_W/8)-1:0] sb_strb [0:STORE_BUF_DEPTH-1];

    // One extra bit on each pointer separates full from empty.
    reg [SB_PTR_W:0] sb_wptr, sb_rptr;

    wire [SB_PTR_W-1:0] sb_head  = sb_rptr[SB_PTR_W-1:0];
    wire [SB_PTR_W-1:0] sb_tail  = sb_wptr[SB_PTR_W-1:0];
    wire                sb_empty = (sb_wptr == sb_rptr);
    wire                sb_full  = (sb_wptr[SB_PTR_W] != sb_rptr[SB_PTR_W]) &&
                                   (sb_tail == sb_head);
    // S1: entry dau dang so huu kenh AW/W khi buffer khong rong.  Duong FSM
    // (uncached) chi chay khi sb_drained, nen hai ben van loai tru nhau.
    wire                sb_active = !sb_empty;

    // S1: entry duoc pop khi W (va AW) xong, truoc khi B ve, nen `sb_empty`
    // chua du de tra kenh ghi: con phai doi moi B dang thieu.  Everything that
    // needs the bus waits on this.
    wire                sb_drained = sb_empty && (sb_outst == 3'd0);

    wire                sb_aw_hs  = sb_active && !sb_aw_done && m_axi_awready;
    wire                sb_w_hs   = sb_active && !sb_w_done  && m_axi_wready;
    wire                sb_pop    = sb_active && (sb_aw_done || sb_aw_hs) &&
                                                 (sb_w_done  || sb_w_hs);
    wire                sb_b_hs   = (sb_outst != 3'd0) && m_axi_bvalid;

    reg  [7:0] sb_err_cnt;   // stretches the imprecise error for the APB PLIC
    assign dcache_sb_error = (sb_err_cnt != 8'd0);

    // AWSIZE la be rong cua BUS, khong phai be rong cua lenh store.  De no
    // bang mem_size thi mot `sb` phat AWSIZE = 0 va axi_ram - chi nhan
    // AxSIZE = 3'd2 - tra SLVERR roi bo qua beat.  Xem ghi chu ve
    // m_axi_awaddr ben duoi.
    assign m_axi_awid = 0; assign m_axi_awsize = $clog2(C_M_AXI_DATA_W/8); assign m_axi_awburst = 2'b01;
    assign m_axi_awlock = 0; assign m_axi_awcache = (sb_active || !uncache_en) ? 4'b0011 : 4'b0000;
    assign m_axi_awprot = 3'b000; assign m_axi_awqos = 0; assign m_axi_awregion = 0; assign m_axi_awlen = 0;
    assign m_axi_arid = 0; assign m_axi_arsize = $clog2(C_M_AXI_DATA_W/8); assign m_axi_arburst = 2'b01;
    assign m_axi_arlock = 0; assign m_axi_arcache = uncache_en ? 4'b0000 : 4'b0011;
    assign m_axi_arprot = 3'b000; assign m_axi_arqos = 0; assign m_axi_arregion = 0;

    reg [C_M_AXI_ADDR_W-1:0] req_addr;
    reg [C_M_AXI_DATA_W-1:0] refill_word;
    reg [WORD_IDX_W-1:0]     beat_cnt;

    // Valid bits and the victim pointer must survive reset, so they stay in
    // flip-flops instead of the reset-less SRAM macros.
    reg [C_WAYS-1:0]         valid_arr [0:NUM_SETS-1];
    reg [WAY_IDX_W-1:0]      rr_ptr    [0:NUM_SETS-1];

    wire [C_M_AXI_ADDR_W-1:0] current_addr = (state == IDLE) ? cpu_addr : req_addr;
    wire [TAG_W-1:0]          tag         = current_addr[C_M_AXI_ADDR_W-1 : C_M_AXI_ADDR_W-TAG_W];
    wire [INDEX_W-1:0]        index       = current_addr[OFFSET_W+INDEX_W-1 : OFFSET_W];
    wire [OFFSET_W-1:0]       offset      = current_addr[OFFSET_W-1 : 0];
    wire [1:0]                byte_offset = offset[1:0];
    wire [WORD_IDX_W-1:0]     word_idx    = offset[OFFSET_W-1 : 2];

    wire [WAY_IDX_W-1:0]      victim_way  = rr_ptr[index];

    // A cacheable store enters the buffer in exactly one cycle: the LOOKUP
    // cycle that also releases the core.  Gating the array write with the same
    // term keeps the merge single-shot when the buffer is full and LOOKUP has
    // to be held for several cycles.
    // R1b - `amo_hold` danh dau cac chu ky cua mot AMO khi ket qua ALU CHUA
    // nam trong thanh ghi: chua duoc day vao store buffer, chua duoc nha stall.
    //
    // 2026-09-13 - tu HAI len BA chu ky.  u_core/MEM gio chot ket qua ALU vao
    // amo_wdata_q (xem pipeline_stage.v) de chan `wd` cua SRAM chi con thay mot
    // flop.  amo_cnt: 0 = chua capture, 1 = amo_read_q vua co (ALU dang chay),
    // 2 = amo_wdata_q hop le -> duoc push / nha stall.
    reg  [1:0] amo_cnt;
    wire amo_hold = cpu_amo_req && (amo_cnt != 2'd2);

    // G2 - `lookup_now`: chu ky nay mang SRAM dang mang ket qua tra cuu CUA
    // CHINH lenh o MEM.  Hai nguon: LOOKUP cu (da doc o IDLE, cpu_addr ==
    // req_addr chung minh van la lenh do), hoac duong nhanh o IDLE (fast_lookup,
    // dinh nghia o khoi "DOC TRUOC TU EX").  Moi cho truoc day viet `state == LOOKUP &&
    // cpu_addr == req_addr` cho store / doc hit gio dung tin hieu nay.
    wire fast_lookup;
    wire lookup_now = ((state == LOOKUP) && (cpu_addr == req_addr)) || fast_lookup;

    wire sb_push = lookup_now && cpu_write_req && !uncache_en &&
                   !sb_full && !amo_hold;

    // Keep the AXI payload/address datapath outside the cache control
    // combinational process.  This removes a false combinational loop between
    // CPU read data and AMO write data at the SoC boundary.
    // Dia chi phat ra bus PHAI can word.  Truoc day ca hai duong duoi day
    // mang nguyen hai bit thap cua dia chi CPU, nen moi `sb`/`sh` va moi
    // `lb`/`lh` uncached bi axi_ram tu choi bang SLVERR va am tham khong lam
    // gi.  D-cache khong kiem tra BRESP/RRESP nen loi hoan toan im lang:
    // voi vung cacheable, write hit van cap nhat mang cua cache nen CPU doc
    // lai thay dung trong khi RAM that khong bao gio nhan duoc byte do; voi
    // DMAPOOL (uncached, khong co cache che lai) du lieu mat ngay lap tuc.
    //
    // Byte lane van duoc bao toan: WSTRB chon lane khi ghi, va khi doc thi
    // read_data_with_size da trich lane bang byte_offset san roi - no von
    // luon giai thiet nhan ve nguyen word chua dia chi do.
    //
    // Hoi quy cho truong hop nay o tests/tb_mem_paths.sv nhom T2 va T6.
    //
    // While the buffer drains it owns the write channel; the direct path below
    // is what an UNCACHED store uses.  The two are mutually exclusive by
    // construction (see rules 1 and 2 above), so this is a select, not an
    // arbiter.
    // -------------------------------------------------------------------------
    // R1a - payload W cua duong FSM duoc CHOT, khong con to hop tu cpu_write_data.
    //
    // Truoc:  m_axi_wdata = sb_active ? sb_data[sb_head]
    //                                 : lane_align_wdata(cpu_write_data, mem_size);
    // Nhanh thu hai la mot duong TO HOP chay thang tu `cpu_write_data` ra chan
    // AXI, tuc ra thang FIFO CDC cua u_dc_axi_bridge. Ma `cpu_write_data` cho
    // mot lenh nguyen tu lai la ket qua cua ca chuoi
    //
    //   dcache state -> so tag 2-way -> mux way -> read_data_with_size
    //     -> AMO ALU trong u_core/MEM -> quay nguoc ve day
    //
    // Do chinh la 99 trong 100 duong toi han cua ban tong hop 2026-09-09
    // (`u_dcache_state_reg[0]` -> `u_dc_axi_bridge_u_w_fifo.../buffer_reg`,
    // slack +2 ps). Chot payload vao thanh ghi CAT HAN duong do: dau ra AXI gio
    // chi den tu flop (`sb_data[sb_head]` hoac `fsm_wdata_q`).
    //
    // An toan ve thoi diem chot: duong FSM (khac duong store buffer) chi phuc vu
    // giao dich UNCACHED. Suot IDLE -> AW_REQ -> W_REQ -> B_WAIT thi
    // `dcache_stall` giu nguyen 1, nen lenh dung yen o tang MEM va
    // `cpu_write_data` / `mem_size` / `cpu_addr` khong doi. Chot lap lai o moi
    // chu ky IDLE co yeu cau la vo hai va idempotent.
    //
    // KHONG doi hanh vi mot chu ky nao: gia tri co mat o W_REQ y het truoc day.
    // Gia: 32 + 4 flop.
    // -------------------------------------------------------------------------
    reg [C_M_AXI_DATA_W-1:0]     fsm_wdata_q;
    reg [(C_M_AXI_DATA_W/8)-1:0] fsm_wstrb_q;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            fsm_wdata_q <= {C_M_AXI_DATA_W{1'b0}};
            fsm_wstrb_q <= {(C_M_AXI_DATA_W/8){1'b0}};
        end else if (state == IDLE && (cpu_read_req || cpu_write_req)) begin
            fsm_wdata_q <= lane_align_wdata(cpu_write_data, mem_size);
            fsm_wstrb_q <= gen_wstrb(mem_size, byte_offset);
        end
    end

    assign m_axi_awaddr = sb_active ? sb_addr[sb_head]
                                    : {current_addr[C_M_AXI_ADDR_W-1:2], 2'b00};
    assign m_axi_wdata  = sb_active ? sb_data[sb_head] : fsm_wdata_q;
    assign m_axi_wstrb  = sb_active ? sb_strb[sb_head] : fsm_wstrb_q;
    assign m_axi_wlast  = 1'b1;
    assign m_axi_arlen  = uncache_en ? 8'd0 : BURST_LEN;
    assign m_axi_araddr = uncache_en
        ? {current_addr[C_M_AXI_ADDR_W-1:2], 2'b00}
        : {tag, index, {OFFSET_W{1'b0}}};

    // Array control
    reg  [C_WAYS-1:0]      way_update;      // tag write (read-miss refill)
    reg  [C_WAYS-1:0]      data_write_en;
    reg  [31:0]            data_write_word;

    // =========================================================================
    // G2 (2026-12-03) - DOC TRUOC TU EX VA DUONG NHANH O IDLE.
    //
    // Macro doc dong bo va GIU dataout cho toi lan doc ke tiep (doc lap voi
    // ghi - xem tests/models/srambank_*.v).  Nen bo (rd_word_q, rd_tag_ok_q,
    // rd_dat_ok_q) mo ta dung thu dang nam o chan ra:
    //   rd_tag_ok_q = 1 : lan doc macro TAG cuoi cung la set rd_word_q[index]
    //                     va tu do khong co lan ghi tag nao (DONE).
    //   rd_dat_ok_q = 1 : lan doc macro DATA cuoi cung la dung word rd_word_q
    //                     va tu do khong co lan ghi data nao (refill, store hit).
    // Voi lenh o MEM co {index, word} = rd_word_q, so tag ngay bay gio cho ket
    // qua y het LOOKUP cu: tag/du lieu ca hai way deu cua dung set/word,
    // valid_arr doc song tu flop.  Ghi bat ky set nao cung xoa co tuong ung -
    // bao thu nhung khong phai so dia chi.
    //
    // HAI MACRO DOC TACH RIENG.  Store khong bao gio ghi macro TAG (chi DONE
    // ghi), nen khi MEM la store thi van doc truoc TAG cho lenh o EX, chi
    // nhuong macro DATA cho phep ghi word tron.  Store NGUYEN WORD (size 1x)
    // khong can du lieu cu de tron, nen chi can tag -> chuoi `sw; sw; sw` (dau
    // ham) cung 1 chu ky / lenh.  Load va store byte/half thi can ca data.
    //
    // Ai duoc doc mang (moi chu ky toi da mot dia chi):
    //   slow_read     : IDLE, lenh o MEM can mang ma duong nhanh khong dung duoc
    //                   -> doc CA HAI macro bang dia chi MEM, sang LOOKUP nhu
    //                   truoc G2.
    //   tag_pre_read  : doc truoc TAG cho lenh o EX, khi chan ra tag khong con
    //                   ai can: IDLE khong slow_read, hoac LOOKUP; tru khi MEM
    //                   la store dang cho slot (sb_full - con can hit_flag de
    //                   ghi mang khi co slot) hoac AMO (giu 3 chu ky o LOOKUP).
    //                   LOOKUP cua lenh doc / store co slot ket thuc trong chu
    //                   ky nay du hit hay miss (miss ma buffer chua xa thi quay
    //                   ve IDLE tra lai, xem nhanh LOOKUP).
    //   data_pre_read : nhu tren va THEM: MEM khong co store (store ghi macro
    //                   data o chinh canh nay).  data_pre_read => tag_pre_read.
    // Khong enable nao phu thuoc hit_flag: chan enable / dia chi macro khong
    // duoc nam sau bo so tag (SRAM -> so tag -> SRAM).  Dia chi doc truoc la
    // to hop tu bo cong o EX, chi bit {index, word} toi macro.
    //
    // Duong nhanh `fast_lookup` (IDLE): cacheable, khong AMO, cpu_fast_en,
    // rd_word_q khop, tag hop le, va data hop le tru khi la store nguyen word.
    // cpu_block khong co mat vi BAT BIEN cpu_fast_en -> !cpu_block (xem cong).
    // =========================================================================
    reg                    rd_tag_ok_q;
    reg                    rd_dat_ok_q;
    reg  [DATA_ADDR_W-1:0] rd_word_q;

    wire [DATA_ADDR_W-1:0] mem_word    = cpu_addr[OFFSET_W+INDEX_W-1 : 2];
    wire [DATA_ADDR_W-1:0] pre_word    = cpu_pre_addr[OFFSET_W+INDEX_W-1 : 2];
    wire                   mem_req     = cpu_read_req || cpu_write_req;
    wire                   st_word     = cpu_write_req && !cpu_read_req && mem_size[1];

    assign fast_lookup = (state == IDLE) && mem_req && !uncache_en_i && !cpu_amo_req &&
                         cpu_fast_en && rd_tag_ok_q && (rd_word_q == mem_word) &&
                         (rd_dat_ok_q || st_word);

    wire                   slow_read   = (state == IDLE) && mem_req && !uncache_en &&
                                         !fast_lookup;
    wire                   pre_slot    = ((state == IDLE) && !slow_read) || (state == LOOKUP);
    wire                   tag_pre_read  = cpu_pre_req && cpu_fast_en && pre_slot &&
                                           !cpu_amo_req && !(cpu_write_req && sb_full);
    wire                   data_pre_read = tag_pre_read && !cpu_write_req;
    wire                   tag_read    = slow_read || tag_pre_read;
    wire                   data_read   = slow_read || data_pre_read;
    wire                   refill_beat = (state == R_WAIT) && !uncache_en &&
                                         m_axi_rvalid && m_axi_rready;

    wire [DATA_ADDR_W-1:0] data_addr   = (state == R_WAIT) ? {index, beat_cnt} :
                                         data_pre_read     ? pre_word
                                                           : {index, word_idx};
    wire [INDEX_W-1:0]     tag_addr    = tag_pre_read ? pre_word[DATA_ADDR_W-1 : WORD_IDX_W]
                                                      : index;

    wire [(C_WAYS*C_M_AXI_DATA_W)-1:0] data_out_bus;
    wire [(C_WAYS*TAG_W)-1:0]          tag_out_bus;

    cache_data_array #(
        .WAYS   (C_WAYS),
        .ADDR_W (DATA_ADDR_W)
    ) DATA_RAM (
        .clk        (clk),
        .addr       (data_addr),
        .read       (data_read),
        .write_en   (data_write_en),
        .write_data (data_write_word),
        .read_data  (data_out_bus)
    );

    cache_tag_array #(
        .WAYS   (C_WAYS),
        .ADDR_W (INDEX_W),
        .TAG_W  (TAG_W)
    ) TAG_RAM (
        .clk       (clk),
        .addr      (tag_addr),
        .read      (tag_read),
        .write_en  (way_update),
        .write_tag (tag),
        .read_tag  (tag_out_bus)
    );

    // G2 - xem ghi chu dau khoi "DOC TRUOC TU EX".  Doc tag ma khong doc data
    // (MEM la store) thi rd_word_q doi sang dia chi moi nen chan ra data khong
    // con khop -> rd_dat_ok_q = 0.  Ghi data cung chu ky voi doc tag la binh
    // thuong (store hit + doc truoc tag); ghi tag (DONE) va refill thi khong bao
    // gio trung chu ky doc.
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rd_tag_ok_q <= 1'b0;
            rd_dat_ok_q <= 1'b0;
            rd_word_q   <= {DATA_ADDR_W{1'b0}};
        end else begin
            if (tag_read)
                rd_word_q <= slow_read ? mem_word : pre_word;

            if (|way_update)        rd_tag_ok_q <= 1'b0;
            else if (tag_read)      rd_tag_ok_q <= 1'b1;

            if (|data_write_en)     rd_dat_ok_q <= 1'b0;
            else if (data_read)     rd_dat_ok_q <= 1'b1;
            else if (tag_read)      rd_dat_ok_q <= 1'b0;
        end
    end

    integer i, w;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state       <= IDLE;
            req_addr    <= 0;
            refill_word <= 0;
            beat_cnt    <= 0;
            uncache_r   <= 1'b0;
            bus_err_r   <= 1'b0;
            for (i = 0; i < NUM_SETS; i = i + 1) begin
                valid_arr[i] <= 0;
                rr_ptr[i]    <= 0;
            end
        end else begin
            state <= next_state;

            // Chot dia chi VA thuoc tinh cacheability cua no trong CUNG mot nhip.
            if (state == IDLE && (cpu_read_req || cpu_write_req)) begin
                req_addr  <= cpu_addr;
                uncache_r <= uncache_en_i;
                bus_err_r <= 1'b0;      // B2 - moi giao dich bat dau sach
            end

            // B2 - RRESP/BRESP = 2'b10 (SLVERR) hoac 2'b11 (DECERR); bit [1] phu
            // ca hai. Chot lai thay vi dung truc tiep vi mot burst refill co 4
            // beat: chi can MOT beat loi la ca line khong dung duoc.
            if (state == R_WAIT && m_axi_rvalid && m_axi_rready && m_axi_rresp[1])
                bus_err_r <= 1'b1;
            if (state == B_WAIT && m_axi_bvalid && m_axi_bready && m_axi_bresp[1])
                bus_err_r <= 1'b1;

            if (state == AR_REQ) beat_cnt <= 0;

            if (state == R_WAIT && m_axi_rvalid && m_axi_rready) begin
                beat_cnt <= beat_cnt + 1'b1;
                if (uncache_en || beat_cnt == word_idx) refill_word <= m_axi_rdata;
            end

            // 2026-12-02 - SUA LOI (tests/tb_dcache.sv T7/T8).  DONE + !uncache_en
            // luon la cuoi mot refill (store cacheable di qua store buffer, khong
            // qua DONE), va R_WAIT DA ghi de du lieu cua way nan nhan.  Truoc day:
            //  - gate `cpu_read_req`: lenh bi huy (commit_kill) dung luc refill ->
            //    tag/valid khong doi, tag CU cua way nan nhan van hit va tra du
            //    lieu cua line moi;
            //  - refill loi (bus_err_r): way_update bi chan, cung hau qua.
            // Nay: bo gate cpu_read_req (way_update o duoi cung bo), va khi loi
            // thi xoa valid cua way nan nhan.
            if (state == DONE && !uncache_en) begin
                for (w = 0; w < C_WAYS; w = w + 1)
                    if (way_update[w]) valid_arr[index][w] <= 1'b1;
                if (bus_err_r)
                    valid_arr[index][victim_way] <= 1'b0;
                rr_ptr[index] <= rr_ptr[index] + 1'b1;
            end
        end
    end

    // =========================================================================
    // Store-buffer FIFO and its drain logic.
    //
    // S1 (2026-12-03): khong con FSM mot-giao-dich.  Xem ghi chu S1 o tren:
    // AW + W cua entry dau cung chu ky, pop khi ca hai xong, `sb_outst` dem B.
    // Thu tu tren day = thu tu chuong trinh vi chi co MOT luong AW (FIFO) va
    // interconnect tra B theo thu tu AW; khong can theo doi BID.
    // =========================================================================
    integer k;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sb_aw_done <= 1'b0;
            sb_w_done  <= 1'b0;
            sb_outst   <= 3'd0;
            sb_wptr    <= {(SB_PTR_W+1){1'b0}};
            sb_rptr    <= {(SB_PTR_W+1){1'b0}};
            sb_err_cnt <= 8'd0;
            for (k = 0; k < STORE_BUF_DEPTH; k = k + 1) begin
                sb_addr[k] <= {C_M_AXI_ADDR_W{1'b0}};
                sb_data[k] <= {C_M_AXI_DATA_W{1'b0}};
                sb_strb[k] <= {(C_M_AXI_DATA_W/8){1'b0}};
            end
        end else begin
            // Push.  current_addr is the address the array lookup used (G2: o
            // IDLE duong nhanh la cpu_addr; o LOOKUP la req_addr, ma sb_push da
            // doi cpu_addr == req_addr), nen store dang trinh mem_size /
            // cpu_write_data van la lenh da tra cuu.
            if (sb_push) begin
                sb_addr[sb_tail] <= {current_addr[C_M_AXI_ADDR_W-1:2], 2'b00};
                sb_data[sb_tail] <= lane_align_wdata(cpu_write_data, mem_size);
                sb_strb[sb_tail] <= gen_wstrb(mem_size, byte_offset);
                sb_wptr          <= sb_wptr + 1'b1;
            end

            // S1 - entry dau: nho bat tay AW / W da xong; pop khi ca hai xong
            // (entry da nam o interconnect), dem B con thieu.
            if (sb_pop) begin
                sb_rptr    <= sb_rptr + 1'b1;
                sb_aw_done <= 1'b0;
                sb_w_done  <= 1'b0;
            end else begin
                if (sb_aw_hs) sb_aw_done <= 1'b1;
                if (sb_w_hs)  sb_w_done  <= 1'b1;
            end

            case ({sb_pop, sb_b_hs})
                2'b10:   sb_outst <= sb_outst + 3'd1;
                2'b01:   sb_outst <= sb_outst - 3'd1;
                default: ;
            endcase

            // SLVERR (2'b10) or DECERR (2'b11); bit [1] covers both.
            // Hold the imprecise error long enough for the clk_apb PLIC gateway
            // to latch it, then release so a single fault cannot wedge the line
            // permanently.  A new fault reloads the counter.
            if (sb_b_hs && m_axi_bresp[1])
                sb_err_cnt <= 8'd255;
            else if (sb_err_cnt != 8'd0)
                sb_err_cnt <= sb_err_cnt - 8'd1;
        end
    end

    reg                      hit_flag;
    reg [WAY_IDX_W-1:0]      hit_way;
    reg [C_M_AXI_DATA_W-1:0] read_word;

    // Isolate lookup/read-data logic from the write datapath.  Keeping both
    // in one combinational process made the AMO path appear as a real loop:
    // dcache_read_data -> AMO result -> cpu_write_data -> dcache_read_data.
    //
    // The array outputs belong to req_addr, so this is only meaningful in LOOKUP.
    always @(*) begin
        hit_flag  = 1'b0;
        hit_way   = {WAY_IDX_W{1'b0}};
        read_word = {C_M_AXI_DATA_W{1'b0}};
        for (w = 0; w < C_WAYS; w = w + 1) begin
            if (valid_arr[index][w] && tag_out_bus[w*TAG_W +: TAG_W] == tag) begin
                hit_flag  = 1'b1;
                hit_way   = w[WAY_IDX_W-1:0];
                read_word = data_out_bus[w*C_M_AXI_DATA_W +: C_M_AXI_DATA_W];
            end
        end
    end

    // R1b - dat sau khoi tinh `hit_flag` o tren vi no dung tin hieu do.
    assign dcache_amo_capture = (state == LOOKUP) && cpu_amo_req && (amo_cnt == 2'd0) &&
                                !uncache_en && (cpu_addr == req_addr) && hit_flag;

    // 1 -> 2 khong can dieu kien them: o LOOKUP thi req_addr, hit_flag va
    // read_word giu nguyen (G2: khong doc truoc khi MEM la AMO), ex_mem_* dong bang.  Neu
    // lenh bi commit_kill thi cpu_read_req ha, FSM ve IDLE va dem ve 0.
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            amo_cnt <= 2'd0;
        else if (state != LOOKUP)
            amo_cnt <= 2'd0;
        else if (dcache_amo_capture)
            amo_cnt <= 2'd1;
        else if (amo_cnt == 2'd1)
            amo_cnt <= 2'd2;
    end

    always @(*) begin
        cpu_read_data = {C_M_AXI_DATA_W{1'b0}};
        // G2: lookup_now gom LOOKUP cu va duong nhanh o IDLE.
        if (lookup_now && cpu_read_req && !uncache_en && hit_flag) begin
            cpu_read_data = read_data_with_size(
                read_word, mem_size, byte_offset, mem_unsigned);
        end else if (state == DONE && cpu_addr == req_addr && cpu_read_req) begin
            cpu_read_data = read_data_with_size(
                refill_word, mem_size, byte_offset, mem_unsigned);
        end
    end

    // Data-array write sources: a store that hits (LOOKUP) or a refill beat.
    // The store write is gated by cpu_addr == req_addr for the same reason the
    // AXI write is: a flushed store must update neither the array nor memory.
    always @(*) begin
        data_write_en   = {C_WAYS{1'b0}};
        data_write_word = m_axi_rdata;

        if (refill_beat) begin
            data_write_en[victim_way] = 1'b1;
        end else if (sb_push && hit_flag) begin
            // The macro has no byte mask, so merge and rewrite the whole word.
            data_write_word = write_data_with_size(
                read_word, cpu_write_data, mem_size, byte_offset);
            data_write_en[hit_way] = 1'b1;
        end
    end

    // The main FSM only ever drives the write channel for an UNCACHED store;
    // the drain FSM drives it for everything else.  Rules 1 and 2 make the two
    // mutually exclusive, so these are ORs, not an arbiter.
    // S1: AW va W cua entry dau phat cung chu ky; bready khi con B thieu.
    assign m_axi_awvalid = fsm_awvalid || (sb_active && !sb_aw_done);
    assign m_axi_wvalid  = fsm_wvalid  || (sb_active && !sb_w_done);
    assign m_axi_bready  = fsm_bready  || (sb_outst != 3'd0);

    always @(*) begin
        next_state    = state; dcache_hit    = 1'b0; dcache_stall  = 1'b0;
        way_update    = {C_WAYS{1'b0}};

        fsm_awvalid = 0; fsm_wvalid = 0; fsm_bready = 0; m_axi_arvalid = 0; m_axi_rready = 0;
        case (state)
            IDLE: begin
                // P2c - FENCE.  Giu core lai cho toi khi entry cuoi cung cua
                // store buffer nhan xong BRESP.  Khong dung toi mang SRAM,
                // khong dung toi kenh AXI nao, nen no o nguyen IDLE va khong
                // bao gio tranh chap voi FSM xa.
                //
                // `dcache_hit` van phai xung dung mot chu ky: giao thuc core-side
                // (`stall` cao suot, `hit` la xung ket thuc) la CHUNG cho ca ba
                // duong dcache/icache/tcm, va testbench cung cho tren no.  Fence
                // khong tra du lieu, nen `cpu_read_data` giu 0 - dung roi, tang
                // MEM khong lay gi tu duong nay cho mot fence.
                //
                // Khong be tac: FSM xa chay doc lap voi tin hieu nay.
                if (cpu_fence && !cpu_read_req && !cpu_write_req) begin
                    dcache_stall = !sb_drained;
                    dcache_hit   =  sb_drained;
                end
                // Address phase: the SRAM read is issued here and resolved in
                // LOOKUP, so even a hit costs one stall cycle.
                // G2: tru khi mang da duoc doc truoc dung word nay
                // (fast_lookup) - khi do tra cuu ngay tai day, y het LOOKUP.
                else if (cpu_read_req || cpu_write_req) begin
                    dcache_stall = 1'b1;
                    if (fast_lookup) begin
                        // fast_lookup da loai uncached / AMO; cpu_block = 0 theo
                        // bat bien cua cpu_fast_en.  Doc va ghi loai tru nhau
                        // (chi AMO dat ca hai).
                        if (cpu_read_req) begin
                            if (hit_flag) begin
                                dcache_stall = 1'b0;
                                dcache_hit   = 1'b1;
                            end else if (sb_drained) begin
                                next_state = AR_REQ;   // req_addr chot o canh nay
                            end
                            // Miss ma buffer chua xa: o lai IDLE va tra lai o
                            // chu ky sau (rule 2).  Khong ai ghi mang trong luc
                            // cho nen neu chua co doc truoc chen vao thi lan sau
                            // van di duong nhanh; neu co thi di LOOKUP.  Ca hai
                            // deu dung.
                        end else if (!sb_full) begin
                            // Store: nha ngay khi co cho trong buffer; hit thi
                            // word tron da vao mang cung canh (data_write_en).
                            dcache_stall = 1'b0;
                            dcache_hit   = 1'b1;
                        end
                    end else if (cpu_block) begin
                        // PMP chan: dung o IDLE, stall giu cao cho toi khi core
                        // trap va rut request (dung mot chu ky).
                    end else if (uncache_en) begin
                        // Rule 2.  A device access must not pass a buffered
                        // memory store, so hold here until the last BRESP has
                        // landed.  Re-latching the same req_addr every cycle
                        // while waiting is harmless.
                        if (sb_drained)
                            next_state = cpu_read_req ? AR_REQ : AW_REQ;
                    end else begin
                        next_state = LOOKUP;
                    end
                end
            end
            LOOKUP: begin
                dcache_stall = 1'b1;
                if (cpu_read_req && cpu_addr == req_addr) begin
                    if (hit_flag) begin
                        // R1b - mot AMO phai o lai cho toi khi ket qua ALU nam
                        // trong thanh ghi (amo_cnt = 2); luc do amo_hold ha va
                        // nhanh nay nha stall y het truoc day.
                        //
                        // 2026-09-13 - VA store buffer phai con cho.  Mot AMO
                        // dat CA read lan write; nhanh doc nay nha stall khi
                        // HIT ma truoc day KHONG nhin sb_full, trong khi sb_push
                        // doi !sb_full.  Buffer day dung luc do -> AMO retire
                        // voi rd dung nhung phan GHI bi bo, im lang.  Lenh doc
                        // thuong co cpu_write_req = 0 nen khong bi anh huong.
                        if (!amo_hold && !(cpu_write_req && sb_full)) begin
                            dcache_stall = 1'b0;
                            dcache_hit   = 1'b1;
                            next_state   = IDLE;
                        end
                    end else if (sb_drained) begin
                        next_state = AR_REQ;
                    end else begin
                        // G2: KHONG giu o LOOKUP nua.  pre_read duoc phep o
                        // LOOKUP cua mot lenh doc (khong duoc nhin hit_flag), nen
                        // sau canh nay chan ra macro co the da la cua lenh o EX.
                        // Ve IDLE tra cuu lai tu dau (slow_read hoac duong
                        // nhanh) cho toi khi buffer xa.
                        next_state = IDLE;
                    end
                    // Rule 2 again, read side: a refill must not read a line
                    // that a still-buffered store belongs to.
                end else if (cpu_write_req && cpu_addr == req_addr) begin
                    // Write-through with a store buffer: the AXI write is
                    // handed to the FIFO and the core is released now.  On a
                    // hit the merged word went into the array in this same
                    // cycle (data_write_en, gated by sb_push).
                    //
                    // When the FIFO is full there is no slot to hand it to, so
                    // stay here stalling - the pre-buffer behaviour - until the
                    // drain FSM frees one.
                    if (!sb_full) begin
                        dcache_stall = 1'b0;
                        dcache_hit   = 1'b1;
                        next_state   = IDLE;
                    end
                end else begin
                    // Lệnh đã bị flush trong lúc đọc mảng SRAM
                    next_state = IDLE;
                end
            end
            AR_REQ: begin
                dcache_stall = 1'b1; m_axi_arvalid = 1'b1;
                if (m_axi_arready) next_state = R_WAIT;
            end
            R_WAIT: begin
                dcache_stall = 1'b1; m_axi_rready = 1'b1;
                if (m_axi_rvalid) begin
                    if (uncache_en) next_state = DONE;
                    else if (m_axi_rlast) next_state = DONE;
                end
            end
            AW_REQ: begin
                dcache_stall = 1'b1; fsm_awvalid = 1'b1;
                if (m_axi_awready) next_state = W_REQ;
            end
            W_REQ: begin
                dcache_stall = 1'b1; fsm_wvalid = 1'b1;
                if (m_axi_wready) next_state = B_WAIT;
            end
            B_WAIT: begin
                dcache_stall = 1'b1; fsm_bready = 1'b1;
                if (m_axi_bvalid) next_state = DONE;
            end
            DONE: begin
                // 1. LUÔN CẬP NHẬT TAG/VALID NẾU LÀ READ MISS (Không Uncache).
                // Kể cả khi CPU đã Flush đổi địa chỉ, ta vẫn giữ block vừa fetch.
                // Dữ liệu đã được ghi từng beat trong R_WAIT.
                // B2 - `!bus_err_r` la BAT BUOC. Neu van danh dau valid thi line
                // rac (du lieu tu mot giao dich DECERR) tro thanh hop le, va lan
                // doc SAU se HIT vao no - tra du lieu sai ma khong con loi nao de
                // bao. Mot lan loi bien thanh loi VINH VIEN va im lang.
                // Du lieu da ghi vao mang o R_WAIT khong sao: valid = 0 nen khong
                // ai doc toi.
                // 2026-12-02 - khong gate cpu_read_req nua: xem ghi chu o khoi
                // cap nhat valid_arr (lenh bi huy van phai giu line vua nap).
                if (!uncache_en && !bus_err_r) begin
                    way_update[victim_way] = 1'b1;
                end

                // 2. RÀNG BUỘC TÍN HIỆU TRẢ VỀ CPU BẰNG ĐỊA CHỈ
                if (cpu_addr == req_addr) begin
                    // ---------------------------------------------------------
                    // R11 - mot AMO TRUOT phai chay lai vong tra cuu, khong duoc
                    // nha o day.
                    //
                    // Loi NAY CO TU TRUOC R1b. Mot AMO dat CA cpu_read_req va
                    // cpu_write_req. O LOOKUP, nhanh doc duoc uu tien; neu TRUOT
                    // thi FSM di AR_REQ -> R_WAIT -> DONE. Nhung `sb_push` doi
                    // `state == LOOKUP`, nen khi DONE nha stall thi lenh nguyen
                    // tu RETIRE MA KHONG HE GHI. Mot `amoadd` vao line chua nam
                    // trong cache am tham bien thanh mot lenh doc.
                    //
                    // Sua: giu stall va quay ve IDLE. Line vua duoc nap va
                    // way_update da danh dau valid ngay trong chu ky nay, nen
                    // vong thu hai chac chan HIT roi chay dung nhip hai chu ky
                    // cua R1b.
                    //
                    // `!bus_err_r` la bat buoc: khi refill loi thi way_update bi
                    // chan (xem muc 1 o tren), line KHONG valid, nen vong thu hai
                    // se truot tiep -> lap vo han. Truong hop do phai nha ra de
                    // `dcache_error` o duoi bao trap.
                    // ---------------------------------------------------------
                    if (cpu_amo_req && !uncache_en && !bus_err_r) begin
                        dcache_stall = 1'b1;
                        dcache_hit   = 1'b0;
                    end else begin
                        // Nhả stall và báo Hit vì lệnh vẫn còn nguyên (không bị Flush)
                        dcache_stall = 1'b0;
                        dcache_hit   = 1'b1;
                    end
                end else begin
                    // Lệnh đã bị Flush sang địa chỉ khác. Giữ stall để FSM quay về IDLE.
                    dcache_stall  = 1'b1;
                    dcache_hit    = 1'b0;
                end

                next_state = IDLE;
            end
            // R8 - khong con `default`: state rong 3 bit, xem duoi.
            // `state` rong 3 bit va tam ma IDLE..DONE (3'd0..3'd7) phu KIN 8 gia
            // tri, nen default la nhanh chet (CDFG-472). Moi ngo ra cua khoi nay
            // da duoc gan mac dinh o dau always @(*) nen bo default KHONG sinh
            // latch.
        endcase
    end

    // B2 - dong bien voi dcache_hit: chinh chu ky lenh duoc tra ve cho core.
    assign dcache_error = (state == DONE) && bus_err_r && (cpu_addr == req_addr);

    // m_axi_bresp / m_axi_rresp DA DUOC DUNG o tren - khong con nam trong danh
    // sach "co y bo qua" nua.
    wire _unused_ok = &{1'b0, m_axi_bid, m_axi_rid};

endmodule
