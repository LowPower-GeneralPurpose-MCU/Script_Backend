# Full chip `chip_top` (mcu_v2 trong pad frame) — Phần 2: bảng gán IO, netlist và file IO — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development. Steps use checkbox (`- [ ]`) syntax.
> Plan này **không chép sẵn code**: mỗi task cho số liệu, giao diện hàm và các assertion test bắt buộc. Người làm viết test trước theo đúng các assertion đó (TDD), rồi viết code cho qua. Không được nới assertion; nếu một assertion có vẻ sai, dừng và báo.

**Goal:** Nửa "netlist + file IO" của `chip_top` = pad ring của `asap7_iolib` + core `top_soc` (mcu_v2) đặt cứng ở giữa. Từ **một** bảng `io_assign.csv` sinh ra `chip_top.v` (netlist cho Innovus/LVS) và `chip_top.io` (file IO cho Innovus). Đây là spec §2, §3 và §6 (đoạn `io_assign.csv`, `gen_chip_top.py`). Các bước Innovus / Calibre / Tempus chỉ có khung (README + stub), vì chạy trên máy Linux và cần core mcu_v2 sạch DRC/LVS trước (spec §7 bước 5).

**Spec:** `docs/superpowers/specs/2026-12-17-asap7-iolib-chip-top-design.md`. **Nền:** plan 1a + 1b + 1c xong (commit b84e1544: LEF, `.lib` ước lượng, `check_iolib` PASS).

**Ngoài phạm vi:** chạy Innovus/Calibre/Tempus; sửa RTL hay vị trí pin của `top_soc`; SDC ở chân PAD; filler trong netlist (Innovus `addIoFiller` thêm sau); bond diagram/package.

---

## Số liệu chung

- Thư mục: `Asap7/run_workspace/chip_v2/` (spec §6). Generator chạy bằng `python -I` (chỉ thư viện chuẩn, kể cả không cần `klayout`), nên phải là **một file** (với `-I` thư mục của script không nằm trong `sys.path`).
- Danh sách port của `top_soc`: **đọc từ RTL golden mà Genus của mcu_v2 dùng**: `Asap7/run_workspace/mcu_v2/genus/rtl/top_soc.v` (`genus.tcl`: `RTL_ROOT = $GENUS_DIR/rtl`; `rtl_filelist.tcl` dòng 76). Không viết cứng tên port. Parser phải đọc được cả kiểu ANSI (RTL) lẫn kiểu non-ANSI mà Genus ghi (`top_soc_syn.v`), để sau này trỏ được vào netlist.
- Port hiện tại (2026-12-18), 28 port / 174 bit: `clk rtc_clk rst_n tck trst_n tms tdi` (vào), `tdo flash_sck flash_cs_n` (ra), `pad_in/pad_out/pad_oe[31:0]`, `flash_io_i/o/oe[3:0]`, và 12 port `sdram_*` = 56 bit (`sdram_dq_i[15:0]` vào, còn lại ra). Không tính SDRAM còn 118 bit = 7 + 3 + 36 × 3.
- Chân của cell IO: `cells.PORTS` trong `Asap7/Script/iolib/cells.py` — đọc bằng `ast` (không import, vì `cells.py` cần `klayout`). Kích thước cell đọc từ `SIZE` của `Asap7/asap7/iolib/asap7_iolib.lef`.
- Kích thước (µm, lưới 4.32): die 1270.08 (= 294 × 4.32), pad 60.48 × 120.96, corner 120.96, filler 4.32 / 8.64 / 17.28. Khoảng giữa hai corner trên một cạnh = 1270.08 − 2 × 120.96 = **1028.16 = 17 pad**: cạnh 17 pad không có khe, cạnh 16 pad dư đúng 60.48 µm = 14 ô lưới.
- Tính toán bên trong dùng **số nguyên nm** (4320 nm một ô) để không có sai số dấu phẩy động; chỉ đổi sang µm khi ghi file (3 chữ số thập phân).
- Hướng đặt (cell vẽ cho cạnh dưới, y = 0 là mép die): S `R0`, E `R90`, N `R180`, W `R270`. Corner (`CLASS ENDCAP BOTTOMLEFT`, ring chữ L ở mép phải và mép trên): SW `R0`, SE `R90`, NE `R180`, NW `R270`.
- Thứ tự `order` trên mỗi cạnh theo `io_order = default` của Innovus: S và N từ tây sang đông, E và W từ nam lên bắc, bắt đầu từ 0. `offset` trong file IO = khoảng cách từ mép die (phía corner gốc) tới mép dưới/trái của pad, đã gồm corner 120.96.
- Pin của core `top_soc` chỉ nằm ở cạnh trên và cạnh dưới của nó (`mcu_v2/innovus/tcl/manual/soc_pins.tcl`): dưới là clock/reset/JTAG + `pad_in`, trên là SDRAM + `pad_out` + flash + `pad_oe`. Vì vậy clock/reset/JTAG đặt ở cạnh S; mỗi `IO_BIDIR` của PA vẫn phải nối tới cả hai cạnh của core (ghi nhận, không sửa ở plan này).

---

### Task 1: Bảng gán IO — `io_assign.csv`

**Cột** (một dòng một pad, theo thứ tự cạnh S, E, N, W rồi `order`):

| Cột | Ý nghĩa |
|---|---|
| `side` | `N` / `E` / `S` / `W` |
| `order` | vị trí trên cạnh, 0..n−1 |
| `pad_type` | `IO_IN` / `IO_OUT` / `IO_BIDIR` / `IO_VDD` / `IO_VDDIO` / `IO_VSS` |
| `signal` | tên logic của pad: port chip (vd. `CLK`, `PA0`, `FLASH_IO3`) với pad tín hiệu; `VDD` / `VDDIO` / `VSS` với pad nguồn |
| `inst` | tên instance trong netlist và trong file IO, duy nhất (vd. `u_pad_PA0`, `u_pad_VSS_S1`) |
| `y`, `a`, `oe` | bit port của `top_soc` nối vào chân Y / A / OE của pad (vd. `pad_in[0]`, `pad_out[0]`, `pad_oe[0]`); để trống nếu pad không có chân đó |

**Quy tắc (spec §2, §3):**
- Mọi bit port của `top_soc` có trong bảng đúng một lần, **trừ SDRAM** (`sdram_*`); không bit SDRAM nào có trong bảng.
- `pad_in[i] / pad_out[i] / pad_oe[i]` → một `IO_BIDIR` (Y / A / OE), tương tự `flash_io_i[i] / flash_io_o[i] / flash_io_oe[i]`. Port vào một chiều → `IO_IN` (chỉ `y`), port ra một chiều → `IO_OUT` (chỉ `a`).
- 46 pad tín hiệu (7 IN, 3 OUT, 36 BIDIR), 6 `IO_VDDIO`, 4 `IO_VDD` (mỗi cạnh 1), 10 `IO_VSS` = 66 pad, chia 17 / 16 / 17 / 16 (S / E / N / W).
- Mỗi `IO_VDD` và `IO_VDDIO` có một `IO_VSS` sát bên cùng cạnh (ghép đôi một-một).
- Đi vòng quanh chip (qua cả góc), không có quá **8** pad tín hiệu liền nhau mà không có pad nguồn xen vào (cách hiểu "khoảng 1 VDDIO cho mỗi 8 pad" khi ring VDDIO chạy liền cả vòng).

**Assertion (`tests/test_io_assign.py`):**
1. Đọc được bảng; mỗi `(side, order)` và mỗi `inst` duy nhất; `order` trên mỗi cạnh liên tục 0..n−1.
2. Số pad theo loại đúng như trên; số pad mỗi cạnh ≤ 17; mỗi cạnh đúng 1 `IO_VDD`.
3. Tập bit trong cột `y`/`a`/`oe` = tập bit port của `top_soc` (parse thật) trừ SDRAM; không bit nào lặp; cột `y` chỉ chứa port vào, `a`/`oe` chỉ chứa port ra; mỗi `IO_BIDIR` có cả 3 cột cùng chỉ số bit và cùng nhóm (`pad_*` hoặc `flash_io_*`).
4. Mỗi `IO_VDD`/`IO_VDDIO` có một `IO_VSS` liền kề cùng cạnh, ghép đôi được hết (không VSS nào dùng hai lần).
5. Chạy vòng quanh chip, chuỗi pad tín hiệu dài nhất ≤ 8.

---

### Task 2: Parser port — `parse_ports`

**Giao diện:** `gen_chip_top.parse_ports(text, module="top_soc") -> list[Port]`, `Port = (name, direction, msb, lsb)` (scalar: `msb = lsb = None`), giữ thứ tự khai báo. `expand(ports) -> list[(bit, direction)]` với bit dạng `name` hoặc `name[i]`.

- Bỏ comment `//` và `/* */` trước khi parse; bỏ phần `#(...)` tham số.
- ANSI: đọc khai báo trong ngoặc của header. Non-ANSI: header chỉ có tên, lấy hướng/độ rộng từ các câu `input`/`output`/`inout` ở mức module (bỏ qua thân `function`/`task`).
- Không thấy module, hoặc một tên trong header không có hướng → raise `ValueError` có tên port.

**Assertion (`tests/test_gen_chip_top.py`):**
1. RTL thật: 28 port, 174 bit, 56 bit SDRAM; `pad_in` là `input [31:0]`, `sdram_dq_i` là `input [15:0]`, `tdo` là output scalar.
2. Một đoạn non-ANSI (viết trong test, kiểu Genus) cho cùng kết quả với đoạn ANSI tương đương.
3. Comment chứa chữ `input wire fake` không sinh port; module có `#(parameter W = 8)` vẫn đọc được; module không có thì raise.

---

### Task 3: Netlist — `chip_top.v`

**Nội dung:**
- `module chip_top` có port: mỗi pad tín hiệu một port tên `signal` (`input` với `IO_IN`, `output` với `IO_OUT`, `inout` với `IO_BIDIR`), cộng `inout VDD, VDDIO, VSS`.
- Wire phía core trùng tên và độ rộng với port của `top_soc` (vd. `wire [31:0] pad_in;`), trừ SDRAM.
- Mỗi dòng CSV → một instance cell IO; chân nối theo `cells.PORTS`: `PAD` → port chip, `Y`/`A`/`OE` → bit core, `VDD`/`VDDIO`/`VSS` → 3 net nguồn. Pad nguồn không có chân `PAD` (bond pad chính là chân nguồn).
- 4 corner `u_corner_{SW,SE,NE,NW}` (`IO_CORNER`), chỉ nối 3 net nguồn.
- `top_soc u_core`: mọi port nối theo tên. SDRAM: output `sdram_*` để hở `.sdram_x()`; `sdram_dq_i` nối concat 16 lần net `sdram_tie_lo` do một `TIELOx1_ASAP7_75t_R u_tie_sdram_dq (.L(sdram_tie_lo))` lái (viết concat tường minh, không dùng `{16{...}}`). Chân `L` lấy từ netlist PnR cũ của mcu (`TIELOx1_ASAP7_75t_R LTIELO (.L(...))`).
- Không có filler (Innovus `addIoFiller`). Đầu file ghi "sinh bởi gen_chip_top.py từ io_assign.csv + <đường dẫn top_soc>; không sửa tay".

**Assertion:**
4. Parse lại `chip_top.v` (parser đơn giản trong test): mỗi bit port không SDRAM của `top_soc` xuất hiện **đúng một lần** trên một chân Y/A/OE của pad, và `u_core` nối port đó vào đúng wire cùng tên.
5. Mọi output SDRAM của `u_core` để hở; `sdram_dq_i` nối đủ 16 bit vào net của chân `L` của TIELO.
6. Mỗi instance cell IO có đúng tập chân `cells.PORTS[cell]`; số instance theo loại khớp CSV (+ 4 corner).
7. CSV ↔ netlist: với mỗi dòng CSV, instance `inst` có cell `pad_type`, chân PAD nối port `signal`, chân Y/A/OE nối đúng bit của cột tương ứng.
8. Port chip: tập = các `signal` của pad tín hiệu + `VDD VDDIO VSS`, hướng đúng loại pad.
9. CSV sai thì raise (mỗi lỗi một test): bit lặp, bit thiếu, bit SDRAM trong bảng, `y` là port ra, `inst` trùng.

---

### Task 4: File IO — `chip_top.io`

**Nội dung:** file IO bản 3 của Innovus: `(globals version = 3 io_order = default)`, `(iopad ...)` gồm 4 khối góc `bottomleft/bottomright/topright/topleft` (corner + hướng như phần số liệu) và 4 khối cạnh `bottom/right/top/left`, mỗi pad `(inst name="..." offset=<µm> orientation=<R..> place_status=fixed)`.

**Offset:** cạnh n pad, khe tự do `free = (1028.16 − n × 60.48) / 4.32` ô; chia đều cho n + 1 khe (corner–pad, giữa các pad, pad–corner): `gap_i = ⌊(i+1)·free/(n+1)⌋ − ⌊i·free/(n+1)⌋`; `offset_i = 120.96 + Σ_{k≤i} gap_k · 4.32 + i · 60.48`. Mỗi khe lấp bằng filler tham lam 4 / 2 / 1.

**Giao diện:** `pad_offsets(n) -> [offset_nm]`, `fillers(gap_nm) -> [cell]`, `io_text(rows) -> str`, `verilog_text(rows, ports, cell_ports, src) -> str`, `generate(csv, top_soc, out_dir) -> [paths]`; CLI `python -I gen_chip_top.py [--csv] [--top-soc] [--out-dir]`.

**Assertion:**
10. Mỗi cạnh: pad không chồng nhau, không chồng corner, nằm trong [120.96, 1149.12]; mọi offset là bội của 4.32 µm; tổng (pad + filler theo `fillers`) mỗi cạnh = 1028.16 µm đúng từng nm; cạnh 17 pad không có filler.
11. Đổi số pad trên một cạnh thành 18 thì raise (không vừa die).
12. File IO có đủ 66 pad + 4 corner, mỗi `inst` của CSV đúng một lần ở đúng khối cạnh, hướng đúng bảng; thứ tự trong mỗi khối theo `order`.
13. Tất định: chạy `generate` hai lần vào hai thư mục, `chip_top.v` và `chip_top.io` giống nhau từng byte; output đã commit trong repo bằng output sinh lại (bắt quên chạy lại sau khi sửa CSV).
14. Khớp thư viện: tập PIN của mỗi MACRO trong `asap7_iolib.lef` = `cells.PORTS` (đọc bằng `ast`), và kích thước pad/corner/filler trong LEF đúng như phần số liệu.

---

### Task 5: Khung Innovus / Calibre / Tempus

Không chạy tool. Mỗi thư mục có `README.md` (tiếng Việt) mô tả luồng spec §6 và điều kiện bắt đầu; script chỉ là stub có `error` rõ ràng ở chỗ chưa làm.

- `innovus/README.md` + `innovus/tcl/chip_top.tcl` (stub): đọc LEF tech 1x, std cell, SRAM, `top_soc.lef` (abstract mcu_v2), `asap7_iolib.lef`; `chip_top.v`, `chip_top.io`; `floorPlan -d 1270.08 1270.08`; đặt `u_core` cố định ở giữa; `addIoFiller -cell {IO_FILL4 IO_FILL2 IO_FILL1}`; `globalNetConnect` VDD/VDDIO/VSS; core ring quanh `top_soc` nối chân trong của `IO_VDD`/`IO_VSS`; route tín hiệu; `streamOut -merge`. Stub dừng (`error`) khi chưa có `top_soc.lef`/GDS của core.
- `calibre/Makefile` + `calibre/project_setup.tcl` theo kiểu `Risc_V/calibre`: `CAL_SCRIPTS` trỏ về `mcu/calibre/scripts`, `include ../../mcu/calibre/Makefile` (CAL_ROOT = thư mục này), `HGVAR_LVS_EXTRA_POWER` mặc định `VDDIO`, thêm `asap7_iolib.cdl` vào CDL, SRAM vẫn LVS BOX. `project_setup.tcl` dừng bằng `error` (chưa hoàn thiện).
- `tempus/README.md`: SDC ở chân PAD (`set_input_delay`/`set_output_delay`), đủ SPEF của `chip_top` và `top_soc`, `.lib` IO là ước lượng (không dùng làm kết luận signoff).

**Assertion:** không có test tool; chỉ kiểm bằng tay rằng file tồn tại và stub `error` khi thiếu đầu vào.

---

### Task 6: Kiểm tra cuối

- `python -I -m pytest -q Asap7/run_workspace/chip_v2/tests` qua.
- Sinh thật, commit cả `io_assign.csv`, `chip_top.v`, `chip_top.io`, generator, test và các khung:
  `chip_v2: io_assign.csv, gen_chip_top.py -> chip_top.v / chip_top.io (plan 2)`
- Báo cáo: số pad mỗi cạnh, số filler mỗi cạnh, các chỗ code khác plan cùng lý do.
- Việc của người dùng trên máy Linux (sau khi core mcu_v2 sạch): hoàn thiện `innovus/tcl/chip_top.tcl`, chạy Calibre/Tempus.

---

## Rủi ro

| Rủi ro | Cách xử lý |
|---|---|
| Pin core chỉ ở cạnh trên/dưới; PA cần cả `pad_in` (dưới) và `pad_out/pad_oe` (trên) | Chấp nhận dây dài vòng qua core ở bước route; nếu timing/route xấu thì gán lại pin core cho ngữ cảnh chip (chạy lại core, ngoài phạm vi) |
| Innovus đọc chân nguồn nối tường minh trong netlist | README Innovus ghi thêm `globalNetConnect` cho 3 net; nếu Innovus không nhận `inout VDD/VDDIO/VSS` thì bỏ các chân nguồn khỏi netlist (một cờ của generator) |
| Chân nguồn của pad nguồn là một PORT gồm ring M8 + bond pad M9/Pad (plan 1c khác plan, mục 4) | Kiểm `sroute -padPin` khi làm Innovus |
| Port `top_soc` đổi (sửa RTL) | Generator parse lại mỗi lần; assertion 3 bắt bit thiếu/thừa trong CSV |

---

## Kết quả (2026-12-18)

Đã triển khai Task 1–5; `python -I -m pytest -q Asap7/run_workspace/chip_v2/tests`: 39 passed.

- Bố trí: S 17 pad (VDDIO×2, VDD, VSS×3, RTC_CLK RST_N TCK TRST_N CLK TMS TDI TDO, PA0–2), E 16 (PA3–14), N 17 (PA15–25), W 16 (FLASH_IO3–0, FLASH_CS_N, FLASH_SCK, PA31–26). Chuỗi tín hiệu dài nhất quanh vòng 7.
- Filler: S 0, E 14 × `IO_FILL1` (14 khe 4.32 µm, 3 khe trống), N 0, W 14.
- `chip_top.v`: 66 pad + 4 corner + `u_tie_sdram_dq` + `u_core`; port chip = 46 tín hiệu + `VDD VDDIO VSS`.

**Khác plan:**
1. Plan không nói rõ cách chia 14 ô dư cho 17 khe: công thức ⌊⌋ cho mỗi khe 0 hoặc 1 ô (4.32 µm), nên mọi filler là `IO_FILL1`. Đúng lưới, ring liền; nếu muốn khe gom lại (ít filler hơn) thì đổi `gaps()`.
2. Thêm `README.md` ở `chip_v2/`. Calibre dùng lại `mcu_v2/calibre` (không phải `mcu/calibre` như Risc_V) vì `chip_top` bọc core mcu_v2.
