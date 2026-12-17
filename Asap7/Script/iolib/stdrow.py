"""Hang std cell ASAP7 dat trong pad (predriver, bo nhan) va noi day bang
V1 + M2 ngang.

Rong cell, hinh chan va nhan chan (M1, 19/251) doc tu GDS cua PDK; thu tu chan
CDL doc tu CDL/LVS cua PDK.  Hang cao 270 nm, TAPCELL hai dau, cac cell sat
nhau; x0 la boi cua pitch gate 54 nm.  Hang le lat MX (mirror=True): cell dat o
mep tren hang, nhan va landing doi theo.

Noi day: M2 ngang rong 18 nm tren 6 track cua std cell (tam y = 45 + 36k nm,
k = 0..5, tinh theo cell ke ca khi lat).  Moi chan co mot so landing = giao cua
track voi M1 cua chan (x theo hinh M1 that, khong theo luoi) sao cho V1 (18 x 18 nm) nam trong M1 voi enclosure 5 nm
theo y (V1.M1.EN.1): V1 chi roi vao M1 cua dung chan do nen M2 khong bao gio
cham M1 chan khac.  `connect` chon mot track ma ca hai chan deu co landing va
doan M2 khong vi pham khoang cach M2 (canh 18, dau-dau 27 nm) voi M2 da co
trong model; trang thai chi la cac hop M2 da ve nen khong co bien toan cuc.

Ten net cua chan ghi vao `Inst.nets` cua model (connect / assign), nen
flatten va CDL dung duoc ngay.
"""
import dataclasses
import re
from dataclasses import dataclass, field

import klayout.db as db

from .connectivity import _std_shapes
from .layers import NM
from .model import Inst
from .pdk import std_cdl, std_gds

TAP = "TAPCELL_ASAP7_75t_R"
CPP = 54 * NM                   # pitch gate
ROW_H = 270 * NM
V = 9 * NM                      # nua canh V1 (18 nm)
ENC_X = 14 * NM                 # M2 bao V1 5 nm o hai dau
ENC_Y = 14 * NM                 # M1 bao V1 5 nm theo y
M2_SPACE = 18 * NM              # canh-canh
M2_TIP = 27 * NM                # dau-dau
TRACKS = [(45 + 36 * k) * NM for k in range(6)]   # tam track M2 trong cell
SUPPLY = ("VDD", "VSS")

_PORTS = {}
_LANDING = {}


# -------------------------------------------------------------- PDK info ---
def _cdl_ports():
    if not _PORTS:
        cur = None
        for line in std_cdl("R").read_text().splitlines():
            if line.startswith("+") and cur:
                _PORTS[cur] += line[1:].split()
                continue
            mt = re.match(r"\.SUBCKT\s+(\S+)\s*(.*)", line, re.I)
            cur = mt.group(1) if mt else None
            if cur:
                _PORTS[cur] = mt.group(2).split()
    return _PORTS


def std_ports(cells):
    """{cell: [chan theo .SUBCKT cua PDK]}; KeyError neu cell khong co .SUBCKT
    (TAPCELL)."""
    ports = _cdl_ports()
    out = {}
    for c in cells:
        if c not in ports:
            raise KeyError(f"{c} khong co .SUBCKT trong CDL cua PDK")
        out[c] = list(ports[c])
    return out


def cell_size(cell):
    """(rong, cao) dbu cua std cell, theo BOUNDARY trong GDS PDK."""
    boxes, _ = _std_shapes(std_gds("R"), cell)
    x0, y0, x1, y1 = boxes["BOUNDARY"][0]
    return x1 - x0, y1 - y0


def _landings(cell):
    """{chan: {"label": (x, y), "landings": [(x, y)]}} toa do cell (dbu).
    Chi chan tin hieu (khong VDD/VSS)."""
    if cell in _LANDING:
        return _LANDING[cell]
    boxes, texts = _std_shapes(std_gds("R"), cell)
    m1 = db.Region()
    for r in boxes.get("M1", []):
        m1.insert(db.Box(*r))
    m1.merge()
    out = {}
    for layer, x, y, text in texts:
        if layer != "M1_PIN" or text in SUPPLY:
            continue
        probe = db.Region(db.Box(x - 1, y - 1, x + 1, y + 1))
        poly = m1.interacting(probe)
        if poly.is_empty():
            raise ValueError(f"{cell}: nhan {text} khong nam tren M1")
        cands = []
        bb = poly.bbox()
        # x ung vien: mep / giua cac hinh M1 nam trong bbox cua chan (M1 chan
        # khong nam tren luoi 36 nm, vd chan Y cua NAND2 o x 180..198 nm)
        xs = set()
        for r in boxes["M1"]:
            if r[2] - r[0] >= 2 * V and bb.left <= r[0] and r[2] <= bb.right \
                    and bb.bottom <= r[1] and r[3] <= bb.top:
                xs |= {r[0] + V, (r[0] + r[2]) // 2, r[2] - V}
        for xc in sorted(xs):
            for yc in TRACKS:
                box = db.Box(xc - V, yc - ENC_Y, xc + V, yc + ENC_Y)
                if (db.Region(box) - poly).is_empty():
                    cands.append((xc, yc))
        ent = out.setdefault(text, {"label": (x, y), "landings": []})
        ent["landings"] += cands
    _LANDING[cell] = out
    return out


# ------------------------------------------------------------- bookkeeping --
@dataclass
class Row:
    """Ket qua `place`: x0..x1 la hang ke ca TAPCELL, y0..y1 mep duoi / tren
    (toa do model).  insts[ten] = (x, rong); pins[(inst, chan)] = {"label":
    (x, y), "landings": [(x, y)]} toa do model, landing = tam V1 tren track M2."""
    x0: int
    x1: int
    y0: int
    y1: int
    mirror: bool
    insts: dict = field(default_factory=dict)
    pins: dict = field(default_factory=dict)


def _find(m, name):
    for k, i in enumerate(m.insts):
        if i.name == name:
            return k, i
    raise KeyError(f"khong co instance {name}")


def _pin_abs(inst, pin):
    info = _landings(inst.cell)
    if pin not in info:
        raise KeyError(f"{inst.cell} khong co chan tin hieu {pin}")
    t = inst.trans()
    lab = t * db.Point(*info[pin]["label"])
    lands = [t * db.Point(x, y) for x, y in info[pin]["landings"]]
    return {"label": (lab.x, lab.y), "landings": [(p.x, p.y) for p in lands]}


def _set_net(m, k, pin, net):
    i = m.insts[k]
    cur = dict(i.nets)
    if pin in cur and cur[pin] != net:
        raise ValueError(f"{i.name}.{pin} da noi {cur[pin]}, khong the doi sang {net}")
    cur[pin] = net
    m.insts[k] = dataclasses.replace(i, nets=tuple(cur.items()))


def _free(m, x0, y0, x1, y1):
    """Hop M2 (x0, y0, x1, y1) khong vi pham khoang cach voi M2 trong m."""
    for q in m.on("M2"):
        if q.y0 < y1 + M2_SPACE and q.y1 > y0 - M2_SPACE:
            if q.x0 < x1 + M2_TIP and q.x1 > x0 - M2_TIP:
                return False
    return True


def _v1(m, x, y):
    m.box("V1", x - V, y - V, x + V, y + V)


# --------------------------------------------------------------------- API --
def place(m, cells, x0, y0, mirror=False, *, vdd="VDD", vss="VSS", tap_prefix=None):
    """Dat hang: TAPCELL, cac cell sat nhau, TAPCELL, bat dau o (x0, y0) = goc
    duoi-trai cua hang (ca khi mirror: cell lat dat o y0 + 270 nm).

    cells: [(ten cell, ten instance)] hoac [(cell, inst, {chan: net})].
    vdd / vss: net cua chan VDD / VSS cua moi cell va TAPCELL.  Chan tin hieu
    chua noi se duoc noi bang `connect` / `assign`.  Tra ve `Row`.
    """
    if x0 % CPP:
        raise ValueError(f"x0 phai la boi cua 54 nm: {x0 // NM} nm")
    names = [c[1] for c in cells]
    tp = tap_prefix or f"tap_{names[0]}"
    ytop = y0 + ROW_H if mirror else y0
    rails = (("VDD", vdd), ("VSS", vss))
    tap_w, _ = cell_size(TAP)
    row = Row(x0, x0, y0, y0 + ROW_H, mirror)

    def put(cell, name, x, nets):
        m.insts.append(Inst(cell, name, x, ytop, tuple(nets), mirror=mirror))
        w, _ = cell_size(cell)
        row.insts[name] = (x, w)
        return x + w

    x = put(TAP, tp + "L", x0, rails)
    for c in cells:
        extra = tuple(c[2].items()) if len(c) > 2 else ()
        x = put(c[0], c[1], x, rails + extra)
        i = m.insts[-1]
        for pin in _landings(i.cell):
            row.pins[(i.name, pin)] = _pin_abs(i, pin)
    row.x1 = put(TAP, tp + "R", x, rails)
    return row


def connect(m, a, b, net):
    """Noi chan a = (inst, chan) voi b bang V1 + M2 ngang tren mot track ma ca
    hai chan deu co landing + V1.  Ghi `net` vao Inst.nets cua ca hai chan.
    Tra ve (xa, xb, y).  ValueError neu khong co track tho."""
    ka, ia = _find(m, a[0])
    kb, ib = _find(m, b[0])
    pa, pb = _pin_abs(ia, a[1]), _pin_abs(ib, b[1])
    best = None
    for xa, ya in pa["landings"]:
        for xb, yb in pb["landings"]:
            if ya != yb:
                continue
            x0, x1 = min(xa, xb) - ENC_X, max(xa, xb) + ENC_X
            if not _free(m, x0, ya - V, x1, ya + V):
                continue
            key = (abs(xa - xb), ya, xa)
            if best is None or key < best[0]:
                best = (key, xa, xb, ya)
    if best is None:
        raise ValueError(f"khong co track M2 chung cho {a} va {b}")
    _, xa, xb, y = best
    _v1(m, xa, y)
    _v1(m, xb, y)
    m.box("M2", min(xa, xb) - ENC_X, y - V, max(xa, xb) + ENC_X, y + V)
    _set_net(m, ka, a[1], net)
    _set_net(m, kb, b[1], net)
    return xa, xb, y


def assign(m, a, net, prefer="top"):
    """Gan net cho chan a = (inst, chan) va ha V1 + mieng M2 28 x 18 nm o mot
    landing con trong (prefer "top": track cao nhat truoc, "bottom": thap nhat)
    de tuyen ra ngoai (vias.stack tu "M2").  Tra ve (x, y) cua V1."""
    if prefer not in ("top", "bottom"):
        raise ValueError(f"prefer la top/bottom: {prefer}")
    k, i = _find(m, a[0])
    pa = _pin_abs(i, a[1])
    order = sorted(pa["landings"], key=lambda p: (p[1], p[0]),
                   reverse=(prefer == "top"))
    for x, y in order:
        if _free(m, x - ENC_X, y - V, x + ENC_X, y + V):
            _v1(m, x, y)
            m.box("M2", x - ENC_X, y - V, x + ENC_X, y + V)
            _set_net(m, k, a[1], net)
            return x, y
    raise ValueError(f"khong co landing tu do cho {a}")
