# ASAP7 IO library — Phần 1c: LEF, `.lib` ước lượng và `check_iolib` — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development. Steps use checkbox (`- [ ]`) syntax.
> Plan này **không chép sẵn code**: mỗi task cho số liệu, giao diện hàm và các assertion test bắt buộc. Người làm viết test trước theo đúng các assertion đó (TDD), rồi viết code cho qua. Không được nới assertion; nếu một assertion có vẻ sai, dừng và báo.

**Goal:** Từ mô hình cell của plan 1b sinh thêm 2 view còn thiếu để `chip_top` (mcu_v2 trong pad frame) đọc được thư viện IO: `asap7_iolib.lef` và `asap7_iolib_{TT,SS,FF}.lib`, cùng `check_iolib.py` tự kiểm 4 view khớp nhau. Đây là spec §5 (các dòng `write_lef.py`, `write_lib.py`, `check_iolib.py`) và §7 bước 3.

**Spec:** `docs/superpowers/specs/2026-12-17-asap7-iolib-chip-top-design.md`. **Nền:** plan 1a + 1b xong; commit fa89445f (Calibre 2026-12-18 19:14: LVS CORRECT mọi cell và ring test; DRC chỉ còn M4–M7.AUX.2 ở IO_IN/OUT/BIDIR/VDD/VDDIO).

**Ngoài phạm vi:** sửa M4–M7.AUX.2 (người dùng hoãn 2026-12-18; khi sửa, tâm track M4/M5 thành 12 + 48k, M6/M7 16 + 64k, nên chân M5 A/OE/Y **dịch 24 nm** — vì vậy LEF phải lấy chân từ mô hình, không được viết cứng toạ độ); characterize thật (SPICE) các cell IO; chip_top (plan 2).

**Thư viện std cell nguồn cho `.lib`:** CCS của `The-OpenROAD-Project/asap7sc7p5t_28` commit `f970bd3c3292b79ae4d022a3ec80533534614066` (người dùng dùng CCS, 2026-12-18), `LIB/CCS/asap7sc7p5t_{INVBUF,SIMPLE}_RVT_{TT,SS,FF}_ccs_*.lib.7z`. Chỉ đọc phần NLDM (`cell_rise`, `cell_fall`, `rise_transition`, `fall_transition`, `capacitance`) có sẵn trong file CCS; `.lib` IO sinh ra là NLDM, không có bảng dòng CCS (không ước lượng được dạng sóng dòng mà không mô phỏng).

---

## Số liệu chung

- Đơn vị LEF: `DATABASE MICRONS 1000`, `MANUFACTURINGGRID 0.001` (như tech LEF 1x). Mô hình dùng 4 dbu = 1 nm, nên mọi toạ độ phải chia hết cho 4 dbu.
- Cell (plan 1b, lưới 4.32 µm): pad 60.48 × 120.96, `IO_CORNER` 120.96 × 120.96, `IO_FILL1/2/4` 4.32/8.64/17.28 × 120.96. Bottom-side: y = 0 là mép die, chân phía core ở y = 120.96.
- Ring: 3 ring M8 (VDDIO y 74..79, VSS 80..85, VDD 86..91 µm), mỗi ring 3 sọc 1 µm, chạy hết chiều rộng cell; corner là chữ L.
- Chân: PAD trên M9 (17 sọc 2 µm dưới lớp `Pad` 50 × 50 µm), A/OE/Y trên M5 rộng 24 nm chạm mép y = 120.96, nguồn trên M8.
- Corner std cell `.lib` (đọc từ file CCS): TT 0.70 V 25 °C, SS 0.63 V 100 °C, FF 0.77 V 0 °C (lấy theo INVBUF; file SIMPLE FF 211120 khai 0.7 V — lỗi đã biết của PDK, chỉ ghi chú).

---

### Task 1: Tách số liệu std cell — `extract_std_timing.py` + `std_timing.json`

**Lý do:** file CCS nặng (SIMPLE ~15 MB/corner, nén `.7z`) và không có trong repo. Generator phải chạy được trên cả Windows lẫn máy Linux, tất định, nên số liệu cần dùng được tách một lần ra một file JSON nhỏ đưa vào repo.

**Giao diện:**
- `extract_std_timing.py <thu_muc_ccs> [<cdl>]`: đọc 6 file `asap7sc7p5t_{INVBUF,SIMPLE}_RVT_{TT,SS,FF}_ccs_*.lib`, ghi `std_timing.json`.
- `parse_cell(text, cell) -> {"pins": {pin: cap}, "arcs": {"out<-in": {table: {"index_1", "index_2", "values"}}}, "area"}` (parser Liberty tối thiểu, chỉ đếm ngoặc).
- JSON: `{"source": {...commit, file}, "corners": {"TT": {"voltage", "temperature", "cells": {BUFx4, INVx1, NAND2xp5, NOR2xp33: ...}}}, "nfin": {cell: {"n": .., "p": ..}}}`. `nfin` lấy từ CDL LVS của PDK (để quy đổi R, C theo fin).

**Assertion (`tests/test_write_lib.py`):**
1. `parse_cell` trên một đoạn Liberty mẫu (viết trong test) lấy đúng index và ma trận 2 × 3, đúng `capacitance` của chân vào.
2. `std_timing.json` có đủ 3 corner × 4 cell; mỗi bảng 7 × 7; delay tăng đơn điệu theo tải ở hàng slew nhỏ nhất.
3. Corner SS chậm hơn TT, TT chậm hơn FF ở cùng điểm bảng (BUFx4 `cell_rise`).

---

### Task 2: `.lib` ước lượng — `write_lib.py`

**Mô hình ước lượng (mọi hằng số có tên, ghi chú nguồn):**
- Điện dung gate mỗi fin `C_FIN = C_in(INVx1.A) / (nfin_n + nfin_p)` của corner; điện trở mỗi fin `R_FIN_{N,P}` từ độ dốc `cell_fall` / `cell_rise` của INVx1 theo tải ở slew nhỏ nhất: `slope = 0.69 · R_inv`, `R_FIN = R_inv · nfin`.
- Số fin lấy từ **mô hình cell** (`CellModel.devices`), không viết cứng: drain PAD của ESD/tầng ra cho điện dung tiếp giáp (`C_J_PER_FIN = 0.5 · C_FIN`, ước lượng), gate `PG` / `NG` cho tải của NAND2 / NOR2, fin PMOS/NMOS tầng ra cho `R_drv`.
- Bond pad: `C_BONDPAD_FF` = diện tích `Pad` + các sọc M9 nhân hệ số diện tích (ước lượng 0.01 fF/µm², ghi chú) — tính từ hình của mô hình.
- `IO_IN` / `IO_BIDIR` PAD → Y: bảng BUFx4 A → Y của corner.
- `IO_OUT` / `IO_BIDIR` A → PAD (positive unate): PAD lên = `NAND2.cell_fall(slew, C_PG) + 0.69·R_P·(C_L + C_self)`; PAD xuống = `NOR2.cell_rise(slew, C_NG) + 0.69·R_N·(C_L + C_self)`; transition = `max(2.2·R·(C_L + C_self), transition của tầng trước)`. Bảng tra ngoài khoảng thì ngoại suy tuyến tính từ hai điểm cuối.
- `IO_BIDIR` OE → PAD: `three_state_enable` (đường chậm hơn trong NAND2.B và INV → NOR2.B) và `three_state_disable` (thời gian tắt tầng ra, không phụ thuộc tải). `PAD` có `three_state : "!OE"`.
- Tải chỉ số `index_2` của chân PAD: 100, 500, 1000, 2000, 5000, 10000, 20000 fF.
- Thuộc tính: `pad_cell : true` cho mọi cell pad và corner; `is_pad : true` ở chân PAD; `pg_pin` VDD / VDDIO (`primary_power`) / VSS (`primary_ground`), `voltage_map` cả 3; A/OE và PAD gắn `related_power_pin VDDIO`, Y gắn `VDD`; area = W × H (µm²); filler và corner `dont_touch`.
- Đầu file có khối chú thích **"ESTIMATED – NOT CHARACTERIZED"** và mỗi cell có `comment` cùng nội dung.

**Giao diện:** `write_lib.lib_text(models, corner, data) -> str`, `write_lib.write_libs(out_dir, models, data=None) -> [paths]` (ghi `asap7_iolib_TT.lib`, `_SS.lib`, `_FF.lib`).

**Assertion (`tests/test_write_lib.py`):**
4. Văn bản có `ESTIMATED` ở đầu và trong mọi cell; ngoặc `{}` / `()` cân; đủ 10 cell; mỗi cell có `pg_pin` VDD, VDDIO, VSS.
5. Tập chân tín hiệu của mỗi cell trong `.lib` = `cells.PORTS` bỏ 3 nguồn.
6. `IO_BIDIR.PAD` có `three_state`, có cung `three_state_enable` và `three_state_disable` từ OE; `IO_OUT.PAD` direction output; `IO_IN.PAD` input; Y có `function : "PAD"`.
7. Delay A → PAD tăng đơn điệu theo tải và theo slew vào; ở 0 fF ngoài vẫn > delay của NAND2 trần (có tải gate tầng ra).
8. Đổi số fin tầng ra trong mô hình (nhân đôi `nfin` các Device gate `PG`) thì `R_P` giảm một nửa, `C_PG` gấp đôi, phần tầng ra `0.69·R_P·C_L` ở 20 pF giảm một nửa và delay A → PAD đổi — chứng minh lấy số từ mô hình. (Sửa khi làm: bản đầu ghi "delay tổng giảm", sai vì predriver NAND2xp5 kéo `C_PG` là phần trội, nhân đôi fin làm tổng *tăng*.)
9. Chạy hai lần ra văn bản giống hệt.

---

### Task 3: LEF — `write_lef.py`

**Nội dung:**
- `SITE IOSite CLASS PAD ; SYMMETRY Y ; SIZE 4.32 BY 120.96` và `SITE CornerSite CLASS PAD ; SYMMETRY X Y R90 ; SIZE 120.96 BY 120.96`.
- `MACRO`: `CLASS PAD INPUT` (IO_IN), `OUTPUT` (IO_OUT), `INOUT` (IO_BIDIR), `POWER` (IO_VDD, IO_VDDIO, IO_VSS), `PAD SPACER` (IO_FILL*), `ENDCAP BOTTOMLEFT` (IO_CORNER); `FOREIGN <tên> 0 0`, `ORIGIN 0 0`, `SIZE`, `SYMMETRY X Y R90`, `SITE`.
- **Chân lấy từ mô hình** (nhãn `*_PIN` + nối điện của `connectivity`), không có toạ độ viết cứng:
  - A / OE / Y: hình M5 của net nhãn, cắt trong dải `PIN_DEPTH = 1.08 µm` sát mép trên, phải chạm y = H.
  - PAD (và net nguồn của bond pad trong IO_VDD/VDDIO/VSS): hình M9 của net chồng lên lớp `Pad`, cộng hình `Pad` của net.
  - VDD / VDDIO / VSS: hình M8 của net chạm mép cell (sọc ring), `SHAPE ABUTMENT`.
  - `DIRECTION` / `USE`: PAD theo loại cell, A/OE INPUT, Y OUTPUT, VDD/VDDIO `INOUT POWER`, VSS `INOUT GROUND`.
- **OBS**: mỗi lớp M1..M9 và Pad, hình của mô hình (kể cả std cell trải phẳng từ GDS PDK) đóng kín bằng `size(+r)` rồi `size(−r)` (`OBS_CLOSE = 0.5 µm`) để gom thành khối, trừ đi hình chân cùng lớp nở thêm khoảng cách tối thiểu của lớp, kẹp trong biên cell; ghi thành `RECT`.
- Mọi số ghi 3 chữ số thập phân, chia hết cho lưới 0.001 µm.

**Giao diện:** `write_lef.macro_shapes(models, name, std_gds) -> {"pins": {pin: [(layer, x0, y0, x1, y1)]}, "obs": [...]}` (dbu), `write_lef.lef_text(models, names, std_gds) -> str`, `write_lef.write_lef(path, ...)`.

**Assertion (`tests/test_write_lef.py`):**
1. Mọi MACRO có đúng tập PIN = `cells.PORTS[name]`; CLASS đúng bảng trên; SIZE = `cells.SIZE`.
2. Chân A/OE/Y của IO_BIDIR là RECT M5 rộng 0.024, chạm y = 120.96, x trùng x của nhãn `M5_PIN` trong mô hình (dịch mô hình 24 nm thì LEF dịch theo — kiểm bằng cách dời nhãn + hình M5 trong một bản sao mô hình).
3. Mỗi ring pin có đúng 3 RECT M8 cao 1.000 ở pad/filler, y đúng `rings` (74/76/78, 80/82/84, 86/88/90); corner có cả nhánh ngang và nhánh dọc.
4. PAD có RECT trên M9 và trên `Pad`; không pin nào chồng OBS cùng lớp.
5. Mọi số trong LEF là bội của 0.001; OBS nằm trong biên cell.
6. LEF tất định (hai lần giống hệt).

---

### Task 4: `check_iolib.py`

**Giao diện:** `check_iolib.check(out_dir) -> list[str]` (rỗng = PASS); `python -I Asap7/Script/iolib/check_iolib.py [out_dir]` in PASS/FAIL, exit 0/1. Chỉ đọc **file output** (LEF, GDS, CDL, `.lib`), không đọc mô hình, để bắt lỗi của chính các writer.

Kiểm:
1. **Tên chân:** với mỗi cell IO, tập PIN của LEF = tập nhãn `*/251` ở mức top của cell trong GDS = tập port `.SUBCKT` trong CDL = tập `pin` + `pg_pin` trong `.lib`.
2. **Kích thước:** `SIZE` LEF = bbox `BOUNDARY` (100/0) trong GDS; là bội của 4.32 µm.
3. **Lưới:** mọi số toạ độ LEF là bội của `MANUFACTURINGGRID` 0.001; mọi đỉnh hình trong các cell iolib của GDS chia hết cho 1 nm (4 dbu).
4. **Ring nối khi đặt sát nhau:** với mỗi pad/filler, các đoạn y của M8 cắt mép x = 0 và mép x = W bằng nhau và bằng nhau giữa mọi cell (cả trong LEF theo tên net, cả trong GDS theo hình); corner: các đoạn ở mép x = W bằng các đoạn của pad, các đoạn x ở mép y = H bằng các đoạn y đó (pad quay 270° ghép vào cạnh trái).

**Assertion (`tests/test_check_iolib.py`):**
1. Output sinh thật: `check` trả rỗng.
2. Phá từng thứ trên một bản sao output, mỗi lần một lỗi, `check` phải bắt: xoá một PIN khỏi LEF; đổi một số LEF lệch lưới (x.xxx5); dời một RECT ring của IO_FILL2 lên 0.1 µm; đổi tên một port CDL; xoá một `pin (Y)` trong `.lib`.

---

### Task 5: Nối vào `gen_iolib.py`

- `generate()` ghi thêm `asap7_iolib.lef` và `asap7_iolib_{TT,SS,FF}.lib` vào `Asap7/asap7/iolib/`, rồi gọi `check_iolib.check(out_dir)`; có lỗi thì raise.
- Docstring liệt kê file mới.

**Assertion (`tests/test_gen_iolib.py`, sửa):** danh sách file gồm 8 file; LEF và `.lib` cũng tất định byte-for-byte.

Sinh thật, commit cả output:
`iolib: LEF, estimated Liberty and check_iolib (plan 1c)`

---

### Task 6: Kiểm tra cuối

- Toàn bộ pytest qua (`python -I -m pytest -q Asap7/Script/iolib/tests`, chạy nền ~4 phút).
- Báo cáo: số MACRO, số RECT OBS/cell, kích thước file, các delay đại diện ở TT (PAD → Y tải 10 fF, A → PAD tải 5 pF), mọi chỗ code khác plan cùng lý do.
- Việc của người dùng trên máy Linux: đọc LEF vào Innovus (`read_physical -lef`) và `.lib` vào MMMC; Calibre không đổi.

---

## Kết quả (2026-12-18)

Đã triển khai Task 1–5; `check_iolib` PASS trên output thật; GDS / CDL / ring test **không đổi byte nào** so với fa89445f (plan 1c không chạm hình học).

- LEF 45 KB, 10 MACRO, 971 RECT. Chân M5 của IO_BIDIR: A x 8.232–8.256, OE 8.040–8.064, Y 29.976–30.000 µm, y 119.880–120.960.
- `.lib` 3 corner, ~28 KB mỗi file. Số đại diện (slew vào 20 ps):

| Corner | PAD → Y, tải 10 fF (lên / xuống) | A → PAD, tải 5 pF (lên / xuống) | transition PAD | C của PAD |
|---|---|---|---|---|
| TT | 37.6 / 39.5 ps | 1612 / 2192 ps | 3.3 / 4.7 ns | 528 fF |
| SS | 52.4 / 57.0 ps | 2315 / 3346 ps | 4.7 / 7.1 ns | 496 fF |
| FF | 28.6 / 29.7 ps | 1421 / 1883 ps | 3.0 / 4.0 ns | 578 fF |

  Đường ra bị **predriver** chi phối: NAND2xp5 / NOR2xp33 phải kéo tải gate ~280 / 186 fF của tầng ra (2700 / 1800 fin), còn R tầng ra chỉ ~6–8 Ω (0.69·R·5 pF ≈ 22 ps). Muốn pad nhanh hơn thì cần một chuỗi buffer tăng dần trước tầng ra (việc của layout, ngoài phạm vi 1c).

**Khác plan:**
1. Assertion 8 của Task 2 (đã ghi ở trên).
2. Kiểm lưới GDS (Task 4 mục 3): generator 1b đặt mảng via V8/V9 và một số miếng stack M3/M4/M6/M7 ở **nửa nm** (GATE cũng nửa nm, giống std cell của PDK). Deck Calibre không có luật lưới 1 nm (IO_VSS, IO_CORNER có mảng V8 nửa nm vẫn DRC 0). `check_iolib` bắt buộc đúng lưới 1 nm cho BOUNDARY, nhãn và các lớp LEF lấy ra (M5, M8, M9, Pad); các lớp khác chỉ in `WARN` (`grid_warnings`). Muốn sửa hẳn thì ép `vias.array` / `vias.stack` lên lưới 1 nm, rồi chạy lại Calibre — nên gộp chung với lần sửa M4–M7.AUX.2.
3. OBS: hình std cell và các miếng nửa nm làm OBS lệch lưới, nên mỗi RECT OBS được nở ra ngoài lên lưới 1 nm rồi trừ lại vùng chân.
4. `SHAPE` chỉ đặt được ở mức PIN, nên chân nguồn VDD/VDDIO/VSS mang `SHAPE ABUTMENT` cho cả pin; ở IO_VDD/VDDIO/VSS pin đó là một PORT gồm cả sọc ring M8 lẫn M9/Pad của bond pad. Cần xem Innovus có chịu nối `sroute -padPin` vào phần bond pad không khi làm chip_top.
