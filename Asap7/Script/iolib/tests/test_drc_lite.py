import pytest

from iolib import drc_lite
from iolib.layers import NM
from iolib.model import CellModel

UM = 4000


def _m(*boxes):
    m = CellModel("T", 10, 10, ports=[])
    for layer, x0, y0, x1, y1 in boxes:
        m.box(layer, x0, y0, x1, y1)
    return m


def test_m8_wide_stripes_need_one_um_gap():
    # plan goc: soc 1.6 um, khe 0.6 um -> vi pham M8.S.8 (rong >= 1 um can 1 um)
    bad = _m(("M8", 0, 0, 60 * UM, 1600 * NM), ("M8", 0, 2200 * NM, 60 * UM, 3800 * NM))
    assert "M8.S.wide1000" in drc_lite.check_model(bad)["M8"]
    ok = _m(("M8", 0, 0, 60 * UM, 1 * UM), ("M8", 0, 2 * UM, 60 * UM, 3 * UM))
    assert drc_lite.check_model(ok) == {}
    close = _m(("M8", 0, 0, 60 * UM, 1 * UM), ("M8", 0, 1900 * NM, 60 * UM, 2900 * NM))
    assert "M8.S.wide1000" in drc_lite.check_model(close)["M8"]


def test_m9_gap_half_um_for_narrow_stripes():
    m = _m(("M9", 0, 0, 800 * NM, 10 * UM), ("M9", 1300 * NM, 0, 2100 * NM, 10 * UM))
    assert drc_lite.check_model(m) == {}
    m = _m(("M9", 0, 0, 800 * NM, 10 * UM), ("M9", 1200 * NM, 0, 2000 * NM, 10 * UM))
    assert "M9.S.wide500" in drc_lite.check_model(m)["M9"]


def test_m8_max_width_two_um():
    ok = _m(("M8", 0, 0, 60 * UM, 2 * UM))
    assert drc_lite.check_model(ok) == {}
    bad = _m(("M8", 0, 0, 60 * UM, 2100 * NM))
    assert "M8.W.max" in drc_lite.check_model(bad)["M8"]


def test_m8_min_width_by_length_and_area():
    # 40 nm x 2 um (>= 1.8 um) can rong 120 nm
    m = _m(("M8", 0, 0, 2 * UM, 40 * NM))
    assert "M8.W.len1800" in drc_lite.check_model(m)["M8"]
    m = _m(("M8", 0, 0, 100 * NM, 40 * NM))
    assert "M8.A.1" in drc_lite.check_model(m)["M8"]
    m = _m(("M8", 0, 0, 188 * NM, 40 * NM))
    assert drc_lite.check_model(m) == {}


def test_m1_m3_width_space():
    assert drc_lite.check_model(_m(("M2", 0, 0, 100 * NM, 17 * NM)))["M2"]
    two = _m(("M2", 0, 0, 100 * NM, 18 * NM), ("M2", 0, 35 * NM, 100 * NM, 53 * NM))
    assert "M2.S.1" in drc_lite.check_model(two)["M2"]
    ok = _m(("M2", 0, 0, 100 * NM, 18 * NM), ("M2", 0, 36 * NM, 100 * NM, 54 * NM))
    assert drc_lite.check_model(ok) == {}


def test_m4_width_table_and_length():
    assert drc_lite.check_model(_m(("M4", 0, 0, 84 * NM, 24 * NM))) == {}
    assert "M4.W.table" in drc_lite.check_model(_m(("M4", 0, 0, 84 * NM, 48 * NM)))["M4"]
    assert "M4.L.1" in drc_lite.check_model(_m(("M4", 0, 0, 40 * NM, 24 * NM)))["M4"]
    tips = _m(("M4", 0, 0, 100 * NM, 24 * NM), ("M4", 130 * NM, 0, 230 * NM, 24 * NM))
    assert "M4.S.tip" in drc_lite.check_model(tips)["M4"]
