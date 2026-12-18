"""Lap 10 cell IO (60.48 x 120.96 um, bottom-side, y = 0 la mep die) tu cac khoi:
bond pad (bondpad.py), 3 ring M8 (rings.py), mang MOS (mosarray.py), hang std
cell (stdrow.py) va via stack (vias.py).

Mat bang (um):  B0 pad y 5..55 | B1 mang MOS y 58..72 | B2 ring M8 y 74..92 |
B3 hang std cell y ~95 | B4 chan M5 phia core toi y = 120.96.
Moi kich thuoc cell la boi cua 4.32 um (= BCNN cua luoi 48/54/64/80 nm).

Cach noi (moi so toa do deu duoc kiem trong tests/test_cells.py):
  * PAD    soc M9 -> vias.stack xuong thanh M3 drain cua ESD_N/ESD_P/DRV_N/DRV_P
           (chi o cac thanh nam trong mot soc); PAD toi BUFx4 bang mot riser M7
           (cot x = 29.680 um, giua cac mang) tu M9 o y = 70 um toi chan A, di
           duoi cac soc M8 cua ring (khong co via V7 o do nen khong cham ring).
  * rail   moi rail (mang MOS, hang std cell) -> vias.stack toi M7 -> riser M7
           toi soc M8 gan nhat cua ring cung net (V7 chi tai soc do).
  * PG/NG  M5 doc thang tu chan Y cua NAND/NOR xuong thanh gate M3 cua DRV_P/DRV_N;
           cac mang va hang predriver duoc xep de hai cot M5 trung nhau.
  * A/OE/Y M5 doc tu hang std cell toi y = 120.96 um, nhan M5_PIN (50/251).
  * cuoi cung: _fix_adjacent_tracks (M4..M7 hai track ke nhau) va
           _fill_gate_columns (GATE.AUX.2: cot gate lien mot, cat bang GCUT).
  * nguon  bond pad VDD/VDDIO/VSS: keo mot so soc M9 qua dai ring toi soc M8 cua
           net do, V8 o giao diem; CLAMP noi rail vao ring bang riser M7.

Bond pad la cell con `IO_BONDPAD` (layout-only, khong co trong CDL) de GDS khong
phai chep ~170k via V9 vao moi cell.  Cac mang MOS duoc chep phang vao cell
(khong co nhan), nen nhan cua cell chi la cac port.
"""
import dataclasses

import klayout.db as db

from . import bondpad, drc_lite, mosarray, rings, rules, stdrow, vias
from .layers import NM
from .model import CellModel, Inst
from .stdrow import connect, assign

UM = 4000                       # dbu / um
GRID = 4320 * NM                # 4.32 um = BCNN(48, 54, 64, 80 nm)
W_IO, H_IO = 14 * GRID, 28 * GRID       # 60.48 x 120.96 um
W_CORNER = 28 * GRID                    # 120.96 um
TAP = mosarray.TAP
INV = "INVx1_ASAP7_75t_R"
NAND = "NAND2xp5_ASAP7_75t_R"
NOR = "NOR2xp33_ASAP7_75t_R"
BUF = "BUFx4_ASAP7_75t_R"
TIEHI = "TIEHIx1_ASAP7_75t_R"
PADCELL = "IO_BONDPAD"
SUPPLY = ("VDDIO", "VSS", "VDD")

PORTS = {
    "IO_IN": ["PAD", "Y", "VDD", "VDDIO", "VSS"],
    "IO_OUT": ["PAD", "A", "VDD", "VDDIO", "VSS"],
    "IO_BIDIR": ["PAD", "A", "OE", "Y", "VDD", "VDDIO", "VSS"],
    "IO_VDD": ["VDD", "VDDIO", "VSS"],
    "IO_VDDIO": ["VDD", "VDDIO", "VSS"],
    "IO_VSS": ["VDD", "VDDIO", "VSS"],
    "IO_CORNER": ["VDD", "VDDIO", "VSS"],
    "IO_FILL1": ["VDD", "VDDIO", "VSS"],
    "IO_FILL2": ["VDD", "VDDIO", "VSS"],
    "IO_FILL4": ["VDD", "VDDIO", "VSS"],
}
SIZE = {n: (W_IO, H_IO) for n in PORTS}
SIZE.update({"IO_CORNER": (W_CORNER, W_CORNER), "IO_FILL1": (1 * GRID, H_IO),
             "IO_FILL2": (2 * GRID, H_IO), "IO_FILL4": (4 * GRID, H_IO)})
STD_CELLS = [INV, NAND, NOR, BUF, TIEHI]

# ---- vi tri (nm / dbu) ------------------------------------------------------
ROW = 270 * NM                  # chieu cao hang MOS / std cell
CPP = 54 * NM
PAD_COL = 29680 * NM            # cot riser M7 cua PAD (track M7: 48 + 64k nm)
STRIPE_MARGIN = 250 * NM        # tam stack cach mep soc M9 >= 250 nm


def snap(y_um):
    """y (um) -> boi cua 270 nm gan nhat (dbu)."""
    return round(y_um * UM / ROW) * ROW


# xo cua cac mang (dbu): boi cua 54 nm; thanh drain trai nam trong mot soc M9.
# DRV_N (8478, truoc 8424) chon de _pre_x0 co nghiem voi track M5 = 36 + 48k.
XO = {"ESD_N": 5400 * NM, "ESD_P": 32562 * NM,
      "DRV_P": 8208 * NM, "DRV_N": 8478 * NM, "CLAMP": 5400 * NM}
YO = {"ESD_N": snap(59.0), "ESD_P": snap(59.0), "CLAMP": snap(59.0),
      "DRV_P": snap(62.4), "DRV_N": snap(65.1)}
ROW_Y = snap(95.0)              # y duoi cua hang predriver / bo nhan
RX_X0 = 29538 * NM              # bo nhan: chan A roi vao cot M7 cua PAD


# PROBES[cell] = [(lop, x, y, net)]: diem ma tests/test_cells.py kiem la dung net
PROBES = {}


# ------------------------------------------------------------------ helpers --
def _new(name):
    w, h = SIZE[name]
    m = CellModel(name, w, h, ports=list(PORTS[name]))
    m.box("BOUNDARY", 0, 0, w, h)
    PROBES[name] = []
    _RISERS.pop(id(m), None)
    return m


def _copy_array(m, arr, ox, oy, prefix):
    """Chep phang mang MOS vao m, dich (ox, oy); khong chep nhan va BOUNDARY.
    Thiet bi doi ten `M<prefix><ten>`, instance TAPCELL `<prefix><ten>`."""
    for b in arr.boxes:
        if b.layer != "BOUNDARY":       # chi giu BOUNDARY cua ca cell
            m.box(b.layer, b.x0 + ox, b.y0 + oy, b.x1 + ox, b.y1 + oy)
    for d in arr.devices:
        m.devices.append(dataclasses.replace(d, name=f"M{prefix}{d.name}"))
    for i in arr.insts:
        m.insts.append(dataclasses.replace(i, name=prefix + i.name,
                                           x=i.x + ox, y=i.y + oy))


def _array(m, name, kind, nf, rows, key, *, gate, drain, low, high, tie, prefix):
    arr, land = mosarray.build(name, kind, nf, rows, gate=gate, drain=drain,
                               rail_low=low, rail_high=high, gate_tie=tie)
    ox, oy = XO[key], YO[key]
    _copy_array(m, arr, ox, oy, prefix)
    return {
        "x0": ox, "y0": oy, "x1": ox + arr.width, "y1": oy + arr.height,
        "drain": [(x + ox, y + oy) for x, y in land["drain"]],
        "gate": [(x + ox, y + oy) for x, y in land["gate"]],
        "rails": {n: [(x + ox, y + oy) for x, y in p]
                  for n, p in land["rails"].items()},
    }


def _stripe_of(stripes, x):
    for s in stripes:
        if s[0] + STRIPE_MARGIN <= x <= s[2] - STRIPE_MARGIN:
            return s
    return None


def _pad_stacks(m, land, stripes):
    """PAD: moi thanh drain nam duoi mot soc M9 duoc noi bang stack M3 -> M9."""
    done = {}
    for x, y in sorted(land["drain"]):
        if x not in done and _stripe_of(stripes, x):
            done[x] = y
    if not done:
        raise ValueError("khong co thanh drain nao nam duoi soc M9")
    for x, y in done.items():
        vias.stack(m, x, y, "M3", "M9")
    return sorted(done)


_RISERS = {}      # id(model) -> [(x7, y0, y1, net)] cac cot M7 da ve


def _claim(m, x7, y0, y1, net):
    """Dang ky cot M7 (x7, y0..y1); loi neu cat / sat mot cot cua net khac."""
    for qx, qy0, qy1, qn in _RISERS.setdefault(id(m), []):
        if qn != net and abs(qx - x7) < 64 * NM and y0 < qy1 + 40 * NM \
                and qy0 < y1 + 40 * NM:
            raise ValueError(f"cot M7 {net} x={x7 // NM} cham {qn} x={qx // NM}")
    _RISERS[id(m)].append((x7, y0, y1, net))


def _riser(m, x, y, lo, stripe, net):
    """Stack tu `lo` len M7 tai (x, y), roi M7 doc toi soc M8 stripe = (y0, y1)
    cua ring va mot V7 o do.  V7.M8.AUX.2 doi V7 cao dung bang M8 tai cho do,
    nen V7 tren soc ring (1 um) cao ca soc: 32 x 1000 nm (V7.W.1 chi doi 32 nm
    theo chieu dai M8); M7 bao V7 11 nm o tren / duoi (V7.M7.EN.1).  Ban truoc
    dat V7 32 x 32 giua soc: Calibre 2026-12-18 bao loi o moi riser.
    Tra ve toa do x cua cot M7."""
    top = vias.stack(m, x, y, lo, "M7")["pieces"]["M7"]
    x7 = (top[0] + top[2]) // 2
    s0, s1 = stripe
    hw = rules.VIA["V7"]["size"][0] * NM // 2
    enc = rules.VIA["V7"]["enc_below"][1] * NM
    m.box("V7", x7 - hw, s0, x7 + hw, s1)
    y0, y1 = min(top[1], s0 - enc), max(top[3], s1 + enc)
    _claim(m, x7, y0, y1, net)
    m.box("M7", top[0], y0, top[2], y1)
    return x7


def _ring_stripe(res, net, below):
    """Soc M8 (y0, y1) gan nhat cua ring `net`: tu duoi len (below=True) la soc
    thap nhat, tu tren xuong la soc cao nhat."""
    return res[net][0] if below else res[net][-1]


def _mos_rail_risers(m, land, res, ends, ypick=None):
    """Noi rail cua mot mang MOS vao ring.  ends = {net: "L" | "R"}: dau mang
    lay stack; ypick = {net: chi so trong cac rail cung net} (mac dinh 0)."""
    xs = [x for p in land["rails"].values() for x, _ in p]
    for net, end in ends.items():
        xe = min(xs) if end == "L" else max(xs)
        pts = sorted((y, x) for x, y in land["rails"][net] if abs(x - xe) < 200 * NM)
        y, x = pts[(ypick or {}).get(net, 0)]
        _riser(m, x, y, "M3", _ring_stripe(res, net, True), net)


def _row_rail_risers(m, row, res, rail_nets):
    """Noi rail cua mot hang std cell vao ring phia duoi: rail duoi (net dau)
    tu TAPCELL trai, rail tren (net sau) tu TAPCELL phai, de hai cot M7 khong
    roi vao cung mot track."""
    (nb, nt) = rail_nets
    _riser(m, row.x0 + 36 * NM, row.y0, "M1", _ring_stripe(res, nb, False), nb)
    _riser(m, row.x1 - 108 * NM + 72 * NM, row.y1, "M1", _ring_stripe(res, nt, False), nt)


def _top_pin(m, x5, y_from, net):
    """M5 doc rong 24 nm tu y_from toi mep tren + nhan.  Khong co mieng pin rong
    hon: M5.AUX.3 cam M5 be goc (ban truoc them mieng 120 nm o dau tren, Calibre
    2026-12-18 bao 12 canh)."""
    m.box("M5", x5 - 12 * NM, y_from, x5 + 12 * NM, H_IO)
    m.label("M5_PIN", x5, H_IO - UM, net)


def _m5_pin_from(m, x, y, net):
    """Stack M2 -> M5 tai (x, y) (tren M2 co san); M5 doc len mep tren."""
    p = vias.stack(m, x, y, "M2", "M5")["pieces"]["M5"]
    x5 = (p[0] + p[2]) // 2
    _top_pin(m, x5, p[1], net)


def _extend_along(m, layer, a, b):
    """Hop moi (dbu) = hop a keo dai theo chieu day sao cho a, b (hai track ke
    nhau) hop le theo drc_lite.adjacent_ok, ngan nhat co the, khong cham hinh
    nao khac cung lop; None neu khong duoc."""
    horiz = rules.RULES[layer]["dir"] == "H"
    p = (a.left, a.right) if horiz else (a.bottom, a.top)
    q = (b.left, b.right) if horiz else (b.bottom, b.top)
    tip, t2t = drc_lite.TIP_W * NM, drc_lite.T2T * NM
    los = sorted({v for v in (p[0], q[0] - tip, q[1] - t2t) if v <= p[0]}, reverse=True)
    his = sorted({v for v in (p[1], q[1] + tip, q[0] + t2t) if v >= p[1]})
    others = drc_lite.region(m, layer) - drc_lite.region(m, layer).interacting(
        db.Region(a))
    best = None
    for lo in los:
        for hi in his:
            if not drc_lite.adjacent_ok((lo, hi), q):
                continue
            box = (lo, a.bottom, hi, a.top) if horiz else (a.left, lo, a.right, hi)
            grown = db.Region(db.Box(*box)).sized(tip if horiz else 0,
                                                  0 if horiz else tip, 2)
            if not (grown & others).is_empty():
                continue
            if best is None or hi - lo < best[0]:
                best = (hi - lo, box)
    return best and best[1]


def _fix_adjacent_tracks(m):
    """M4..M7: hai mieng tren hai track ke nhau ma dau day lech nhau < 40 nm
    (M*.S.3/S.4) hoac chay song song < 44 nm (S.5) - vi du mieng M4 cua hai
    stack chan A / Y cua BUFx4, Calibre 2026-12-18 bao M4.S.2/S.3 - thi keo dai
    mot mieng cho hop le.  Lap toi khi sach; loi neu khong sua duoc."""
    for layer in ("M4", "M5", "M6", "M7"):
        for _ in range(50):
            pairs = drc_lite.adjacent_pairs(drc_lite.region(m, layer), layer)
            if not pairs:
                break
            _, a, b = pairs[0]
            short, long_ = sorted((a, b), key=lambda h: max(h.width(), h.height()))
            box = _extend_along(m, layer, short, long_) or \
                _extend_along(m, layer, long_, short)
            if box is None:
                raise ValueError(f"{m.name}: khong sua duoc {layer} {a} {b}")
            m.box(layer, *box)
        else:
            raise ValueError(f"{m.name}: {layer} van con loi track ke nhau")


_FEOL_KEEP_OUT = ("ACTIVE", "FIN", "LISD", "LIG", "SDT", "V0")


def _fill_gate_columns(m):
    """GATE.AUX.2 (EXTERNAL GATE_HE > 0 < 1000 OPPOSITE) cam hai doan GATE cung
    cot doi mat nhau theo chieu doc, du cach xa bao nhieu: deck muon gate lien
    mot doc, cat dien bang GCUT (nhu luoi poly cua std cell).  Mang MOS, TAPCELL
    va hang std cell trong cell IO cung pha gate (tam 27 + 54k nm) nen cac khoi
    xep chong nhau co cot gate trung x (Calibre IO_BIDIR 2026-12-18: 945 loi,
    vi du ESD_N y 59.675 doi hang predriver y 95.035).

    Lap moi khe giua hai doan GATE lien tiep cua mot cot bang GATE.  Dau moi
    khoi da nam trong GCUT (mos.py: gate -5 .. 275.5, GCUT -22..22 / 248..292;
    std cell tuong tu) nen phan lap la mot dao GATE_NGC noi, khong cham ACTIVE,
    khong noi gate hai khoi voi nhau (ngoai GCUT khong cham ACTIVE / FIN / LISD
    / LIG / SDT / V0).  Kiem ca hai dieu do o day."""
    from .connectivity import flatten
    from .pdk import std_gds
    t = CellModel("T", m.width, m.height, [])
    t.insts = [i for i in m.insts if i.cell != PADCELL]
    t.boxes = [b for b in m.boxes if b.layer in ("GATE", "GCUT") + _FEOL_KEEP_OUT]
    flat = flatten({"T": t}, "T", std_gds("R"), std_labels=False)
    gate = drc_lite.region(flat, "GATE")
    gcut = drc_lite.region(flat, "GCUT")
    keep_out = db.Region()
    for layer in _FEOL_KEEP_OUT:
        keep_out += drc_lite.region(flat, layer)
    # trong GCUT gate da bi cat (GATE_NGC = GATE NOT GCUT): dai LIG rail o mep
    # hang (y 262..278) nam duoi dau gate 275.5 cung nhu trong std cell
    keep_out -= gcut
    cols = {}
    for p in gate.each():
        b = p.bbox()
        cols.setdefault((b.left, b.right), []).append((b.bottom, b.top))
    for (x0, x1), ys in sorted(cols.items()):
        ys.sort()
        xm = (x0 + x1) // 2
        for (_, a1), (b0, _) in zip(ys, ys[1:]):
            fill = db.Box(x0, a1, x1, b0)
            if not (db.Region(fill) & keep_out).is_empty():
                raise ValueError(f"{m.name}: lap gate x={xm // NM} cham FEOL")
            for y in (a1, b0):
                if not gcut.interacting(db.Region(db.Box(xm, y, xm + 1, y + 1))):
                    raise ValueError(f"{m.name}: dau gate x={xm // NM} y={y // NM} "
                                     "khong nam trong GCUT")
            m.box("GATE", x0, a1, x1, b0)
    gate = drc_lite.region(flat, "GATE") + drc_lite.region(m, "GATE")
    if drc_lite.gate_facing(gate.merged()):
        raise ValueError(f"{m.name}: van con GATE doi mat (cot lech x)")


# ---------------------------------------------------------- khoi chuc nang --
_PAD = []


def pad_model():
    """(CellModel IO_BONDPAD, cac soc M9): ve mot lan, dung chung moi cell."""
    if not _PAD:
        sub = CellModel(PADCELL, W_IO, 72 * UM, ports=["PAD"])
        _PAD.extend([sub, bondpad.draw(sub, "PAD")])
    return _PAD[0], _PAD[1]


def _add_pad(m, net):
    """Dat bond pad (cell con) len m; PAD cua pad la net `net` cua cell.  Tra ve
    cac soc M9."""
    m.insts.append(Inst(PADCELL, "pad", 0, 0, (("PAD", net),)))
    # Calibre chi doc text o cell top (TEXT DEPTH PRIMARY): nhan PAD nam trong
    # IO_BONDPAD thi cell IO dung rieng khong co ten port PAD -> LVS INCORRECT
    # (IO_IN / IO_BIDIR 2026-12-18; ring test qua vi top ring tu dan PAD<i>).
    # Pad dat o (0, 0) nen chep thang toa do nhan len cell cha.
    for t in pad_model()[0].labels:
        if t.layer == "M9_PIN" and t.text == "PAD":
            m.label("M9_PIN", t.x, t.y, net)
    return pad_model()[1]


def _m5(x):
    """Tam track M5 gan x nhat (dbu)."""
    return rules.track("M5", x / NM) * NM


def _pre_x0(cells, gates):
    """x0 (boi cua 54 nm, gan gate DRV nhat) de cot M5 cua chan Y cua NAND / NOR
    trung cot M5 cua gate DRV_P / DRV_N: gates = {inst: x gate (dbu)}."""
    off, pin = 108 * NM, {}
    for cell, inst in cells:
        pin[inst] = off + stdrow._landings(cell)["Y"]["landings"][0][0] if "Y" in \
            stdrow._landings(cell) else None
        off += stdrow.cell_size(cell)[0]
    lo = min(gates.values()) - off
    for x0 in range((lo // CPP) * CPP, lo + 400 * UM, CPP):
        if all(_m5(x0 + pin[i]) == _m5(g) for i, g in gates.items()):
            return x0
    raise ValueError("khong tim duoc x0 cho predriver")


def _predriver(m, res, gates, *, tie_oe):
    cells = ([(TIEHI, "tie")] if tie_oe else []) + [(INV, "inv"), (NAND, "nand"),
                                                    (NOR, "nor")]
    x0 = _pre_x0(cells, gates)
    row = stdrow.place(m, cells, x0, ROW_Y, vdd="VDDIO", vss="VSS", tap_prefix="tap_pre")
    _row_rail_risers(m, row, res, ("VSS", "VDDIO"))
    PROBES[m.name] += [("M1", row.x0 + 36 * NM, row.y0, "VSS"),
                       ("M1", row.x1 - 36 * NM, row.y1, "VDDIO"),
                       ("M1", row.x1 - 36 * NM, row.y0, "VSS"),
                       ("M1", row.x0 + 36 * NM, row.y1, "VDDIO")]
    if tie_oe:
        connect(m, ("tie", "H"), ("inv", "A"), "OE")
    xa, _, ya = connect(m, ("inv", "A"), ("nand", "B"), "OE")
    connect(m, ("inv", "Y"), ("nor", "B"), "OE_n")
    xA, _, yA = connect(m, ("nand", "A"), ("nor", "A"), "A")
    return row, {"OE": (xa, ya), "A": (xA, yA)}


def _receiver(m, res):
    row = stdrow.place(m, [(BUF, "rx")], RX_X0, ROW_Y, vdd="VDD", vss="VSS",
                       tap_prefix="tap_rx")
    _row_rail_risers(m, row, res, ("VSS", "VDD"))
    PROBES[m.name] += [("M1", row.x0 + 36 * NM, row.y0, "VSS"),
                       ("M1", row.x1 - 36 * NM, row.y1, "VDD"),
                       ("M1", row.x1 - 36 * NM, row.y0, "VSS"),
                       ("M1", row.x0 + 36 * NM, row.y1, "VDD")]
    xa, ya = assign(m, ("rx", "A"), "PAD")
    xy, yy = assign(m, ("rx", "Y"), "Y")
    return row, (xa, ya), (xy, yy)


# ------------------------------------------------------------------ cells ---
def _signal_cell(name):
    has_rx = name in ("IO_IN", "IO_BIDIR")
    has_drv = name in ("IO_OUT", "IO_BIDIR")
    m = _new(name)
    res = rings.draw(m, W_IO / UM)
    stripes = _add_pad(m, "PAD")
    arrays = {}
    arrays["ESD_N"] = _array(m, "ESD_N", "n", 400, 2, "ESD_N", gate="VSS", drain="PAD",
                             low="VSS", high="VDDIO", tie="low", prefix="eN_")
    arrays["ESD_P"] = _array(m, "ESD_P", "p", 400, 2, "ESD_P", gate="VDDIO", drain="PAD",
                             low="VSS", high="VDDIO", tie="high", prefix="eP_")
    if has_drv:
        arrays["DRV_P"] = _array(m, "DRV_P", "p", 300, 3, "DRV_P", gate="PG", drain="PAD",
                                 low="VSS", high="VDDIO", tie=None, prefix="dP_")
        arrays["DRV_N"] = _array(m, "DRV_N", "n", 300, 2, "DRV_N", gate="NG", drain="PAD",
                                 low="VSS", high="VDDIO", tie=None, prefix="dN_")
    probes = PROBES.setdefault(name, [])
    for key, a in arrays.items():
        _pad_stacks(m, a, stripes)
        probes += [("M3", x, y, "PAD") for x, y in a["drain"]]
        probes += [("M3", x, y, n) for n, pts in a["rails"].items() for x, y in pts]
        if a["gate"]:
            probes += [("M3", x, y, "PG" if key == "DRV_P" else "NG")
                       for x, y in a["gate"]]
    # rail cua mang MOS -> ring.  Moi mang lay hai cot M7 o hai dau (hoac cung
    # dau) sao cho khong cot nao roi vao track cua cot kia / mang DRV o tren;
    # _claim bao loi neu hai net khac nhau chung track.
    _mos_rail_risers(m, arrays["ESD_N"], res, {"VSS": "L", "VDDIO": "R"})
    _mos_rail_risers(m, arrays["ESD_P"], res, {"VSS": "L", "VDDIO": "R"})
    if has_drv:
        _mos_rail_risers(m, arrays["DRV_P"], res, {"VSS": "L", "VDDIO": "L"})
        _mos_rail_risers(m, arrays["DRV_N"], res, {"VSS": "L", "VDDIO": "R"})
    pins = {}
    if has_drv:
        gates = {"nand": min(arrays["DRV_P"]["gate"])[0],
                 "nor": min(arrays["DRV_N"]["gate"])[0]}
        row, pins = _predriver(m, res, gates, tie_oe=name == "IO_OUT")
        # PG / NG: M5 tu chan Y cua NAND / NOR xuong thanh gate DRV
        for net, inst, arr in (("PG", "nand", "DRV_P"), ("NG", "nor", "DRV_N")):
            xs, ys = assign(m, (inst, "Y"), net, prefer="bottom")
            top = vias.stack(m, xs, ys, "M2", "M5")["pieces"]["M5"]
            gx, gy = min(arrays[arr]["gate"])
            bot = vias.stack(m, gx, gy, "M3", "M5")["pieces"]["M5"]
            xt, xb = (top[0] + top[2]) // 2, (bot[0] + bot[2]) // 2
            assert xt == xb, (net, xt, xb)
            m.box("M5", bot[0], bot[1], top[2], top[3])
        _m5_pin_from(m, *pins["A"], "A")
        if name == "IO_BIDIR":
            _m5_pin_from(m, *pins["OE"], "OE")
    if has_rx:
        row, (xa, ya), (xy, yy) = _receiver(m, res)
        # PAD: riser M7 tu soc M9 (y = 70 um) toi chan A cua BUFx4
        pa = vias.stack(m, xa, ya, "M2", "M7")["pieces"]["M7"]
        x7 = (pa[0] + pa[2]) // 2
        assert x7 == PAD_COL, (x7, PAD_COL)
        st = vias.stack(m, x7, 70 * UM, "M7", "M9")["pieces"]
        _claim(m, x7, st["M7"][1], pa[3], "PAD")
        m.box("M7", pa[0], st["M7"][1], pa[2], pa[3])
        _m5_pin_from(m, xy, yy, "Y")
    _fix_adjacent_tracks(m)
    _fill_gate_columns(m)
    return m


def _power_cell(name, net):
    """IO_VDD / IO_VDDIO / IO_VSS: bond pad noi thang ring cua net."""
    m = _new(name)
    res = rings.draw(m, W_IO / UM)
    stripes = _add_pad(m, net)
    # keo mot so soc M9 (cach xa cac dai M9 cua ring) len toi soc cao nhat cua ring
    ties = [t for k in range(len(rings.NETS)) for t in rings.tie_xs(W_IO, k)]
    y_top = res[net][-1][1]
    pick = [s for s in stripes
            if all(t - 100 * NM - s[2] >= UM or s[0] - (t + 100 * NM) >= UM
                   for t in ties)][:6]
    for s in pick:
        m.box("M9", s[0], 72 * UM, s[2], y_top)
        for y0, y1 in res[net]:
            vias.array(m, (s[0], y0, s[2], y1), "V8", "M8", "M9")
    if net != "VSS":
        clamp = _array(m, "CLAMP_" + net, "n", 400, 4, "CLAMP", gate="VSS", drain=net,
                       low="VSS", high=net, tie="low", prefix="cl_")
        _mos_rail_risers(m, clamp, res, {"VSS": "L", net: "R"})
        PROBES.setdefault(name, []).extend(
            ("M3", x, y, n) for n, pts in clamp["rails"].items() for x, y in pts)
    _fix_adjacent_tracks(m)
    _fill_gate_columns(m)
    return m


def _ring_cell(name, w_um):
    m = _new(name)
    rings.draw(m, w_um)
    return m


def _corner():
    """Goc 120.96 x 120.96 um: moi ring thanh chu L long nhau (nhanh ngang ra phia +x,
    nhanh doc ra phia +y, dinh L o (d, d)), moi nhanh co 2 dai M9 noi 3 soc
    (dai 10 um, lech x theo ring nhu rings.tie_xs)."""
    m = _new("IO_CORNER")
    size = W_CORNER
    probes = PROBES.setdefault("IO_CORNER", [])
    half = rings.TIE_W // 2
    for k, net in enumerate(rings.NETS):
        base = rings.BAND_Y0 + k * rings.RING_PITCH
        ds = [base + s * rings.STRIPE_STEP for s in range(rings.STRIPES_PER_RING)]
        for d in ds:
            m.box("M8", d, d, size, d + rings.STRIPE_W)           # nhanh ngang
            m.box("M8", d, d, d + rings.STRIPE_W, size)           # nhanh doc
            probes.append(("M8", 110 * UM, d + rings.STRIPE_W // 2, net))
            probes.append(("M8", d + rings.STRIPE_W // 2, 110 * UM, net))
        lo, hi = ds[0], ds[-1] + rings.STRIPE_W
        t0, t1 = rings.tie_span(k, lo, hi)                        # dai 10 um (M9.W.5)
        for c in (100 * UM + (k - 1) * rings.TIE_DX, 115 * UM + (k - 1) * rings.TIE_DX):
            m.box("M9", c - half, t0, c + half, t1)               # noi 3 nhanh ngang
            m.box("M9", t0, c - half, t1, c + half)               # noi 3 nhanh doc
            for d in ds:
                vias.array(m, (c - half, d, c + half, d + rings.STRIPE_W),
                           "V8", "M8", "M9")
                vias.array(m, (d, c - half, d + rings.STRIPE_W, c + half),
                           "V8", "M8", "M9")
        m.label("M8_PIN", 110 * UM, ds[1] + rings.STRIPE_W // 2, net)
    return m


def build_all():
    """({ten: CellModel}, [10 ten cell IO]).  models con IO_BONDPAD."""
    models = {PADCELL: pad_model()[0]}
    for n in ("IO_IN", "IO_OUT", "IO_BIDIR"):
        models[n] = _signal_cell(n)
    for n, net in (("IO_VDD", "VDD"), ("IO_VDDIO", "VDDIO"), ("IO_VSS", "VSS")):
        models[n] = _power_cell(n, net)
    models["IO_CORNER"] = _corner()
    for k in (1, 2, 4):             # chieu rong = k x 4.32 um
        models[f"IO_FILL{k}"] = _ring_cell(f"IO_FILL{k}", k * GRID / UM)
    return models, list(PORTS)
