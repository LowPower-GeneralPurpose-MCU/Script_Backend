# mcu_v2: MCU `top_soc` với SRAM thật sinh bằng OpenFinRAM

`mcu_v2` là bản sao **chỉ gồm script/config/RTL** của `run_workspace/mcu`
(Genus, Innovus, Quantus/Tempus/Voltus, Netsim, Conformal LEC, Calibre; không có ECO). Khác biệt duy nhất là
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

### 5. Quantus → Tempus → Voltus (thêm 2026-12-04)

Script chép từ `mcu/{quantus,tempus,voltus}`, dùng chung `genus/rtl/flow/project_config.tcl`
của mcu_v2 (tên macro OpenFinRAM, lib cell UPF đã nằm trong `ALL_TIMING_LIBS`).

```bash
cd Asap7/run_workspace/mcu_v2/quantus && make all     # SPEF rc_ss/typ/ff từ saved/top_soc_final.enc.dat
cd ../tempus  && make all                              # -> reports/tempus_summary.rpt (PASS/FAIL)
cd ../voltus  && make all                              # -> reports/voltus_summary.rpt (DONE/FAIL)
```

Muốn check nhanh, bỏ Quantus: `make all TEMPUS_SPEF=pnr` / `make all VOLTUS_SPEF=pnr`
(SPEF tQuantus của KHỐI 16). Push về: `git add -f Asap7/run_workspace/mcu_v2/{quantus,tempus,voltus}/reports`.

Giới hạn riêng mcu_v2 (đều được ghi WARNING trong file tóm tắt):
- `.lib` OpenFinRAM: `cell_leakage_power 0`, không có `internal_power` → Voltus tính 84 macro **0 W**,
  tổng công suất và sụt áp lạc quan. Timing qua SRAM chỉ định hướng (clk→Q hằng số).
- Tempus/Voltus không đọc UPF; rail chỉ VDD/VSS, net `VDD_ACC` không phân tích sụt áp.

### 6. Netsim → Conformal LEC → Calibre DRC/LVS (thêm 2026-12-07)

Chép từ `mcu/{netsim,conformal,calibre}`. Cả ba đọc `innovus/tcl/project_config.tcl`
(→ `genus/rtl/flow/project_config.tcl`) của mcu_v2, nên tên macro, LEF/LIB
(`mcu_ofr_file`) và cell UPF giống Genus/Innovus. Đầu vào là output KHỐI 16:
`innovus/outputs/top_soc_pnr{,_pg}.v`, `top_soc_pnr_{ss,ff}.sdf`, `top_soc.gds`,
`top_soc_pnr.def`; netlist Genus `genus/outputs/top_soc_syn.v`.

**Trước khi chạy, phải `git pull` trên Linux.** Kiểm bằng `ls Asap7/run_workspace/mcu_v2/netsim/tb/models`
(phải thấy `sram_x256x32x1.v sram_x128x20x1.v asap7_lp_cells.v`).

```bash
cd ~/Desktop/Script_Backend && git pull
cd Asap7/run_workspace/mcu_v2/netsim
make rtl            # tb trên RTL (nhanh, chạy trước)
make syn            # netlist Genus, unit delay
make func           # netlist PnR + SDF SS, không kiểm timing
make -k sdf_max sdf_min   # SDF SS/FF + kiểm setup/hold (tuỳ chọn)
cd ../conformal
make all            # LEC netlist Genus vs netlist PnR   -> reports/lec_verdict.txt
make rtl            # LEC RTL vs netlist Genus (dofile Genus) -> reports/lec_rtl_verdict.txt
cd ../calibre
make drc            # -> reports/drc_summary.rpt
make lvs            # -> reports/lvs_summary.rpt
```

Push về (từ `Script_Backend/`):

```bash
git add -f Asap7/run_workspace/mcu_v2/{netsim,conformal,calibre}/{reports,logs}
git commit -m "mcu_v2 netsim/lec/calibre run" && git push
```

Dòng đầu mỗi file tóm tắt là PASS/FAIL. Khác `mcu`:

| Flow | Riêng mcu_v2 |
|---|---|
| Netsim | `tb/models/sram_x*.v`: model hành vi macro OpenFinRAM (giống `macros/sim/`, `Q = X` ngoài chu kỳ đọc) + `specify clk→Q` cho SDF. `tb/models/asap7_lp_cells.v`: ISOLO/ISOHI/HDRSW (thư viện Verilog ASAP7 không có); switch luôn đóng, không mô phỏng tắt PD_ACC |
| Conformal | SRAM là hộp đen (`add_notranslate_modules`), như mcu. Isolation có `function` nên được so; chuỗi HDRSWx1 tương đương BUFx2 giữ chỗ của golden. Hier báo khác ở `pd_power_switch` → `make all LEC_MODE=flat`. `make rtl` thay cho thư mục `mcu/lec_rtl` chạy tay |
| Calibre DRC | Mặc định `EXCLUDE CELL` 2 macro SRAM: DRC của chính macro OpenFinRAM chưa sạch. `DRC_EXCLUDE_CELLS=NONE` để xem |
| Calibre LVS | `LVS BOX` 2 macro SRAM (LVS macro đang lỗi, đã biết): chỉ so chân. Nhãn TEXT trong GDS macro (`A[i] D[i] Q[i] clk ce_n we_n oe_n sdel[i] vdd vss`) trùng tên chân LEF. `LVS POWER NAME` thêm `VDD_ACC`. 3 cell UPF không có GDS/CDL → bị bỏ ở cả hai phía như filler: LVS **không** kiểm switch và isolation |

GDS macro trong `Asap7/Script/sram_gen/macros/sram_x128x20x1/` là bản cũ (dựng từ netlist còn
chập wordline). LVS BOX và EXCLUDE CELL không nhìn vào bên trong macro, nên chip DRC/LVS không đổi.
Muốn GDS chip chứa macro mới: chép `~/Desktop/OpenFinRAM/build/results/sram_x128x20x1_20261204_232737/`
bằng `export_macros.sh` vào `mcu_v2/macros/`, rồi chạy lại KHỐI 16.

## LEF abstract chi tiết (2026-12-03)

LEF gốc của OpenFinRAM phủ OBS kín M1–M5 và chân nguồn chỉ là 2 sợi M3 18 nm ở
mép trái, nên chân D/Q (M3 giữa thân) không route được và không đặt được cặp M5
nguồn trên thân. `innovus/scripts/ofr_lef_abstract.py` sinh `<m>.abs.lef` từ GDS:
OBS M3/M4/M5/V3/V4 theo hình thật, mỗi rail M4 của OpenFinRAM (32+32 / 20+20)
thành port của `vdd`/`vss`. Flow đọc `Asap7/Script/sram_gen/macros/<m>/<m>.abs.lef`
trước, `<m>.lef` gốc chỉ là dự phòng. `SOC_BODY_TAP_X` = `auto`: tự chọn khe M5
trống (data 6 kênh, tag 2 kênh).

## Miền nguồn PD_ACC – giai đoạn 2 (UPF, 2026-12-03)

ASCON/TRNG/PUF + CORDIC (`u_pd_acc`) là miền tắt được, nguồn `VDD_ACC` lấy từ
`VDD` qua chuỗi header switch. Bật/tắt mặc định bằng `MCU_POWER_INTENT`
(`genus/rtl/flow/project_config.tcl`, mặc định 1; `export MCU_POWER_INTENT=0`
về flow một miền cũ — phải chạy lại từ Genus khi đổi).

| Phần | File |
|---|---|
| Power intent (UPF 2.0) | `upf/top_soc.upf`: PD_TOP / PD_ACC, `SW_ACC` (en `acc_pwr_en`, ack `acc_pwr_ack`), isolation `ISO_ACC_LO` (clamp 0) / `ISO_ACC_HI` (pready, pslverr clamp 1), enable `acc_iso_en`, `-location parent` |
| Cell tự làm | `upf/cells/` – `HDRSWx1`, `ISOLOx1`, `ISOHIx1` (`_ASAP7_75t_R`), Liberty TT/SS/FF + LEF 1x, **mô hình viết tay**, xem `upf/cells/README.md` |
| RTL | `define MCU_UPF` (chỉ Genus): `pd_iso_cell` thành dây nối (isolation do UPF chèn), `pd_power_switch` giữ BUFx2 `u_sw_acc/u_ack_ph` làm driver tạm cho `acc_pwr_ack`. Mô phỏng / Vivado không đổi |
| Genus | giữ hierarchy `pd_acc`, `pmu_pd_ctrl`, `pd_power_switch`; `read_power_intent` + `apply_power_intent` sau elaborate, `commit_power_intent` sau `syn_generic`; dừng nếu netlist không có đúng 71 isolation / BUFx2 giữ chỗ / ba net điều khiển; `check_power_structure` (cần license Conformal LP) → `reports/power_structure_syn.rpt`; `outputs/top_soc_syn*.upf` |
| Innovus | KHỐI 0 đọc + commit UPF, bind thư viện từng miền; **KHỐI 8B** (mới, sau KHỐI 8): fence góc trên-phải vùng logic, xoá BUFx2 giữ chỗ, `addPowerSwitch -column` + `rechainPowerSwitch` thành MỘT chuỗi `acc_pwr_en → … → acc_pwr_ack` (≤ 96 switch để chuỗi ack lọt 1 chu kỳ), stripe M3 VDD trên mỗi cột switch; KHỐI 10 rail M1 `VDD_ACC` + stripe M5 `VDD_ACC/VSS` trong fence; `soc_pd_acc_verify` chặn ở KHỐI 8B/10/16; KHỐI 16 ghi `outputs/top_soc_pnr.upf` |

Thứ tự chạy Innovus: KHỐI 0 → 8, **8B**, 9 → 16 (checkpoint mới `saved/top_soc_pd_acc.enc`).
Chưa chạy trên Genus/Innovus thật: các lệnh low-power viết theo tài liệu 23.14
(`D:/Subject/DocCadence`), cú pháp Tcl đã kiểm bằng `info complete`.

## Chỗ có thể dừng và cách sửa

| Dừng ở | Nguyên nhân có thể | Sửa |
|---|---|---|
| preflight: `does not advertise Y symmetry` | LEF thiếu SYMMETRY | `export_macros.sh` dùng `prep_ofr_lef.py` thêm sẵn; chạy lại bước 2 |
| KHỐI 5: `SOC_BODY_TAP_X(...) cham cot M5` | M5 của `ctrl_decode` OpenFinRAM chiếm khác cột giữa của srambank | sửa `SOC_BODY_TAP_X` trong `innovus/tcl/manual/soc_fp_config.tcl` theo "x-range M5" trong `macros/<m>.report.txt` |
| KHỐI 16: `toa do lech manufacturing grid` | LEF chưa qua `prep_ofr_lef.py` | chạy lại bước 2 |
| init_design: chân `vdd/vss` không nối | — | đã thêm `globalNetConnect ... -pin vdd/vss` trong `init_common.tcl` và `soc_fp_procs.tcl` |

## Giới hạn (chưa phải signoff)

- Liberty của macro là ước lượng TT; timing qua SRAM chỉ để định hướng.
- LVS/DRC của chính macro OpenFinRAM chưa sạch (run 19:15: `LVS failed`); chip LVS
  dùng LVS BOX cho macro, DRC chip `EXCLUDE CELL` macro (mục 6).
- Diện tích SRAM tăng ~18 % (30.888×50.328 so với 30.348×43.2) nên lõi lớn hơn bản `mcu`.
