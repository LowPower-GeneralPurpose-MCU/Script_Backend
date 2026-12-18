import re

import klayout.db as db
import pytest

from iolib import cells, drc_lite, rings, rules, stdrow
from iolib.connectivity import flatten, net_at, nets_by_label
from iolib.layers import NM
from iolib.model import CellModel, Inst
from iolib.pdk import std_gds
from iolib.write_cdl import cdl_text

UM = 4000
IO = list(cells.PORTS)
SIGNAL = ("IO_IN", "IO_OUT", "IO_BIDIR")
POWER = ("IO_VDD", "IO_VDDIO", "IO_VSS")
TAP = cells.TAP
METALS = ("M1", "M2", "M3", "M4", "M5", "M6", "M7", "M8", "M9")
_C = {}


def _lib():
    if "lib" not in _C:
        _C["lib"] = cells.build_all()
    return _C["lib"]


def _flat(name, std_labels=False, full=False):
    """Cell phang.  Mac dinh thua mang V9 duoi bond pad (con ~10 via moi soc, van
    noi M9 voi Pad); full=True giu du ~170k via V9."""
    key = (name, std_labels, full)
    if key not in _C:
        models, _ = _lib()
        _C[key] = flatten(models, name, std_gds("R"), std_labels=std_labels,
                          thin=None if full else {"V9": 1000})
    return _C[key]


# --------------------------------------------------------------- bang cell --
def test_build_all_returns_ten_cells_and_the_pad_subcell():
    models, names = _lib()
    assert names == ["IO_IN", "IO_OUT", "IO_BIDIR", "IO_VDD", "IO_VDDIO", "IO_VSS",
                     "IO_CORNER", "IO_FILL1", "IO_FILL2", "IO_FILL4"]
    assert set(models) == set(names) | {cells.PADCELL}


@pytest.mark.parametrize("name", IO)
def test_ports_follow_the_table_and_size(name):
    models, _ = _lib()
    m = models[name]
    assert m.ports == cells.PORTS[name]
    w, h = {"IO_CORNER": (120.96, 120.96), "IO_FILL1": (4.32, 120.96),
            "IO_FILL2": (8.64, 120.96),
            "IO_FILL4": (17.28, 120.96)}.get(name, (60.48, 120.96))
    w, h = round(w * UM), round(h * UM)
    assert (m.width, m.height) == (w, h)
    b = m.on("BOUNDARY")
    assert len(b) == 1 and (b[0].x0, b[0].y0, b[0].x1, b[0].y1) == (0, 0, w, h)


@pytest.mark.parametrize("name", IO)
def test_cell_width_and_height_are_multiples_of_4_32_um(name):
    """4320 nm = BCNN(48, 54, 64, 80 nm): moi cell tren vong pad phai nam tron
    tren luoi track M4..M9 va luoi gate / hang std cell."""
    models, _ = _lib()
    b = models[name].on("BOUNDARY")
    assert len(b) == 1
    w, h = b[0].x1 - b[0].x0, b[0].y1 - b[0].y0
    assert (b[0].x0, b[0].y0) == (0, 0)
    assert w % (4320 * NM) == 0 and h % (4320 * NM) == 0, (name, w / UM, h / UM)


EXPECTED_PORTS = {
    "IO_IN": "PAD Y VDD VDDIO VSS", "IO_OUT": "PAD A VDD VDDIO VSS",
    "IO_BIDIR": "PAD A OE Y VDD VDDIO VSS", "IO_VDD": "VDD VDDIO VSS",
    "IO_VDDIO": "VDD VDDIO VSS", "IO_VSS": "VDD VDDIO VSS",
    "IO_CORNER": "VDD VDDIO VSS", "IO_FILL1": "VDD VDDIO VSS",
    "IO_FILL2": "VDD VDDIO VSS", "IO_FILL4": "VDD VDDIO VSS",
}


@pytest.mark.parametrize("name", IO)
def test_labels_equal_ports_and_every_port_is_its_own_net(name):
    nets = nets_by_label(_flat(name))
    assert set(nets) == set(cells.PORTS[name])
    assert len(set(nets.values())) == len(cells.PORTS[name])
    assert " ".join(cells.PORTS[name]) == EXPECTED_PORTS[name]


@pytest.mark.parametrize("name", IO)
def test_all_shapes_inside_boundary(name):
    models, _ = _lib()
    m = models[name]
    for b in m.boxes:
        assert 0 <= b.x0 and b.x1 <= m.width and 0 <= b.y0 and b.y1 <= m.height, b
    tol = 22 * NM       # std cell lan 0.022 um (GCUT / GATE quy uoc std cell)
    for b in _flat(name).boxes:
        assert -tol <= b.x0 and b.x1 <= m.width + tol, (name, b)
        assert -tol <= b.y0 and b.y1 <= m.height + tol, (name, b)


# --------------------------------------------------------- noi dien trong ---
@pytest.mark.parametrize("name", IO)
def test_probe_points_sit_on_the_expected_nets(name):
    """Mang / rail / thanh gate / rail hang std cell: dung net, ke ca PG, NG,
    OE_n (net noi bo, lay ten tu nhan cua std cell)."""
    flat = _flat(name, std_labels=True)
    nets = nets_by_label(flat)
    internal = {"IO_OUT": {"OE", "OE_n", "PG", "NG"},
                "IO_BIDIR": {"OE_n", "PG", "NG"}}.get(name, set())
    assert set(nets) == set(cells.PORTS[name]) | internal
    assert len(set(nets.values())) == len(nets)          # khong net nao cham net khac
    probes = cells.PROBES.get(name, [])
    assert bool(probes) == (name in SIGNAL + ("IO_VDD", "IO_VDDIO", "IO_CORNER"))
    for layer, x, y, net in probes:
        assert net_at(flat, layer, x, y) == nets[net], (name, layer, x, y, net)


def test_predriver_is_connected_to_both_drivers_and_to_the_pins():
    flat = _flat("IO_BIDIR", std_labels=True)
    nets = nets_by_label(flat)
    pg = [p for p in cells.PROBES["IO_BIDIR"] if p[3] == "PG"]
    ng = [p for p in cells.PROBES["IO_BIDIR"] if p[3] == "NG"]
    assert len(pg) == 3 and len(ng) == 2          # moi hang DRV mot diem gate
    # chan Y cua NAND / NOR (nhan std cell) cung net voi gate DRV
    labels = {t.text: t for t in flat.labels}
    for net in ("PG", "NG", "OE_n", "OE", "A", "Y"):
        assert net in labels
    assert nets["PG"] != nets["NG"]


def test_pad_reaches_every_array_and_the_receiver():
    flat = _flat("IO_BIDIR", std_labels=True)
    nets = nets_by_label(flat)
    probes = [p for p in cells.PROBES["IO_BIDIR"] if p[3] == "PAD"]
    assert len(probes) >= 8                       # 4 mang x (>= 1 bus) x thanh
    for layer, x, y, _ in probes:
        assert net_at(flat, layer, x, y) == nets["PAD"]
    # cot M7 cua PAD toi chan A cua BUFx4: M7 tai cot do cung net PAD
    assert net_at(flat, "M7", cells.PAD_COL, 82 * UM) == nets["PAD"]
    assert net_at(flat, "M7", cells.PAD_COL, 94 * UM) == nets["PAD"]


@pytest.mark.parametrize("name", SIGNAL)
def test_core_pins_reach_the_top_edge_on_m5(name):
    models, _ = _lib()
    m = models[name]
    pins = {t.text: t for t in m.labels if t.layer == "M5_PIN"}
    want = {"IO_IN": {"Y"}, "IO_OUT": {"A"}, "IO_BIDIR": {"A", "OE", "Y"}}[name]
    assert set(pins) == want
    for t in pins.values():
        assert t.y < cells.H_IO
        boxes = [b for b in m.on("M5") if b.x0 <= t.x <= b.x1 and b.y0 <= t.y <= b.y1]
        assert boxes, t
        assert max(b.y1 for b in m.on("M5") if b.x0 <= t.x <= b.x1) == cells.H_IO


def test_supply_pad_cells_tie_pad_to_the_ring_of_their_net():
    for name, net in (("IO_VDD", "VDD"), ("IO_VDDIO", "VDDIO"), ("IO_VSS", "VSS")):
        flat = _flat(name, full=True)
        nets = nets_by_label(flat)
        # soc M9 o giua pad (y = 40 um) cung net voi ring
        hit = [b for b in flat.on("M9") if b.y0 <= 40 * UM <= b.y1]
        assert hit
        assert any(net_at(flat, "M9", (b.x0 + b.x1) // 2, 40 * UM) == nets[net]
                   for b in hit)
    # IO_VSS khong co clamp; IO_VDD / IO_VDDIO co 4 hang NMOS
    models, _ = _lib()
    assert not models["IO_VSS"].devices
    assert len(models["IO_VDD"].devices) == 4 and len(models["IO_VDDIO"].devices) == 4


# ------------------------------------------------------------------ DRC -----
def _violations(model):
    return drc_lite.check_model(model, METALS)


def _std_only(name):
    """Cac std cell + TAPCELL cua cell, tach khoi hinh sinh ra."""
    models, _ = _lib()
    m = models[name]
    t = CellModel("T", m.width, m.height, [])
    t.insts = [i for i in m.insts if i.cell not in models]
    return flatten({"T": t}, "T", std_gds("R"), std_labels=False)


@pytest.mark.parametrize("name", IO)
def test_no_wide_m7_m8_m9_and_metal_rules_hold(name):
    flat = _flat(name)
    for layer in ("M7", "M8", "M9"):
        # khong hinh nao rong hon 2 um (thu nho moi canh 1 um phai rong)
        assert drc_lite.region(flat, layer).sized(-1000 * NM).is_empty(), layer
    v = _violations(flat)
    # M1.S.tip: drc_lite coi canh dai > 36 nm la dau day nen bao gia o std cell cua
    # PDK; hinh sinh ra khong duoc them loi nao so voi chinh cac std cell do.
    if name in SIGNAL:
        base = _violations(_std_only(name))
        assert set(base) <= {"M1"} and set(base.get("M1", {})) <= {"M1.S.tip"}
        assert v.get("M1", {}).get("M1.S.tip", 0) <= base.get("M1", {}).get("M1.S.tip", 0)
        v.pop("M1", None)
    assert v == {}, v


@pytest.mark.parametrize("name", IO)
def test_own_geometry_alone_is_clean(name):
    models, _ = _lib()
    own = CellModel("own", 1, 1, [])
    own.boxes = list(models[name].boxes)
    own.boxes += list(models[cells.PADCELL].boxes) if name in SIGNAL + POWER else []
    assert _violations(own) == {}


@pytest.mark.parametrize("name", SIGNAL + POWER + ("IO_CORNER",))
def test_via_spacing_and_enclosure(name):
    models, _ = _lib()
    own = CellModel("own", 1, 1, [])
    own.boxes = [b for b in models[name].boxes if b.layer != "BOUNDARY"]
    if name in SIGNAL + POWER:
        own.boxes += [b for b in models[cells.PADCELL].boxes
                      if b.layer not in ("V9", "Pad")]
    for vname in ("V2", "V3", "V4", "V5", "V6", "V7", "V8"):
        v = rules.VIA[vname]
        vr = drc_lite.region(own, vname)
        if vr.is_empty():
            continue
        assert vr.space_check(v["s_min"] * NM).is_empty(), vname
        for p in vr.each():
            bb = p.bbox()
            size = (bb.width(), bb.height())
            if vname == "V7" and size == (32 * NM, rings.STRIPE_W):
                continue            # V7 cao ca soc ring (V7.M8.AUX.2, cells._riser)
            assert size == tuple(s * NM for s in v["size"]), vname
        for side, enc in (("below", v["enc_below"]), ("above", v["enc_above"])):
            metal = drc_lite.region(own, v[side])
            grown = vr.sized(enc[0] * NM, enc[1] * NM, 2)
            assert (grown - metal).is_empty(), (name, vname, side)


@pytest.mark.parametrize("name", SIGNAL)
def test_m4_to_m7_wires_are_on_tracks_and_widths_are_legal(name):
    models, _ = _lib()
    m = models[name]
    for layer in ("M4", "M5", "M6", "M7"):
        rl = rules.RULES[layer]
        for b in m.on(layer):
            if rl["dir"] == "H":
                w, c = b.y1 - b.y0, (b.y0 + b.y1) / 2
            else:
                w, c = b.x1 - b.x0, (b.x0 + b.x1) / 2
            assert w == rl["w_min"] * NM, (layer, b)   # khong con mieng pin 120 nm
            nm = c / NM
            assert (nm - rl["offset"]) % rl["pitch"] == 0, (layer, b)


# Calibre IO_BIDIR 2026-12-18 (truoc khi sua): GATE.AUX.2 945, M4..M7.AUX.1/2/3
# 426, V7.M8.AUX.2 21, M9.W.5 12, M2/M3.S.2 4, M4.S.2/3/5 + M5.S.4 5.  drc_lite
# .check_aux gia lap cac luat do (doi chieu trong test_drc_lite.py); cell phang
# (ca std cell) phai sach.  IO_FILL1 / IO_FILL2 dung rieng co soc M8 dai 4.32 /
# 8.64 um (M8.W.5: > 2 < 10 um) - chi hop le khi ghep canh cell khac.
AUX_EXPECTED = {"IO_FILL1": {"M8.W.5": 9}, "IO_FILL2": {"M8.W.5": 9}}


@pytest.mark.parametrize("name", IO)
def test_calibre_aux_rules_hold(name):
    assert drc_lite.check_aux(_flat(name)) == AUX_EXPECTED.get(name, {})


@pytest.mark.parametrize("name", ("IO_OUT", "IO_BIDIR"))   # IO_IN: khong khoi nao chong cot
def test_gate_fill_is_cut_by_gcut_and_never_on_active(name):
    """Cot gate lien mot doc (GATE.AUX.2) nhung phan lap giua hai khoi la dao
    GATE NOT GCUT rieng: khong cham ACTIVE va khong noi gate khoi nay voi khoi
    kia (gate ESD buoc VSS / VDDIO, PG / NG, gate std cell)."""
    flat = _flat(name)
    gate = drc_lite.region(flat, "GATE")
    gcut = drc_lite.region(flat, "GCUT")
    active = drc_lite.region(flat, "ACTIVE")
    tall = db.Region([p for p in gate.each() if p.bbox().height() > 2 * UM])
    assert not tall.is_empty(), "khong co cot gate nao duoc lap"
    floating = (tall - gcut).merged().not_interacting(active)
    assert floating.count() > 0
    for p in floating.each():                       # dao lap nam tron giua hai GCUT
        b = p.bbox()
        assert not gcut.interacting(db.Region(db.Box(b.left, b.bottom - 1, b.right, b.bottom))).is_empty()
        assert not gcut.interacting(db.Region(db.Box(b.left, b.top, b.right, b.top + 1))).is_empty()


def test_ring_m9_ties_are_ten_um_and_one_column_per_ring():
    """M9.W.5: dai M9 noi 3 soc ring dai 10 um (khong phai 5 um), moi ring mot
    cot x rieng; V8 chi o soc cua chinh ring do (ba ring van la ba net)."""
    models, _ = _lib()
    m = models["IO_VSS"]
    ties = [b for b in m.on("M9") if b.y0 >= rings.BAND_Y0 and b.x1 - b.x0 == rings.TIE_W]
    assert len(ties) == 3 * len(rings.tie_xs(cells.W_IO, 0))
    assert {b.y1 - b.y0 for b in ties} == {rings.TIE_LEN}
    assert len({b.x0 for b in ties}) == len(ties)


def test_pad_column_and_pins_on_deck_tracks():
    """Cot riser M7 PAD va chan M5 A / OE / Y nam tren track deck (tam
    2*w*k - w/2: M7 48 + 64k, M5 36 + 48k)."""
    assert (cells.PAD_COL // NM + 16) % 64 == 0
    models, _ = _lib()
    pins = [lb for lb in models["IO_BIDIR"].labels if lb.layer == "M5_PIN"]
    assert len(pins) == 3
    for lb in pins:
        assert (lb.x // NM + 12) % 48 == 0, lb


# ---------------------------------------------------- ghep canh nhau ---------
def test_bidir_fill_vss_side_by_side_keep_three_continuous_nets():
    models, _ = _lib()
    top = CellModel("TOP", 130 * UM, 121 * UM, ports=["VDD", "VDDIO", "VSS"])
    nm = tuple((n, n) for n in ("VDD", "VDDIO", "VSS"))
    top.insts.append(Inst("IO_BIDIR", "a", 0, 0, nm + (("PAD", "P0"), ("A", "A0"),
                                                       ("OE", "O0"), ("Y", "Y0"))))
    w_io, w_f = cells.SIZE["IO_BIDIR"][0], cells.SIZE["IO_FILL2"][0]
    top.insts.append(Inst("IO_FILL2", "f", w_io, 0, nm))
    top.insts.append(Inst("IO_VSS", "b", w_io + w_f, 0, nm))
    flat = flatten({**models, "TOP": top}, "TOP", std_gds("R"), std_labels=False,
                   thin={"V9": 1000})
    nets = nets_by_label(flat)
    assert set(nets) == {"VDD", "VDDIO", "VSS", "P0", "A0", "O0", "Y0"}
    assert len({nets[n] for n in ("VDD", "VDDIO", "VSS")}) == 3
    for net in ("VDDIO", "VSS", "VDD"):
        ys = [(y0 + y1) // 2 for y0, y1 in _ring_ranges(net)]
        for x in (1 * UM, 59 * UM, 61 * UM, 65 * UM, 69 * UM, 75 * UM, 129 * UM):
            for y in ys:
                assert net_at(flat, "M8", x, y) == nets[net], (net, x, y)
    assert drc_lite.check_model(flat, ("M8", "M9")) == {}


def _ring_ranges(net):
    from iolib import rings
    k = rings.NETS.index(net)
    return [(rings.BAND_Y0 + k * rings.RING_PITCH + s * rings.STRIPE_STEP,
             rings.BAND_Y0 + k * rings.RING_PITCH + s * rings.STRIPE_STEP + rings.STRIPE_W)
            for s in range(rings.STRIPES_PER_RING)]


def test_corner_rings_are_nested_l_shapes():
    models, _ = _lib()
    m = models["IO_CORNER"]
    r8 = drc_lite.region(m, "M8")
    assert r8.count() == 9                      # 3 ring x 3 chu L, khong cham nhau
    for p in r8.each():
        assert p.num_points() == 6              # hinh chu L
        bb = p.bbox()
        assert bb.right == cells.W_CORNER and bb.top == cells.W_CORNER
    assert drc_lite.check_model(m, ("M8", "M9")) == {}


# ------------------------------------------------------------------ CDL -----
_CDL = {}


def _cdl(name):
    if name not in _CDL:
        models, _ = _lib()
        ext = stdrow.std_ports([cells.INV, cells.NAND, cells.NOR, cells.BUF,
                                cells.TIEHI])
        _CDL[name] = cdl_text(models, name, stubs={TAP: ["VDD", "VSS"]}, extern=ext,
                              skip={cells.PADCELL})
    return _CDL[name]


@pytest.mark.parametrize("name", IO)
def test_cdl_subckt_ports_in_table_order(name):
    text = _cdl(name)
    line = [l for l in text.splitlines() if l.startswith(f".SUBCKT {name} ")]
    assert line == [f".SUBCKT {name} {EXPECTED_PORTS[name]}"]
    assert cells.PADCELL not in text


def test_cdl_devices_and_instances():
    def lines(name, p):
        return [l for l in _cdl(name).splitlines() if l.startswith(p)]
    # ESD 2 + 2 hang, DRV_N 2, DRV_P 3
    assert len(lines("IO_IN", "M")) == 4
    assert len(lines("IO_OUT", "M")) == 9
    assert len(lines("IO_BIDIR", "M")) == 9
    assert len(lines("IO_VDD", "M")) == 4 and len(lines("IO_VSS", "M")) == 0
    for l in lines("IO_BIDIR", "M"):
        assert l.split()[0].startswith("M") and "_MM" in l.split()[0]
    xs = {l.split()[-1] for l in lines("IO_BIDIR", "X")}
    assert xs == {cells.INV, cells.NAND, cells.NOR, cells.BUF}   # TAPCELL: khong X
    assert cells.TIEHI not in xs
    assert cells.TIEHI in {l.split()[-1] for l in lines("IO_OUT", "X")}
    assert cells.BUF not in {l.split()[-1] for l in lines("IO_OUT", "X")}
    # nhan X khong trung ten
    for name in SIGNAL:
        names = [l.split()[0] for l in lines(name, "X")]
        assert len(names) == len(set(names))
    inv = [l for l in lines("IO_BIDIR", "X") if l.endswith(cells.INV)][0]
    assert inv.split()[1:-1] == ["OE", "VDDIO", "VSS", "OE_n"]      # A VDD VSS Y
    buf = [l for l in lines("IO_BIDIR", "X") if l.endswith(cells.BUF)][0]
    assert buf.split()[1:-1] == ["PAD", "VDD", "VSS", "Y"]


@pytest.mark.parametrize("name", SIGNAL + POWER)
def test_every_port_has_a_label_at_the_cell_top(name):
    """Calibre doc text o cell top (TEXT DEPTH PRIMARY): moi port cua cell IO
    phai co nhan ngay trong cell, khong chi trong IO_BONDPAD (LVS IO_IN /
    IO_BIDIR 2026-12-18 INCORRECT vi thieu nhan PAD)."""
    models, _ = _lib()
    m = models[name]
    texts = {t.text for t in m.labels}
    assert set(m.ports) <= texts, set(m.ports) - texts
