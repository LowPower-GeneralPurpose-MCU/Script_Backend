"""Via stack va mang via, theo bang luat trong rules.py (toa do dbu, 4 dbu = 1 nm)."""
from . import rules
from .layers import NM

_METALS = ["M1", "M2", "M3", "M4", "M5", "M6", "M7", "M8", "M9"]
TIP_SIDE = {"M2": 38, "M3": 38}   # do dai toi thieu mieng stack (nm), xem _grow


def _foot(via, which, cx, cy):
    """Hinh chu nhat (x0, y0, x1, y1, dbu) ma kim loai `which` ("below" hoac
    "above") cua via phai phu quanh cut tam (cx, cy)."""
    v = rules.VIA[via]
    w, h = v["size"]
    ex, ey = v["enc_" + which]
    hx = (w + 2 * ex) * NM // 2
    hy = (h + 2 * ey) * NM // 2
    layer = v[which]
    r = rules.RULES[layer]
    # be rong vuong goc voi day khong duoc nho hon w_min
    if r["dir"] == "H":
        hy = max(hy, r["w_min"] * NM // 2)
    else:
        hx = max(hx, r["w_min"] * NM // 2)
    return (cx - hx, cy - hy, cx + hx, cy + hy)


def _grow(layer, rect):
    """Keo dai mieng theo chieu day cho du do dai toi thieu va dien tich toi
    thieu (doi xung quanh tam)."""
    r = rules.RULES[layer]
    x0, y0, x1, y1 = rect
    if r["dir"] == "H":
        cross, length = y1 - y0, x1 - x0
    else:
        cross, length = x1 - x0, y1 - y0
    # dien tich (nm^2) / be rong (nm), lam tron len
    cross_nm = cross / NM
    need_nm = max(r["len_min"], int(-(-r["area"] // cross_nm)))
    if layer in TIP_SIDE:
        # M2/M3.S.2: canh <= 36 nm la "dau day", phai cach than day khac >= 25
        # nm.  Mieng 28 nm (vua du dien tich) co ca bon canh la dau day nen nam
        # sat mot day dai o track ke (khe 18) la loi (Calibre 2026-12-18, chan Y
        # NAND -> PG); dai >= 38 nm thi canh dai thanh than day, khe 18 hop le.
        need_nm = max(need_nm, TIP_SIDE[layer])
    delta = need_nm * NM - length
    if delta <= 0:
        return rect
    lo, hi = delta // 2, delta - delta // 2
    if r["dir"] == "H":
        return (x0 - lo, y0, x1 + hi, y1)
    return (x0, y0 - lo, x1, y1 + hi)


def stack(m, x, y, lo, hi):
    """Chong via tu kim loai `lo` len `hi` (vi du "M2", "M9") tai (x, y).

    Moi lop via V(lo+1)..V(hi) co dung mot cut.  Mieng M4..M7 duoc ep tam len
    track (M4 y = 36 + 48k, M5 x = 36 + 48k, M6 y = 48 + 64k, M7 x = 48 + 64k nm), cac lop khac
    giu toa do (x, y) ban dau, nen mieng noi giua hai lop (vi du M3 tu y den
    track M4) tu keo dai.  Moi mieng du enclosure cua cac cut cham no, du
    do dai/dien tich toi thieu.

    Tra ve {"vias": {"V2": (cx, cy)}, "pieces": {"M2": (x0, y0, x1, y1)}}.
    """
    if lo not in _METALS or hi not in _METALS or _METALS.index(lo) >= _METALS.index(hi):
        raise ValueError(f"lo/hi khong hop le: {lo} {hi}")
    i0, i1 = _METALS.index(lo), _METALS.index(hi)
    cx, cy = x, y
    pos = {}      # lop -> toa do tam (x neu doc, y neu ngang)
    for i in range(i0, i1 + 1):
        layer = _METALS[i]
        if rules.RULES[layer]["dir"] == "V":
            if layer in ("M5", "M7"):
                cx = rules.track(layer, cx / NM) * NM
            pos[layer] = cx
        else:
            if layer in ("M4", "M6"):
                cy = rules.track(layer, cy / NM) * NM
            pos[layer] = cy

    def center(a, b):  # toa do cut giua kim loai a va b
        px = pos[a] if rules.RULES[a]["dir"] == "V" else pos[b]
        py = pos[a] if rules.RULES[a]["dir"] == "H" else pos[b]
        return px, py

    vias, feet = {}, {n: [] for n in _METALS[i0:i1 + 1]}
    for i in range(i0, i1):
        a, b = _METALS[i], _METALS[i + 1]
        name = f"V{i + 1}"
        c = center(a, b)
        vias[name] = c
        feet[a].append(_foot(name, "below", *c))
        feet[b].append(_foot(name, "above", *c))
    pieces = {}
    for layer, fs in feet.items():
        rect = (min(f[0] for f in fs), min(f[1] for f in fs),
                max(f[2] for f in fs), max(f[3] for f in fs))
        rect = _grow(layer, rect)
        pieces[layer] = rect
        m.box(layer, *rect)
    for name, (vx, vy) in vias.items():
        w, h = rules.VIA[name]["size"]
        m.box(name, vx - w * NM // 2, vy - h * NM // 2,
              vx + w * NM // 2, vy + h * NM // 2)
    return {"vias": vias, "pieces": pieces}


def array(m, box, via, below, above, metal=False):
    """Mang cut `via` deu trong hinh chu nhat box = (x0, y0, x1, y1) dbu: cach
    nhau dung khoang cach toi thieu (`rules.VIA[via]["s_min"]`), cach mep box
    du de kim loai `below` va `above` (neu box la hinh kim loai) bao cut theo
    enclosure.  metal=True ve luon hai hinh kim loai bang box.  Tra ve danh
    sach (x0, y0, x1, y1) cua cac cut."""
    v = rules.VIA[via]
    if (v["below"], v["above"]) != (below, above):
        raise ValueError(f"{via} noi {v['below']}-{v['above']}, khong phai {below}-{above}")
    x0, y0, x1, y1 = box
    w, h = (s * NM for s in v["size"])
    mx = max(v["enc_below"][0], v["enc_above"][0]) * NM
    my = max(v["enc_below"][1], v["enc_above"][1]) * NM
    ix0, iy0, ix1, iy1 = x0 + mx, y0 + my, x1 - mx, y1 - my
    px, py = w + v["s_min"] * NM, h + v["s_min"] * NM
    nx = (ix1 - ix0 - w) // px + 1 if ix1 - ix0 >= w else 0
    ny = (iy1 - iy0 - h) // py + 1 if iy1 - iy0 >= h else 0
    if metal:
        m.box(below, *box)
        m.box(above, *box)
    out = []
    if nx <= 0 or ny <= 0:
        return out
    sx = ix0 + ((ix1 - ix0) - ((nx - 1) * px + w)) // 2
    sy = iy0 + ((iy1 - iy0) - ((ny - 1) * py + h)) // 2
    for j in range(ny):
        for i in range(nx):
            r = (sx + i * px, sy + j * py, sx + i * px + w, sy + j * py + h)
            m.box(via, *r)
            out.append(r)
    return out
