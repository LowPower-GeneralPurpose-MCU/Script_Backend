import pytest

from iolib import drc_lite, rings, rules
from iolib.connectivity import flatten, net_at, nets_by_label
from iolib.layers import NM
from iolib.model import CellModel, Inst

UM = 4000
NETS = ("VDDIO", "VSS", "VDD")


def _ring_cell(name, width_um):
    m = CellModel(name, round(width_um * UM), 120 * UM, ports=list(NETS))
    return m, rings.draw(m, width_um)


def _stripe_probe(res, x):
    """Moi (net, x, y) giua mot soc: (net, x, y_giua)."""
    return [(n, x, (y0 + y1) // 2) for n, rs in res.items() for y0, y1 in rs]


def test_three_distinct_nets_each_stripe_width_and_spacing():
    m, res = _ring_cell("R60", 60)
    assert set(res) == set(NETS)
    assert all(len(v) == 3 for v in res.values())
    nets = nets_by_label(m)
    assert set(nets) == set(NETS)
    assert len({nets[n] for n in NETS}) == 3
    # moi soc cua mot ring cung net voi nhan cua ring do (3 soc duoc noi)
    for n, x, y in _stripe_probe(res, 30 * UM):
        assert net_at(m, "M8", x, y) == nets[n], (n, y)
    stripes = sorted((y0, y1) for rs in res.values() for y0, y1 in rs)
    assert stripes[0][0] >= 74 * UM and stripes[-1][1] <= 92 * UM
    for y0, y1 in stripes:
        assert y1 - y0 <= 2000 * NM
    for (a0, a1), (b0, b1) in zip(stripes, stripes[1:]):
        # M8.S.*: soc rong >= 1 um cach soc ke >= 1 um
        assert b0 - a1 >= rules.min_space("M8", (a1 - a0) // NM) * NM
    for p in drc_lite.region(m, "M8").each():
        bb = p.bbox()
        assert min(bb.width(), bb.height()) <= 2000 * NM
    assert drc_lite.check_model(m, ("M8", "M9")) == {}


def test_without_ties_stripes_of_one_ring_would_be_separate():
    """Doi chung: bo M9 + V8 thi 3 soc cua mot ring thanh 3 net."""
    m, res = _ring_cell("R60", 60)
    m.boxes[:] = [b for b in m.boxes if b.layer not in ("M9", "V8")]
    probes = [net_at(m, "M8", 30 * UM, (y0 + y1) // 2) for y0, y1 in res["VSS"]]
    assert len(set(probes)) == 3


def test_two_cells_abut_each_ring_is_one_net():
    cell, res = _ring_cell("R60", 60)
    top = CellModel("TOP", 120 * UM, 120 * UM, ports=list(NETS))
    nm = tuple((n, n) for n in NETS)
    top.insts.append(Inst("R60", "a", 0, 0, nm))
    top.insts.append(Inst("R60", "b", 60 * UM, 0, nm))
    flat = flatten({"R60": cell, "TOP": top}, "TOP")
    nets = nets_by_label(flat)
    assert len({nets[n] for n in NETS}) == 3
    for n, _, y in _stripe_probe(res, 0):
        for x in (1 * UM, 59 * UM, 61 * UM, 119 * UM):
            assert net_at(flat, "M8", x, y) == nets[n], (n, x)
    r8 = drc_lite.region(flat, "M8")
    assert r8.count() == 9                    # moi soc noi qua cho giap
    for p in r8.each():
        assert p.bbox().width() == 120 * UM
    assert drc_lite.check_model(flat, ("M8", "M9")) == {}


@pytest.mark.parametrize("w", [1, 5, 10])
def test_filler_widths(w):
    m, res = _ring_cell(f"R{w}", w)
    assert set(res) == set(NETS)
    nets = nets_by_label(m)
    assert len({nets[n] for n in NETS}) == 3
    for n, x, y in _stripe_probe(res, w * UM // 2):
        assert net_at(m, "M8", x, y) == nets[n]
    for b in m.on("M8"):
        assert b.x0 == 0 and b.x1 == w * UM
    assert drc_lite.check_model(m, ("M8", "M9")) == {}


def test_fillers_next_to_io_cell_keep_three_nets():
    cells = {n: _ring_cell(n, w)[0] for n, w in (("R60", 60), ("R1", 1), ("R5", 5))}
    top = CellModel("TOP", 66 * UM, 120 * UM, ports=list(NETS))
    nm = tuple((n, n) for n in NETS)
    for name, x in (("R60", 0), ("R5", 60 * UM), ("R1", 65 * UM)):
        top.insts.append(Inst(name, "i" + name, x, 0, nm))
    models = dict(cells, TOP=top)
    flat = flatten(models, "TOP")
    nets = nets_by_label(flat)
    assert len({nets[n] for n in NETS}) == 3
    assert drc_lite.region(flat, "M8").count() == 9
    assert drc_lite.check_model(flat, ("M8", "M9")) == {}
