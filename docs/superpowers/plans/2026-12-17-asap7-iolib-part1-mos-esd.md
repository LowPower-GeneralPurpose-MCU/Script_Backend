# ASAP7 IO library — Phần 1a: generator nền, hàng MOS và cell ESD thử — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Sinh bằng Python + KLayout hai cell ESD thử (`ESD_N_TEST`: GGNMOS, `ESD_P_TEST`: GDPMOS) ở dạng GDS + CDL, và cho chúng qua Calibre DRC sạch và LVS CORRECT trên máy Linux. Đây là bước 1 trong mục 7 của spec.

**Architecture:** Một mô hình cell chung trong bộ nhớ (`model.py`) được `mos.py` điền vào theo công thức lớp chép từ `INVx1_ASAP7_75t_R`. Từ mô hình đó, `write_gds.py` và `write_cdl.py` sinh hai view, nên tên chân không thể lệch nhau. Kiểm tra cục bộ bằng pytest (hình học so với INVx1, nối điện bằng union-find trên kim loại/via). Kiểm tra thật bằng Calibre qua thư mục `run_workspace/iolib/calibre/`, dùng lại bộ script của `mcu_v2/calibre` như Risc_V.

**Tech Stack:** Python 3 + `klayout.db` (đã có trên Windows), pytest 9, Calibre (máy Linux), Tcl/bash theo khung `pv/` của thầy.

**Spec:** `docs/superpowers/specs/2026-12-17-asap7-iolib-chip-top-design.md`.

**Ngoài phạm vi plan này (plan 1b, viết sau khi Task 9 qua):** bond pad, ring, hàng std cell trong pad, các cell `IO_*`, LEF, `.lib`, `check_iolib.py`, `iolib_ring_test`.

---

## Số liệu nền (đã đo 2026-12-17, dùng trong mọi task)

- GDS std cell ASAP7 1x: `dbu = 0.00025 µm` → **4 dbu = 1 nm**. Mọi toạ độ trong code là số nguyên dbu; công thức viết bằng nm rồi nhân 4.
- Số lớp (`asap7_TechLib_08.layermap`, `calibreDRC.rul` dòng 45–80): WELL 1, FIN 2, GATE 7, GCUT 10, ACTIVE 11, NSELECT 12, PSELECT 13, LIG 16, LISD 17, V0 18, M1 19, M2 20, V1 21, SDT 88, BOUNDARY 100. Nhãn chân: datatype 251 (`19/251` = M1 pin, `20/251` = M2 pin).
- Hình `INVx1_ASAP7_75t_R` (nm): rộng 162, cao 270; gate rộng 20 tại tâm 27 + 54k, y −5…275.5; 10 fin cao 7 tại y = 10 + 27i; ACTIVE N 46…116 × 27…108, P × 162…243; LISD rộng 24 tại tâm 54k; LIG 54…93 × 124…146; GCUT mép y −22…22 và 248…292, giữa 113…157 chỉ trên gate dummy; NSELECT nửa dưới, PSELECT và WELL nửa trên; rail M1 y −9…9 và 261…279.
- CDL ASAP7: `MM0 Y A VSS VSS nmos_rvt w=81.0n l=20n nfin=3` (w = 27 nm × nfin).
- Luật DRC dùng ở đây: M1/M2 rộng ≥ 18 nm, khoảng cách cạnh–cạnh ≥ 18 nm (cạnh > 36 nm), đầu–cạnh ≥ 25 nm; V1 phải nằm trong M1 và M2, M1 bao V1 ≥ 5 & 2 nm trên hai phía đối diện, M2 bao ≥ 5 & 5 nm.
- `TAPCELL_ASAP7_75t_R`: rộng 108 nm, nhãn VDD/VSS, **không có** `.SUBCKT` trong CDL của PDK (phải sinh stub rỗng).
- GDS std cell: Windows `D:/GITHUB_PROJECT/asap7sc7p5t_28/GDS/`, Linux `Asap7/asap7/asap7sc7p5t_28/GDS/` (submodule đầy đủ).

## Cấu trúc file

| File | Trách nhiệm |
|---|---|
| `Asap7/Script/iolib/__init__.py` | Đánh dấu package (rỗng) |
| `Asap7/Script/iolib/pdk.py` | Tìm GDS std cell của PDK, đường dẫn gốc `Asap7/` |
| `Asap7/Script/iolib/layers.py` | Hằng số dbu và bảng lớp GDS |
| `Asap7/Script/iolib/model.py` | `Box`, `Label`, `Device`, `Inst`, `CellModel` |
| `Asap7/Script/iolib/mos.py` | `mos_row()`: hàng NMOS hoặc PMOS nhiều finger |
| `Asap7/Script/iolib/connectivity.py` | Nối điện kim loại/via bằng union-find, tra net theo nhãn |
| `Asap7/Script/iolib/write_gds.py` | Mô hình → GDS (std cell chép từ GDS của PDK) |
| `Asap7/Script/iolib/write_cdl.py` | Mô hình → CDL |
| `Asap7/Script/iolib/gen_esd_test.py` | Sinh `ESD_N_TEST`, `ESD_P_TEST` vào `Asap7/asap7/iolib/test/` |
| `Asap7/Script/iolib/tests/conftest.py` | Đưa `Asap7/Script` vào `sys.path` |
| `Asap7/Script/iolib/tests/test_*.py` | Test pytest |
| `Asap7/run_workspace/iolib/calibre/Makefile` | `make drc` (dùng chung mcu_v2), `make lvs_cell` |
| `Asap7/run_workspace/iolib/calibre/project_setup.tcl` | Biến `HGVAR_*` cho cell thử |
| `Asap7/run_workspace/iolib/calibre/scripts/run_cell_lvs.sh` | LVS một cell với source là CDL |

Mọi lệnh pytest chạy từ `Asap7/Script`:

```powershell
cd D:\GITHUB_PROJECT\MCU_LowPower_GeneralPurpose\Script_Backend\Asap7\Script
python -m pytest iolib/tests -v
```

Mọi lệnh `git` chạy từ gốc repo `D:\GITHUB_PROJECT\MCU_LowPower_GeneralPurpose\Script_Backend`. Không thêm dòng `Co-Authored-By` vào commit.

---

### Task 1: Khung package, `pdk.py`, `layers.py`

**Files:**
- Create: `Asap7/Script/iolib/__init__.py`
- Create: `Asap7/Script/iolib/pdk.py`
- Create: `Asap7/Script/iolib/layers.py`
- Create: `Asap7/Script/iolib/tests/__init__.py`
- Create: `Asap7/Script/iolib/tests/conftest.py`
- Test: `Asap7/Script/iolib/tests/test_pdk.py`

- [ ] **Step 1: Tạo package rỗng và conftest**

`Asap7/Script/iolib/__init__.py` và `Asap7/Script/iolib/tests/__init__.py`: file rỗng.

`Asap7/Script/iolib/tests/conftest.py`:

```python
import sys
from pathlib import Path

# Asap7/Script vao sys.path de "import iolib" chay ca khi pytest goi tu noi khac.
sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
```

- [ ] **Step 2: Viết test thất bại**

`Asap7/Script/iolib/tests/test_pdk.py`:

```python
import klayout.db as db

from iolib.layers import DBU_UM, LAYERS, NM
from iolib.pdk import std_gds


def test_std_gds_found_and_unit_matches():
    path = std_gds("R")
    ly = db.Layout()
    ly.read(str(path))
    assert abs(ly.dbu - DBU_UM) < 1e-12
    assert NM == 4
    assert ly.cell("INVx1_ASAP7_75t_R") is not None


def test_layer_numbers_match_invx1():
    ly = db.Layout()
    ly.read(str(std_gds("R")))
    cell = ly.cell("INVx1_ASAP7_75t_R")
    used = set()
    for li in ly.layer_indices():
        if not cell.shapes(li).is_empty():
            info = ly.get_info(li)
            used.add((info.layer, info.datatype))
    for name in ("WELL", "FIN", "GATE", "GCUT", "ACTIVE", "NSELECT",
                 "PSELECT", "LIG", "LISD", "V0", "M1", "SDT", "BOUNDARY",
                 "M1_PIN"):
        assert LAYERS[name] in used, name
```

- [ ] **Step 3: Chạy để thấy thất bại**

Run: `python -m pytest iolib/tests/test_pdk.py -v`
Expected: FAIL, `ModuleNotFoundError: No module named 'iolib.layers'`

- [ ] **Step 4: Viết `layers.py` và `pdk.py`**

`Asap7/Script/iolib/layers.py`:

```python
"""Lop GDS cua ASAP7 (asap7_TechLib_08.layermap, calibreDRC.rul dong 45-80).

GDS std cell ASAP7 1x ghi dbu = 0.00025 um, tuc 4 dbu = 1 nm.  Moi toa do
trong iolib la so nguyen dbu theo dung don vi do, nen GDS iolib merge voi GDS
std cell ma khong doi ti le.
"""

DBU_UM = 0.00025
NM = 4  # dbu / nm

LAYERS = {
    "WELL": (1, 0),
    "FIN": (2, 0),
    "GATE": (7, 0),
    "GCUT": (10, 0),
    "ACTIVE": (11, 0),
    "NSELECT": (12, 0),
    "PSELECT": (13, 0),
    "LIG": (16, 0),
    "LISD": (17, 0),
    "V0": (18, 0),
    "M1": (19, 0),
    "M2": (20, 0),
    "V1": (21, 0),
    "SDT": (88, 0),
    "BOUNDARY": (100, 0),
    "M1_PIN": (19, 251),
    "M2_PIN": (20, 251),
}

# Lop nhan -> lop kim loai ma nhan gan vao.
PIN_OF = {"M1_PIN": "M1", "M2_PIN": "M2"}
```

`Asap7/Script/iolib/pdk.py`:

```python
"""Duong dan PDK ASAP7 dung chung cho iolib."""
import os
from pathlib import Path

HERE = Path(__file__).resolve().parent
ASAP7 = HERE.parents[1]  # .../Script_Backend/Asap7


def std_gds(vt="R"):
    """GDS std cell ASAP7 (vt = "R" hoac "L").

    Thu lan luot: bien moi truong IOLIB_STD_GDS_<vt>, submodule tren may Linux
    (Asap7/asap7/asap7sc7p5t_28/GDS), ban clone tren may Windows.
    """
    name = f"asap7sc7p5t_28_{vt}_220121a.gds"
    candidates = [
        os.environ.get(f"IOLIB_STD_GDS_{vt}", ""),
        str(ASAP7 / "asap7" / "asap7sc7p5t_28" / "GDS" / name),
        str(Path("D:/GITHUB_PROJECT/asap7sc7p5t_28/GDS") / name),
    ]
    for c in candidates:
        if c and Path(c).is_file():
            return Path(c)
    raise FileNotFoundError(
        f"khong thay {name}; dat IOLIB_STD_GDS_{vt}=<duong dan>. Da thu: "
        + ", ".join(c for c in candidates if c))
```

- [ ] **Step 5: Chạy lại để thấy qua**

Run: `python -m pytest iolib/tests/test_pdk.py -v`
Expected: `2 passed`

- [ ] **Step 6: Commit**

```powershell
git add Asap7/Script/iolib
git commit -m "iolib: package skeleton, ASAP7 layer table, PDK GDS lookup"
```

---

### Task 2: Mô hình cell `model.py`

**Files:**
- Create: `Asap7/Script/iolib/model.py`
- Test: `Asap7/Script/iolib/tests/test_model.py`

- [ ] **Step 1: Viết test thất bại**

`Asap7/Script/iolib/tests/test_model.py`:

```python
import pytest

from iolib.model import Box, CellModel, Device, Inst


def test_box_rejects_unknown_layer_and_empty_box():
    with pytest.raises(ValueError):
        Box("NOPE", 0, 0, 1, 1)
    with pytest.raises(ValueError):
        Box("M1", 0, 0, 0, 5)


def test_cell_model_collects_shapes():
    m = CellModel("X", 100, 200, ports=["A", "VSS"])
    m.box("M1", 0, 0, 10, 20)
    m.box("M2", 0, 0, 10, 20)
    m.label("M1_PIN", 5, 5, "A")
    assert [b.layer for b in m.on("M1")] == ["M1"]
    assert m.labels[0].text == "A"


def test_device_cdl_line_matches_asap7_style():
    d = Device("MM0", "nmos_rvt", d="Y", g="A", s="VSS", b="VSS", nfin=3)
    assert d.cdl() == "MM0 Y A VSS VSS nmos_rvt w=81n l=20n nfin=3"


def test_inst_net_lookup():
    i = Inst("TAPCELL_ASAP7_75t_R", "tap0", 0, 0, (("VDD", "VDD"), ("VSS", "G")))
    assert i.net("VSS") == "G"
    with pytest.raises(KeyError):
        i.net("A")
```

- [ ] **Step 2: Chạy để thấy thất bại**

Run: `python -m pytest iolib/tests/test_model.py -v`
Expected: FAIL, `ModuleNotFoundError: No module named 'iolib.model'`

- [ ] **Step 3: Viết `model.py`**

`Asap7/Script/iolib/model.py`:

```python
"""Mo hinh cell chung: moi writer (GDS, CDL, sau nay LEF/.lib) doc tu day."""
from dataclasses import dataclass, field

from .layers import LAYERS


@dataclass(frozen=True)
class Box:
    layer: str
    x0: int
    y0: int
    x1: int
    y1: int

    def __post_init__(self):
        if self.layer not in LAYERS:
            raise ValueError(f"lop la: {self.layer}")
        if not (self.x0 < self.x1 and self.y0 < self.y1):
            raise ValueError(f"hop rong: {self}")


@dataclass(frozen=True)
class Label:
    layer: str
    x: int
    y: int
    text: str


@dataclass(frozen=True)
class Device:
    name: str
    model: str
    d: str
    g: str
    s: str
    b: str
    nfin: int

    def cdl(self):
        return (f"{self.name} {self.d} {self.g} {self.s} {self.b} {self.model}"
                f" w={27 * self.nfin}n l=20n nfin={self.nfin}")


@dataclass(frozen=True)
class Inst:
    cell: str
    name: str
    x: int
    y: int
    nets: tuple  # ((port, net), ...)

    def net(self, port):
        for p, n in self.nets:
            if p == port:
                return n
        raise KeyError(f"{self.name}: khong noi chan {port}")


@dataclass
class CellModel:
    name: str
    width: int
    height: int
    ports: list
    boxes: list = field(default_factory=list)
    labels: list = field(default_factory=list)
    devices: list = field(default_factory=list)
    insts: list = field(default_factory=list)

    def box(self, layer, x0, y0, x1, y1):
        self.boxes.append(Box(layer, x0, y0, x1, y1))

    def label(self, layer, x, y, text):
        if layer not in LAYERS:
            raise ValueError(f"lop la: {layer}")
        self.labels.append(Label(layer, x, y, text))

    def on(self, layer):
        return [b for b in self.boxes if b.layer == layer]
```

- [ ] **Step 4: Chạy để thấy qua**

Run: `python -m pytest iolib/tests/test_model.py -v`
Expected: `4 passed`

- [ ] **Step 5: Commit**

```powershell
git add Asap7/Script/iolib/model.py Asap7/Script/iolib/tests/test_model.py
git commit -m "iolib: shared in-memory cell model (boxes, labels, devices, instances)"
```

---

### Task 3: `mos.py` — hàng MOS, FEOL khớp đúng INVx1

**Files:**
- Create: `Asap7/Script/iolib/mos.py`
- Test: `Asap7/Script/iolib/tests/test_mos_feol.py`

Test so hình học của `mos_row(nf=1)` với `INVx1_ASAP7_75t_R` lớp theo lớp: các lớp phủ cả cell phải trùng hoàn toàn, các lớp ACTIVE/LISD/SDT chỉ so nửa của loại transistor đó. Nếu test này qua, transistor do script vẽ có cùng hình với transistor của std cell đã sạch DRC.

- [ ] **Step 1: Viết test thất bại**

`Asap7/Script/iolib/tests/test_mos_feol.py`:

```python
import klayout.db as db
import pytest

from iolib.layers import LAYERS, NM
from iolib.mos import mos_row
from iolib.pdk import std_gds

FULL = ("FIN", "GATE", "GCUT", "NSELECT", "PSELECT", "WELL", "LIG", "BOUNDARY")
HALF = ("ACTIVE", "LISD", "SDT")


def _ref_region(cell_name, layer):
    ly = db.Layout()
    ly.read(str(std_gds("R")))
    li = ly.find_layer(*LAYERS[layer])
    return db.Region(ly.cell(cell_name).begin_shapes_rec(li)).merged()


def _model_region(model, layer):
    r = db.Region()
    for b in model.on(layer):
        r.insert(db.Box(b.x0, b.y0, b.x1, b.y1))
    return r.merged()


def _row(kind):
    if kind == "n":
        return mos_row("T", "n", 1, gate="A", drain="Y", source="VSS",
                       rail_bot="VSS", rail_top="VDD")
    return mos_row("T", "p", 1, gate="A", drain="Y", source="VDD",
                   rail_bot="VSS", rail_top="VDD")


@pytest.mark.parametrize("layer", FULL)
@pytest.mark.parametrize("kind", ["n", "p"])
def test_full_layers_match_invx1(kind, layer):
    got = _model_region(_row(kind), layer)
    ref = _ref_region("INVx1_ASAP7_75t_R", layer)
    assert (got ^ ref).is_empty(), f"{layer}: {got ^ ref}"


@pytest.mark.parametrize("layer", HALF)
@pytest.mark.parametrize("kind", ["n", "p"])
def test_half_layers_match_invx1(kind, layer):
    half = (db.Box(-400, -400, 2000, 135 * NM) if kind == "n"
            else db.Box(-400, 135 * NM, 2000, 2000))
    got = _model_region(_row(kind), layer) & db.Region(half)
    ref = _ref_region("INVx1_ASAP7_75t_R", layer) & db.Region(half)
    assert (got ^ ref).is_empty(), f"{layer}: {got ^ ref}"


def test_only_one_device_type_has_active():
    r = _model_region(_row("n"), "ACTIVE")
    assert (r & db.Region(db.Box(-400, 135 * NM, 2000, 2000))).is_empty()


@pytest.mark.parametrize("nf", [1, 2, 8])
def test_width_and_nfin(nf):
    m = mos_row("T", "n", nf, gate="A", drain="Y", source="VSS",
                rail_bot="VSS", rail_top="VDD")
    assert m.width == (nf + 2) * 54 * NM
    assert m.height == 270 * NM
    assert [d.nfin for d in m.devices] == [3 * nf]


def test_rejects_bad_arguments():
    with pytest.raises(ValueError):
        mos_row("T", "x", 1, gate="A", drain="Y", source="VSS",
                rail_bot="VSS", rail_top="VDD")
    with pytest.raises(ValueError):
        mos_row("T", "n", 0, gate="A", drain="Y", source="VSS",
                rail_bot="VSS", rail_top="VDD")
    with pytest.raises(ValueError):  # source NMOS phai la rail duoi
        mos_row("T", "n", 1, gate="A", drain="Y", source="VDD",
                rail_bot="VSS", rail_top="VDD")
```

- [ ] **Step 2: Chạy để thấy thất bại**

Run: `python -m pytest iolib/tests/test_mos_feol.py -v`
Expected: FAIL, `ModuleNotFoundError: No module named 'iolib.mos'`

- [ ] **Step 3: Viết `mos.py` đầy đủ (FEOL + nối kim loại)**

Phần nối kim loại viết luôn ở đây vì nằm trong cùng một hàm; Task 4 mới kiểm nó.

`Asap7/Script/iolib/mos.py`:

```python
"""Hang MOS nhieu finger cao 1 hang std cell (270 nm), cong thuc lop chep tu
INVx1_ASAP7_75t_R.  So sanh tung lop o tests/test_mos_feol.py.

kind "n": chi co ACTIVE nua duoi (NMOS); kind "p": chi co ACTIVE nua tren
(PMOS).  NSELECT/PSELECT/WELL/FIN/GATE giong het std cell nen hang nay dat
canh std cell / TAPCELL nhu mot cell binh thuong.

Gate k = 0 va k = nf+1 la gate dummy o mep; k = 1..nf la gate that (pitch
54 nm, moi finger 3 fin).  LISD k = 1..nf+1 nam giua cac gate: k le = source
(noi xuong rail qua V0), k chan = drain (V0 -> M1 stub -> V1 -> bus M2).
Moi gate noi chung bang mot dai LIG; V0 o dau trai cua dai LIG dua gate len M1.
"""
from .layers import NM
from .model import CellModel, Device

CPP = 54   # nm, gate pitch
H = 270    # nm, chieu cao hang


def _b(m, layer, x0, y0, x1, y1):
    m.box(layer, round(x0 * NM), round(y0 * NM), round(x1 * NM), round(y1 * NM))


def _ports(*nets):
    out = []
    for n in nets:
        if n not in out:
            out.append(n)
    return out


def mos_row(name, kind, nf, *, gate, drain, source, rail_bot, rail_top,
            gate_tie=None):
    """Tra ve CellModel cua mot hang NMOS (kind "n") hoac PMOS (kind "p").

    gate_tie: None = gate ra chan M1 rieng (nhan `gate`);
              "bot" / "top" = noi gate thang vao rail duoi / tren (ESD).
    """
    if kind not in ("n", "p"):
        raise ValueError(f"kind phai la 'n' hoac 'p': {kind}")
    if nf < 1:
        raise ValueError(f"nf phai >= 1: {nf}")
    if kind == "n" and source != rail_bot:
        raise ValueError("source NMOS phai la rail duoi (VSS)")
    if kind == "p" and source != rail_top:
        raise ValueError("source PMOS phai la rail tren")
    if gate_tie not in (None, "bot", "top"):
        raise ValueError(f"gate_tie la: {gate_tie}")
    if gate_tie == "bot" and gate != rail_bot:
        raise ValueError("gate_tie='bot' nhung gate khac rail duoi")
    if gate_tie == "top" and gate != rail_top:
        raise ValueError("gate_tie='top' nhung gate khac rail tren")

    W = (nf + 2) * CPP
    m = CellModel(name, W * NM, H * NM,
                  ports=_ports(drain, gate, rail_bot, rail_top))

    # ---- FEOL chung, giong std cell --------------------------------------
    _b(m, "BOUNDARY", 0, 0, W, H)
    for i in range(10):
        _b(m, "FIN", 0, 10 + 27 * i, W, 17 + 27 * i)
    for k in range(nf + 2):
        c = 27 + CPP * k
        _b(m, "GATE", c - 10, -5, c + 10, 275.5)
    _b(m, "GCUT", 0, -22, W, 22)
    _b(m, "GCUT", 0, 248, W, 292)
    _b(m, "GCUT", 0, 113, CPP, 157)
    _b(m, "GCUT", W - CPP, 113, W, 157)
    _b(m, "NSELECT", 0, 0, W, 135)
    _b(m, "PSELECT", 0, 135, W, H)
    _b(m, "WELL", 0, 135, W, H)

    # ---- Active + LISD + SDT ---------------------------------------------
    if kind == "n":
        ay0, ay1 = 27, 108          # active N
        src_y = (0, 108)            # LISD source cham rail duoi
        rail_v0 = (-9, 9)
        via_y = (58, 76)            # V0/V1 tren drain
        stub_y = (36, 108)          # M1 drain, cach rail 27 nm (>= 25 dau-canh)
    else:
        ay0, ay1 = 162, 243
        src_y = (162, 270)
        rail_v0 = (261, 279)
        via_y = (193, 211)
        stub_y = (162, 234)
    _b(m, "ACTIVE", CPP - 8, ay0, CPP * (nf + 1) + 8, ay1)

    drains = []
    for k in range(1, nf + 2):
        x = CPP * k
        _b(m, "SDT", x - 12, ay0, x + 12, ay1)
        if k % 2:  # source
            _b(m, "LISD", x - 12, src_y[0], x + 12, src_y[1])
            _b(m, "V0", x - 9, rail_v0[0], x + 9, rail_v0[1])
        else:      # drain
            _b(m, "LISD", x - 12, ay0, x + 12, ay1)
            _b(m, "V0", x - 9, via_y[0], x + 9, via_y[1])
            _b(m, "M1", x - 9, stub_y[0], x + 9, stub_y[1])
            _b(m, "V1", x - 9, via_y[0], x + 9, via_y[1])
            drains.append(x)

    # ---- Rail M1 (giong std cell) ------------------------------------------
    _b(m, "M1", 0, -9, W, 9)
    _b(m, "M1", 0, 261, W, 279)
    m.label("M1_PIN", W * NM // 2, 0, rail_bot)
    m.label("M1_PIN", W * NM // 2, H * NM, rail_top)

    # ---- Bus drain M2: M2 bao V1 dau/cuoi 5 nm ------------------------------
    _b(m, "M2", drains[0] - 14, via_y[0], drains[-1] + 14, via_y[1])
    m.label("M2_PIN", drains[0] * NM, (via_y[0] + via_y[1]) * NM // 2, drain)

    # ---- Gate: dai LIG qua moi gate that, V0 + M1 o dau trai ---------------
    g1 = 27 + CPP
    gn = 27 + CPP * nf
    _b(m, "LIG", g1 - 27, 124, gn + 12, 146)
    _b(m, "V0", 55, 126, 73, 144)
    if gate_tie == "bot":
        _b(m, "M1", 50, -9, 78, 146)
    elif gate_tie == "top":
        _b(m, "M1", 50, 124, 78, 279)
    else:
        _b(m, "M1", 50, 120, 78, 150)
        m.label("M1_PIN", 64 * NM, 135 * NM, gate)

    model = "nmos_rvt" if kind == "n" else "pmos_rvt"
    bulk = rail_bot if kind == "n" else rail_top
    m.devices.append(Device("MM0", model, d=drain, g=gate, s=source, b=bulk,
                            nfin=3 * nf))
    return m
```

- [ ] **Step 4: Chạy để thấy qua**

Run: `python -m pytest iolib/tests/test_mos_feol.py -v`
Expected: `27 passed` (8 lớp × 2 + 3 lớp × 2 + 1 + 3 + 1).

Nếu một lớp không khớp, thông báo in ra phần XOR (toạ độ dbu). Sửa hằng số trong `mos.py` theo số đo ở mục "Số liệu nền", không sửa test.

- [ ] **Step 5: Commit**

```powershell
git add Asap7/Script/iolib/mos.py Asap7/Script/iolib/tests/test_mos_feol.py
git commit -m "iolib: multi-finger MOS row, FEOL recipe verified against INVx1"
```

---

### Task 4: Nối điện kim loại/via (`connectivity.py`) và kiểm `mos_row`

**Files:**
- Create: `Asap7/Script/iolib/connectivity.py`
- Test: `Asap7/Script/iolib/tests/test_mos_nets.py`

- [ ] **Step 1: Viết test thất bại**

`Asap7/Script/iolib/tests/test_mos_nets.py`:

```python
import klayout.db as db
import pytest

from iolib.connectivity import net_at, nets_by_label
from iolib.layers import NM
from iolib.mos import mos_row


def _esd_n(nf):
    return mos_row("ESD_N", "n", nf, gate="VSS", drain="PAD", source="VSS",
                   rail_bot="VSS", rail_top="VDD", gate_tie="bot")


def _esd_p(nf):
    return mos_row("ESD_P", "p", nf, gate="VDD", drain="PAD", source="VDD",
                   rail_bot="VSS", rail_top="VDD", gate_tie="top")


@pytest.mark.parametrize("make", [_esd_n, _esd_p])
@pytest.mark.parametrize("nf", [1, 2, 8])
def test_esd_labels_are_three_distinct_nets(make, nf):
    nets = nets_by_label(make(nf))
    assert set(nets) == {"PAD", "VDD", "VSS"}
    assert len(set(nets.values())) == 3


@pytest.mark.parametrize("nf", [1, 2, 8])
def test_esd_n_gate_tied_to_vss(nf):
    m = _esd_n(nf)
    nets = nets_by_label(m)
    for k in range(1, nf + 1):          # moi gate that
        x = (27 + 54 * k) * NM
        assert net_at(m, "GATE", x, 200 * NM) == nets["VSS"]


@pytest.mark.parametrize("nf", [1, 2, 8])
def test_esd_p_gate_tied_to_vdd(nf):
    m = _esd_p(nf)
    nets = nets_by_label(m)
    for k in range(1, nf + 1):
        x = (27 + 54 * k) * NM
        assert net_at(m, "GATE", x, 200 * NM) == nets["VDD"]


def test_driver_gate_is_its_own_pin():
    m = mos_row("DRV_N", "n", 4, gate="NG", drain="PAD", source="VSS",
                rail_bot="VSS", rail_top="VDDIO")
    nets = nets_by_label(m)
    assert set(nets) == {"NG", "PAD", "VSS", "VDDIO"}
    assert len(set(nets.values())) == 4


@pytest.mark.parametrize("nf", [1, 8])
def test_metal_min_width_and_spacing(nf):
    m = _esd_n(nf)
    for layer in ("M1", "M2"):
        r = db.Region()
        for b in m.on(layer):
            r.insert(db.Box(b.x0, b.y0, b.x1, b.y1))
        r.merge()
        assert r.width_check(18 * NM).is_empty(), layer
        assert r.space_check(18 * NM).is_empty(), layer
```

- [ ] **Step 2: Chạy để thấy thất bại**

Run: `python -m pytest iolib/tests/test_mos_nets.py -v`
Expected: FAIL, `ModuleNotFoundError: No module named 'iolib.connectivity'`

- [ ] **Step 3: Viết `connectivity.py`**

`Asap7/Script/iolib/connectivity.py`:

```python
"""Noi dien chi qua kim loai / via / LIG (khong qua transistor).

Dung de test generator: hai nhan khac ten khong duoc chung net (chap), va
mot hinh can noi (gate ESD) phai cung net voi rail.  Khong thay Calibre LVS.
"""
import klayout.db as db

from .layers import PIN_OF

# Cap lop noi nhau khi chong len nhau.
CONNECT = {
    ("LISD", "V0"), ("LIG", "V0"), ("GATE", "LIG"),
    ("V0", "M1"), ("M1", "V1"), ("V1", "M2"),
}


def _nodes(model):
    regions = {}
    for b in model.boxes:
        regions.setdefault(b.layer, db.Region()).insert(
            db.Box(b.x0, b.y0, b.x1, b.y1))
    nodes = []
    for layer, r in regions.items():
        for poly in r.merged().each():
            nodes.append((layer, poly))
    return nodes


def _union_find(nodes):
    parent = list(range(len(nodes)))

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    for i, (la, pa) in enumerate(nodes):
        ra = db.Region(pa)
        for j in range(i + 1, len(nodes)):
            lb, pb = nodes[j]
            if (la, lb) in CONNECT or (lb, la) in CONNECT:
                if not ra.interacting(db.Region(pb)).is_empty():
                    parent[find(i)] = find(j)
    return find


def _locate(nodes, find, layer, x, y):
    probe = db.Region(db.Box(x - 1, y - 1, x + 1, y + 1))
    for i, (la, poly) in enumerate(nodes):
        if la == layer and not db.Region(poly).interacting(probe).is_empty():
            return find(i)
    raise LookupError(f"khong co hinh {layer} tai ({x}, {y})")


def nets_by_label(model):
    """{ten nhan: so net}; loi neu mot ten roi vao hai net (ho)."""
    nodes = _nodes(model)
    find = _union_find(nodes)
    out = {}
    for t in model.labels:
        net = _locate(nodes, find, PIN_OF[t.layer], t.x, t.y)
        if t.text in out and out[t.text] != net:
            raise AssertionError(f"nhan {t.text} nam tren hai net khac nhau")
        out[t.text] = net
    return out


def net_at(model, layer, x, y):
    nodes = _nodes(model)
    find = _union_find(nodes)
    return _locate(nodes, find, layer, x, y)
```

- [ ] **Step 4: Chạy để thấy qua**

Run: `python -m pytest iolib/tests/test_mos_nets.py -v`
Expected: `15 passed` (6 + 3 + 3 + 1 + 2).

Nếu `test_esd_labels_are_three_distinct_nets` báo ít hơn 3 net: có chập. Gọi `net_at` cho từng drain stub M1 để tìm hình chạm rail.

- [ ] **Step 5: Commit**

```powershell
git add Asap7/Script/iolib/connectivity.py Asap7/Script/iolib/tests/test_mos_nets.py
git commit -m "iolib: metal/via connectivity check; ESD rows keep PAD/VDD/VSS apart"
```

---

### Task 5: `write_gds.py`

**Files:**
- Create: `Asap7/Script/iolib/write_gds.py`
- Test: `Asap7/Script/iolib/tests/test_write_gds.py`

- [ ] **Step 1: Viết test thất bại**

`Asap7/Script/iolib/tests/test_write_gds.py`:

```python
import klayout.db as db
import pytest

from iolib.layers import DBU_UM, LAYERS
from iolib.model import CellModel, Inst
from iolib.mos import mos_row
from iolib.pdk import std_gds
from iolib.write_gds import write_gds

TAP = "TAPCELL_ASAP7_75t_R"


def test_roundtrip_with_std_cell_instance(tmp_path):
    row = mos_row("ROW", "n", 2, gate="VSS", drain="PAD", source="VSS",
                  rail_bot="VSS", rail_top="VDD", gate_tie="bot")
    top = CellModel("TOP", 432 + row.width, row.height, ports=["PAD"])
    top.insts.append(Inst(TAP, "tap0", 0, 0, (("VDD", "VDD"), ("VSS", "VSS"))))
    top.insts.append(Inst("ROW", "r0", 432, 0, ()))
    out = tmp_path / "t.gds"
    write_gds(out, "TOP", {"ROW": row, "TOP": top}, std_gds("R"))

    ly = db.Layout()
    ly.read(str(out))
    assert abs(ly.dbu - DBU_UM) < 1e-12
    names = {c.name for c in ly.each_cell()}
    assert {"TOP", "ROW", TAP} <= names
    assert ly.top_cell().name == "TOP"
    li = ly.find_layer(*LAYERS["M2_PIN"])
    texts = [s.text_string for s in ly.cell("ROW").shapes(li).each()]
    assert texts == ["PAD"]
    # TAPCELL chep nguyen tu PDK: cung so hinh tren M1
    ref = db.Layout()
    ref.read(str(std_gds("R")))
    m1 = ly.find_layer(*LAYERS["M1"])
    m1r = ref.find_layer(*LAYERS["M1"])
    assert ly.cell(TAP).shapes(m1).size() == ref.cell(TAP).shapes(m1r).size()


def test_unknown_cell_without_std_gds_fails(tmp_path):
    top = CellModel("TOP", 10, 10, ports=[])
    top.insts.append(Inst("NOPE", "x", 0, 0, ()))
    with pytest.raises(KeyError):
        write_gds(tmp_path / "t.gds", "TOP", {"TOP": top}, None)
```

- [ ] **Step 2: Chạy để thấy thất bại**

Run: `python -m pytest iolib/tests/test_write_gds.py -v`
Expected: FAIL, `ModuleNotFoundError: No module named 'iolib.write_gds'`

- [ ] **Step 3: Viết `write_gds.py`**

`Asap7/Script/iolib/write_gds.py`:

```python
"""Mo hinh -> GDS.  Instance tro toi cell khong co trong `models` duoc chep
nguyen tu GDS std cell cua PDK (khi Innovus streamOut -merge, ban trung ten
bi bo qua - IMPOGDS-4004 - nen chip van dung ban goc)."""
import klayout.db as db

from .layers import DBU_UM, LAYERS


def write_gds(path, top, models, std_gds_path):
    ly = db.Layout()
    ly.dbu = DBU_UM
    std = None
    if std_gds_path is not None:
        std = db.Layout()
        std.read(str(std_gds_path))
    made = {}

    def make(name):
        if name in made:
            return made[name]
        if name in models:
            m = models[name]
            cell = ly.create_cell(name)
            made[name] = cell
            for b in m.boxes:
                li = ly.layer(*LAYERS[b.layer])
                cell.shapes(li).insert(db.Box(b.x0, b.y0, b.x1, b.y1))
            for t in m.labels:
                li = ly.layer(*LAYERS[t.layer])
                cell.shapes(li).insert(db.Text(t.text, db.Trans(t.x, t.y)))
            for i in m.insts:
                child = make(i.cell)
                cell.insert(db.CellInstArray(child.cell_index(),
                                             db.Trans(i.x, i.y)))
            return cell
        if std is None or std.cell(name) is None:
            raise KeyError(f"cell {name} khong co trong models va GDS std cell")
        cell = ly.create_cell(name)
        cell.copy_tree(std.cell(name))
        made[name] = cell
        return cell

    make(top)
    ly.write(str(path))
```

- [ ] **Step 4: Chạy để thấy qua**

Run: `python -m pytest iolib/tests/test_write_gds.py -v`
Expected: `2 passed`

- [ ] **Step 5: Commit**

```powershell
git add Asap7/Script/iolib/write_gds.py Asap7/Script/iolib/tests/test_write_gds.py
git commit -m "iolib: GDS writer, std cells copied from the PDK GDS"
```

---

### Task 6: `write_cdl.py`

**Files:**
- Create: `Asap7/Script/iolib/write_cdl.py`
- Test: `Asap7/Script/iolib/tests/test_write_cdl.py`

- [ ] **Step 1: Viết test thất bại**

`Asap7/Script/iolib/tests/test_write_cdl.py`:

```python
import pytest

from iolib.model import CellModel, Inst
from iolib.mos import mos_row
from iolib.write_cdl import cdl_text

TAP = "TAPCELL_ASAP7_75t_R"


def _models():
    row = mos_row("ESD_N2", "n", 2, gate="VSS", drain="PAD", source="VSS",
                  rail_bot="VSS", rail_top="VDD", gate_tie="bot")
    top = CellModel("ESD_N_TEST", 432 + row.width, row.height,
                    ports=["PAD", "VDD", "VSS"])
    top.insts.append(Inst(TAP, "tap0", 0, 0, (("VSS", "VSS"), ("VDD", "VDD"))))
    top.insts.append(Inst("ESD_N2", "esd0", 432, 0,
                          (("PAD", "PAD"), ("VSS", "VSS"), ("VDD", "VDD"))))
    return {"ESD_N2": row, "ESD_N_TEST": top}


def test_cdl_children_first_ports_in_child_order():
    text = cdl_text(_models(), "ESD_N_TEST", stubs={TAP: ["VDD", "VSS"]})
    lines = [l for l in text.splitlines() if l and not l.startswith("*")]
    assert lines == [
        f".SUBCKT {TAP} VDD VSS",
        ".ENDS",
        ".SUBCKT ESD_N2 PAD VSS VDD",
        "MM0 PAD VSS VSS VSS nmos_rvt w=162n l=20n nfin=6",
        ".ENDS",
        ".SUBCKT ESD_N_TEST PAD VDD VSS",
        f"Xtap0 VDD VSS {TAP}",
        "Xesd0 PAD VSS VDD ESD_N2",
        ".ENDS",
    ]


def test_missing_port_connection_fails():
    models = _models()
    models["ESD_N_TEST"].insts[1] = Inst("ESD_N2", "esd0", 432, 0,
                                         (("PAD", "PAD"),))
    with pytest.raises(KeyError):
        cdl_text(models, "ESD_N_TEST", stubs={TAP: ["VDD", "VSS"]})
```

- [ ] **Step 2: Chạy để thấy thất bại**

Run: `python -m pytest iolib/tests/test_write_cdl.py -v`
Expected: FAIL, `ModuleNotFoundError: No module named 'iolib.write_cdl'`

- [ ] **Step 3: Viết `write_cdl.py`**

`Asap7/Script/iolib/write_cdl.py`:

```python
"""Mo hinh -> CDL.  `stubs` = cell std khong co .SUBCKT trong CDL cua PDK
(vd TAPCELL): sinh .SUBCKT rong de LVS khop, nhu v2lvs.tcl cua mcu_v2."""


def cdl_text(models, top, stubs=None):
    stubs = stubs or {}
    ports_of = {name: m.ports for name, m in models.items()}
    ports_of.update(stubs)
    order = []

    def visit(name):
        if name in order or name not in models:
            return
        for i in models[name].insts:
            visit(i.cell)
        order.append(name)

    visit(top)
    used_stubs = []
    for name in order:
        for i in models[name].insts:
            if i.cell in stubs and i.cell not in used_stubs:
                used_stubs.append(i.cell)

    out = ["* asap7_iolib - sinh boi Asap7/Script/iolib, khong sua tay"]
    for s in used_stubs:
        out += [f".SUBCKT {s} {' '.join(stubs[s])}", ".ENDS", ""]
    for name in order:
        m = models[name]
        out.append(f".SUBCKT {m.name} {' '.join(m.ports)}")
        for d in m.devices:
            out.append(d.cdl())
        for i in m.insts:
            if i.cell not in ports_of:
                raise KeyError(f"{i.name}: khong biet chan cua cell {i.cell}")
            nets = [i.net(p) for p in ports_of[i.cell]]
            out.append(f"X{i.name} {' '.join(nets)} {i.cell}")
        out += [".ENDS", ""]
    return "\n".join(out)


def write_cdl(path, models, top, stubs=None):
    with open(path, "w", newline="\n") as f:
        f.write(cdl_text(models, top, stubs))
```

- [ ] **Step 4: Chạy để thấy qua**

Run: `python -m pytest iolib/tests/test_write_cdl.py -v`
Expected: `2 passed`

- [ ] **Step 5: Commit**

```powershell
git add Asap7/Script/iolib/write_cdl.py Asap7/Script/iolib/tests/test_write_cdl.py
git commit -m "iolib: CDL writer with empty stubs for CDL-less std cells"
```

---

### Task 7: `gen_esd_test.py` và sinh hai cell thử

**Files:**
- Create: `Asap7/Script/iolib/gen_esd_test.py`
- Test: `Asap7/Script/iolib/tests/test_gen_esd_test.py`
- Output (commit): `Asap7/asap7/iolib/test/ESD_N_TEST.gds`, `ESD_N_TEST.cdl`, `ESD_P_TEST.gds`, `ESD_P_TEST.cdl`

Cell thử = `TAPCELL_ASAP7_75t_R` (nối well vào VDD và substrate vào VSS) đặt sát bên trái một hàng ESD 8 finger. Nhãn PAD/VDD/VSS chép lên cell top để LVS có tên port.

- [ ] **Step 1: Viết test thất bại**

`Asap7/Script/iolib/tests/test_gen_esd_test.py`:

```python
import klayout.db as db

from iolib.connectivity import nets_by_label
from iolib.gen_esd_test import NF, build, generate


def test_build_top_has_tap_then_row_and_three_ports():
    for kind in ("n", "p"):
        models, top = build(kind, NF)
        t = models[top]
        assert t.ports == ["PAD", "VDD", "VSS"]
        assert t.insts[0].cell == "TAPCELL_ASAP7_75t_R"
        assert t.insts[1].x == 108 * 4
        row = models[t.insts[1].cell]
        assert len(set(nets_by_label(row).values())) == 3


def test_generate_writes_gds_and_cdl(tmp_path):
    written = generate(tmp_path)
    assert sorted(p.name for p in written) == [
        "ESD_N_TEST.cdl", "ESD_N_TEST.gds", "ESD_P_TEST.cdl", "ESD_P_TEST.gds"]
    ly = db.Layout()
    ly.read(str(tmp_path / "ESD_N_TEST.gds"))
    assert ly.top_cell().name == "ESD_N_TEST"
    cdl = (tmp_path / "ESD_P_TEST.cdl").read_text()
    assert f"pmos_rvt w={27 * 3 * NF}n l=20n nfin={3 * NF}" in cdl
```

- [ ] **Step 2: Chạy để thấy thất bại**

Run: `python -m pytest iolib/tests/test_gen_esd_test.py -v`
Expected: FAIL, `ModuleNotFoundError: No module named 'iolib.gen_esd_test'`

- [ ] **Step 3: Viết `gen_esd_test.py`**

`Asap7/Script/iolib/gen_esd_test.py`:

```python
"""Sinh hai cell ESD thu cho Calibre (spec muc 7, buoc 1):
  ESD_N_TEST = TAPCELL + GGNMOS NF finger (gate/source = VSS, drain = PAD)
  ESD_P_TEST = TAPCELL + GDPMOS NF finger (gate/source = VDD, drain = PAD)
Chay:  python -I Asap7/Script/iolib/gen_esd_test.py [thu_muc_ra]
Mac dinh ghi vao Asap7/asap7/iolib/test/.
"""
import sys
from pathlib import Path

if __package__ in (None, ""):
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
    from iolib.layers import NM
    from iolib.model import CellModel, Inst
    from iolib.mos import mos_row
    from iolib.pdk import ASAP7, std_gds
    from iolib.write_cdl import write_cdl
    from iolib.write_gds import write_gds
else:
    from .layers import NM
    from .model import CellModel, Inst
    from .mos import mos_row
    from .pdk import ASAP7, std_gds
    from .write_cdl import write_cdl
    from .write_gds import write_gds

NF = 8
TAP = "TAPCELL_ASAP7_75t_R"
TAP_W = 108 * NM
OUT = ASAP7 / "asap7" / "iolib" / "test"


def build(kind, nf):
    if kind == "n":
        row = mos_row(f"ESD_N{nf}", "n", nf, gate="VSS", drain="PAD",
                      source="VSS", rail_bot="VSS", rail_top="VDD",
                      gate_tie="bot")
    else:
        row = mos_row(f"ESD_P{nf}", "p", nf, gate="VDD", drain="PAD",
                      source="VDD", rail_bot="VSS", rail_top="VDD",
                      gate_tie="top")
    name = f"ESD_{kind.upper()}_TEST"
    top = CellModel(name, TAP_W + row.width, row.height,
                    ports=["PAD", "VDD", "VSS"])
    top.insts.append(Inst(TAP, "tap0", 0, 0, (("VDD", "VDD"), ("VSS", "VSS"))))
    top.insts.append(Inst(row.name, "esd0", TAP_W, 0,
                          tuple((p, p) for p in row.ports)))
    for t in row.labels:  # nhan o top de LVS co ten port
        top.label(t.layer, t.x + TAP_W, t.y, t.text)
    return {row.name: row, name: top}, name


def generate(out_dir=OUT):
    out_dir = Path(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    written = []
    for kind in ("n", "p"):
        models, top = build(kind, NF)
        gds = out_dir / f"{top}.gds"
        cdl = out_dir / f"{top}.cdl"
        write_gds(gds, top, models, std_gds("R"))
        write_cdl(cdl, models, top, stubs={TAP: ["VDD", "VSS"]})
        written += [gds, cdl]
    return written


if __name__ == "__main__":
    for p in generate(sys.argv[1] if len(sys.argv) > 1 else OUT):
        print(p)
```

- [ ] **Step 4: Chạy toàn bộ test**

Run: `python -m pytest iolib/tests -v`
Expected: mọi test PASS (Task 1–7, tổng 54).

- [ ] **Step 5: Sinh file thật**

```powershell
cd D:\GITHUB_PROJECT\MCU_LowPower_GeneralPurpose\Script_Backend
python -I Asap7/Script/iolib/gen_esd_test.py
```

Expected: in 4 đường dẫn trong `Asap7\asap7\iolib\test\`.

- [ ] **Step 6: Commit (kể cả output, để máy Linux pull về)**

```powershell
git add Asap7/Script/iolib/gen_esd_test.py Asap7/Script/iolib/tests/test_gen_esd_test.py Asap7/asap7/iolib/test
git commit -m "iolib: ESD_N_TEST / ESD_P_TEST cells (GDS + CDL) for the first Calibre gate"
```

---

### Task 8: Thư mục Calibre cho iolib

**Files:**
- Create: `Asap7/run_workspace/iolib/calibre/Makefile`
- Create: `Asap7/run_workspace/iolib/calibre/project_setup.tcl`
- Create: `Asap7/run_workspace/iolib/calibre/scripts/run_cell_lvs.sh`

DRC dùng nguyên target `drc` của `mcu_v2/calibre/Makefile` (như Risc_V). LVS không đi qua `v2lvs` vì source đã là CDL: target mới `lvs_cell` gọi `run_cell_lvs.sh`. Script này giữ đúng khung `run_lvs.sh` của mcu_v2 (comment 4 lệnh trong deck, header `run.lvs.cal`, `INCLUDE` deck). `gen_env.tcl` chạy ở chế độ `drc` vẫn ghi đủ `LVS_DECK`, `GDS_PRECISION`, `CALIBRE`, `CORES`, `HYPER`, `DESIGN`, `GDS_FILE`, `LVS_EXTRA_POWER` vào `scripts/sourceme`.

- [ ] **Step 1: Viết `project_setup.tcl`**

`Asap7/run_workspace/iolib/calibre/project_setup.tcl`:

```tcl
############################################################
## Bien Calibre cho cell thu vien IO (asap7_iolib).  Cung khung pv/ cua thay
## (bien HGVAR_*): mcu_v2/calibre/scripts/gen_env.tcl doi chung thanh
## scripts/sourceme.  Cell chon bang IOLIB_CELL (Makefile: make ... CELL=...).
############################################################
set CAL_DIR   [file dirname [file normalize [info script]]]
set ASAP7_DIR [file normalize [file join $CAL_DIR .. .. ..]]

proc cal_env {name default_value} {
    if {[info exists ::env($name)] && $::env($name) ne ""} {
        return $::env($name)
    }
    return $default_value
}

set TOP [cal_env IOLIB_CELL ESD_N_TEST]
set HGVAR_DESIGN      $TOP
set HGVAR_CORES       [cal_env CAL_CORES 4]
set HGVAR_HYPER       [expr {[cal_env CAL_HYPER 1] ? "-hyper" : ""}]
set HGVAR_CALIBRE     [cal_env CALIBRE calibre]
set HGVAR_V2LVS       [cal_env V2LVS v2lvs]
set HGVAR_V2LVS_OPTS  [cal_env V2LVS_OPTS "-64 -sn"]

set IOLIB_TEST_DIR [file join $ASAP7_DIR asap7 iolib test]
set HGVAR_SIGNOFF_GDS \
    [file normalize [cal_env CAL_GDS [file join $IOLIB_TEST_DIR ${TOP}.gds]]]
# lvs_cell doc CDL truc tiep, khong co netlist Verilog / DEF.
set HGVAR_SIGNOFF_NETLIST_PWR ""
set HGVAR_SIGNOFF_DEF         [cal_env CAL_DEF ""]

set CAL_RUL_DIR [file join $ASAP7_DIR asap7 asap7sc7p5t_28 rul]
set HGVAR_DRC_RULE_FILE \
    [file normalize [cal_env CAL_DRC_DECK [file join $CAL_RUL_DIR calibreDRC.rul]]]
set HGVAR_LVS_RULE_FILE \
    [file normalize [cal_env CAL_LVS_DECK [file join $CAL_RUL_DIR calibreLVS.rul]]]
set HGVAR_DRC_MAX_RESULTS   [cal_env DRC_MAX_RESULTS 1000]
set HGVAR_DRC_EXCLUDE_CELLS ""
set HGVAR_LVS_EXTRA_POWER   VDDIO

set HGVAR_STDCELL_CDL {}
set HGVAR_SRAM_CDL    {}
set HGVAR_FLASH_CDL   {}
set HGVAR_STUB_LEFS   {}
set HGVAR_LVS_BOX     {}
set HGVAR_LVS_BOX_PHYS 0
set HGVAR_HCELL_LIST_FILE       hcell.list
set HGVAR_LVS_HCELL_LIST_APPEND {}
set HGVAR_LVS_HCELL_LIST_FILES  {}
```

- [ ] **Step 2: Viết `Makefile`**

`Asap7/run_workspace/iolib/calibre/Makefile`:

```make
# Calibre DRC / LVS cho cell thu vien IO tu tao (Asap7/Script/iolib).
# DRC dung chung Makefile + scripts cua mcu_v2/calibre (nhu Risc_V); LVS doc
# thang CDL do generator sinh, khong qua v2lvs.
#     cd Asap7/run_workspace/iolib/calibre && make drc CELL=ESD_N_TEST
#     cd Asap7/run_workspace/iolib/calibre && make lvs_cell CELL=ESD_N_TEST
# Offset luat track M4-M7 = 0: cell dat goc (0,0), khong co DEF.

CELL ?= ESD_N_TEST
export IOLIB_CELL := $(CELL)
export IOLIB_CDL  := $(abspath ../../../asap7/iolib/test/$(CELL).cdl)
export VAR_M4_YOFFSET ?= 0
export VAR_M5_XOFFSET ?= 0
export VAR_M6_YOFFSET ?= 0
export VAR_M7_XOFFSET ?= 0

CAL_SCRIPTS := $(abspath ../../mcu_v2/calibre/scripts)
DRC_DEFAULT_GROUPS ?= feol m1_m3 m4_m5 m6_m7 m8_m9

include ../../mcu_v2/calibre/Makefile

.PHONY: lvs_cell
lvs_cell:
	@/bin/mkdir -p logs reports
	tclsh $(CAL_SCRIPTS)/gen_env.tcl drc
	/bin/rm -rf run_lvs_cell && /bin/mkdir run_lvs_cell
	-cd run_lvs_cell && /bin/bash $(CURDIR)/scripts/run_cell_lvs.sh 2>&1 \
	    | tee ../logs/calibre_lvs_cell_$(CELL).log
```

- [ ] **Step 3: Viết `scripts/run_cell_lvs.sh`**

`Asap7/run_workspace/iolib/calibre/scripts/run_cell_lvs.sh`:

```bash
#!/bin/bash
# LVS mot cell thu vien IO.  Khung run_lvs.sh cua mcu_v2 (header run.lvs.cal +
# INCLUDE deck), nhung source = CDL do Asap7/Script/iolib sinh ($IOLIB_CDL).
# Chay trong run_lvs_cell/ (Makefile: make lvs_cell CELL=...).
source ../scripts/sourceme

if [ ! -s "$IOLIB_CDL" ]; then
    echo "ERROR: thieu CDL $IOLIB_CDL - chay python -I Asap7/Script/iolib/gen_esd_test.py"
    exit 1
fi
cp "$IOLIB_CDL" "$DESIGN.source.net"

# hcell: moi .SUBCKT co transistor (MM...), tru cell top.
awk -v top="$DESIGN" '/^\.SUBCKT/{n=$2} /^MM/{if (n != "" && n != top) print n" "n; n=""}' \
    "$DESIGN.source.net" | sort -u > hcell.list

# Deck ASAP7 tu khai LVS REPORT / POWER NAME / GROUND NAME / RECOGNIZE GATES:
# comment 4 lenh do roi khai lai o header (giong mcu_v2/calibre/scripts/run_lvs.sh).
deck=asap7_lvs.rul
tag='// [run_cell_lvs.sh]'
sed -E "s#^[[:space:]]*(LVS[[:space:]]+REPORT[[:space:]]+[^[:space:]]+[[:space:]]*\$|LVS[[:space:]]+(POWER|GROUND)[[:space:]]+NAME[[:space:]]|LVS[[:space:]]+RECOGNIZE[[:space:]]+GATES[[:space:]])#$tag &#" \
    "$LVS_DECK" > $deck
n=$(grep -cF "$tag" $deck)
if [ "$n" != 4 ]; then
    echo "ERROR: comment duoc $n/4 lenh trong $LVS_DECK - deck da doi, sua run_cell_lvs.sh"
    exit 1
fi

extra_pwr=""
for p in $LVS_EXTRA_POWER; do extra_pwr="$extra_pwr \"$p\""; done

cal=run.lvs.cal
echo "LAYOUT PRIMARY \"$DESIGN\""                       > $cal
echo "LAYOUT PATH \"$GDS_FILE\""                       >> $cal
echo "LAYOUT SYSTEM GDSII"                             >> $cal
echo "LAYOUT PRECISION $GDS_PRECISION"                 >> $cal
echo "LAYOUT MAGNIFY AUTO"                             >> $cal
echo "SOURCE PRIMARY \"$DESIGN\""                      >> $cal
echo "SOURCE PATH \"$PWD/$DESIGN.source.net\""         >> $cal
echo "SOURCE SYSTEM SPICE"                             >> $cal
echo "LVS REPORT \"$DESIGN.lvs.report\""               >> $cal
echo "ERC RESULTS DATABASE \"$DESIGN.erc.db\" ASCII"   >> $cal
echo "ERC SUMMARY REPORT \"$DESIGN.lvs.summary\" REPLACE HIER" >> $cal
echo "MASK SVDB DIRECTORY \"svdb\" QUERY"               >> $cal
echo "LVS POWER NAME \"VDD\" \"vdd!\" \"VDD!\"$extra_pwr" >> $cal
echo "LVS GROUND NAME \"VSS\" \"VSS!\" \"vss!\""       >> $cal
echo "LVS RECOGNIZE GATES ALL"                         >> $cal
echo "INCLUDE \"$PWD/$deck\""                          >> $cal

$CALIBRE -64 -lvs -hier -spice $DESIGN.extracted.net -turbo $CORES $HYPER \
    -hcell hcell.list $cal

if grep -q "#     CORRECT     #" "$DESIGN.lvs.report"; then
    echo "LVS_CELL $DESIGN: CORRECT"
else
    echo "LVS_CELL $DESIGN: INCORRECT - doc run_lvs_cell/$DESIGN.lvs.report"
fi
```

- [ ] **Step 4: Kiểm cú pháp bash trên Windows (Git Bash)**

Run: `bash -n D:/GITHUB_PROJECT/MCU_LowPower_GeneralPurpose/Script_Backend/Asap7/run_workspace/iolib/calibre/scripts/run_cell_lvs.sh`
Expected: không in gì, mã thoát 0. (`project_setup.tcl` và Makefile được kiểm khi chạy thật ở Task 9.)

- [ ] **Step 5: Commit**

```powershell
git add Asap7/run_workspace/iolib/calibre
git commit -m "iolib calibre: drc via shared mcu_v2 scripts, lvs_cell straight from generator CDL"
```

---

### Task 9: Cổng Calibre trên máy Linux (bước 1 của spec mục 7)

Task này chạy tay trên máy Linux (Calibre không có trên Windows). Kết quả quyết định viết tiếp plan 1b hay phải sửa `mos.py` trước.

- [ ] **Step 1: Đẩy code và kéo về máy Linux**

Trên Windows (cần người dùng đồng ý trước khi push):

```powershell
git push
```

Trên Linux:

```bash
cd ~/Desktop/Script_Backend && git pull
```

- [ ] **Step 2: DRC hai cell**

```bash
cd ~/Desktop/Script_Backend/Asap7/run_workspace/iolib/calibre
make drc CELL=ESD_N_TEST
make drc CELL=ESD_P_TEST
```

Expected: `reports/drc_summary.rpt` báo 0 kết quả cho mỗi cell. Nếu có lỗi, ghi tên rule và toạ độ. Lỗi ở fin/gate/active/LISD không nên xảy ra nếu Task 3 qua; lỗi còn lại sẽ nằm ở V0/M1/V1/M2/LIG do script tự thêm.

- [ ] **Step 3: LVS hai cell**

```bash
make lvs_cell CELL=ESD_N_TEST
make lvs_cell CELL=ESD_P_TEST
```

Expected: dòng cuối mỗi log là `LVS_CELL ESD_N_TEST: CORRECT` và `LVS_CELL ESD_P_TEST: CORRECT`.

- [ ] **Step 4: Ghi kết quả**

```bash
cd ~/Desktop/Script_Backend
git add Asap7/run_workspace/iolib/calibre/logs Asap7/run_workspace/iolib/calibre/reports
git commit -m "iolib: Calibre DRC/LVS results for ESD test cells"
git push
```

- [ ] **Step 5: Quyết định tiếp**

- Cả 4 lần chạy sạch: viết plan 1b (bond pad, ring, hàng std cell trong pad, các cell `IO_*`, LEF, `.lib`, `check_iolib.py`, `iolib_ring_test`).
- Có lỗi: sửa `mos.py` theo rule bị vi phạm, thêm một test pytest tái hiện đúng hình bị lỗi, rồi chạy lại Task 7 Step 5 và Task 9.
