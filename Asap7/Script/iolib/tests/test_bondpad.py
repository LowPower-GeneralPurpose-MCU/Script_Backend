import klayout.db as db

from iolib import bondpad, drc_lite, rules
from iolib.connectivity import net_at, nets_by_label
from iolib.layers import NM
from iolib.model import CellModel

UM = 4000


import pytest


@pytest.fixture(scope="module")
def pad():
    m = CellModel("BP", 60 * UM, 120 * UM, ports=["PAD"])
    return m, bondpad.draw(m, "PAD")


def _region(m, layer):
    return drc_lite.region(m, layer)


def test_m9_stripes_width_and_spacing(pad):
    m, stripes = pad
    r9 = _region(m, "M9")
    polys = list(r9.each())
    assert len(polys) == len(stripes) > 10
    for p in polys:
        bb = p.bbox()
        w = min(bb.width(), bb.height())
        assert 40 * NM <= w <= 2000 * NM
    xs = sorted((s[0], s[2]) for s in stripes)
    for (a0, a1), (b0, b1) in zip(xs, xs[1:]):
        # M9.S.8: hinh rong >= 1 um cach hinh khac >= 1 um (khong phai 0.5 um)
        assert b0 - a1 >= rules.min_space("M9", (a1 - a0) // NM) * NM
    assert drc_lite.check_model(m, ("M9",)) == {}
    # stripe nam trong y 5..72 va phu het be rong Pad
    assert min(s[1] for s in stripes) == 5 * UM
    assert max(s[3] for s in stripes) == 72 * UM
    assert min(s[0] for s in stripes) == 5 * UM
    assert max(s[2] for s in stripes) == 55 * UM


def test_v9_array_inside_m9_and_pad(pad):
    m, _ = pad
    v9 = _region(m, "V9")
    assert len(m.on("V9")) > 100000
    for b in m.on("V9"):
        assert (b.x1 - b.x0, b.y1 - b.y0) == (40 * NM, 40 * NM)
    assert v9.space_check(57 * NM).is_empty()
    assert v9.width_check(40 * NM).is_empty()
    grown = v9.sized(20 * NM)
    inside = _region(m, "M9") & _region(m, "Pad")
    assert (grown - inside).is_empty()          # bao >= 20 nm quanh moi V9
    # va moi stripe co V9
    for p in _region(m, "M9").each():
        assert not (db.Region(p) & v9).is_empty()


def test_pad_is_one_50um_block(pad):
    m, _ = pad
    pad = _region(m, "Pad")
    assert pad.count() == 1
    bb = pad.bbox()
    assert (bb.left, bb.bottom, bb.right, bb.top) == (5 * UM, 5 * UM, 55 * UM, 55 * UM)
    assert pad.area() == 50 * UM * 50 * UM
    assert len(m.on("Pad")) == 1


def test_all_stripes_share_the_pad_net(pad):
    m, stripes = pad
    nets = nets_by_label(m)
    assert set(nets) == {"PAD"}
    for x0, y0, x1, y1 in stripes:
        assert net_at(m, "M9", (x0 + x1) // 2, (y0 + y1) // 2) == nets["PAD"]
    assert [t.layer for t in m.labels] == ["M9_PIN"]


def test_net_name_is_a_parameter():
    m = CellModel("BP", 60 * UM, 120 * UM, ports=["X"])
    bondpad.draw(m, "MYPAD")
    assert [t.text for t in m.labels] == ["MYPAD"]
