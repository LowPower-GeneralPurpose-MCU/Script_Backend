# ASAP7 IO library — Phần 1b: các cell IO (GDS + CDL) — Implementation Plan

> **Cập nhật 2026-12-17 (kích thước theo lưới 4.32 µm):** các kích thước trong plan này đã được đổi sau khi plan viết xong. Cell tín hiệu/nguồn là 60.48 × 120.96 µm, `IO_CORNER` 120.96 × 120.96 µm, filler `IO_FILL1/IO_FILL2/IO_FILL4` rộng 4.32/8.64/17.28 µm (thay `IO_FILL1/5/10`), vòng thử 501.12 µm. Lý do: track M4/M5 lặp 48 nm, M6/M7 64 nm, M8/M9 80 nm và lưới gate/std cell 54 nm có bội chung nhỏ nhất 4320 nm; khi cell xếp sát nhau (và ở các cạnh quay, nơi chiều cao cell thành khoảng cách tới mép die) mọi kích thước không là bội của 4.32 µm làm lệch track và bị luật track (AUX) của Calibre bắt. Bond pad (5..55 µm), vị trí ring và mảng MOS giữ nguyên; các số cũ (60, 120, 1/5/10 µm) bên dưới là số gốc của plan.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development. Steps use checkbox (`- [ ]`) syntax.
> Plan này **không chép sẵn code**: mỗi task cho số liệu, giao diện hàm và các assertion test bắt buộc. Người làm viết test trước theo đúng các assertion đó (TDD), rồi viết code cho qua. Không được nới assertion; nếu một assertion có vẻ sai, dừng và báo.

**Goal:** Sinh `asap7_iolib.gds` + `asap7_iolib.cdl` chứa 10 cell: `IO_IN`, `IO_OUT`, `IO_BIDIR`, `IO_VDD`, `IO_VDDIO`, `IO_VSS`, `IO_CORNER`, `IO_FILL1`, `IO_FILL5`, `IO_FILL10`, cùng GDS thử `iolib_ring_test`.

**Quyết định của người dùng (2026-12-17):** bỏ qua cổng Calibre của plan 1a, làm tiếp ngay. Hệ quả: nếu Calibre sau này bắt lỗi trong `mos.py`, chạy lại `gen_iolib.py` là sinh lại toàn bộ.

**Spec:** `docs/superpowers/specs/2026-12-17-asap7-iolib-chip-top-design.md` (mục 3, 4, 5). **Nền:** plan 1a đã xong (`Asap7/Script/iolib/`: `layers.py`, `model.py`, `mos.py`, `connectivity.py`, `write_gds.py`, `write_cdl.py`, 54 test).

**Ngoài phạm vi (plan 1c):** LEF, `.lib`, `check_iolib.py` đầy đủ, chip_top.

---

## Số liệu chung

- Đơn vị: dbu, 4 dbu = 1 nm, 4000 dbu = 1 µm (như 1a).
- Kim loại (tech LEF 1x `asap7_tech_1x_201209.fixed.lef`; deck `calibreDRC.rul`):

| Lớp | Hướng | Rộng min | Pitch | GDS |
|---|---|---|---|---|
| M1 | dọc | 18 nm | 36 | 19 |
| M2 | ngang | 18 | 36 | 20 |
| M3 | dọc | 18 | 36 | 30 |
| M4 | ngang | 24 | 48 | 40 |
| M5 | dọc | 24 | 48 | 50 |
| M6 | ngang | 32 | 64 | 60 |
| M7 | dọc | 32 | 64 | 70 |
| M8 | ngang | 40 | 80 | 80 |
| M9 | (đọc LEF) | 40 | 80 | 90 |
| Pad | ngang | — | — | 96 |

- Via (nm): V1 18, V2 18, V3 18×24, V4 24, V5 24×32, V6 32, V7 32, V8 40, V9 40 (V9 chỉ được 40×40, 40×120, 120×40; cách nhau ≥ 57; M9 và Pad bao ≥ 20). GDS: V1 21, V2 25, V3 35, V4 45, V5 55, V6 65, V7 75, V8 85, V9 95. Enclosure lấy theo các `VIA xy` trong tech LEF (ví dụ VIA23: M2 bao V2 5 nm theo chiều ngang, M3 bao 5 nm theo chiều dọc). Người làm Task 1 đọc đủ các luật `Vn.*`, `Mn.W.*`, `Mn.S.*` trong `calibreDRC.rul` và ghi vào `rules.py`.
- M7, M8, M9 rộng **tối đa 2 µm**. Lớp `Pad` không giới hạn.
- Luật track M4–M7 trong deck dùng offset (`VAR_M4_YOFFSET`…); với cell đặt ở gốc (0,0), offset = 0. Tâm dây M4 tại y = 0.003 + 0.048·k µm, M5 tại x = 0.048·k, M6 tại y = 0.064·k, M7 tại x = 0.064·k.

## Mặt bằng cell IO (bottom-side, 60 × 120 µm, y = 0 là mép die)

| Dải | y (µm) | Nội dung |
|---|---|---|
| B0 | 0 … 56 | Bond pad `Pad` x 5…55, y 5…55. Dưới đó sọc M9 (net PAD) rộng 2.0 µm, khe 0.5 µm, mảng V9 40×40 nm |
| B1 | 58 … 72 | Các mảng MOS (ESD và tầng ra). Sọc M9 của PAD kéo xuống tới y = 72; ngăn via V8…V2 nối M9 xuống thanh drain của từng mảng |
| B2 | 74 … 92 | 3 ring M8 ngang, mỗi ring 3 sọc rộng 1.6 µm: VDDIO y 74…80, VSS y 80…86, VDD y 86…92. Ring chạy hết chiều rộng cell |
| B3 | 94 … 110 | Hàng std cell: predriver (miền VDDIO) ở y 94…100, khe well ≥ 1 hàng (0.27 µm), bộ nhận (miền VDD) ở y 101…107 |
| B4 | 110 … 120 | Chân phía core `A`, `OE`, `Y` trên M5 (dọc), chạm mép y = 120; nhãn `50/251` |

Std cell và hàng MOS cao 0.27 µm. Hàng chồng nhau theo kiểu std cell: hàng lẻ lật MX để dùng chung rail.

---

### Task 1: Hạ tầng — `rules.py`, via stack, instance lật, nối điện đủ lớp

**Files:** Create `Asap7/Script/iolib/rules.py`, `Asap7/Script/iolib/vias.py`. Modify `layers.py` (thêm M3–M9, V2–V9, Pad, nhãn `30/251`…`90/251`), `model.py` (`Inst` thêm `mirror: bool = False` = lật MX quanh y = 0 rồi dịch, và `rot: int = 0` độ, bội 90), `write_gds.py` (ghi lật/xoay bằng `db.Trans`), `connectivity.py` (CONNECT thêm mọi cặp Mn–Vn–Mn+1 tới M9–V9–Pad; thêm `flatten(models, top, std_gds_path)` trả về một CellModel phẳng, gồm cả hình của std cell lấy từ GDS của PDK, để kiểm nối điện cell có instance).

**Giao diện:**
- `rules.RULES[layer] = dict(w_min, s_min, w_max=None, pitch, offset, dir)` (nm); `rules.VIA[name] = dict(size=(w, h), below, above, enc_below=(ex, ey), enc_above=(ex, ey))`.
- `vias.stack(m, x, y, lo, hi)`: chồng via tại (x, y) (dbu) từ lớp `lo` lên `hi` (ví dụ `"M2"`, `"M9"`), kèm miếng kim loại trung gian đủ enclosure và đủ diện tích tối thiểu; tâm miếng M4–M7 đặt đúng track.
- `vias.array(m, box, via, below, above)`: mảng via đều trong một hình chữ nhật, tôn trọng khoảng cách tối thiểu.

**Assertion test bắt buộc (`tests/test_infra.py`):**
1. `stack(m, x, y, "M2", "M9")` sinh đúng một via mỗi lớp V2…V8; mọi miếng kim loại ≥ `w_min`; mỗi via nằm trong cả hai lớp kim loại kề nó với enclosure ≥ giá trị trong `rules.VIA`.
2. `flatten` + `nets_by_label`: nhãn M2 ở chân stack và nhãn M9 ở đỉnh stack cùng một net.
3. Với x, y bất kỳ là bội của 4 dbu: tâm miếng M4 có `(y_nm − 3) % 48 == 0`, M5 `x_nm % 48 == 0`, M6 `y_nm % 64 == 0`, M7 `x_nm % 64 == 0` (stack tự làm tròn miếng về track gần nhất và via trên/dưới vẫn nằm trong miếng).
4. `Inst(..., mirror=True)` và `rot=90` ghi ra GDS rồi đọc lại: hình cell con biến đổi đúng.
5. 54 test của plan 1a vẫn qua.

Commit: `iolib: rule table, via stacks to M9, mirrored/rotated instances, full-stack connectivity`

---

### Task 2: Bond pad — `bondpad.py`

**Giao diện:** `bondpad.draw(m, net="PAD")`: vẽ `Pad` x 5…55, y 5…55 µm; sọc M9 dọc x = 5 + 2.5k … +2.0 (k = 0…19), y 5…72; mảng V9 40×40 nm trong `Pad` ∩ M9, cách nhau 57 nm, cách mép 20 nm; nhãn `PAD` trên M9 (`90/251`). Trả về danh sách sọc M9.

**Assertion (`tests/test_bondpad.py`):**
1. Mọi hình M9 rộng ≤ 2000 nm và ≥ 40 nm; khoảng cách giữa các sọc ≥ luật `M9.S.*`.
2. Mọi V9 đúng 40×40 nm, nằm trong cả M9 và Pad với biên ≥ 20 nm, cách nhau ≥ 57 nm.
3. `Pad` là một khối liền 50×50 µm.
4. Mọi sọc M9 cùng net với nhãn PAD.

Commit: `iolib: bond pad with striped M9 and V9 arrays`

---

### Task 3: Ring — `rings.py`

**Giao diện:** `rings.draw(m, width_um)`: 3 ring M8 ngang hết chiều rộng (x 0…width), mỗi ring 3 sọc 1.6 µm, theo dải B2; nhãn VDDIO / VSS / VDD (`80/251`) giữa mỗi ring. Trả về `{net: [y-ranges]}`. Dùng cho cell IO, corner và filler.

**Assertion (`tests/test_rings.py`):**
1. Ba net khác nhau; mỗi sọc rộng ≤ 2 µm; khoảng cách giữa sọc ≥ `M8.S.*`.
2. Hai cell 60 µm đặt sát nhau (x = 0 và x = 60) sau `flatten`: mỗi ring là một net qua chỗ giáp.
3. `draw(m, 1)` (filler 1 µm) vẫn đúng.

Commit: `iolib: three M8 supply rings that abut across cells`

---

### Task 4: Mảng MOS — `mosarray.py`

**Giao diện:** `mosarray.build(name, kind, nf_per_row, rows, *, gate, drain, rail_low, rail_high, gate_tie)`: CellModel gồm `rows` hàng `mos_row` chồng nhau (hàng lẻ `mirror=True`), mỗi hàng có `TAPCELL_ASAP7_75t_R` ở hai đầu. Bus drain M2 của các hàng nối lên thanh M3 dọc chung (net `drain`); rail nguồn các hàng nối nhau ở hai đầu bằng M2/M3. Trả thêm toạ độ điểm hạ via cho `drain` và cho từng rail.

| Mảng | kind | nf/hàng | hàng | gate |
|---|---|---|---|---|
| ESD_N | n | 400 | 2 | tie VSS |
| ESD_P | p | 400 | 2 | tie VDDIO |
| DRV_N | n | 300 | 2 | chân `NG` |
| DRV_P | p | 300 | 3 | chân `PG` |
| CLAMP (pad nguồn) | n | 400 | 4 | tie VSS, drain = net nguồn |

Hàng 400 finger rộng 402 × 0.054 = 21.7 µm, cộng 2 TAPCELL: vừa trong 60 µm.

**Assertion (`tests/test_mosarray.py`):**
1. CDL của mảng có đúng `rows` thiết bị, tổng nfin = 3 × nf × rows.
2. Sau `flatten`: drain, các rail và (nếu không tie) chân gate là các net khác nhau đúng số lượng; gate tie nằm cùng net rail.
3. Hàng lẻ lật: rail chung giữa hai hàng kề là cùng một net.
4. M1/M2/M3 qua `width_check` / `space_check` theo `rules.py`.

Commit: `iolib: stacked MOS arrays with taps for ESD, drivers and clamps`

---

### Task 5: Hàng std cell trong pad — `stdrow.py`

**Giao diện:** `stdrow.place(m, cells, x0, y0, mirror=False)`: đặt nối tiếp các std cell (tên + tên instance) thành hàng bắt đầu ở (x0, y0), TAPCELL hai đầu; đọc bề rộng và vị trí chân (nhãn `19/251`) của từng std cell từ GDS của PDK. `stdrow.connect(m, a, b, net)`: nối chân `a = (inst, pin)` tới `b` bằng V1 + dây M2 ngang trên track trống + V1. Trả về vị trí từng chân.

Mạch:
- Predriver (rail VDDIO/VSS): `INVx1` (OE → OE_n), `NAND2xp5` (A, OE → PG), `NOR2xp33` (A, OE_n → NG).
- Bộ nhận (rail VDD/VSS): `BUFx4_ASAP7_75t_R` (PADIN → Y), PADIN = net PAD đưa lên qua stack.

**Assertion (`tests/test_stdrow.py`):**
1. Sau `flatten`: mỗi net (OE, OE_n, A, PG, NG) nối đúng các chân theo mạch trên, không chạm net khác.
2. Không hai cell nào chồng nhau (BOUNDARY không giao).
3. CDL có đúng các dòng `X...` với thứ tự port theo `.SUBCKT` của std cell trong `CDL/LVS/asap7sc7p5t_28_R.cdl` (tìm file theo cùng cách `pdk.std_gds`).

Commit: `iolib: std-cell rows inside pads (predriver, receiver) with M2 routing`

---

### Task 6: Lắp cell — `cells.py`

**Giao diện:** `cells.build_all() -> (models: dict, names: list)` sinh 10 cell. Mỗi cell IO tín hiệu = bond pad + ring + mảng MOS trong B1 + hàng std cell trong B3 + chân phía core M5 ở B4; nối:
- PAD: sọc M9 → `vias.stack` xuống thanh M3 drain của ESD_N, ESD_P, DRV_N, DRV_P; PAD → tới chân vào của BUFx4 (PADIN = PAD).
- Rail của mảng MOS và hàng std cell → ring tương ứng bằng `vias.stack` lên M8.
- PG, NG: từ predriver xuống gate DRV_P/DRV_N bằng M3/M4.
- A, OE, Y: từ chân std cell lên M5 ở mép trên.

| Cell | Ports CDL (thứ tự) | Thành phần |
|---|---|---|
| `IO_IN` | PAD Y VDD VDDIO VSS | ESD_N, ESD_P, BUFx4 |
| `IO_OUT` | PAD A VDD VDDIO VSS | ESD, DRV_N/P, predriver với OE nối cứng lên VDDIO qua `TIEHIx1` |
| `IO_BIDIR` | PAD A OE Y VDD VDDIO VSS | tất cả |
| `IO_VDD` / `IO_VDDIO` | VDD VDDIO VSS | bond pad nối thẳng ring của net đó (stack M9→M8), CLAMP drain = net đó |
| `IO_VSS` | VDD VDDIO VSS | bond pad nối ring VSS, không clamp |
| `IO_CORNER` | VDD VDDIO VSS | 120 × 120 µm, chỉ ring, ring chạy chữ L |
| `IO_FILL1/5/10` | VDD VDDIO VSS | chỉ ring, rộng 1/5/10 µm, cao 120 |

**Assertion (`tests/test_cells.py`):**
1. Mỗi cell: `flatten` + `nets_by_label` cho tập nhãn = tập port, và số net khác nhau = số port.
2. Kích thước đúng bảng; mọi hình nằm trong BOUNDARY (trừ phần std cell lấn −0.022 µm theo quy ước std cell).
3. Không hình M7/M8/M9 nào rộng > 2 µm; `width_check` / `space_check` theo `rules.py` cho M1…M9 đều rỗng.
4. Đặt `IO_BIDIR` | `IO_FILL5` | `IO_VSS` sát nhau: VDD, VDDIO, VSS mỗi net liền qua 3 cell.

Commit: `iolib: assemble IO_IN/OUT/BIDIR, power pads, corner and fillers`

---

### Task 7: `gen_iolib.py` và GDS vòng thử

**Giao diện:** `python -I Asap7/Script/iolib/gen_iolib.py [out_dir]` (mặc định `Asap7/asap7/iolib/`) ghi:
- `asap7_iolib.gds`: mọi cell IO (và cell con), không có top chung.
- `asap7_iolib.cdl`: mọi `.SUBCKT` của iolib, stub rỗng cho TAPCELL; std cell khác tham chiếu tới CDL của PDK (không chép).
- `test/iolib_ring_test.gds` + `.cdl`: vòng nhỏ gồm 4 corner, mỗi cạnh một `IO_BIDIR`, `IO_VDD`, `IO_VSS`, `IO_VDDIO` và filler lấp đủ cạnh (cạnh trong 4 × 60 + 10 = 250 µm); cell trên các cạnh khác xoay bằng `Inst.rot`.

**Assertion (`tests/test_gen_iolib.py`):**
1. File được ghi; `asap7_iolib.gds` có đủ 10 cell như bảng Task 6.
2. `iolib_ring_test` sau `flatten`: mỗi net nguồn (VDD, VDDIO, VSS) là **một** net chạy liền quanh vòng; 4 PAD của 4 `IO_BIDIR` là 4 net khác nhau.
3. Chạy hai lần ra GDS giống hệt byte-for-byte (generator tất định).

Sinh thật, kiểm `.gitignore` không bỏ sót file, commit cả output:
`iolib: gen_iolib.py, full library GDS/CDL and ring test`

---

### Task 8: Kiểm tra cuối (không cần Calibre)

- Toàn bộ pytest qua.
- Báo cáo: số cell, kích thước GDS, tổng số test, mọi chỗ code khác số liệu trong plan cùng lý do.
- Calibre DRC/LVS cho `ESD_*_TEST`, từng cell `IO_*` và `iolib_ring_test` chạy trên máy Linux khi người dùng muốn (`make drc CELL=...`, `make lvs_cell CELL=...` với `CAL_GDS` / `IOLIB_CDL` trỏ tới file mới).
