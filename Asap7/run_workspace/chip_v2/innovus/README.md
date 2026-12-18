# chip_v2 / innovus — flow `chip_top` (bản nhanh 2026-12-18, CHƯA CHẠY)

Mục tiêu bản này: ra `outputs/chip_top.gds` full chip mở được trong Virtuoso.
Physical-only (không MMMC, không timing); DRC / connectivity chỉ **báo cáo**,
không chặn flow. Sửa đúng sai sau.

## Điều kiện

- mcu_v2 đã chạy KHỐI 16 (`mcu_v2/innovus/tcl/innovus.tcl`): có
  `mcu_v2/innovus/outputs/top_soc.lef` (write_lef_abstract), `top_soc.gds`, và nên có
  `top_soc_pnr_pg.v` (để ghép netlist LVS). Dùng file khác: `export CHIP_CORE_LEF=...`,
  `CHIP_CORE_GDS=...`, `CHIP_CORE_NETLIST=...`.
- `../chip_top.v`, `../chip_top.io` mới nhất (`python -I Asap7/run_workspace/chip_v2/gen_chip_top.py`).
- Cùng môi trường thư viện với mcu_v2 (script source `mcu_v2/innovus/tcl/project_config.tcl`).

## Chạy (một session Innovus = một lần chạy)

    cd Asap7/run_workspace/chip_v2/innovus
    innovus -no_gui -files tcl/chip_top.tcl -log logs/chip_top.log

Xem kết quả: `reports/chip_top_summary.rpt` (mỗi bước một dòng: số pad fixed, số IO
filler, vị trí `u_core`, lệnh sroute nào chạy được, số special wire, số lỗi DRC).

## Các bước của `tcl/chip_top.tcl`

1. Kiểm đầu vào; LEF = tech 1x + std cell + `asap7_iolib.lef` + `top_soc.lef`.
2. `init_design` (pwr `VDD VDDIO`, gnd `VSS`), `globalNetConnect` 3 net.
3. `floorPlan -d 1270.08 1270.08` (lề 120.96), `loadIoFile ../chip_top.io` → 66 pad + 4 corner fixed.
4. `u_core` fixed ở giữa, gốc bám lưới 8.64 µm.
5. `addIoFiller -cell {IO_FILL4 IO_FILL2 IO_FILL1}` (đợi 28).
6. Block ring VDD/VSS quanh `u_core` (M8 ngang / M9 dọc, rộng 1.8, cách 1.8, offset 4.32);
   dải 4 hàng std cell ngay trên mép trên core (trong ring) cho TIELO `u_tie_sdram_dq`
   + well tap + filler.
7. `sroute` blockPin (PG của top_soc), padPin (IO_VDD/IO_VSS → ring), corePin (rail dải
   TIELO). Mỗi lệnh thử vài bộ tham số; bộ nào chạy được ghi vào summary.
8. `routeDesign` M2–M7, không timing-driven.
9. `verify_drc`, `verifyConnectivity` (signal và VDD/VDDIO/VSS) → `reports/`.
10. Xuất `outputs/chip_top_pnr.v`, `_pnr_pg.v`, `chip_top_lvs.v` (= `top_soc_pnr_pg.v` +
    `chip_top_pnr_pg.v`, cho Calibre), `chip_top_pnr.def`, `chip_top.gds`
    (merge `top_soc.gds` + `asap7_iolib.gds` + GDS std cell, 20000 dbu/µm);
    `saved/chip_top_final.enc`.

Mở trong Virtuoso: `../virtuoso/strmin_chip_top.sh`.

## Chỗ chưa chắc (xem log khi chạy lần đầu)

- `sroute -connect padPin`: chân VDD/VSS của pad nguồn là một PORT gồm ring M8 + bond pad
  M9/Pad (plan 1c, khác plan mục 4); dây từ ring VSS phải băng qua ring VDD của pad.
- Chân `inout VDD/VDDIO/VSS` trong `chip_top.v` nối tường minh vào chân PG của cell IO.
- Pin của `top_soc` chỉ ở cạnh trên/dưới: dây PA phải vòng tới cả hai cạnh core.
- Timing chưa có: cần model `.lib` của `top_soc` (vd. `do_extract_model` ở mcu_v2) để
  chạy Tempus.
