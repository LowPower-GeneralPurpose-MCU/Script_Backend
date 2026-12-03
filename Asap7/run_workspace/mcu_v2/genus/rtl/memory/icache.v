`timescale 1ns / 1ps

// =============================================================================
// MAIN MODULE: Instruction Cache
// =============================================================================
//
// 16 KiB, 2-way set associative, 16-byte blocks (512 sets).
//
// Storage is held in ASAP7 srambank_256x4x32_6t122 hard macros through
// cache_data_array / cache_tag_array:
//   data : 2 ways x 2 macros, addressed by {index[8:0], word_idx[1:0]}
//   tag  : 2 ways x 1 macro,  addressed by index[8:0]
// Valid bits and the round-robin victim pointer stay in flip-flops because the
// macros have no reset.
//
// -----------------------------------------------------------------------------
// G1 (2026-12-03) - GIAO THUC PIPELINE, 1 LENH / CHU KY KHI HIT.
//
// Ban cu la FSM IDLE -> LOOKUP -> IDLE: moi lan hit ton 2 chu ky nen IPC cua
// core bi kep o 0.5 (P5 trong CORE_FIX_PLAN.md).  Bay gio cache la 2 tang:
//
//   tang A (chu ky N)  : core dat cpu_read_req + cpu_addr.  Neu cache NHAN
//                        (icache_stall = 0) thi doc mang SRAM ngay va chot
//                        dia chi vao req_addr (pend = 1).
//   tang B (chu ky N+1): so tag cua req_addr.  Hit -> icache_hit = 1 cung du
//                        lieu, VA cung chu ky do tang A nhan dia chi ke tiep.
//                        Miss -> refill nhu cu, tra du lieu o DONE.
//
// Hop dong voi core (instruction_fetch):
//   * icache_stall = cpu_read_req && !nhan : core GIU cpu_addr cho toi khi nhan.
//   * Moi yeu cau da nhan co DUNG MOT phan hoi (icache_hit = 1), theo dung thu
//     tu, toi da 1 yeu cau dang bay.  Phan hoi khong mang dia chi: core tu nho
//     dia chi cua yeu cau dang bay.
//   * Cache KHONG con so cpu_addr voi dia chi dang cho (truoc day o DONE /
//     LOOKUP).  Neu PC doi huong, core tu bo phan hoi cu - cache van tra.
//   * icache_busy = con phan hoi chua tra (dung cho WFI / chon nguon o top_soc).
// -----------------------------------------------------------------------------
module instruction_cache #(
    parameter C_CACHE_SIZE       = 16384,
    parameter C_BLOCK_SIZE       = 16,
    parameter C_WAYS             = 2,
    parameter C_M_AXI_ID_W       = 5,
    parameter C_M_AXI_ADDR_W     = 32,
    parameter C_M_AXI_DATA_W     = 32
)(
    input  wire                          clk,
    input  wire                          rst_n,

    input  wire                          cpu_read_req,
    input  wire [C_M_AXI_ADDR_W-1:0]     cpu_addr,
    // Ban TO HOP tu dia chi song cua CPU. KHONG dung truc tiep trong FSM - xem
    // ghi chu ve chot uncache ben duoi; ten `uncache_en` la ban DA CHOT.
    input  wire                          uncache_en_i,
    output reg  [C_M_AXI_DATA_W-1:0]     cpu_read_data,
    output reg                           icache_hit,
    output reg                           icache_stall,

    // -------------------------------------------------------------------------
    // B3 - LOI BUS KHI LAY LENH (mcause 1 - instruction access fault).
    //
    // Truoc day m_axi_rresp nam trong danh sach "co y bo qua". Nhay vao mot dia
    // chi khong map -> interconnect tra DECERR -> cache van bao hit va dua rac
    // vao pipeline. CPU chay rac, khong trap, khong dau vet.
    //
    // Xung mot chu ky, dung chu ky lenh duoc tra ve, de tang IF gan no vao dung
    // lenh do roi cho no di suot pipeline toi tang MEM.
    // -------------------------------------------------------------------------
    output wire                          icache_error,
    output wire                          icache_busy,     // G1 - con phan hoi chua tra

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
    output reg  [C_M_AXI_ADDR_W-1:0]     m_axi_araddr,
    output reg  [7:0]                    m_axi_arlen,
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

    // IDLE   : nhan yeu cau moi (tang A) va so tag yeu cau truoc (tang B)
    // AR_REQ / R_WAIT : refill (hoac doc uncached 1 beat) cho req_addr
    // DONE   : ghi tag + valid, tra word cho core
    localparam IDLE   = 3'd0,
               AR_REQ = 3'd2,
               R_WAIT = 3'd3,
               DONE   = 3'd4;

    reg [2:0] state, next_state;

    // ---- yeu cau dang bay (tang B) ----
    // uncache duoc chot CUNG NHIP voi dia chi (xem ghi chu AXI ben duoi): ARLEN
    // va ARCACHE phai on dinh tu ARVALID toi ARREADY, nen chung lay tu ban chot.
    reg                        pend;
    reg [C_M_AXI_ADDR_W-1:0]   req_addr;
    reg                        uncache_r;
    reg                        bus_err_r;   // B3 - da thay RRESP loi trong giao dich nay

    assign m_axi_awid = 0; assign m_axi_awaddr = 0; assign m_axi_awlen = 0;
    assign m_axi_awsize = 0; assign m_axi_awburst = 0; assign m_axi_awlock = 0;
    assign m_axi_awcache = 0; assign m_axi_awprot = 0; assign m_axi_awqos = 0;
    assign m_axi_awregion = 0; assign m_axi_awvalid = 0;
    assign m_axi_wdata = 0; assign m_axi_wstrb = 0; assign m_axi_wlast = 0;
    assign m_axi_wvalid = 0; assign m_axi_bready = 1'b1;

    assign m_axi_arid = 0; assign m_axi_arsize = $clog2(C_M_AXI_DATA_W/8);
    assign m_axi_arburst = 2'b01; assign m_axi_arlock = 1'b0;
    assign m_axi_arcache = uncache_r ? 4'b0000 : 4'b0011;
    assign m_axi_arprot = 3'b100; assign m_axi_arqos = 4'b0000; assign m_axi_arregion = 4'b0000;

    reg [C_M_AXI_DATA_W-1:0]   refill_word;
    reg [WORD_IDX_W-1:0]       beat_cnt;

    reg [C_WAYS-1:0]           valid_arr [0:NUM_SETS-1];
    reg [WAY_IDX_W-1:0]        rr_ptr    [0:NUM_SETS-1];

    // Dia chi cua yeu cau dang bay (so tag, refill, ghi tag)
    wire [TAG_W-1:0]      r_tag      = req_addr[C_M_AXI_ADDR_W-1 : C_M_AXI_ADDR_W-TAG_W];
    wire [INDEX_W-1:0]    r_index    = req_addr[OFFSET_W+INDEX_W-1 : OFFSET_W];
    wire [WORD_IDX_W-1:0] r_word_idx = req_addr[OFFSET_W-1 : $clog2(C_M_AXI_DATA_W/8)];
    // Dia chi cua yeu cau MOI (doc mang SRAM o tang A)
    wire [INDEX_W-1:0]    a_index    = cpu_addr[OFFSET_W+INDEX_W-1 : OFFSET_W];
    wire [WORD_IDX_W-1:0] a_word_idx = cpu_addr[OFFSET_W-1 : $clog2(C_M_AXI_DATA_W/8)];

    wire [WAY_IDX_W-1:0]  victim_way = rr_ptr[r_index];

    // ---- so tag tang B ----
    wire [(C_WAYS*C_M_AXI_DATA_W)-1:0] data_out_bus;
    wire [(C_WAYS*TAG_W)-1:0]          tag_out_bus;

    reg hit_flag;
    reg [C_M_AXI_DATA_W-1:0] read_word;
    integer i, w;
    always @(*) begin
        hit_flag  = 1'b0;
        read_word = {C_M_AXI_DATA_W{1'b0}};
        for (w = 0; w < C_WAYS; w = w + 1) begin
            if (valid_arr[r_index][w] && tag_out_bus[w*TAG_W +: TAG_W] == r_tag) begin
                hit_flag  = 1'b1;
                read_word = data_out_bus[w*C_M_AXI_DATA_W +: C_M_AXI_DATA_W];
            end
        end
    end

    // Tang B ket thuc trong IDLE: hit -> tra ngay; miss/uncached -> refill.
    wire b_hit  = (state == IDLE) && pend && !uncache_r && hit_flag;
    wire b_miss = (state == IDLE) && pend && (uncache_r || !hit_flag);

    // Nhan yeu cau moi: chi o IDLE va khi tang B khong chuyen sang refill.
    wire accept = (state == IDLE) && !b_miss && cpu_read_req;

    // ---- dieu khien mang ----
    // Doc SRAM KHONG cho b_miss (ket qua so tag - duong cham): neu sau do miss
    // thi lan doc nay bi bo, vo hai vi refill ghi lai mang o R_WAIT.
    wire array_read  = (state == IDLE) && cpu_read_req && !uncache_en_i;
    wire refill_beat = (state == R_WAIT) && !uncache_r && m_axi_rvalid && m_axi_rready;

    reg  [C_WAYS-1:0]       way_update;
    reg  [C_WAYS-1:0]       data_write_en;
    wire [DATA_ADDR_W-1:0]  data_addr = (state == IDLE) ? {a_index, a_word_idx}
                                                        : {r_index, beat_cnt};
    wire [INDEX_W-1:0]      tag_addr  = (state == IDLE) ? a_index : r_index;

    always @(*) begin
        data_write_en = {C_WAYS{1'b0}};
        if (refill_beat) data_write_en[victim_way] = 1'b1;
        way_update = {C_WAYS{1'b0}};
        // B3 - khong danh dau line hop le khi refill loi.
        if (state == DONE && !uncache_r && !bus_err_r) way_update[victim_way] = 1'b1;
    end

    cache_data_array #(
        .WAYS   (C_WAYS),
        .ADDR_W (DATA_ADDR_W)
    ) DATA_RAM (
        .clk        (clk),
        .addr       (data_addr),
        .read       (array_read),
        .write_en   (data_write_en),
        .write_data (m_axi_rdata),
        .read_data  (data_out_bus)
    );

    cache_tag_array #(
        .WAYS   (C_WAYS),
        .ADDR_W (INDEX_W),
        .TAG_W  (TAG_W)
    ) TAG_RAM (
        .clk       (clk),
        .addr      (tag_addr),
        .read      (array_read),
        .write_en  (way_update),
        .write_tag (r_tag),
        .read_tag  (tag_out_bus)
    );

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state       <= IDLE;
            pend        <= 1'b0;
            req_addr    <= 0;
            uncache_r   <= 1'b0;
            refill_word <= 0;
            beat_cnt    <= 0;
            bus_err_r   <= 1'b0;
            for (i = 0; i < NUM_SETS; i = i + 1) begin
                valid_arr[i] <= 0;
                rr_ptr[i]    <= 0;
            end
        end else begin
            state <= next_state;

            // Chot dia chi VA thuoc tinh cacheability trong CUNG mot nhip.
            if (accept) begin
                pend      <= 1'b1;
                req_addr  <= cpu_addr;
                uncache_r <= uncache_en_i;
                bus_err_r <= 1'b0;
            end else if (b_hit || state == DONE) begin
                pend      <= 1'b0;
            end

            if (state == R_WAIT && m_axi_rvalid && m_axi_rready && m_axi_rresp[1])
                bus_err_r <= 1'b1;

            if (state == AR_REQ) beat_cnt <= 0;

            if (state == R_WAIT && m_axi_rvalid && m_axi_rready) begin
                beat_cnt <= beat_cnt + 1'b1;
                if (uncache_r || beat_cnt == r_word_idx) refill_word <= m_axi_rdata;
            end

            if (state == DONE && !uncache_r) begin
                if (!bus_err_r)
                    valid_arr[r_index][victim_way] <= 1'b1;
                else
                    // 2026-12-02 (tb_icache T6): way nan nhan da bi ghi de du lieu
                    // trong R_WAIT -> tag cu cua no khong duoc hit nua.
                    valid_arr[r_index][victim_way] <= 1'b0;
                rr_ptr[r_index] <= rr_ptr[r_index] + 1'b1;
            end
        end
    end

    always @(*) begin
        next_state    = state;
        m_axi_arvalid = 1'b0;
        m_axi_rready  = 1'b0;
        m_axi_arlen   = uncache_r ? 8'd0 : BURST_LEN;
        m_axi_araddr  = uncache_r ? req_addr
                                  : {req_addr[C_M_AXI_ADDR_W-1:OFFSET_W], {OFFSET_W{1'b0}}};

        case (state)
            IDLE:   if (b_miss) next_state = AR_REQ;
            AR_REQ: begin
                m_axi_arvalid = 1'b1;
                if (m_axi_arready) next_state = R_WAIT;
            end
            R_WAIT: begin
                m_axi_rready = 1'b1;
                if (m_axi_rvalid && m_axi_rlast) next_state = DONE;
            end
            DONE:    next_state = IDLE;
            default: next_state = IDLE;
        endcase
    end

    // ---- phan hoi cho core ----
    always @(*) begin
        icache_hit    = b_hit || (state == DONE);
        cpu_read_data = (state == DONE) ? refill_word : read_word;
        icache_stall  = cpu_read_req && !accept;
    end

    // B3 - dong bien voi icache_hit cua phan hoi refill.
    assign icache_error = (state == DONE) && bus_err_r;
    assign icache_busy  = pend;

    wire _unused_ok = &{1'b0, m_axi_awready, m_axi_wready, m_axi_bid,
                        m_axi_bresp, m_axi_bvalid, m_axi_rid};

endmodule
