# trng — Genus + Innovus cho riêng khối TRNG (ASAP7)

Top là **`trng_128b`**: RO 11 tầng (1 NAND2x1 + 10 INVx1) + Ring Generator G128 128 bit. **Không có APB, không có PUF.**
Cổng: `clock`, `reset` (mức cao), `enable` → `valid`, `rand_out[127:0]`.
Script tham khảo `mcu/` (Genus, init Innovus, CTS/route, streamOut) và `Risc_V/` (lưới nguồn khối 1x không SRAM).

## Cấu trúc
| Đường dẫn | Nội dung |
|---|---|
| `flow/project_config.tcl` | Source `mcu/genus/rtl/flow/project_config.tcl` (PDK, LEF, QRC, derate dùng chung), rồi đặt `TOP = trng_128b`, bỏ SRAM, đặt số cell RO = 11 |
| `genus/rtl/trng_128b.v` | RTL TRNG (bản gốc ở `D:/GITHUB_PROJECT/TRNG/rtl`). `ro_puf.v` và `apb_trng_puf.v` vẫn nằm đây nhưng **không** được tổng hợp |
| `genus/tcl/genus.tcl` | MMMC SS/TT/FF, RVT+LVT, PLE; `.preserve` 11 cell RO; xuất `outputs/ro_cells.txt` cho Innovus |
| `genus/tcl/constraint.sdc` | 1 clock `CLK_SYS` trên cổng `clock`, 4 ns (250 MHz như MCU); RO không có clock |
| `innovus/tcl/innovus.tcl` | Chạy một mạch: init → floorplan → PG → **đặt cố định RO** → place → CTS → route → filler → verify → GDS/LEF |

## Chạy (trên máy Linux có Cadence)
```
cd run_workspace/trng/genus   && genus -files tcl/genus.tcl -log logs/genus
cd run_workspace/trng/innovus && innovus -no_gui -files tcl/innovus.tcl -log logs/innovus
```
Checkpoint của từng bước nằm trong `innovus/saved/`: `_floorplan`, `_placed`, `_cts`, `_routed`, `_final`.

## Điểm riêng cho RO
- **Genus:** RO được instantiate thẳng bằng `NAND2x1/INVx1_ASAP7_75t_R` (`define ASAP7`). Mỗi cell được đặt `.preserve`, giữ hierarchy của `RingOscillator`/`RingGenerator`, cắt vòng ở NAND B→Y và đặt false path qua mọi tap. Flow sẽ dừng nếu sau `syn_opt` thiếu bất kỳ cell RO nào, hoặc nếu có flop `stateReg` của Ring Generator bị xoá.
- **Innovus:** 11 cell RO được đặt `dontTouch` và `FIXED` liền nhau trên một row trước placement, kèm placement blockage mềm quanh vòng. Cuối flow, script kiểm lại rằng cả 11 cell vẫn đúng loại và vẫn FIXED.

## Đã kiểm (2026-12-02, trên Windows, chưa có Cadence)
| Kiểm tra | Kết quả |
|---|---|
| Cú pháp Tcl (`info complete`) cho 8 file script | OK |
| Mô phỏng nhánh `ASAP7` của `trng_128b` (stub cell 10 ps/tầng) | TRNG khác 0, cùng giá trị với mô phỏng FPGA (cùng đại số G128) → **PASS** |

**Chưa chạy Genus/Innovus thật.** Những chỗ cần xem kỹ ở lần chạy đầu:
1. Lưới nguồn M5→M1 (`addStripe` + `sroute`) lấy theo Risc_V. Run 1x của mcu từng gặp vấn đề via M1–M6 (memory `asap7-pg-stack-via-min-area`).
2. Core→die = 2.5 row; từ lõi ra: `RING_OFFSET` | VDD | spacing | VSS, mỗi phần 0.5 row (0.134/0.136 µm cho chẵn lưới mfg), còn khe 0.5 row tới die. 132 pin chia đều 4 cạnh (33/cạnh, trái/phải M4, trên/dưới M5), dài đúng bằng khe nên chạm mép ngoài ring VSS. Script dừng nếu margin ngoài 2–2.5 row hoặc ring VSS lệch vị trí.
3. Đọc `verify_rpt/welltap_final.rpt`: well tap được thêm sau khi RO đã FIXED.
