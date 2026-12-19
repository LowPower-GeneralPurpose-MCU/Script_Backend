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

## Run 2026-12-19 03:07 — lỗi tìm thấy và đã sửa (cần chạy lại để xác nhận)

| Report | Lỗi | Nguyên nhân | Sửa |
|---|---|---|---|
| drc.rpt | 98872 OFFGRID + 1022 WIDTH (net `_FILLS_RESERVED`), chạm trần 100000 | `addMetalFill` mặc định vẽ hình 2×10 µm lệch track trên lớp ASAP7 `RIGHTWAYONGRIDONLY`/`WIDTHTABLE`, cả trong hàng pad | Fill mặc định TẮT (`CHIP_METAL_FILL=1` để bật), `verify_drc` chạy TRƯỚC fill; bật fill thì DRC sau fill ra `drc_fill.rpt` |
| drc.rpt | 8 SHORT VDD/VSS × Blockage `u_core` (M8/M9) | `top_soc.lef` xuất bằng `write_lef_abstract -noCutObs` = một OBS phủ kín lớp, đè lên chân PG | mcu_v2 KHỐI 16 đổi sang `-cutObsMinSpacing` → **phải xuất lại `top_soc.lef`** |
| drc.rpt | 4 MINSTEP M8/M9 ở góc block ring | Vùng stripe trên/dưới/trái/phải `top_soc` lấy theo mép ngoài block ring → cặp stripe đầu đè một phần lên cạnh ring | Vùng đó lấy trong mép trong block ring (`IX0..IX1`, `IY0..IY1`) |
| conn_pg.rpt | VDD/VSS "special routes with opens": core ring không nối pad | `sroute padPin` tạo **0 dây** (IMPSR-1256: pad không có PORT `CLASS CORE`) mà summary vẫn ghi OK | `asap7_iolib.lef`: chân M8 VDD của `IO_VDD`, VSS của `IO_VSS` thành `PORT CLASS CORE` (`write_lef.CORE_PORT`); script đếm dây, 0 dây = LỖI |
| conn_pg.rpt | 238 dây treo M8/M9 ở 121.46 / 1148.62 | Stripe kéo tới mép pad, vượt core ring | Stripe dừng ở mép ngoài core ring (đọc từ DB) |
| conn_pg.rpt | 25464 IMPVFC-92 + 60 IMPVFC-96: 25491 well tap + TIELO không có nguồn | Row phủ cả chip, `sroute corePin` bị tắt (quá chậm với ~3600 row) | (sau run 11:54, theo frame mẫu) Row phủ toàn vùng trong frame trừ keepout `top_soc`, đổ decap `DECAPx*` + filler sau route; nguồn row như mcu_v2 KHỐI 10: followpin M1 không via + stripe M5 hẹp (0.024/0.12, pitch 25.92) chồng via `*_PG` M1→M8 (`CHIP_RAILS=0` để tắt) |
| drc.rpt | 94 Geometric "Rect Only" M5 trên `pad_in/out/oe` cạnh E/W | Chân A/OE/Y của pad là M5 dọc; xoay R90/R270 thành M5 nằm ngang, M5 ASAP7 `RECTONLY` → mọi dây nối vào tạo hình chữ L | **CHƯA SỬA** — cần đổi chân pad trong iolib (xem dưới) |

Còn lại vô hại: IMPVFC-97 (cổng `VDD/VDDIO/VSS` của `chip_top` không có hình pin — pin là bond pad), IMPFP-3961 (IOSite/CornerSite).

## Chỗ chưa chắc (xem log khi chạy lần đầu)

- Chân tín hiệu pad cạnh E/W: M5 nằm ngang vi phạm `RECTONLY` (94 lỗi run 2026-12-19).
  Đã thử (2026-12-19) cột chân M5 rộng đều 0.120 µm: drc_lite báo `V4.M5.AUX.2`
  (via phải rộng đúng bằng dây) → via của router lên chân rộng cũng sai, bỏ hướng này.
  Gốc: ASAP7 kim loại một chiều (M4/M6 ngang, M5/M7 dọc, cấm góc, via = bề rộng dây);
  pad xoay R90/R270 ở cạnh E/W thì MỌI lớp bên trong pad đổi chiều, nên không có chân
  nào nối hợp lệ được. Sửa thật: sinh biến thể pad E/W vẽ sẵn theo hướng chip (đặt
  R0/MY, không xoay), hoặc chấp nhận waiver cho chip học tập. Nên chạy Calibre DRC
  `chip_top` để xem cả lỗi bên trong pad E/W trước khi quyết.

- `sroute -connect padPin`: chân VDD/VSS của pad nguồn là một PORT gồm ring M8 + bond pad
  M9/Pad (plan 1c, khác plan mục 4); dây từ ring VSS phải băng qua ring VDD của pad.
- Chân `inout VDD/VDDIO/VSS` trong `chip_top.v` nối tường minh vào chân PG của cell IO.
- Pin của `top_soc` chỉ ở cạnh trên/dưới: dây PA phải vòng tới cả hai cạnh core.
- Timing chưa có: cần model `.lib` của `top_soc` (vd. `do_extract_model` ở mcu_v2) để
  chạy Tempus.
