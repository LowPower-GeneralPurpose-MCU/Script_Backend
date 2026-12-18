"""Sinh thu vien IO ASAP7 (10 cell) va vong IO thu.
Chay:  python -I Asap7/Script/iolib/gen_iolib.py [thu_muc_ra]
Mac dinh ghi vao Asap7/asap7/iolib/:
  asap7_iolib.gds / .cdl            10 cell IO + cell con IO_BONDPAD (khong top chung)
  asap7_iolib.lef                   SITE IOSite / CornerSite + 10 MACRO (chan tu mo hinh)
  asap7_iolib_{TT,SS,FF}.lib        Liberty UOC LUONG (chua characterize), tu bang
                                    NLDM std cell (std_timing.json) + RC tang ra / bond pad
  test/iolib_ring_test.gds / .cdl   vong 501.12 x 501.12 um: 4 corner, moi canh
                                    IO_BIDIR, IO_VDD, IO_VSS, IO_VDDIO + IO_FILL4
Dau ra tat dinh (GDS khong co dau thoi gian).  Cuoi cung chay check_iolib tren
cac file vua ghi; co loi thi dung (RuntimeError).
"""
import sys
from pathlib import Path

if __package__ in (None, ""):
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
    from iolib import cells, check_iolib, stdrow, write_lef, write_lib
    from iolib.model import CellModel, Inst
    from iolib.pdk import ASAP7, std_gds
    from iolib.write_cdl import write_cdl
    from iolib.write_gds import write_gds
else:
    from . import cells, check_iolib, stdrow, write_lef, write_lib
    from .model import CellModel, Inst
    from .pdk import ASAP7, std_gds
    from .write_cdl import write_cdl
    from .write_gds import write_gds

import klayout.db as db

UM = 4000
OUT = ASAP7 / "asap7" / "iolib"
RING = "iolib_ring_test"
DIE = 116 * 4320 * 4            # 501.12 um = 116 x 4.32 = 2 x 120.96 + 4 x 60.48 + 17.28
SIDE_CELLS = [("IO_BIDIR", cells.W_IO), ("IO_VDD", cells.W_IO), ("IO_VSS", cells.W_IO),
              ("IO_VDDIO", cells.W_IO), ("IO_FILL4", cells.SIZE["IO_FILL4"][0])]
SUPPLY_NETS = (("VDD", "VDD"), ("VDDIO", "VDDIO"), ("VSS", "VSS"))


def _std_extern():
    return stdrow.std_ports(cells.STD_CELLS)


def _label_at(inst, label_model, layer, text):
    """(layer, x, y) cua nhan `text` (lop `layer`) cua cell con, theo toa do cha."""
    for t in label_model.labels:
        if t.layer == layer and t.text == text:
            p = inst.trans() * db.Point(t.x, t.y)
            return p.x, p.y
    raise KeyError((label_model.name, layer, text))


def ring_test_model(models):
    """CellModel `iolib_ring_test` (da them vao `models`): 4 corner, moi canh
    IO_BIDIR | IO_VDD | IO_VSS | IO_VDDIO | IO_FILL4 bat dau tu s = 120.96 um.
    Canh duoi quay 0, phai 90, tren 180, trai 270.  IO_BIDIR thu i co cac net
    PAD<i>, A<i>, OE<i>, Y<i>; nhan o cell goc de LVS co ten port."""
    ports = ["VDD", "VDDIO", "VSS"] + [f"{p}{i}" for p in ("PAD", "A", "OE", "Y")
                                       for i in range(4)]
    m = CellModel(RING, DIE, DIE, ports=ports)
    m.box("BOUNDARY", 0, 0, DIE, DIE)
    corners = [("c_bl", 0, 0, 0), ("c_br", DIE, 0, 90),
               ("c_tr", DIE, DIE, 180), ("c_tl", 0, DIE, 270)]
    for n, x, y, rot in corners:
        m.insts.append(Inst("IO_CORNER", n, x, y, SUPPLY_NETS, rot=rot))
    # (ten canh, rot, ham (s) -> (x, y) goc cell)
    sides = [("b", 0, lambda s: (s, 0)), ("r", 90, lambda s: (DIE, s)),
             ("t", 180, lambda s: (DIE - s, DIE)), ("l", 270, lambda s: (0, DIE - s))]
    for k, (side, rot, pos) in enumerate(sides):
        s = cells.W_CORNER
        for cell, w in SIDE_CELLS:
            x, y = pos(s)
            nets = SUPPLY_NETS
            if cell == "IO_BIDIR":
                nets = SUPPLY_NETS + tuple((p, f"{p}{k}") for p in ("PAD", "A", "OE", "Y"))
            inst = Inst(cell, f"{side}_{cell}", x, y, nets, rot=rot)
            m.insts.append(inst)
            if cell == "IO_BIDIR":
                bidir = models[cell]
                for p, (layer, host) in {"PAD": ("M9_PIN", models[cells.PADCELL]),
                                         "A": ("M5_PIN", bidir),
                                         "OE": ("M5_PIN", bidir),
                                         "Y": ("M5_PIN", bidir)}.items():
                    px, py = _label_at(inst, host, layer, p)
                    m.label(layer, px, py, f"{p}{k}")
            s += w
    for net, _ in SUPPLY_NETS:           # nhan nguon o corner duoi-trai
        px, py = _label_at(m.insts[0], models["IO_CORNER"], "M8_PIN", net)
        m.label("M8_PIN", px, py, net)
    models[RING] = m
    return m


def generate(out_dir=OUT):
    """Ghi thu vien va vong thu; tra ve danh sach file."""
    out_dir = Path(out_dir)
    test_dir = out_dir / "test"
    out_dir.mkdir(parents=True, exist_ok=True)
    test_dir.mkdir(parents=True, exist_ok=True)
    models, names = cells.build_all()
    std = std_gds("R")
    stubs = {cells.TAP: ["VDD", "VSS"]}
    skip = {cells.PADCELL}
    written = []
    gds, cdl = out_dir / "asap7_iolib.gds", out_dir / "asap7_iolib.cdl"
    write_gds(gds, names, models, std)
    write_cdl(cdl, models, names, stubs=stubs, extern=_std_extern(), skip=skip)
    written += [gds, cdl]
    lef = out_dir / "asap7_iolib.lef"
    write_lef.write_lef(lef, models, names, std)
    written.append(lef)
    written += write_lib.write_libs(out_dir, models)
    ring_test_model(models)
    gds, cdl = test_dir / f"{RING}.gds", test_dir / f"{RING}.cdl"
    write_gds(gds, RING, models, std)
    write_cdl(cdl, models, RING, stubs=stubs, extern=_std_extern(), skip=skip)
    written += [gds, cdl]
    errs = check_iolib.check(out_dir)
    if errs:
        raise RuntimeError("check_iolib FAIL:\n  " + "\n  ".join(errs))
    return written


if __name__ == "__main__":
    for p in generate(sys.argv[1] if len(sys.argv) > 1 else OUT):
        print(p, p.stat().st_size)
