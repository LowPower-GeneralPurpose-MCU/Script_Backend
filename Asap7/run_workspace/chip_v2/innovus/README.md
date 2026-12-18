# chip_v2 / innovus — KHUNG, chưa chạy

Điều kiện bắt đầu: core mcu_v2 đã sạch Calibre DRC/LVS và đã xuất được abstract
`top_soc.lef` + `top_soc.gds` (+ netlist PG `top_soc_pnr_pg.v`) — spec §7 bước 5.

Luồng (spec §6), dự kiến ở `tcl/chip_top.tcl`:

1. Đọc LEF tech 1x, std cell, SRAM (OpenFinRAM), `top_soc.lef`, `Asap7/asap7/iolib/asap7_iolib.lef`;
   MMMC dùng `asap7_iolib_{TT,SS,FF}.lib` (ước lượng) cùng `.lib` của core.
2. `init_verilog ../chip_top.v`, `init_top_cell chip_top`, `init_io_file ../chip_top.io`.
3. `floorPlan -d 1270.08 1270.08 ...`; đặt `u_core` cố định ở giữa (`placeInstance u_core x y R0 -fixed`).
4. `addIoFiller -cell {IO_FILL4 IO_FILL2 IO_FILL1} -prefix IOFILL` (khe luôn là bội 4.32 µm).
5. `globalNetConnect` VDD/VDDIO/VSS cho mọi cell IO (netlist đã nối tường minh, thêm để chắc).
   Ring của pad tự nối khi đặt sát nhau. Core ring quanh `top_soc` nối chân trong của
   `IO_VDD`/`IO_VSS` (`sroute -padPin`) và chân PG M8/M9 của `top_soc`. VDDIO chỉ ở pad ring.
   Cần kiểm `sroute -padPin` có nối vào phần bond pad của PORT nguồn không (plan 1c, khác plan mục 4).
6. Route ~46 dây tín hiệu pad ↔ `top_soc`, tầng top chỉ có TIELO `u_tie_sdram_dq`.
7. `streamOut -merge` GDS std cell, SRAM, `top_soc`, `asap7_iolib.gds`; xuất `chip_top_pnr_pg.v`, DEF.
