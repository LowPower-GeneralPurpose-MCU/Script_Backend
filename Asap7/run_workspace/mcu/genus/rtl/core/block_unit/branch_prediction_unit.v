module branch_prediction_unit (
    input clk, reset_n,
    input stall,
    input [31:0] pc_in, ex_mem_pc_in,
    input ex_mem_branch, ex_mem_branch_taken, ex_mem_predict_taken, ex_mem_btb_hit,
    // D1 (2026-12-03): JAL cung duoc cap phat BTB (dich = jal_target qua
    // ex_mem_branch_target).  Entry JAL doan "nhay" ngay khi hit, khong qua BHT.
    input ex_mem_jal,
    input [31:0] ex_mem_branch_target,
    output bpu_correct, predict_taken, btb_hit, actual_taken,
    output [31:0] predict_target
);
    assign actual_taken = ex_mem_branch && ex_mem_branch_taken;
    // bpu_correct chi xet nhanh dieu kien: JAL khong doan duoc thi van doi huong
    // o ID/EX (flush_jal) nhu truoc, xem riscv_pipeline.v `id_ex_jal_redir`.
    assign bpu_correct = !ex_mem_branch || (ex_mem_predict_taken == actual_taken);
    // D1: JAL = "nhanh luon nhay".  Ghi entry khi (nhanh nhay hoac JAL) ma chua
    // duoc doan nhay; xoa entry khi hit tren lenh khong phai nhanh / JAL.
    wire taken_ctl = (ex_mem_branch && actual_taken) || ex_mem_jal;
    wire [1:0] update_btb = stall ? 2'b00 :
                            (taken_ctl && (!ex_mem_btb_hit || !ex_mem_predict_taken)) ? 2'b01 :
                            ((ex_mem_btb_hit && !ex_mem_branch && !ex_mem_jal) ? 2'b10 : 2'b00);
    wire btb_jal;
    wire bht_taken;
    assign predict_taken = bht_taken || btb_jal;
    wire update_bht = ex_mem_branch && !stall;

    branch_target_buffer BTB (
        .clk(clk),
        .reset_n(reset_n),
        .pc_in(pc_in),
        .ex_mem_pc_in(ex_mem_pc_in),
        .update_btb(update_btb), 
        .actual_target(ex_mem_branch_target),
        .update_jal(ex_mem_jal),
        .predict_target(predict_target),
        .btb_hit(btb_hit),
        .btb_jal(btb_jal)
    );

    branch_history_table BHT (
        .clk(clk), 
        .reset_n(reset_n),
        .pc_in(pc_in),
        .ex_mem_pc_in(ex_mem_pc_in),
        .update_bht(update_bht),
        .btb_hit(btb_hit),
        .actual_taken(actual_taken),
        .predict_taken(bht_taken)
    );
endmodule

module branch_target_buffer (
    input clk, reset_n,
    input [31:0] pc_in, ex_mem_pc_in,
    input [1:0] update_btb,
    input [31:0] actual_target,
    input update_jal,              // D1: entry la JAL
    output [31:0] predict_target,
    output btb_hit,
    output btb_jal                 // D1: hit va entry la JAL
);
    // D3 (2026-12-03): 16 -> 64 entry.  CoreMark IM (-O2 -funroll-all-loops
    // -finline-functions, sau E2): 16 = 2.963, 32 = 3.000, 64 = 3.017 CM/MHz.
    // Gia: ~1 900 flop va mux doc 64:1 tren duong IF - CHUA qua Genus.  Neu
    // khong dat timing thi lui ve 32 (INDEX 5).
    parameter ENTRY = 64;
    parameter INDEX = 6;
    parameter TAG = 30 - INDEX;
    // 2026-12-03 (CoreMark rv32imc treo trong core_list_init): dich luu theo
    // HALFWORD (target[31:1]). Truoc day chi luu target[31:2] va tra ve
    // {.., 2'b00}, nen voi RVC mot nhanh nhay toi 0x..2 duoc doan toi 0x..0:
    // nua word thap bi chay nhu mot lenh that. bpu_correct chi so HUONG nhay,
    // khong so dich, nen duong sai nay khong bao gio bi flush.
    parameter TARGET_ADDR = 31;

    wire [29:0] update_address = ex_mem_pc_in[31:2];
    wire [29:0] fetch_address  = pc_in[31:2];
    // 2026-12-02 (tb_riscv_pipeline sec_rvc, vplan/branch_prediction_unit.csv):
    // tag them pc[1]. Truoc day BTB so theo WORD (pc[31:2]); voi RVC mot lenh
    // nen KHONG phai nhanh nam chung word voi mot nhanh da nhay (vd c.addi o
    // 0x..0, bne o 0x..2) cung bi doan "nhay", va vi bpu_correct coi moi lenh
    // khong-nhanh la doan dung nen duong sai KHONG bao gio bi flush: lenh bi
    // lay/chay lap, vong lap khong thoat. Tag gio khop dung PC cua lenh nhanh.
    wire [TAG:0] update_tag = {update_address[29:INDEX], ex_mem_pc_in[1]};
    wire [TAG:0] fetch_tag  = {fetch_address [29:INDEX], pc_in[1]};
    wire [INDEX-1:0] update_index = update_address[INDEX-1:0];
    wire [INDEX-1:0] fetch_index  = fetch_address [INDEX-1:0];
    
`ifdef FPGA
    (* ram_style = "distributed" *)
`endif
    reg [TAG:0] tags [0:ENTRY-1];       // {pc[31:2+INDEX], pc[1]}
`ifdef FPGA
    (* ram_style = "distributed" *)
`endif
    reg [TARGET_ADDR-1:0] targets [0:ENTRY-1];
    reg valids [0:ENTRY-1];
    reg jals   [0:ENTRY-1];         // D1 - khong can reset: chi doc khi valid

    assign btb_hit = valids[fetch_index] && (tags[fetch_index] == fetch_tag);
    assign btb_jal = btb_hit && jals[fetch_index];
    assign predict_target = btb_hit ? {targets[fetch_index], 1'b0} : (pc_in + 4);
    
    integer i;
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            for (i = 0; i < ENTRY; i = i + 1) begin
                valids[i] <= 1'b0;
            end
        end else begin
            if (update_btb == 2'b01) begin // New or update entry
                tags[update_index] <= update_tag;
                targets[update_index] <= actual_target[31:1];
                valids[update_index] <= 1'b1;
                jals[update_index] <= update_jal;
            end else if (update_btb == 2'b10) begin // Clear entry
                valids[update_index] <= 1'b0;
            end
        end
    end
endmodule

module branch_history_table (
    input clk, reset_n,
    input [31:0] pc_in, ex_mem_pc_in,
    input update_bht,
    input btb_hit,
    input actual_taken,
    output predict_taken
);
    parameter ENTRY = 64;
    parameter INDEX = 6;
    parameter PREDICT = 2;

    // D2 (2026-12-03): 16 -> 64 bo dem, index pc[7:2] thay pc[5:2] (hai nhanh
    // cach nhau 64 byte khong con dung chung bo dem).  CoreMark IM: flush_branch
    // 7 512 -> 6 617.  BTB giu 16 entry: 32 entry do duoc them +1,2 % nhung ton
    // ~940 flop va mux doc to gap doi tren duong toi han IF - cho Genus.
    wire [INDEX-1:0] index = ex_mem_pc_in[INDEX+1:2];
    wire [INDEX-1:0] rd_index = pc_in[INDEX+1:2];
    
    reg [PREDICT-1:0] predicts [0:ENTRY-1];

    assign predict_taken = !btb_hit ? 1'b0 : (predicts[rd_index][1]) ? 1'b1 : 1'b0;
    
    integer i;
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            for (i = 0; i < ENTRY; i = i + 1) begin
                predicts[i] <= 2'b10; // Reset to weakly taken
            end 
        end else if (update_bht) begin
            if (actual_taken) begin
                if (predicts[index] != 2'b11) begin
                    predicts[index] <= predicts[index] + 1;
                end
            end else if (!actual_taken) begin
                if (predicts[index] != 2'b00) begin
                    predicts[index] <= predicts[index] - 1;
                end
            end
        end
    end

endmodule
