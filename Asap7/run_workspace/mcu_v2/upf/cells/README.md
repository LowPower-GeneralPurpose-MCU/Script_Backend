# Cell low-power tự làm cho ASAP7 7.5T (mcu_v2, miền PD_ACC)

**Đây là mô hình viết tay, KHÔNG đặc trưng từ SPICE và KHÔNG có layout.**
ASAP7 7.5T (`asap7sc7p5t_28`) không có cell power switch, isolation hay
always-on, nên miền tắt được PD_ACC (`../top_soc.upf`) dùng 3 cell dưới đây
để Genus và Innovus chạy được luồng UPF.

| Cell | Kích thước (1x) | Chức năng | Dùng ở |
|---|---|---|---|
| `HDRSWx1_ASAP7_75t_R` | 16 site = 0.864 × 0.27 µm | header PMOS VDD → VDDV, buffer `NSLEEPIN → NSLEEPOUT` cho chuỗi ack. `NSLEEPIN = 1` là đóng (cấp nguồn) | Innovus KHỐI 8B (addPowerSwitch) |
| `ISOLOx1_ASAP7_75t_R` | 6 site = 0.324 × 0.27 µm | clamp 0: `Y = A & !ISO` | Genus commit_power_intent (ISO_ACC_LO) |
| `ISOHIx1_ASAP7_75t_R` | 6 site = 0.324 × 0.27 µm | clamp 1: `Y = A \| ISO` | Genus commit_power_intent (ISO_ACC_HI) |

## File

| File | Nội dung |
|---|---|
| `gen_lp_cells.py` | nguồn duy nhất; sửa thông số ở đây rồi chạy `python3 gen_lp_cells.py` |
| `asap7_lp_cells_RVT_{TT,SS,FF}_ccs_hand.lib` | Liberty 3 góc (0.70 V/25 °C, 0.63 V/100 °C, 0.77 V/0 °C), tên khớp `mcu_corner_lib_list` |
| `asap7_lp_cells_1x.lef` | LEF 1x, `SITE asap7sc7p5t`, chỉ có chân |

`genus/rtl/flow/project_config.tcl` nạp chúng khi `MCU_POWER_INTENT = 1`
(mặc định): thêm 3 `.lib` vào `ALL_TIMING_LIBS*` và LEF vào `CELL_LEFS`.

## Liberty

- Isolation: `is_isolation_cell`, chân `A` có `isolation_cell_data_pin`, chân
  `ISO` có `isolation_cell_enable_pin`, `Y` có `power_down_function`. Một cặp
  nguồn (VDD/VSS) vì cell nằm ở PD_TOP (`-location parent`), nguồn luôn sống.
- Switch: `switch_cell_type : coarse_grain`, `pg_pin VDD` (primary_power, vào),
  `pg_pin VDDV` (internal_power, ra, `pg_function "VDD"`,
  `switch_function "!NSLEEPIN"` = điều kiện switch MỞ theo cách viết của
  Liberty), `NSLEEPIN` có `switch_pin`. `dont_use` + `dont_touch` để không ai
  ngoài addPowerSwitch dùng nó.
- Bảng trễ 7×7 tuyến tính `d0 + a·slew + R·C` nhân hệ số góc (SS ×1.40, FF
  ×0.75), cùng bậc AND2x2 / BUFx2 của ASAP7. Đủ để timing qua 71 cell
  isolation và chuỗi ack có ý nghĩa định hướng, không phải signoff.
- Không có `internal_power`, không có `dc_current` / Ron: Voltus không tính
  được sụt áp qua switch từ thư viện này.

## LEF

- Rail M1 dưới = `VSS`, rail M1 trên = `VDD` (isolation) hoặc `VDDV` (switch:
  chính là follow-pin, nối vào rail `VDD_ACC` của row trong miền).
- Switch: `VDD` luôn sống là thanh M2 ngang giữa cell (x 0.162–0.702). Innovus
  KHỐI 8B kẻ một stripe M3 VDD dọc theo mỗi cột switch, via M2–M3 xuống thanh
  này và chồng via lên lưới VDD M6.
- Chân tín hiệu là thanh M1 dọc 0.018 × 0.144. Không có OBS bên trong.
- Không có GDS: Calibre DRC/LVS sẽ coi 3 cell là hộp đen. Muốn tape-out phải
  vẽ layout, trích, đặc trưng lại rồi thay 4 file này.

## Còn phải kiểm trên máy Linux

ASAP7 7.5T không có cell low-power nào là theo kiến thức về bản phát hành
`asap7sc7p5t_28`; trong repo không có `.lib` / `.lef` std cell để grep. Chạy:

```sh
cd ~/Desktop/asap7/asap7sc7p5t_28
grep -l "switch_cell_type\|is_isolation_cell\|always_on\|retention_cell\|is_level_shifter" LIB/CCS/*.lib
grep -c "pg_pin" LIB/CCS/asap7sc7p5t_SIMPLE_RVT_TT_ccs_211120.lib
grep "voltage_map" LIB/CCS/asap7sc7p5t_SIMPLE_RVT_TT_ccs_211120.lib
grep "^MACRO" LEF/asap7sc7p5t_28_R_1x_220121a.lef | grep -i "hdr\|head\|foot\|iso\|sw"
```

Kỳ vọng: lệnh 1 và 4 không in gì; lệnh 2 > 0 và lệnh 3 có `VDD`/`VSS` (luồng
UPF cần `pg_pin` trên mọi std cell). Nếu lệnh 1 in ra file thì dùng cell thật
đó thay cho mô hình ở đây.
