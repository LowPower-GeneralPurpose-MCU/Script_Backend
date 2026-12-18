# chip_v2 — full chip `chip_top` = pad ring `asap7_iolib` + core `top_soc` (mcu_v2)

Spec: `docs/superpowers/specs/2026-12-17-asap7-iolib-chip-top-design.md` §6.
Plan: `docs/superpowers/plans/2026-12-18-asap7-chip-top-part2.md`.

| File | Việc |
|---|---|
| `io_assign.csv` | Nguồn **duy nhất**: mỗi pad một dòng (`side,order,pad_type,signal,inst,y,a,oe`). Sửa bảng này, không sửa `chip_top.v` / `chip_top.io` |
| `gen_chip_top.py` | Đọc bảng + port của `top_soc` (parse `mcu_v2/genus/rtl/top_soc.v`), kiểm quy tắc, sinh `chip_top.v` và `chip_top.io` |
| `chip_top.v` | Netlist: 66 pad + 4 corner + `top_soc u_core` + TIELO cho `sdram_dq_i` (SDRAM không ra pad) |
| `chip_top.io` | File IO bản 3 của Innovus: offset theo lưới 4.32 µm, hướng S R0 / E R90 / N R180 / W R270 |
| `tests/` | `python -I -m pytest -q Asap7/run_workspace/chip_v2/tests` |
| `innovus/` | Flow Innovus batch (bản nhanh, physical-only) → `outputs/chip_top.gds`; xem `innovus/README.md` |
| `virtuoso/strmin_chip_top.sh` | Nạp `chip_top.gds` vào Virtuoso để xem |
| `calibre/` | `make drc` / `make lvs` dùng chung script mcu_v2 (CAL_ROOT); netlist LVS `chip_top_lvs.v` |
| `tempus/` | Chỉ là khung: cần model timing của `top_soc` |

Sinh lại sau khi sửa bảng (hoặc sau khi port `top_soc` đổi):

    python -I Asap7/run_workspace/chip_v2/gen_chip_top.py
    python -I -m pytest -q Asap7/run_workspace/chip_v2/tests

Netlist Genus non-ANSI cũng đọc được: `--top-soc mcu_v2/genus/outputs/top_soc_syn.v`.

Bố trí hiện tại (die 1270.08 µm): S 17 pad (VDD, 2 VDDIO, clock/reset/JTAG, PA0–2),
E 16 (PA3–14), N 17 (PA15–25), W 16 (flash, PA26–31). Cạnh 16 pad có 14 filler
(`addIoFiller`), cạnh 17 pad không có khe. Core `top_soc` chỉ có pin ở cạnh trên/dưới
(`mcu_v2/innovus/tcl/manual/soc_pins.tcl`), nên dây PA phải vòng tới cả hai cạnh core.
