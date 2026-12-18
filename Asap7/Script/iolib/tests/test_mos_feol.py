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


# ---- V0 gate tren M1 (Calibre 2026-12-18: V0.M1.AUX.3 x2, V0.M1.EN.1 x1) ----

def _tied(kind, tie, nf=8):
    rb, rt = "VSS", "VDD"
    gate = {"bot": rb, "top": rt, None: "A"}[tie]
    src = rb if kind == "n" else rt
    return mos_row("T", kind, nf, gate=gate, drain="PAD", source=src,
                   rail_bot=rb, rail_top=rt, gate_tie=tie)


CASES = [("n", "bot"), ("p", "top"), ("n", None), ("p", None), ("n", "top"),
         ("p", "bot")]


def _v0_m1_violations(model):
    """Gia lap V0.M1.AUX.3 va V0.M1.EN.1 cua asap7_drc.rul tren moi V0.

    AUX.3: canh V0 khong trung canh M1 (V0NCIEM1) ma co dau mut la goc loi
    noi hai canh nhu vay (CONVEX EDGE > 0) -> loi.  Voi V0 vuong: loi khi hai
    canh ke nhau deu khong trung canh M1.
    EN.1: it nhat mot canh enclosure >= 5 va khong canh nao co 0 < enc < 5."""
    m1_all = _model_region(model, "M1")
    bad = []
    for v in model.on("V0"):
        x0, y0, x1, y1 = v.x0, v.y0, v.x1, v.y1
        # cua so cuc bo 60 nm quanh V0 (nhanh); canh cua so khong cham V0
        win = db.Box(x0 - 60 * NM, y0 - 60 * NM, x1 + 60 * NM, y1 + 60 * NM)
        m1 = m1_all & db.Region(win)
        edges = m1.edges()
        sides = {"l": db.Edge(x0, y0, x0, y1), "r": db.Edge(x1, y0, x1, y1),
                 "b": db.Edge(x0, y0, x1, y0), "t": db.Edge(x0, y1, x1, y1)}
        coinc = {}
        for k, e in sides.items():
            on = db.Edges([e]) & edges
            coinc[k] = on.length() == e.length()
        free = [k for k, c in coinc.items() if not c]
        adj = {("l", "b"), ("l", "t"), ("r", "b"), ("r", "t")}
        if any((a, b) in adj or (b, a) in adj for a in free for b in free):
            bad.append(("AUX.3", v))
        if not (db.Region(db.Box(x0, y0, x1, y1)) - m1).is_empty():
            bad.append(("AUX.1", v))
            continue

        def enc(dx0, dy0, dx1, dy1):
            n = 0
            while n < 40:
                k = (n + 1) * NM
                b = db.Box(x0 - dx0 * k, y0 - dy0 * k, x1 + dx1 * k, y1 + dy1 * k)
                if not (db.Region(b) - m1).is_empty():
                    return n
                n += 1
            return n
        e = [enc(1, 0, 0, 0), enc(0, 0, 1, 0), enc(0, 1, 0, 0), enc(0, 0, 0, 1)]
        # GOOD ... : mot canh >= 5; ENCLOSURE > 0 < 0.005: khong canh nao 1..4
        if max(e) < 5 or any(0 < x < 5 for x in e):
            bad.append(("EN.1", v, e))
    return bad


@pytest.mark.parametrize("kind,tie", CASES[:4])
def test_gate_and_rail_v0_obey_v0_m1_rules(kind, tie):
    assert _v0_m1_violations(_tied(kind, tie)) == []


def test_rule_emulation_catches_the_old_28nm_strap():
    """Hinh cu (M1 50..78, -9..146) phai bi bat lai dung 2 AUX.3 + 1 EN.1
    nhu Calibre da bao."""
    m = _tied("n", "bot")
    m.boxes = [b for b in m.boxes
               if not (b.layer == "M1" and b.x0 == 18 * NM)]
    m.box("M1", 50 * NM, -9 * NM, 78 * NM, 146 * NM)
    kinds = sorted(b[0] for b in _v0_m1_violations(m))
    assert kinds == ["AUX.3", "AUX.3", "EN.1"]


@pytest.mark.parametrize("kind,tie", CASES[:4])
def test_gate_strap_is_18nm_and_aligned_with_v0(kind, tie):
    m = _tied(kind, tie)
    m1 = _model_region(m, "M1")
    v0 = db.Box(55 * NM, 126 * NM, 73 * NM, 144 * NM)
    assert v0 in [db.Box(b.x0, b.y0, b.x1, b.y1) for b in m.on("V0")]
    # tab: dung y 126..144 quanh V0, keo qua V0 5 nm ben phai
    probe = m1 & db.Region(db.Box(37 * NM, 100 * NM, 98 * NM, 170 * NM))
    assert probe.merged().bbox() == db.Box(37 * NM, 126 * NM, 78 * NM, 144 * NM)
    assert m1.width_check(18 * NM).is_empty()


@pytest.mark.parametrize("kind,tie", CASES[:4])
def test_gate_strap_m1_spacing(kind, tie):
    """M1.S.1 18 nm (canh-canh), M1.S.2 25 nm dau-canh: kiem bang drc_lite."""
    from iolib import drc_lite
    m = _tied(kind, tie)
    assert drc_lite.check_region(_model_region(m, "M1"), "M1") == {}


@pytest.mark.parametrize("kind,tie", CASES[:2])
def test_tied_gate_reaches_its_rail_only(kind, tie):
    m = _tied(kind, tie)
    m1 = _model_region(m, "M1")
    tab = db.Region(db.Box(60 * NM, 130 * NM, 61 * NM, 131 * NM))
    piece = m1.interacting(tab)
    rail_bot = db.Region(db.Box(0, -9 * NM, 1, 0))
    rail_top = db.Region(db.Box(0, 261 * NM, 1, 279 * NM))
    assert bool(piece.interacting(rail_bot).count()) == (tie == "bot")
    assert bool(piece.interacting(rail_top).count()) == (tie == "top")
    # cot doc khong cham V0 rail k = 1 (x 45..63)
    bar = m1 & (db.Region(db.Box(0, 20 * NM, 98 * NM, 120 * NM))
                + db.Region(db.Box(0, 150 * NM, 98 * NM, 250 * NM)))
    assert bar.bbox() == db.Box(18 * NM, (20 if tie == "bot" else 150) * NM,
                                36 * NM, (120 if tie == "bot" else 250) * NM)


def test_untied_gate_tab_floats_and_is_labeled():
    m = _tied("n", None)
    m1 = _model_region(m, "M1")
    piece = m1.interacting(db.Region(db.Box(60 * NM, 130 * NM, 61 * NM, 131 * NM)))
    assert piece.bbox() == db.Box(18 * NM, 126 * NM, 78 * NM, 144 * NM)
    assert piece.area() >= 504 * NM * NM          # M1.A.1
    assert any(t.text == "A" and t.layer == "M1_PIN" for t in m.labels)
