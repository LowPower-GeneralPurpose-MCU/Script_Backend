import random
import re

import klayout.db as db
import pytest

from iolib import drc_lite, rules, vias
from iolib.connectivity import flatten, nets_by_label
from iolib.layers import LAYERS, NM
from iolib.model import CellModel, Inst
from iolib.pdk import ASAP7, std_gds
from iolib.write_gds import write_gds

LEF = (ASAP7 / "asap7" / "asap7sc7p5t_28" / "techlef_misc"
       / "asap7_tech_1x_201209.fixed.lef")


def _region(m, layer):
    r = db.Region()
    for b in m.on(layer):
        r.insert(db.Box(b.x0, b.y0, b.x1, b.y1))
    return r.merged()


def _stack_cell(x, y, lo="M2", hi="M9"):
    m = CellModel("STK", 40000, 40000, ports=["A", "B"])
    res = vias.stack(m, x, y, lo, hi)
    return m, res


# ---- 1. mot via moi lop, mieng du rong, enclosure ---------------------------
@pytest.mark.parametrize("x,y", [(8000, 8000), (8004, 8012), (12340, 9996),
                                 (4, 4), (16000, 20004)])
def test_stack_one_via_per_layer_with_enclosure(x, y):
    m, res = _stack_cell(x, y)
    for k in range(2, 9):
        assert len(m.on(f"V{k}")) == 1, f"V{k}"
    assert not m.on("V1") and not m.on("V9")
    for layer in ("M2", "M3", "M4", "M5", "M6", "M7", "M8", "M9"):
        w_min = rules.RULES[layer]["w_min"] * NM
        for b in m.on(layer):
            assert min(b.x1 - b.x0, b.y1 - b.y0) >= w_min, layer
    for k in range(2, 9):
        v = m.on(f"V{k}")[0]
        spec = rules.VIA[f"V{k}"]
        assert (v.x1 - v.x0, v.y1 - v.y0) == tuple(s * NM for s in spec["size"])
        for which in ("below", "above"):
            ex, ey = (e * NM for e in spec["enc_" + which])
            grown = db.Region(db.Box(v.x0 - ex, v.y0 - ey, v.x1 + ex, v.y1 + ey))
            assert (grown - _region(m, spec[which])).is_empty(), (k, which)


def test_stack_pieces_meet_area_and_length_rules():
    m, _ = _stack_cell(8000, 8000)
    for layer in ("M2", "M3", "M4", "M5", "M6", "M7", "M8", "M9"):
        r = rules.RULES[layer]
        for p in _region(m, layer).each():
            bb = p.bbox()
            assert p.area() >= r["area"] * NM * NM, layer
            assert max(bb.width(), bb.height()) >= r["len_min"] * NM, layer


def test_stack_partial_range():
    m = CellModel("S", 4000, 4000, ports=[])
    vias.stack(m, 800, 800, "M4", "M6")
    assert [k for k in range(1, 10) if m.on(f"V{k}")] == [4, 5]
    assert not m.on("M3") and not m.on("M7")


def test_stack_rejects_bad_range():
    m = CellModel("S", 4000, 4000, ports=[])
    with pytest.raises(ValueError):
        vias.stack(m, 0, 0, "M5", "M3")
    with pytest.raises(ValueError):
        vias.stack(m, 0, 0, "M2", "Pad")


# ---- 2. noi dien qua flatten -------------------------------------------------
def test_flatten_stack_connects_m2_foot_to_m9_top():
    stk, res = _stack_cell(8000, 8000)
    stk.label("M2_PIN", 8000, 8000, "A")
    x0, y0, x1, y1 = res["pieces"]["M9"]
    stk.label("M9_PIN", (x0 + x1) // 2, (y0 + y1) // 2, "B")
    top = CellModel("TOP", 100000, 100000, ports=["N1", "N2", "N3", "N4"])
    top.insts.append(Inst("STK", "s0", 0, 0, (("A", "N1"), ("B", "N2"))))
    top.insts.append(Inst("STK", "s1", 50000, 50000, (("A", "N3"), ("B", "N4"))))
    nets = nets_by_label(flatten({"STK": stk, "TOP": top}, "TOP"))
    assert nets["N1"] == nets["N2"]
    assert nets["N3"] == nets["N4"]
    assert nets["N1"] != nets["N3"]


def test_stack_short_of_m9_does_not_reach_m9():
    stk, res = _stack_cell(8000, 8000, "M2", "M8")
    stk.label("M2_PIN", 8000, 8000, "A")
    # mot hinh M9 roi (khong via) nam day dung cho cua stack
    stk.box("M9", 7000, 7000, 9000, 9000)
    stk.label("M9_PIN", 8000, 8000, "B")
    top = CellModel("TOP", 100000, 100000, ports=["N1", "N2"])
    top.insts.append(Inst("STK", "s0", 0, 0, (("A", "N1"), ("B", "N2"))))
    nets = nets_by_label(flatten({"STK": stk, "TOP": top}, "TOP"))
    assert nets["N1"] != nets["N2"]


def test_flatten_includes_std_cell_shapes_and_pin_labels():
    top = CellModel("TOP", 4000, 2000, ports=["VDD", "VSS", "IN", "OUT"])
    top.insts.append(Inst("INVx1_ASAP7_75t_R", "i0", 0, 0,
                          (("A", "IN"), ("Y", "OUT"), ("VDD", "VDD"),
                           ("VSS", "VSS"))))
    flat = flatten({"TOP": top}, "TOP", std_gds("R"))
    assert flat.on("M1") and flat.on("GATE")
    nets = nets_by_label(flat)
    assert {"IN", "OUT", "VDD", "VSS"} <= set(nets)
    assert len({nets[k] for k in ("IN", "OUT", "VDD", "VSS")}) == 4


# ---- 3. track M4..M7 ---------------------------------------------------------
def test_track_alignment_for_any_xy():
    rnd = random.Random(7)
    for _ in range(300):
        x, y = rnd.randrange(0, 400000) * NM, rnd.randrange(0, 400000) * NM
        m = CellModel("S", 10, 10, ports=[])
        res = vias.stack(m, x, y, "M2", "M9")
        pc = res["pieces"]
        c = {k: ((v[0] + v[2]) / 2 / NM, (v[1] + v[3]) / 2 / NM)
             for k, v in pc.items()}
        # deck (VAR_M*_OFFSET = 0): tam = 2*w*k - w/2 -> canh tren luoi w
        assert (c["M4"][1] + 12) % 48 == 0, (x, y)
        assert (c["M5"][0] + 12) % 48 == 0, (x, y)
        assert (c["M6"][1] + 16) % 64 == 0, (x, y)
        assert (c["M7"][0] + 16) % 64 == 0, (x, y)
        flat = drc_lite.check_aux(m)
        assert not {k for k in flat if ".AUX" in k}, (x, y, flat)
        for k in range(2, 9):
            v = m.on(f"V{k}")[0]
            spec = rules.VIA[f"V{k}"]
            for which in ("below", "above"):
                p = pc[spec[which]]
                assert p[0] <= v.x0 and v.x1 <= p[2] and p[1] <= v.y0 and v.y1 <= p[3]


# ---- 4. instance lat / xoay --------------------------------------------------
def _asym_child():
    c = CellModel("C", 100, 200, ports=[])
    c.box("M1", 40, 80, 120, 200)          # khong doi xung
    c.box("M2", 0, 0, 400, 72)
    return c


def _gds_regions(path):
    ly = db.Layout()
    ly.read(str(path))
    top = ly.top_cell()
    out = {}
    for name in ("M1", "M2"):
        li = ly.find_layer(*LAYERS[name])
        out[name] = db.Region(top.begin_shapes_rec(li)).merged()
    return out


@pytest.mark.parametrize("mirror,rot,expect", [
    (False, 0, lambda b: (b[0], b[1], b[2], b[3])),
    (True, 0, lambda b: (b[0], -b[3], b[2], -b[1])),
    (False, 90, lambda b: (-b[3], b[0], -b[1], b[2])),
    (True, 90, lambda b: (b[1], b[0], b[3], b[2])),
    (False, 180, lambda b: (-b[2], -b[3], -b[0], -b[1])),
    (False, 270, lambda b: (b[1], -b[2], b[3], -b[0])),
])
def test_inst_mirror_rot_gds_roundtrip_and_flatten(tmp_path, mirror, rot, expect):
    child = _asym_child()
    top = CellModel("TOP", 100, 100, ports=[])
    top.insts.append(Inst("C", "c0", 1000, 2000, (), mirror=mirror, rot=rot))
    models = {"C": child, "TOP": top}
    path = tmp_path / "t.gds"
    write_gds(path, "TOP", models, None)
    got = _gds_regions(path)
    flat = flatten(models, "TOP")
    for layer in ("M1", "M2"):
        b = child.on(layer)[0]
        e = expect((b.x0, b.y0, b.x1, b.y1))
        want = db.Region(db.Box(e[0] + 1000, e[1] + 2000, e[2] + 1000, e[3] + 2000))
        assert (got[layer] ^ want).is_empty(), layer
        assert (_region(flat, layer) ^ want).is_empty(), layer


def test_inst_rejects_bad_rotation():
    with pytest.raises(ValueError):
        Inst("C", "c0", 0, 0, (), rot=45)


# ---- mang via ----------------------------------------------------------------
def test_via_array_spacing_enclosure_and_count():
    m = CellModel("A", 10, 10, ports=[])
    box = (0, 0, 2000 * NM, 600 * NM)
    cuts = vias.array(m, box, "V9", "M9", "Pad", metal=True)
    assert len(cuts) == len(m.on("V9")) > 100
    r = _region(m, "V9")
    assert r.space_check(57 * NM).is_empty()
    assert r.width_check(40 * NM).is_empty()
    for c in cuts:
        assert (c[2] - c[0], c[3] - c[1]) == (40 * NM, 40 * NM)
        assert c[0] >= 20 * NM and c[1] >= 20 * NM
        assert c[2] <= box[2] - 20 * NM and c[3] <= box[3] - 20 * NM
    with pytest.raises(ValueError):
        vias.array(m, box, "V9", "M8", "M9")


def test_via_array_too_small_box_is_empty():
    m = CellModel("A", 10, 10, ports=[])
    assert vias.array(m, (0, 0, 60 * NM, 60 * NM), "V9", "M9", "Pad") == []


# ---- bang luat khop tech LEF -------------------------------------------------
def _lef_vias():
    text = LEF.read_text()
    out = {}
    for name, body in re.findall(r"VIA (VIA\d+) Default(.*?)END \1", text, re.S):
        layers = re.findall(r"LAYER (\w+) ;\s*RECT\s+(\S+) (\S+) (\S+) (\S+)", body)
        out[name] = {la: tuple(float(v) * 1000 for v in r) for la, *r in layers}
    return out


def test_rules_via_sizes_match_tech_lef():
    lef = _lef_vias()
    # LEF dat ten VIAxy = Mx-My, cut lop Vx.
    for k in range(2, 9):
        cut = lef[f"VIA{k}{k + 1}"][f"V{k}"]
        size = (round(cut[2] - cut[0]), round(cut[3] - cut[1]))
        if k == 7:
            # LEF VIA78 32 x 32 trai deck V7.M8.AUX.2 (V7 phai cao bang M8 >= 40):
            # iolib co y dung 32 x 40 (Calibre IO_BIDIR 2026-12-18)
            assert size == (32, 32) and rules.VIA["V7"]["size"] == (32, 40)
            continue
        assert size == rules.VIA[f"V{k}"]["size"], k
    assert rules.RULES["M8"]["dir"] == "H" and rules.RULES["M9"]["dir"] == "V"


# ---- hinh cung lop cham / chong nhau la mot net -------------------------------
def test_same_layer_touching_and_overlapping_shapes_connect():
    m = CellModel("T", 10, 10, ports=[])
    m.box("M8", 0, 0, 1000, 160)
    m.box("M8", 1000, 0, 2000, 160)          # chi cham mep
    m.box("M8", 1900, 0, 3000, 160)          # chong
    m.box("M8", 3200, 0, 4000, 160)          # roi
    for i, x in enumerate((10, 1990, 2990, 3990)):
        m.label("M8_PIN", x, 80, f"L{i}")
    n = nets_by_label(m)
    assert n["L0"] == n["L1"] == n["L2"]
    assert n["L3"] != n["L0"]
