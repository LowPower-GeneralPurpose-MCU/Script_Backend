# mcu_v2: MCU `top_soc` với SRAM thật sinh bằng OpenFinRAM

`mcu_v2` là bản sao **chỉ gồm script/config/RTL** của `run_workspace/mcu`
(Genus và Innovus; không có Tempus/Voltus/Calibre/ECO). Khác biệt duy nhất là
84 macro SRAM:

| | `mcu` (cũ) | `mcu_v2` |
|---|---|---|
| Data, 80 macro (RAM 64, I$/D$ 8, TCM 8) | `srambank_256x4x32_6t122`, 1024×32, 30.348×43.2 µm | `sram_x256x32x1` (OpenFinRAM `--num-wls 128 --num-data-bits 32`), 1024×32, 30.888×50.328 µm |
| Tag, 4 macro | `srambank_128x4x20_6t122`, 512×20, 16.0×30.24 µm | `sram_x128x20x1` (`--num-wls 64 --num-data-bits 20`), 512×20, kích thước đọc từ LEF |
| GDS SRAM trong GDS chip | hộp đen (`innovus/sram_gds/`, chỉ boundary + chân) | **layout thật**: mảng bitcell 6T-122 của ASAP7 + `ctrl_decode` đã P&R |
| Chân | `clk ADDRESS wd dataout banksel read write (sdel)` | `clk ce_n we_n oe_n sdel[3:0] A D Q`, PG `vdd vss` |
| Liberty | asap7_sram_0p0, TT | **ước lượng** (OpenFinRAM `--skip-characterization`, clk→Q 0.218 ns hằng số) |

## Ánh xạ chân (RTL)

Đã sửa trực tiếp `genus/rtl/memory/asap7_sram_1rw.v` (macro data) và
`genus/rtl/memory/cache_sram_array.v` (macro tag); tên instance `u_sram` giữ
nguyên nên nhóm SRAM trong floorplan không đổi.

```
ce_n = ~((read | write) & bank_hit)     // banksel cũ
we_n = ~write                            // ghi ưu tiên đọc, giống srambank
oe_n = ~(read & ~write & bank_hit)
sdel = 4'b1111                           // tap trễ dài nhất = nhiều margin đọc nhất
A = row_addr, D = wd, Q -> dataout
```

Macro OpenFinRAM chỉ đưa `Q` ra trong chu kỳ ngay sau lệnh đọc (`oe_out = read_q`),
còn `srambank` **giữ** `dataout` tới lần đọc sau và cache/TCM có dựa vào điều đó.
Wrapper thêm `rd_q` + `q_hold` (1 + 32 hoặc 20 flop/macro, ~2.7 k flop toàn chip):
`rdata = rd_q ? Q : q_hold`, nên không thêm chu kỳ trễ nào.

Kiểm chứng: `macros/sim/tb_ofr_wrapper.v` so wrapper mới (model `macros/sim/sram_x*.v`,
cho `Q = X` ở chu kỳ không đọc) với RTL cũ + model `srambank` từng chu kỳ, kích thích
ngẫu nhiên, RAM 2 bank + tag: **PASS, 39 985 lần so sánh, 0 sai** (Vivado xsim 2025.1, 2026-12-03).

## Các bước chạy trên Linux

Tất cả đường dẫn tính từ `Script_Backend/`. Source môi trường Cadence + Calibre như thường lệ.

### 1. Sinh 2 macro bằng OpenFinRAM

```bash
git pull
cd Asap7/Script/sram_gen
bash run_openfinram.sh 128 32      # sram_x256x32x1 (đã có từ run 2026-12-03 19:15, chạy lại để có LVS)
bash run_openfinram.sh 64 20       # sram_x128x20x1 (CHƯA chạy lần nào)
```

`run_openfinram.sh` giờ tự sửa đường dẫn CDL hard-code
`/home/s1111534/...` trong OpenFinRAM (lý do `v2lvs failed` ở run 19:15) rồi build lại,
và gom log vào `debug/<ts>/` (thêm `errors.txt` = mọi dòng ERROR của log đầy đủ, `lvs/`).

### 2. Đưa macro vào mcu_v2

```bash
bash export_macros.sh              # chép LEF/LIB/GDS vào run_workspace/mcu_v2/macros/, push LEF/LIB/report
```

Mỗi macro có `macros/<m>.report.txt`: chân theo layer, x-range M5, OBS, cell trong GDS
(có `sram_cell_6t_122`, `ctrl_decode` hay không) và số bitcell. GDS (~1.5 MB/macro)
**không** push mặc định (`PUSH_GDS=1` để push).

### 3. Genus

```bash
cd ../../run_workspace/mcu_v2/genus
genus -files tcl/genus.tcl
```

Kiểm tra: `outputs/top_soc_syn.v` có 80 × `sram_x256x32x1` + 4 × `sram_x128x20x1`
(flow tự kiểm), `reports/qor_syn.rpt`.

### 4. Innovus tới GDS

```bash
cd ../innovus
tclsh preflight.tcl
innovus -files tcl/innovus.tcl
```

`innovus.tcl` chạy KHỐI 0 → 16. Floorplan SRAM được KHỐI 3 tự xếp (không có
`tcl/manual/soc_sram_place.tcl` cho macro mới). KHỐI 16 merge GDS thật của
OpenFinRAM (`macros/*.gds`) thay cho GDS hộp đen, `-units 20000`.

Sau khi chạy, push về (từ `Script_Backend/`):

```bash
git add -f Asap7/run_workspace/mcu_v2/genus/reports Asap7/run_workspace/mcu_v2/innovus/reports \
           Asap7/run_workspace/mcu_v2/innovus/verify_rpt Asap7/run_workspace/mcu_v2/innovus/logs
git commit -m "mcu_v2 run" && git push
```

## LEF abstract chi tiết (2026-12-03)

LEF gốc của OpenFinRAM phủ OBS kín M1–M5 và chân nguồn chỉ là 2 sợi M3 18 nm ở
mép trái, nên chân D/Q (M3 giữa thân) không route được và không đặt được cặp M5
nguồn trên thân. `innovus/scripts/ofr_lef_abstract.py` sinh `<m>.abs.lef` từ GDS:
OBS M3/M4/M5/V3/V4 theo hình thật, mỗi rail M4 của OpenFinRAM (32+32 / 20+20)
thành port của `vdd`/`vss`. Flow đọc `Asap7/Script/sram_gen/macros/<m>/<m>.abs.lef`
trước, `<m>.lef` gốc chỉ là dự phòng. `SOC_BODY_TAP_X` = `auto`: tự chọn khe M5
trống (data 6 kênh, tag 2 kênh).

## Chỗ có thể dừng và cách sửa

| Dừng ở | Nguyên nhân có thể | Sửa |
|---|---|---|
| preflight: `does not advertise Y symmetry` | LEF thiếu SYMMETRY | `export_macros.sh` dùng `prep_ofr_lef.py` thêm sẵn; chạy lại bước 2 |
| KHỐI 5: `SOC_BODY_TAP_X(...) cham cot M5` | M5 của `ctrl_decode` OpenFinRAM chiếm khác cột giữa của srambank | sửa `SOC_BODY_TAP_X` trong `innovus/tcl/manual/soc_fp_config.tcl` theo "x-range M5" trong `macros/<m>.report.txt` |
| KHỐI 16: `toa do lech manufacturing grid` | LEF chưa qua `prep_ofr_lef.py` | chạy lại bước 2 |
| init_design: chân `vdd/vss` không nối | — | đã thêm `globalNetConnect ... -pin vdd/vss` trong `init_common.tcl` và `soc_fp_procs.tcl` |

## Giới hạn (chưa phải signoff)

- Liberty của macro là ước lượng TT; timing qua SRAM chỉ để định hướng.
- LVS/DRC của chính macro OpenFinRAM chưa sạch (run 19:15: `LVS failed`); LVS chip
  với SRAM thật cần deck nhận bitcell 6T của ASAP7 — chưa làm.
- Diện tích SRAM tăng ~18 % (30.888×50.328 so với 30.348×43.2) nên lõi lớn hơn bản `mcu`.
