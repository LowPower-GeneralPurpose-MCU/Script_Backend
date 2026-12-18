"""Kiem luat be rong / khoang cach / dien tich bang klayout, theo rules.py.

Khong thay Calibre: chi bat cac loi hinh hoc ma generator co the tu gay ra
(be rong, khoang cach canh-canh va dau-dau, dien tich, be rong toi da M8/M9,
be rong cho phep cua M4..M7; check_aux: luoi track / khong be goc M4..M7, track
ke nhau, dau-than M2/M3, M8/M9 2..10 um, GATE lien cot, via rong bang kim loai).
Gia tri la nm, toa do model la dbu.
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


# ---------------------------------------------------------------------------
# Cac luat Calibre ma kiem be rong / khoang cach o tren khong bat duoc.  Moi ham
# nhan Region da merge (dbu) va tra ve so loi; `check_aux` gom tat ca theo lop.
# Da doi chieu voi lan chay Calibre IO_BIDIR 2026-12-18 18:23 (truoc khi sua):
# tests/test_drc_lite.py dung lai tung hinh loi Calibre da bao.

# luoi canh / track M4..M7 voi VAR_M*_OFFSET = 0 (cell o goc):
#   M*.AUX.1: canh vuong goc chieu day nam tren luoi `grid` (24 / 32 nm);
#   M*.AUX.2: duong tam day be rong toi thieu nam tren luoi 2*grid, lech
#             -grid/2 (tam = 2*grid*k - grid/2, vi du M4 y = 48k - 12).
TRACK_GRID = {"M4": 24, "M5": 24, "M6": 32, "M7": 32}
T2T = 44          # VAR_BLOCK_MASK_T2T: chieu dai chay song song toi thieu (M*.S.5)
TIP_W = 40        # VAR_BLOCK_MASK_W: dau-dau tren track ke nhau (M*.S.2/3/4)


def _span(bb, axis):
    """(lo, hi) cua hop theo truc 'x' hoac 'y'."""
    return (bb.left, bb.right) if axis == "x" else (bb.bottom, bb.top)


def track_grid(r, layer):
    """{"AUX.1": n, "AUX.2": n, "AUX.3": n} cho M4..M7 (r da merge).

    AUX.3 (khong be goc): moi da giac phai la hinh chu nhat."""
    g = TRACK_GRID[layer] * NM
    w_min = rules.RULES[layer]["w_min"] * NM
    cross = "y" if rules.RULES[layer]["dir"] == "H" else "x"
    out = {"AUX.1": 0, "AUX.2": 0, "AUX.3": 0}
    for p in r.each():
        if not p.is_box():
            out["AUX.3"] += 1
        pts = list(p.each_point_hull())
        if any(((pt.y if cross == "y" else pt.x) % g) for pt in pts):
            out["AUX.1"] += 1
            continue
        lo, hi = _span(p.bbox(), cross)
        if p.is_box() and hi - lo == w_min and ((lo + hi) // 2 + g // 2) % (2 * g):
            out["AUX.2"] += 1
    return {k: v for k, v in out.items() if v}


def adjacent_ok(p, q):
    """Hai khoang (lo, hi) dbu theo chieu day cua hai hinh tren hai track ke
    nhau co hop le khong: khong chay song song thi khe dau-dau >= 40 nm
    (M*.S.3); co chay song song thi dai >= 44 nm (S.5) va hai dau cung phia
    lech nhau >= 40 nm (S.4; dau trung nhau cung khong dung, cho chac)."""
    ov = min(p[1], q[1]) - max(p[0], q[0])
    if ov <= 0:
        return -ov >= TIP_W * NM
    return ov >= T2T * NM and all(abs(e - f) >= TIP_W * NM
                                  for e, f in ((p[0], q[0]), (p[1], q[1])))


def adjacent_pairs(r, layer):
    """[(luat, hop a, hop b)] cac cap hinh tren hai track ke nhau (khe ngang
    s_min .. 1.25 x w_min, khong co track nao o giua) vi pham adjacent_ok:
      S.5: chay song song (chieu chong len nhau theo chieu day) > 0 ma < 44;
      S.4: co chay song song, hai dau day cung phia lech nhau 0 < d < 40;
      S.3: khong chay song song, khe dau-dau theo chieu day < 40."""
    rl = rules.RULES[layer]
    along = "x" if rl["dir"] == "H" else "y"
    cross = "y" if along == "x" else "x"
    lo_gap, hi_gap = rl["s_min"] * NM, rl["w_min"] * NM * 5 // 4
    boxes = sorted((p.bbox() for p in r.each()), key=lambda b: _span(b, cross)[0])
    out = []
    for i, a in enumerate(boxes):
        a0, a1 = _span(a, cross)
        for b in boxes[i + 1:]:
            b0, b1 = _span(b, cross)
            if b0 - a1 > hi_gap:
                break
            gap = max(b0 - a1, a0 - b1)
            if not lo_gap <= gap <= hi_gap:
                continue
            p, q = _span(a, along), _span(b, along)
            if adjacent_ok(p, q):
                continue
            ov = min(p[1], q[1]) - max(p[0], q[0])
            if ov <= 0:
                out.append(("S.3", a, b))
            elif ov < T2T * NM:
                out.append(("S.5", a, b))
            else:
                out.append(("S.4", a, b))
    return out


def adjacent_tracks(r, layer):
    """{"S.3"/"S.4"/"S.5": so cap} theo adjacent_pairs."""
    out = {}
    for k, _, _ in adjacent_pairs(r, layer):
        out[k] = out.get(k, 0) + 1
    return out


def tip_to_side(r, tip_max=36, space=25):
    """M2.S.2 / M3.S.2: canh <= tip_max (dau day) cach canh > tip_max (than day)
    cua hinh khac < space, do theo hinh chieu (PROJECTING NOT CORNER)."""
    lim = (tip_max + 1) * NM
    n = 0
    for ep in r.space_check(space * NM, True, db.Region.Projection):
        a, b = ep.first.length() < lim, ep.second.length() < lim
        n += a != b
    return n


def long_width(r, lo_um=2.0, hi_um=10.0):
    """M8.W.5 / M9.W.5 (INTERNAL > 2 < 10 um): moi cap canh doi dien ben trong
    mot da giac, ke ca theo chieu dai, khong duoc cach nhau trong (2, 10) um."""
    hi, lo = round(hi_um * 4000), round(lo_um * 4000)
    return sum(1 for ep in r.width_check(hi, False, db.Region.Projection)
               if ep.distance() > lo)


def gate_facing(r):
    """GATE.AUX.2 (EXTERNAL GATE_HE > 0 < 1000 OPPOSITE): hai da giac GATE
    chong nhau theo x ma tach nhau theo y (canh ngang doi mat) -> loi; gate
    phai lien mot doc tu dau den cuoi, cat dien bang GCUT."""
    boxes = sorted((p.bbox() for p in r.each()), key=lambda b: b.left)
    n = 0
    for i, a in enumerate(boxes):
        for b in boxes[i + 1:]:
            if b.left >= a.right:
                break
            if b.bottom >= a.top or a.bottom >= b.top:
                n += 1
    return n


def gate_neighbor(r, cpp=54):
    """GATE.S.3 (NOT WITH NEIGHBOR GATE >= 1 SPACE == 0.054 CENTERS ORTHOGONAL
    ONLY): moi da giac GATE (da merge) phai co mot da giac khac cung khoang y
    (tam thang hang ngang) cach tam dung cpp nm.  Lap cot gate (gate_facing)
    lam cac cot dai ngan khac nhau nen phai kiem lai luat nay."""
    key = {}
    boxes = [p.bbox() for p in r.each()]
    for b in boxes:
        key.setdefault((b.bottom, b.top), set()).add(b.left + b.right)
    d = 2 * cpp * NM
    return sum(1 for b in boxes
               if not {b.left + b.right - d, b.left + b.right + d}
               & key[(b.bottom, b.top)])


def via_full_width(via_r, metal_r):
    """V*.M*.AUX.2 / V0.M1.AUX.3: via phai co hai canh doi dien trung canh kim
    loai (via rong dung bang day theo phuong vuong goc chieu dai).  Tra ve so
    via khong co cap canh nao nhu vay."""
    n = 0
    for p in via_r.each():
        b = p.bbox()

        def free(strip):
            return (db.Region(strip) & metal_r).is_empty()

        tb = free(db.Box(b.left, b.top, b.right, b.top + 1)) and \
            free(db.Box(b.left, b.bottom - 1, b.right, b.bottom))
        lr = free(db.Box(b.right, b.bottom, b.right + 1, b.top)) and \
            free(db.Box(b.left - 1, b.bottom, b.left, b.top))
        inside = (db.Region(b) - metal_r).is_empty()
        if not (inside and (tb or lr)):
            n += 1
    return n


def check_aux(model):
    """{luat: so loi} cac luat AUX / tip / W.5 o tren, tren model phang (gom ca
    hinh std cell neu da flatten).  Rong = sach."""
    out = {}

    def add(name, n):
        if n:
            out[name] = n

    for layer in ("M4", "M5", "M6", "M7"):
        r = region(model, layer)
        for k, v in track_grid(r, layer).items():
            add(f"{layer}.{k}", v)
        for k, v in adjacent_tracks(r, layer).items():
            add(f"{layer}.{k}", v)
    for layer in ("M2", "M3"):
        add(f"{layer}.S.2", tip_to_side(region(model, layer)))
    for layer in ("M8", "M9"):
        add(f"{layer}.W.5", long_width(region(model, layer)))
    gate = region(model, "GATE")
    add("GATE.AUX.2", gate_facing(gate))
    add("GATE.S.3", gate_neighbor(gate))
    for i in range(1, 8):
        v = region(model, f"V{i}")
        if not v.is_empty():
            add(f"V{i}.M{i + 1}.AUX.2", via_full_width(v, region(model, f"M{i + 1}")))
    return out
