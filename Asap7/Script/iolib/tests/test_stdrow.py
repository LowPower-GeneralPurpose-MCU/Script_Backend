import re

import klayout.db as db
import pytest

from iolib import drc_lite, stdrow
from iolib.connectivity import flatten, net_at, nets_by_label
from iolib.layers import NM
from iolib.model import CellModel
from iolib.pdk import std_cdl, std_gds
from iolib.write_cdl import cdl_text

INV = "INVx1_ASAP7_75t_R"
NAND = "NAND2xp5_ASAP7_75t_R"
NOR = "NOR2xp33_ASAP7_75t_R"
BUF = "BUFx4_ASAP7_75t_R"
TAP = stdrow.TAP
CPP = 54 * NM
H = 270 * NM

# (cell, inst) cua predriver, mach theo plan Task 5
PRE = [(INV, "inv"), (NAND, "nand"), (NOR, "nor")]
# net -> cac chan (inst, pin) can noi
PRE_NETS = {
    "OE": [("inv", "A"), ("nand", "B")],
    "OE_n": [("inv", "Y"), ("nor", "B")],
    "A": [("nand", "A"), ("nor", "A")],
}
PRE_SINGLE = {"PG": ("nand", "Y"), "NG": ("nor", "Y")}


def _predriver(mirror=False, y0=0):
    m = CellModel("PRE", 40 * 4000, 2 * H, ports=["OE", "A", "PG", "NG", "VDDIO", "VSS"])
    row = stdrow.place(m, PRE, 54 * NM * 2, y0, mirror=mirror,
                       vdd="VDDIO", vss="VSS")
    for net, pins in PRE_NETS.items():
        stdrow.connect(m, pins[0], pins[1], net)
    for net, pin in PRE_SINGLE.items():
        stdrow.assign(m, pin, net)
    return m, row


def _receiver():
    m = CellModel("RX", 40 * 4000, 2 * H, ports=["PAD", "Y", "VDD", "VSS"])
    row = stdrow.place(m, [(BUF, "buf")], 0, 0)
    stdrow.assign(m, ("buf", "A"), "PAD")
    stdrow.assign(m, ("buf", "Y"), "Y")
    return m, row


def _check_routing(flat, y0=0):
    """M2 sach theo rules.py; moi V1 nam trong M1 (enc 5 nm theo y), tren track
    M2 cua cell (tam y = 45 + 36k nm so voi mep hang).  Khong kiem M1: cac
    cell std tu co M1.S.tip gia cua drc_lite (canh dai > 36 nm tinh nhu dau)."""
    assert drc_lite.check_model(flat, layers=("M2",)) == {}
    m1 = drc_lite.region(flat, "M1")
    m2 = drc_lite.region(flat, "M2")
    for v in flat.on("V1"):
        assert (v.x1 - v.x0, v.y1 - v.y0) == (18 * NM, 18 * NM)
        enc = db.Region(db.Box(v.x0, v.y0 - 5 * NM, v.x1, v.y1 + 5 * NM))
        assert (enc - m1).is_empty(), v
        assert (db.Region(db.Box(v.x0 - 5 * NM, v.y0, v.x1 + 5 * NM, v.y1)) - m2).is_empty(), v
        assert ((v.y0 + v.y1) // 2 - y0 - 45 * NM) % (36 * NM) == 0, v


def _flat(m):
    return flatten({m.name: m}, m.name, std_gds("R"))


@pytest.mark.parametrize("mirror", [False, True])
def test_predriver_nets_connect_exactly_their_pins(mirror):
    m, row = _predriver(mirror=mirror, y0=3 * H)
    flat = _flat(m)
    nets = nets_by_label(flat)      # nem loi neu mot ten roi vao hai net
    names = {"OE", "OE_n", "A", "PG", "NG", "VDDIO", "VSS"}
    assert set(nets) == names
    assert len(set(nets.values())) == len(names)      # khong net nao cham net khac
    expect = dict(PRE_NETS)
    expect.update({n: [p] for n, p in PRE_SINGLE.items()})
    for net, pins in expect.items():
        for pin in pins:
            x, y = row.pins[pin]["label"]
            assert net_at(flat, "M1", x, y) == nets[net], (net, pin)
    # so nhan moi net dung bang so chan: OE 2, OE_n 2, A 2, PG 1, NG 1
    for net, pins in expect.items():
        assert sum(1 for t in flat.labels if t.text == net) == len(pins), net
    _check_routing(flat, 3 * H)


def test_receiver_row_and_rails():
    m, row = _receiver()
    flat = _flat(m)
    nets = nets_by_label(flat)
    assert set(nets) == {"PAD", "Y", "VDD", "VSS"}
    assert len(set(nets.values())) == 4
    _check_routing(flat)


@pytest.mark.parametrize("builder", [_predriver, _receiver])
def test_cells_do_not_overlap_and_row_geometry(builder):
    m, row = builder()
    flat = _flat(m)
    bounds = [(b.x0, b.y0, b.x1, b.y1) for b in flat.on("BOUNDARY")]
    assert len(bounds) == len(m.insts)
    for i, a in enumerate(bounds):
        for b in bounds[i + 1:]:
            assert a[2] <= b[0] or b[2] <= a[0] or a[3] <= b[1] or b[3] <= a[1], (a, b)
    # TAPCELL hai dau, cac cell sat nhau, x la boi cua pitch gate 54 nm
    taps = [i for i in m.insts if i.cell == TAP]
    assert len(taps) == 2
    xs = sorted(i.x for i in m.insts)
    assert all(x % CPP == 0 for x in xs)
    assert min(xs) == taps[0].x and max(xs) == taps[1].x
    ordered = sorted(bounds)
    for a, b in zip(ordered, ordered[1:]):
        assert a[2] == b[0]                     # abut
    assert ordered[0][0] == row.x0 and ordered[-1][2] == row.x1


def test_mirrored_row_instances_sit_on_top_edge():
    m, row = _predriver(mirror=True, y0=3 * H)
    for i in m.insts:
        assert i.mirror and i.y == 4 * H
    flat = _flat(m)
    for b in flat.on("BOUNDARY"):
        assert (b.y0, b.y1) == (3 * H, 4 * H)


def test_connect_rejects_conflicting_net_and_unknown_pin():
    m, _ = _predriver()
    with pytest.raises(ValueError):
        stdrow.assign(m, ("inv", "A"), "OTHER")
    with pytest.raises(KeyError):
        stdrow.assign(m, ("inv", "ZZ"), "X")
    with pytest.raises(KeyError):
        stdrow.assign(m, ("nope", "A"), "X")


def test_x0_must_be_gate_pitch_multiple():
    m = CellModel("X", 4000, H, ports=[])
    with pytest.raises(ValueError):
        stdrow.place(m, [(INV, "i")], 5 * NM, 0)


# ---------------------------------------------------------------- CDL -----
def _std_subckt_ports():
    out = {}
    cur = None
    for line in std_cdl("R").read_text().splitlines():
        if line.startswith("+") and cur:
            out[cur] += line[1:].split()
            continue
        mt = re.match(r"\.SUBCKT\s+(\S+)\s*(.*)", line, re.I)
        cur = mt.group(1) if mt else None
        if cur:
            out[cur] = mt.group(2).split()
    return out


def test_cdl_x_lines_follow_std_subckt_port_order():
    ports = _std_subckt_ports()
    m, _ = _predriver()
    text = cdl_text({"PRE": m}, "PRE", stubs={TAP: ["VDD", "VSS"]},
                    extern=stdrow.std_ports([c for c, _ in PRE]))
    got = [l for l in text.splitlines() if l.startswith("X")]
    # moi inst co dung 1 dong; thu tu chan = thu tu .SUBCKT cua PDK
    expect_nets = {
        "inv": {"A": "OE", "Y": "OE_n", "VDD": "VDDIO", "VSS": "VSS"},
        "nand": {"A": "A", "B": "OE", "Y": "PG", "VDD": "VDDIO", "VSS": "VSS"},
        "nor": {"A": "A", "B": "OE_n", "Y": "NG", "VDD": "VDDIO", "VSS": "VSS"},
    }
    want = [f"Xtap_inv{s} VDD VSS {TAP}".replace("VDD VSS", "VDDIO VSS") for s in "LR"]
    for cell, inst in PRE:
        want.append(f"X{inst} " + " ".join(expect_nets[inst][p] for p in ports[cell])
                    + f" {cell}")
    assert sorted(got) == sorted(want)
    assert len(got) == 5


def test_std_ports_reads_pdk_cdl():
    p = stdrow.std_ports([INV, NAND, NOR, BUF])
    assert p[INV] == ["A", "VDD", "VSS", "Y"]
    assert p[NAND] == ["A", "B", "VDD", "VSS", "Y"]
    with pytest.raises(KeyError):
        stdrow.std_ports([TAP])        # TAPCELL khong co .SUBCKT trong PDK
