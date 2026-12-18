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


# ---- cac luat Calibre IO_BIDIR 2026-12-18 bao ma ban truoc khong kiem --------
# Moi test dung lai dung hinh loi (toa do lay tu run_drc/IO_BIDIR.*.drc.db) va
# hinh da sua; check_aux phai bat hinh cu va bo qua hinh moi.
def _aux(*boxes):
    return drc_lite.check_aux(_m(*boxes))


def test_m3_tip_to_side_rail_bars():
    """M3.S.2: thanh rail_high 18 x 34 nm (hai canh <= 36 la dau day) cach
    than thanh rail_low dai 18 nm (x 27..45 / 63..81 cu) -> loi; khe 36 (27 / 81)
    thi sach."""
    long_bar = ("M3", 27 * NM, -17 * NM, 45 * NM, 557 * NM)
    old = ("M3", 63 * NM, 253 * NM, 81 * NM, 287 * NM)
    new = ("M3", 72 * NM, 253 * NM, 90 * NM, 287 * NM)
    assert _aux(long_bar, old) == {"M3.S.2": 1}
    assert _aux(long_bar, new) == {}


def test_m2_short_stack_piece_next_to_long_wire():
    """M2.S.2 (chan Y NAND -> PG): mieng stack 28 x 18 nm o track ke mot day M2
    dai, khe 18 -> loi; mieng dai 38 nm thi canh dai la than day -> sach."""
    wire = ("M2", 8167 * NM, 95148 * NM, 8573 * NM, 95166 * NM)
    assert _aux(wire, ("M2", 8383 * NM, 95184 * NM, 8411 * NM, 95202 * NM)) == {"M2.S.2": 1}
    assert _aux(wire, ("M2", 8378 * NM, 95184 * NM, 8416 * NM, 95202 * NM)) == {}


def test_m9_internal_two_to_ten_um_counts_the_length_too():
    """M9.W.5 (INTERNAL M9 > 2 < 10): dai M9 ring 0.2 x 5 um bi bat vi chieu dai
    5 um; 0.2 x 10 um va soc pad 2 x 67 um thi khong."""
    assert _aux(("M9", 0, 74 * UM, 200 * NM, 79 * UM)) == {"M9.W.5": 1}
    assert _aux(("M9", 0, 74 * UM, 200 * NM, 84 * UM)) == {}
    assert _aux(("M9", 0, 5 * UM, 2 * UM, 72 * UM)) == {}
    assert _aux(("M8", 0, 74 * UM, 4320 * NM, 75 * UM)) == {"M8.W.5": 1}


def test_v7_must_be_as_tall_as_m8():
    """V7.M8.AUX.2: V7 32 x 32 trong M8 cao 40 (stack cu) hoac giua soc ring
    1 um -> loi; V7 32 x 40 tren M8 40, V7 32 x 1000 tren soc 1 um -> sach."""
    m8 = ("M8", 0, 0, 200 * NM, 40 * NM)
    m7 = ("M7", 32 * NM, -11 * NM, 64 * NM, 51 * NM)         # track M7 x = 48
    assert _aux(m8, m7, ("V7", 32 * NM, 4 * NM, 64 * NM, 36 * NM)) == {"V7.M8.AUX.2": 1}
    assert _aux(m8, m7, ("V7", 32 * NM, 0, 64 * NM, 40 * NM)) == {}
    ring = ("M8", 0, 74 * UM, 60 * UM, 75 * UM)
    x7 = 5024 * NM                                           # track M7 x = 5040
    r7 = ("M7", x7, 70 * UM, x7 + 32 * NM, 75 * UM + 11 * NM)
    assert _aux(ring, r7, ("V7", x7, 74484 * NM, x7 + 32 * NM, 74516 * NM)) \
        == {"V7.M8.AUX.2": 1}
    assert _aux(ring, r7, ("V7", x7, 74 * UM, x7 + 32 * NM, 75 * UM)) == {}


def test_v1_to_v6_stack_vias_are_full_width():
    """Cac via stack hien co (V1..V6) da dung V*.M*.AUX.2 (Calibre 0 loi): bo
    kiem cung phai cho 0, ke ca V7 sau khi doi kich thuoc."""
    from iolib import vias
    m = CellModel("S", 10, 10, ports=[])
    vias.stack(m, 5 * UM, 60 * UM, "M1", "M9")
    assert drc_lite.check_aux(m) == {}


def test_gate_columns_must_not_face_each_other():
    """GATE.AUX.2: hai doan GATE cung cot (ESD_N y .. 59.675 va hang predriver
    y 95.035 ..) -> loi; lap khe thanh mot cot -> sach.  GATE.S.3: cot phai co
    hang xom cung khoang y cach tam 54 nm."""
    a = ("GATE", 7955 * NM, 59125 * NM, 7975 * NM, 59675 * NM)
    b = ("GATE", 7955 * NM, 95035 * NM, 7975 * NM, 95315 * NM)
    n = [("GATE", x0 + 54 * NM, y0, x1 + 54 * NM, y1) for _, x0, y0, x1, y1 in (a, b)]
    assert _aux(a, b, *n) == {"GATE.AUX.2": 2}
    fill = ("GATE", 7955 * NM, 59675 * NM, 7975 * NM, 95035 * NM)
    nfill = ("GATE", 8009 * NM, 59675 * NM, 8029 * NM, 95035 * NM)
    assert _aux(a, b, fill, *n, nfill) == {}
    # chi lap mot cot: cot ben canh con doi mat, va cac doan khong con hang xom
    # cung khoang y
    assert _aux(a, b, fill, *n) == {"GATE.AUX.2": 1, "GATE.S.3": 3}


def test_m4_to_m7_track_grid_and_no_bend():
    """M4.AUX.1: tam cu 3 + 48k (canh y -9 / 15 + 48k) -> loi; tam 36 + 48k -> sach.
    M7.AUX.2: canh tren luoi 32 nhung tam 64k + 16 -> loi.  M5.AUX.3: mieng pin
    120 nm chong len day 24 nm (chu T) -> loi."""
    assert _aux(("M4", 0, (3 + 480 - 12) * NM, 100 * NM, (3 + 480 + 12) * NM)) \
        == {"M4.AUX.1": 1}
    assert _aux(("M4", 0, (36 + 480 - 12) * NM, 100 * NM, (36 + 480 + 12) * NM)) == {}
    assert _aux(("M7", 640 * NM, 0, 672 * NM, 400 * NM)) == {"M7.AUX.2": 1}
    assert _aux(("M7", (688 - 16) * NM, 0, (688 + 16) * NM, 400 * NM)) == {}
    x5 = (36 + 48 * 168) * NM
    line = ("M5", x5 - 12 * NM, 0, x5 + 12 * NM, 23 * UM)
    pin = ("M5", x5 - 60 * NM, 21 * UM, x5 + 60 * NM, 23 * UM)
    assert _aux(line, pin) == {"M5.AUX.3": 1}
    assert _aux(line) == {}


def test_adjacent_track_tips():
    """Hai mieng M4 cua stack chan A / Y BUFx4 (track ke nhau, lech 15 nm theo
    x, khong chay song song) -> M4.S.3; chay song song 30 nm -> S.5; song song
    du dai ma dau cung phia lech 20 nm -> S.4; dau lech >= 40 -> sach."""
    def m4(x0, x1, k):
        y = (36 + 48 * k) * NM
        return ("M4", x0 * NM, y - 12 * NM, x1 * NM, y + 12 * NM)
    assert _aux(m4(0, 84, 0), m4(99, 183, 1)) == {"M4.S.3": 1}
    assert _aux(m4(0, 84, 0), m4(54, 138, 1)) == {"M4.S.5": 1}
    assert _aux(m4(0, 200, 0), m4(20, 300, 1)) == {"M4.S.4": 1}
    assert _aux(m4(0, 200, 0), m4(40, 300, 1)) == {}
    assert _aux(m4(0, 84, 0), m4(124, 208, 1)) == {}
    assert _aux(m4(0, 84, 0), m4(99, 183, 2)) == {}          # cach mot track
