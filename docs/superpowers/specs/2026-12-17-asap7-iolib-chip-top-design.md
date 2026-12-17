# Thư viện IO tự tạo cho ASAP7 và full chip `chip_top` (mcu_v2)

Ngày: 2026-12-17. Trạng thái: thiết kế đã duyệt, chưa triển khai.

## 1. Bối cảnh và mục tiêu

ASAP7 không có thư viện IO: không có pad cell, corner, IO filler, ESD hay thiết bị
oxit dày. Tech LEF chỉ có lớp `Pad` (ROUTING, pitch 2.24 µm) và `V9`. Muốn làm
full chip thì phải tự tạo thư viện IO, rồi đặt core `top_soc` của mcu_v2 vào một
pad frame.

Mục tiêu:

1. Thư viện IO `asap7_iolib` gồm 4 view (GDS, LEF, `.lib`, CDL), sinh từ một nguồn
   tham số duy nhất. Mỗi cell sạch Calibre DRC và LVS ở mức cell.
2. Top mới `chip_top` = pad ring + `top_soc` (block cứng), P&R trên Innovus, sạch
   Calibre DRC/LVS full chip và qua Tempus.

Ngoài phạm vi: mô phỏng ESD (HBM/CDM), level shifting, IO điện áp cao, bond
diagram, package, sửa RTL của core.

## 2. Các quyết định đã chốt

| Mục | Quyết định |
|---|---|
| Mức chi tiết pad | Buffer và ESD thật bằng transistor ASAP7, có CDL để LVS kiểm cả bên trong pad |
| Danh sách IO | Mọi port của `top_soc` ra pad, **trừ SDRAM** |
| SDRAM | Giữ nguyên RTL/netlist core. Trong `chip_top`: output `sdram_*` để hở, `sdram_dq_i` buộc về 0 bằng `TIELOx1` |
| Nguồn pad ring | 3 net: VDD (core, phần nhận phía core), VDDIO (driver, ESD phía trên) và VSS chung. Cả VDD và VDDIO đều 0.7 V, không level shifter. Ground không tách được: deck LVS gán bulk mọi NMOS vào `psub` chung (`calibreLVS.rul` dòng 189), nên VSSIO riêng sẽ bị trích thành chập với VSS (quyết định 2026-12-17) |
| Kích thước pad | Pitch 60.48 µm (14 × 4.32), cao 120.96 µm (28 × 4.32), bond pad 50×50 µm, một hàng (wire-bond in-line). Mọi kích thước cell là bội của 4.32 µm = BCNN của lưới track 48/64/80 nm và lưới gate 54 nm, để track không bị lệch khi cell xếp sát nhau hoặc quay (đổi 2026-12-17) |
| Cách sinh | Python + `klayout.db`, chạy được trên Windows, kết quả đẩy sang máy Linux |

## 3. Bộ cell

| Cell | Chân | Dùng cho | Số lượng |
|---|---|---|---|
| `IO_IN` | PAD, Y | clk, rtc_clk, rst_n, tck, trst_n, tms, tdi | 7 |
| `IO_OUT` | PAD, A | tdo, flash_sck, flash_cs_n | 3 |
| `IO_BIDIR` | PAD, A, OE, Y | pad_in/out/oe[31:0], flash_io[3:0] | 36 |
| `IO_VDDIO` | PAD (nguồn) | khoảng 1 cho mỗi 8 pad tín hiệu | 6 |
| `IO_VDD` | PAD (nguồn) | mỗi cạnh 1 | 4 |
| `IO_VSS` | PAD (ground) | ground chung: 1 cạnh mỗi `IO_VDDIO` và 1 cạnh mỗi `IO_VDD` | 10 |
| `IO_CORNER` | — | 4 góc, 120.96×120.96 µm | 4 |
| `IO_FILL1` / `IO_FILL2` / `IO_FILL4` | — | lấp khe, rộng 4.32/8.64/17.28 µm (số = bội của 4.32 µm), cao 120.96 µm | tuỳ khe |

Tổng 66 pad, khoảng 17 pad mỗi cạnh. Cạnh die ≈ 17×60.48 + 2×120.96 = **1270.08 µm**
(= 294 × 4.32),
vùng trong khoảng 1028.16×1028.16 µm, còn core `top_soc` là 576×416 µm.

Mọi cell IO có 3 chân nguồn VDD, VDDIO (`USE POWER`) và VSS (`USE GROUND`) nằm
trên 3 ring.

Giới hạn kim loại dày: deck cấm M7, M8, M9 rộng hơn 2 µm (`M7.W.5`, `M8.W.5`,
`M9.W.5`). Mọi tấm rộng (bond pad, ring) trên các lớp này phải chia thành nhiều sọc
song song, mỗi sọc ≤ 2 µm. Lớp `Pad` không có giới hạn độ rộng.

## 4. Cấu trúc bên trong pad tín hiệu (60.48 × 120.96 µm)

Đi từ mép die (y = 0 của cell) vào phía core:

1. **Bond pad** 50×50 µm là một tấm liền trên lớp `Pad`. Bên dưới là các sọc M9
   rộng 2 µm, mỗi sọc có mảng `V9` 40×40 nm (khoảng cách ≥ 57 nm, được M9 và `Pad`
   bao ≥ 20 nm, theo `V9.*`). Các sọc M9 đi xuống qua V8…V4 tới mạch bên dưới.
   Đây là chân `PAD`.
2. **Vùng ESD**: GGNMOS (drain = PAD, gate/source = VSS, bulk = psub) và GDPMOS
   (drain = PAD, gate/source/bulk = VDDIO), nhiều finger, do `mos.py` sinh.
3. **Tầng ra** (chỉ `IO_OUT`, `IO_BIDIR`): một PMOS kéo lên VDDIO và một NMOS kéo
   xuống VSS, nhiều finger, do `mos.py` sinh. ASAP7 không có cell tristate nên
   tầng này phải tự vẽ.
4. **Predriver** (miền VDDIO): std cell ASAP7. Gate PMOS = NAND2(A, OE), gate
   NMOS = NOR2(A, OE_n). `OE_n` lấy từ một INV. Với `IO_OUT` thì OE nối cứng lên 1
   trong cell.
5. **3 ring** chạy ngang hết chiều rộng cell, trên M7/M8: VDDIO, VSS, VDD. Mỗi
   ring là nhiều sọc ≤ 2 µm. Pad, filler và corner đặt sát nhau thì ring tự nối
   liền.
6. **Phía core** (miền VDD): std cell `BUFx4` làm bộ nhận PAD → Y (cho `IO_IN`,
   `IO_BIDIR`). Chân `A`, `OE`, `Y` nằm ở mép trong (y = 120.96 µm), trên M4/M5.

Std cell trong pad đặt thành hàng std cell bình thường (cao 0.27 µm ở 1x). Hàng
thuộc miền VDDIO và hàng thuộc miền VDD có nwell riêng, cách nhau ít nhất bằng
khoảng cách giữa hai nwell khác điện thế theo deck.

Pad nguồn: bond pad nối thẳng xuống ring của net đó. `IO_VDDIO` và `IO_VDD` có
thêm một clamp ESD lớn (GGNMOS) từ net đó xuống VSS; `IO_VSS` không có clamp.
Corner và filler chỉ có 3 ring, cộng lớp đệm well/fill nếu deck đòi.

## 5. Generator

Thư mục `Asap7/Script/iolib/`. Output vào `Asap7/asap7/iolib/{gds,lef,lib,cdl}`.
Chỉ phụ thuộc `klayout.db`. Lệnh chạy: `python -I Script/iolib/gen_iolib.py`.

| File | Việc |
|---|---|
| `params.py` | Mọi con số: pitch, chiều cao, bond pad, y và độ rộng 3 ring, số finger ESD và tầng ra, vị trí chân phía core |
| `layers.py` | Số lớp GDS của ASAP7 (lấy từ layer map của PDK) và các luật DRC tối thiểu mà generator phải tuân theo |
| `mos.py` | Sinh NMOS/PMOS nhiều finger, gồm fin, gate, active, LISD/LIG, V0, M1, select/well, Vt. Công thức lớp chép từ std cell ASAP7 |
| `cells.py` | Lắp từng cell thành một mô hình chung trong bộ nhớ: shape, pin, instance std cell, thiết bị MOS |
| `write_gds.py` | Mô hình → GDS. Std cell chỉ tham chiếu theo tên; khi Innovus `streamOut -merge` thì bản trùng tên bị bỏ (IMPOGDS-4004), nên luôn dùng bản std cell gốc |
| `write_lef.py` | Mô hình → LEF: `SITE IOSite`, `CLASS PAD INPUT/OUTPUT/INOUT/POWER`, `CLASS PAD SPACER` (filler), `CLASS ENDCAP` (corner), OBS cho vùng có mạch |
| `write_cdl.py` | Mô hình → `.SUBCKT` gồm instance std cell và MOS (nfin, l) theo đúng quy ước CDL của ASAP7 |
| `write_lib.py` | `.lib` ghép từ timing của std cell (BUFx4, NAND2, NOR2, INV) cộng tải RC ước lượng của tầng ra và bond pad. Có ghi chú rằng đây là ước lượng, chưa characterize |
| `check_iolib.py` | Tự kiểm: tên chân khớp giữa LEF, nhãn GDS và CDL; toạ độ trên lưới chế tạo; ring nối liền khi hai cell đặt sát nhau |
| `gen_iolib.py` | Chạy tuần tự các bước trên, và sinh thêm GDS thử `iolib_ring_test` |

Luồng: `params` → mô hình cell → 4 view → `check_iolib` → Calibre.

## 6. Full chip `chip_top`

Thư mục `run_workspace/chip_v2/` gồm `innovus/`, `calibre/`, `tempus/`. Thư mục này
dùng lại script của mcu_v2 qua biến `CAL_ROOT`, giống Risc_V.

**Bảng gán IO `io_assign.csv`**: các cột tín hiệu, loại pad, cạnh, thứ tự. Đây là
nguồn duy nhất cho cả netlist lẫn file IO.

**`gen_chip_top.py`** đọc bảng đó và danh sách port của `top_soc`, rồi sinh:

- `chip_top.v`: mỗi bộ ba `pad_in[i]/pad_out[i]/pad_oe[i]` nối vào Y/A/OE của một
  `IO_BIDIR`, tương tự `flash_io_i/o/oe`. Các port SDRAM xử lý như mục 2. Thêm các
  pad nguồn và corner.
- `chip_top.io`: file IO cho Innovus.

**Innovus:**

1. Đọc LEF tech, std cell, SRAM, `top_soc.lef` (abstract của mcu_v2) và
   `iolib.lef`; đọc `chip_top.v`, `chip_top.io`.
2. `floorPlan -d 1270.08 1270.08`, đặt `top_soc` cố định ở giữa, `addIoFiller`.
3. Nguồn: ring của pad tự nối liền. Chân trong của `IO_VDD`/`IO_VSS` nối vào một
   core ring quanh `top_soc`, ring đó nối vào chân PG M8/M9 của `top_soc`.
   VDDIO chỉ nằm trong pad ring.
4. Route khoảng 46 dây tín hiệu giữa pad và `top_soc`; tầng top chỉ thêm tie cell.
5. `streamOut` merge GDS của std cell, SRAM, `top_soc` và iolib.

**Signoff:** Calibre DRC và LVS full chip (khai thêm VDDIO là net power qua
`LVS_EXTRA_POWER` đã có sẵn trong `run_lvs.sh`; SRAM vẫn để LVS BOX), rồi Tempus với SDC ở chân PAD
(`set_input_delay` / `set_output_delay`) và đủ SPEF của cả `chip_top` lẫn `top_soc`.

## 7. Thứ tự kiểm tra

Mỗi bước phải sạch mới sang bước sau.

1. Cell ESD từ `mos.py` đứng riêng: Calibre DRC sạch, LVS khớp CDL.
2. Từng cell IO: DRC và LVS mức cell.
3. `check_iolib.py` PASS.
4. `iolib_ring_test` (4 corner, filler và mỗi loại pad một cái, ghép thành vòng):
   DRC sạch ở chỗ các cell giáp nhau, ring nối liền.
5. `chip_top`: DRC/LVS full chip sạch, Tempus PASS.

Phụ thuộc: bước 5 cần core mcu_v2 đã sạch DRC/LVS (sinh lại macro OpenFinRAM và
chạy lại core). Bước 1–4 làm được ngay, song song với việc đó.

## 8. Rủi ro

| Rủi ro | Cách xử lý |
|---|---|
| Luật `V9`/`Pad`/M9 (đã đọc 2026-12-17: V9 chỉ 40×40, 40×120, 120×40 nm; M7–M9 tối đa 2 µm) | Ghi các luật vào `layers.py`; bond pad và ring dùng sọc ≤ 2 µm |
| Khoảng cách well theo deck chỉ là `WELL.S.1/S.2` (108/54 nm), không có luật riêng cho hai nwell khác điện thế | Vẫn để khe giữa nwell VDDIO và nwell VDD là một tham số trong `params.py`, mặc định rộng hơn luật (≥ 1 hàng std cell) |
| MOS vẽ bằng script vi phạm luật FinFET (fin/gate grid, LISD, gate cut) | `mos.py` chép công thức từ std cell, và là thứ đầu tiên phải qua Calibre (bước 1) |
| `.lib` chỉ là ước lượng | Ghi rõ trong `.lib` và trong báo cáo; không dùng timing IO làm kết luận signoff |
| Calibre LVS không nhận diode | ESD dùng MOS nối kiểu diode (GGNMOS/GDPMOS), không dùng thiết bị diode |
