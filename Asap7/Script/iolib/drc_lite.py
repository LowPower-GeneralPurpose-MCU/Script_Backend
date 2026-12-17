"""Kiem luat be rong / khoang cach / dien tich bang klayout, theo rules.py.

Khong thay Calibre: chi bat cac loi hinh hoc ma generator co the tu gay ra
(be rong, khoang cach canh-canh va dau-dau, dien tich, be rong toi da M8/M9,
be rong cho phep cua M4..M7).  Gia tri la nm, toa do model la dbu.
"""
import klayout.db as db

from . import rules
from .layers import NM


def region(model, layer):
    r = db.Region()
    for b in model.on(layer):
        r.insert(db.Box(b.x0, b.y0, b.x1, b.y1))
    return r.merged()


def _wide_polys(r, threshold_nm):
    """Cac da giac cua r (da merge) ma moi be rong deu >= threshold_nm."""
    bad = r.width_check(threshold_nm * NM)
    if bad.is_empty():
        return r
    return r - r.interacting(bad.polygons())


def check_region(r, layer):
    """{ten luat: so loi} cua mot Region da merge tren `layer` (M1..M9)."""
    rl = rules.RULES[layer]
    out = {}

    def add(name, n):
        if n:
            out[name] = n

    r = r.merged()
    add(f"{layer}.W.min", r.width_check(rl["w_min"] * NM).count())
    vert_tip = rl["dir"] == "H"   # day ngang -> dau day la canh doc

    if "s_by_width" in rl:       # M8 / M9: khoang cach theo be rong
        add(f"{layer}.S.1", r.space_check(rl["s_min"] * NM).count())
        for wth, sp in rl["s_by_width"]:
            wide = _wide_polys(r, wth)
            if wide.is_empty():
                continue
            rest = r - wide
            n = wide.space_check(sp * NM).count()
            if not rest.is_empty():
                n += wide.separation_check(rest, sp * NM).count()
            add(f"{layer}.S.wide{wth}", n)
        for ln, wmin in rl["w_by_len"]:
            n = 0
            for p in r.each():
                bb = p.bbox()
                if max(bb.width(), bb.height()) >= ln * NM:
                    n += db.Region(p).width_check(wmin * NM).count()
            add(f"{layer}.W.len{ln}", n)
    else:
        add(f"{layer}.S.1", r.space_check(rl["s_min"] * NM).count())
        if rl["tip_s"] > rl["s_min"]:
            # tip-to-tip: chi cap canh ngan (huong vuong goc day), theo metric
            # Projection nhu deck (PROJECTING NOT CORNER): cap chi cham goc khong tinh
            n = 0
            for ep in r.space_check(rl["tip_s"] * NM, False, db.Region.Projection):
                if all((e.dx() == 0) if vert_tip else (e.dy() == 0)
                       for e in (ep.first, ep.second)):
                    n += 1
            add(f"{layer}.S.tip", n)

    if rl["w_max"]:
        if layer in ("M8", "M9"):
            n = r.sized(-(rl["w_max"] // 2) * NM).count()   # be rong > 2000
            add(f"{layer}.W.max", n)
        else:
            add(f"{layer}.W.max", r.sized(-(rl["w_max"] // 2) * NM - 1).count())
    if "w_table" in rl:
        n = 0
        for p in r.each():
            bb = p.bbox()
            cross = min(bb.width(), bb.height()) // NM
            if p.is_box() and cross not in rl["w_table"]:
                n += 1
        add(f"{layer}.W.table", n)
    min_a = rl["area"] * NM * NM
    if min_a:
        add(f"{layer}.A.1", sum(1 for p in r.each() if p.area() < min_a))
    if rl["len_min"] > rl["w_min"]:
        add(f"{layer}.L.1", sum(1 for p in r.each()
                                if max(p.bbox().width(), p.bbox().height())
                                < rl["len_min"] * NM))
    return out


def check_model(model, layers=("M1", "M2", "M3", "M4", "M5", "M6", "M7", "M8", "M9")):
    """{lop: {luat: so loi}} chi gom lop co loi; rong = sach."""
    res = {}
    for layer in layers:
        r = region(model, layer)
        if r.is_empty():
            continue
        v = check_region(r, layer)
        if v:
            res[layer] = v
    return res
