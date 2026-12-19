import copy
from decimal import Decimal

import klayout.db as db

from iolib import cells, rings, write_lef
from iolib.check_iolib import parse_lef
from iolib.layers import NM
from iolib.model import Box, Label
from iolib.pdk import std_gds

UM = 4000
_C = {}


def _lib():
    if "lib" not in _C:
        _C["lib"] = cells.build_all()
    return _C["lib"]


def _shapes(name):
    key = ("shapes", name)
    if key not in _C:
        models, _ = _lib()
        _C[key] = write_lef.macro_shapes(models, name, std_gds("R"))
    return _C[key]


def _all_shapes():
    _, names = _lib()
    return {n: _shapes(n) for n in names}


def _lef():
    if "lef" not in _C:
        models, names = _lib()
        _C["lef"] = write_lef.lef_text(models, names, std_gds("R"), _all_shapes())
    return _C["lef"]


def test_um_is_exact_and_three_decimals():
    assert write_lef.um(0) == "0.000"
    assert write_lef.um(4000) == "1.000"
    assert write_lef.um(483840) == "120.960"
    assert write_lef.um(2) == "0.0005"          # lech luoi: hien ra, khong lam tron


def test_every_macro_has_ports_class_size_and_sites():
    lef = parse_lef(_lef())
    text = _lef()
    assert "SITE IOSite" in text and "SITE CornerSite" in text
    assert "SIZE 4.320 BY 120.960 ;" in text
    assert set(lef["macros"]) == set(cells.PORTS)
    for name, mac in lef["macros"].items():
        assert set(mac["pins"]) == set(cells.PORTS[name])
        assert mac["class"] == write_lef.CLASS[name]
        w, h = cells.SIZE[name]
        assert mac["size"] == (Decimal(w) / UM, Decimal(h) / UM)
    assert lef["macros"]["IO_FILL2"]["class"] == "PAD SPACER"
    assert lef["macros"]["IO_CORNER"]["class"] == "ENDCAP BOTTOMLEFT"
    assert lef["macros"]["IO_BIDIR"]["class"] == "PAD INOUT"
    assert lef["macros"]["IO_VSS"]["class"] == "PAD POWER"


def _label(model, layer, text):
    return [t for t in model.labels if t.layer == layer and t.text == text][0]


def test_core_pins_are_m5_at_top_edge_at_the_label_x():
    models, _ = _lib()
    s = _shapes("IO_BIDIR")
    for p in ("A", "OE", "Y"):
        (la, x0, y0, x1, y1), = s["pins"][p]
        assert la == "M5"
        assert x1 - x0 == 24 * NM
        assert y1 == cells.H_IO and y1 - y0 == write_lef.PIN_DEPTH
        t = _label(models["IO_BIDIR"], "M5_PIN", p)
        assert x0 < t.x < x1


def test_core_pin_follows_the_model_when_m5_moves_24nm():
    """Khi sua M4..M7.AUX.2, track M5 dich 24 nm: dich nhan va dau tren day M5
    cua chan A trong ban sao mo hinh, LEF phai dich theo (khong viet cung)."""
    models, _ = _lib()
    m = copy.copy(models["IO_OUT"])
    t = _label(m, "M5_PIN", "A")
    d = -24 * NM
    wire = [b for b in m.boxes if b.layer == "M5" and b.x0 < t.x < b.x1
            and b.y1 == cells.H_IO]
    assert len(wire) == 1
    w = wire[0]
    cut = 118 * UM          # chi dau tren (tren 118 um) dich, noi lai bang M4
    m.boxes = [b for b in m.boxes if b is not w] + [
        Box("M5", w.x0, w.y0, w.x1, cut + 24 * NM),
        Box("M5", w.x0 + d, cut, w.x1 + d, w.y1),
        Box("V4", w.x0, cut, w.x1, cut + 24 * NM),
        Box("V4", w.x0 + d, cut, w.x1 + d, cut + 24 * NM),
        Box("M4", w.x0 + d, cut, w.x1, cut + 24 * NM)]
    m.labels = [x for x in m.labels if x is not t] + [Label("M5_PIN", t.x + d, t.y, "A")]
    s0 = _shapes("IO_OUT")["pins"]["A"][0]
    s1 = write_lef.macro_shapes(dict(models, IO_OUT=m), "IO_OUT", std_gds("R"))["pins"]["A"]
    assert len(s1) == 1
    assert (s1[0][1], s1[0][3]) == (s0[1] + d, s0[3] + d)


def test_ring_pins_three_m8_stripes_of_one_um_at_ring_y():
    for name in ("IO_IN", "IO_VSS", "IO_FILL1", "IO_FILL4"):
        s = _shapes(name)
        w = cells.SIZE[name][0]
        for k, net in enumerate(rings.NETS):
            m8 = sorted(r for r in s["pins"][net] if r[0] == "M8")
            assert len(m8) == 3, (name, net)
            base = rings.BAND_Y0 + k * rings.RING_PITCH
            assert [(r[2], r[4]) for r in m8] == [
                (base + i * rings.STRIPE_STEP, base + i * rings.STRIPE_STEP + UM)
                for i in range(3)]
            assert all(r[1] == 0 and r[3] == w for r in m8)
    corner = _shapes("IO_CORNER")
    size = cells.W_CORNER
    for net in rings.NETS:
        m8 = corner["pins"][net]
        assert sum(1 for r in m8 if r[3] == size) == 3         # nhanh ngang ra +x
        assert sum(1 for r in m8 if r[4] == size) == 3         # nhanh doc ra +y


def test_pad_pin_on_m9_and_pad_layer_and_no_pin_overlaps_obs():
    for name in ("IO_IN", "IO_OUT", "IO_BIDIR"):
        layers = {r[0] for r in _shapes(name)["pins"]["PAD"]}
        assert layers == {"M9", "Pad"}
        m9 = [r for r in _shapes(name)["pins"]["PAD"] if r[0] == "M9"]
        assert len(m9) == 17                       # 17 soc bond pad
    for net, name in (("VDD", "IO_VDD"), ("VDDIO", "IO_VDDIO"), ("VSS", "IO_VSS")):
        layers = {r[0] for r in _shapes(name)["pins"][net]}
        assert layers == {"M8", "M9", "Pad"}
    for name, s in _all_shapes().items():
        for la in write_lef.OBS_LAYERS:
            obs = db.Region([db.Box(*r[1:]) for r in s["obs"] if r[0] == la])
            pins = db.Region([db.Box(*r[1:]) for p in s["pins"].values()
                              for r in p if r[0] == la])
            assert (obs & pins).is_empty(), (name, la)


def test_obs_inside_cell_and_covers_lower_metals_of_signal_cells():
    for name, s in _all_shapes().items():
        w, h = cells.SIZE[name]
        for la, x0, y0, x1, y1 in s["obs"]:
            assert 0 <= x0 < x1 <= w and 0 <= y0 < y1 <= h, (name, la)
    for name in ("IO_IN", "IO_OUT", "IO_BIDIR"):
        assert {"M1", "M2", "M3", "M5", "M7"} <= {r[0] for r in _shapes(name)["obs"]}


def test_obs_covers_every_non_pin_metal_shape():
    """Moi hinh kim loai cua cell nam trong OBS hoac chan, tru phan sat chan
    (trong khoang cach toi thieu cua lop quanh chan: day khac net khong vao
    duoc vung do vi phai cach chan it nhat chung ay)."""
    from iolib import rules
    models, _ = _lib()
    from iolib.connectivity import flatten
    flat = flatten(models, "IO_BIDIR", std_gds("R"), std_labels=False, thin={"V9": 1000})
    s = _shapes("IO_BIDIR")
    w, h = cells.SIZE["IO_BIDIR"]
    for la in write_lef.OBS_LAYERS:
        metal = db.Region([db.Box(b.x0, b.y0, b.x1, b.y1) for b in flat.on(la)])
        metal &= db.Region(db.Box(0, 0, w, h))
        pins = [r for p in s["pins"].values() for r in p if r[0] == la]
        cover = db.Region([db.Box(*r[1:]) for r in s["obs"] if r[0] == la])
        for _, x0, y0, x1, y1 in pins:
            sp = rules.min_space(la, min(x1 - x0, y1 - y0) // NM) * NM
            cover.insert(db.Box(x0 - sp, y0 - sp, x1 + sp, y1 + sp))
        assert (metal - cover).is_empty(), la


def test_lef_numbers_on_manufacturing_grid():
    lef = parse_lef(_lef())
    assert lef["numbers"]
    for ln, t in lef["numbers"]:
        assert Decimal(t) % Decimal("0.001") == 0, (ln, t)


def test_lef_is_deterministic():
    models, names = _lib()
    again = write_lef.lef_text(models, names, std_gds("R"),
                               {n: write_lef.macro_shapes(models, n, std_gds("R"))
                                for n in names})
    assert again == _lef()


def _pin_ports(text, macro, pin):
    """[(class hoac None, [lop])] cua tung PORT cua MACRO.PIN trong LEF."""
    lines = text.splitlines()
    i = lines.index(f"MACRO {macro}")
    i = lines.index(f"  PIN {pin}", i)
    ports, cur = [], None
    for raw in lines[i + 1:]:
        w = raw.split()
        if w[:2] == ["END", pin]:
            break
        if w == ["PORT"]:
            cur = [None, []]
        elif w[:1] == ["CLASS"] and cur is not None:
            cur[0] = w[1]
        elif w[:1] == ["LAYER"] and cur is not None:
            cur[1].append(w[1])
        elif w == ["END"] and cur is not None:
            ports.append((cur[0], cur[1]))
            cur = None
    return ports


def test_power_pad_core_supply_has_class_core_port_on_m8_ring():
    # sroute -connect padPin chi noi chan pad co PORT CLASS CORE (IMPSR-1256,
    # run chip_v2 2026-12-19: 0 day pad -> core ring).
    text = _lef()
    for macro, pin in (("IO_VDD", "VDD"), ("IO_VSS", "VSS")):
        ports = _pin_ports(text, macro, pin)
        core = [p for p in ports if p[0] == "CORE"]
        assert len(core) == 1, (macro, ports)
        assert core[0][1] == ["M8"]
        # hinh M9 / Pad (bond pad) van la chan, o PORT khac
        assert any("Pad" in p[1] for p in ports if p[0] is None)
    # VDDIO khong noi vao core ring; cell tin hieu khong co CLASS CORE
    for macro, pin in (("IO_VDDIO", "VDDIO"), ("IO_BIDIR", "VDD"), ("IO_VDD", "VSS")):
        assert all(p[0] is None for p in _pin_ports(text, macro, pin)), (macro, pin)
    # parse_lef van lay CLASS cua MACRO, khong bi CLASS CORE cua PORT de len
    lef = parse_lef(text)
    assert lef["macros"]["IO_VDD"]["class"] == "PAD POWER"
    assert {s[0] for s in lef["macros"]["IO_VSS"]["pins"]["VSS"]} >= {"M8", "M9", "Pad"}
