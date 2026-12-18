"""Hang MOS nhieu finger cao 1 hang std cell (270 nm), cong thuc lop chep tu
INVx1_ASAP7_75t_R.  So sanh tung lop o tests/test_mos_feol.py.

kind "n": chi co ACTIVE nua duoi (NMOS); kind "p": chi co ACTIVE nua tren
(PMOS).  NSELECT/PSELECT/WELL/FIN/GATE giong het std cell nen hang nay dat
canh std cell / TAPCELL nhu mot cell binh thuong.

Gate k = 0 va k = nf+1 la gate dummy o mep; k = 1..nf la gate that (pitch
54 nm, moi finger 3 fin).  LISD k = 1..nf+1 nam giua cac gate: k le = source
(noi xuong rail qua V0), k chan = drain (V0 -> M1 stub -> V1 -> bus M2).
Moi gate noi chung bang mot dai LIG; V0 o dau trai cua dai LIG dua gate len M1.
"""
from .layers import NM
from .model import CellModel, Device

CPP = 54   # nm, gate pitch
H = 270    # nm, chieu cao hang
GATE_V0 = (55, 126, 73, 144)    # V0 gate tren dai LIG (nhu INVx1)
GATE_TAB = (18, 126, 78, 144)   # tab M1 ngang = INVx1 o y 126..144
GATE_BAR = (18, 36)             # x cot M1 doc noi gate xuong/len rail


def _b(m, layer, x0, y0, x1, y1):
    m.box(layer, round(x0 * NM), round(y0 * NM), round(x1 * NM), round(y1 * NM))


def _ports(*nets):
    out = []
    for n in nets:
        if n not in out:
            out.append(n)
    return out


def mos_row(name, kind, nf, *, gate, drain, source, rail_bot, rail_top,
            gate_tie=None):
    """Tra ve CellModel cua mot hang NMOS (kind "n") hoac PMOS (kind "p").

    gate_tie: None = gate ra chan M1 rieng (nhan `gate`);
              "bot" / "top" = noi gate thang vao rail duoi / tren (ESD).
    """
    if kind not in ("n", "p"):
        raise ValueError(f"kind phai la 'n' hoac 'p': {kind}")
    if nf < 1:
        raise ValueError(f"nf phai >= 1: {nf}")
    if kind == "n" and source != rail_bot:
        raise ValueError("source NMOS phai la rail duoi (VSS)")
    if kind == "p" and source != rail_top:
        raise ValueError("source PMOS phai la rail tren")
    if gate_tie not in (None, "bot", "top"):
        raise ValueError(f"gate_tie la: {gate_tie}")
    if gate_tie == "bot" and gate != rail_bot:
        raise ValueError("gate_tie='bot' nhung gate khac rail duoi")
    if gate_tie == "top" and gate != rail_top:
        raise ValueError("gate_tie='top' nhung gate khac rail tren")

    W = (nf + 2) * CPP
    m = CellModel(name, W * NM, H * NM,
                  ports=_ports(drain, gate, rail_bot, rail_top))

    # ---- FEOL chung, giong std cell --------------------------------------
    _b(m, "BOUNDARY", 0, 0, W, H)
    for i in range(10):
        _b(m, "FIN", 0, 10 + 27 * i, W, 17 + 27 * i)
    for k in range(nf + 2):
        c = 27 + CPP * k
        _b(m, "GATE", c - 10, -5, c + 10, 275.5)
    _b(m, "GCUT", 0, -22, W, 22)
    _b(m, "GCUT", 0, 248, W, 292)
    _b(m, "GCUT", 0, 113, CPP, 157)
    _b(m, "GCUT", W - CPP, 113, W, 157)
    _b(m, "NSELECT", 0, 0, W, 135)
    _b(m, "PSELECT", 0, 135, W, H)
    _b(m, "WELL", 0, 135, W, H)

    # ---- Active + LISD + SDT ---------------------------------------------
    if kind == "n":
        ay0, ay1 = 27, 108          # active N
        src_y = (0, 108)            # LISD source cham rail duoi
        rail_v0 = (-9, 9)
        via_y = (58, 76)            # V0/V1 tren drain
        stub_y = (36, 108)          # M1 drain, cach rail 27 nm (>= 25 dau-canh)
    else:
        ay0, ay1 = 162, 243
        src_y = (162, 270)
        rail_v0 = (261, 279)
        via_y = (193, 211)
        stub_y = (162, 234)
    _b(m, "ACTIVE", CPP - 8, ay0, CPP * (nf + 1) + 8, ay1)

    drains = []
    for k in range(1, nf + 2):
        x = CPP * k
        _b(m, "SDT", x - 12, ay0, x + 12, ay1)
        if k % 2:  # source
            _b(m, "LISD", x - 12, src_y[0], x + 12, src_y[1])
            _b(m, "V0", x - 9, rail_v0[0], x + 9, rail_v0[1])
        else:      # drain
            _b(m, "LISD", x - 12, ay0, x + 12, ay1)
            _b(m, "V0", x - 9, via_y[0], x + 9, via_y[1])
            _b(m, "M1", x - 9, stub_y[0], x + 9, stub_y[1])
            _b(m, "V1", x - 9, via_y[0], x + 9, via_y[1])
            drains.append(x)

    # ---- Rail M1 (giong std cell) ------------------------------------------
    _b(m, "M1", 0, -9, W, 9)
    _b(m, "M1", 0, 261, W, 279)
    # LIG rail: moi std cell (INVx1/x2, NAND2, TAPCELL) deu co dai LIG full
    # rong duoi M1 rail, y -8..8 va 262..278.
    _b(m, "LIG", 0, -8, W, 8)
    _b(m, "LIG", 0, 262, W, 278)
    m.label("M1_PIN", W * NM // 2, 0, rail_bot)
    m.label("M1_PIN", W * NM // 2, H * NM, rail_top)

    # ---- Bus drain M2: M2 bao V1 dau/cuoi 5 nm ------------------------------
    _b(m, "M2", drains[0] - 14, via_y[0], drains[-1] + 14, via_y[1])
    m.label("M2_PIN", drains[0] * NM, (via_y[0] + via_y[1]) * NM // 2, drain)

    # ---- Gate: dai LIG qua moi gate that, V0 + M1 o dau trai ---------------
    # Cach INVx1 dat V0 gate len M1: tab M1 ngang cao dung 18 nm = canh V0
    # (y 126..144, V0.M1.AUX.3: V0 rong bang M1 theo phuong vuong goc chieu
    # dai), dau phai keo qua V0 5 nm (x 78, V0.M1.EN.1 "5 & 0").  Gate tie
    # xuong/len rail bang cot M1 doc x GATE_BAR (giong cot doc cua INVx1), dat
    # o ben trai V0 rail k = 1 (x 45..63): neu M1 phu len V0 rail thi canh
    # tren V0 rail khong con trung canh M1 -> lai AUX.3.  Tab cach stub drain
    # (x 99, y <= 108 / >= 162) 21 nm ngang va 18 nm doc.
    g1 = 27 + CPP
    gn = 27 + CPP * nf
    _b(m, "LIG", g1 - 27, 124, gn + 12, 146)
    _b(m, "V0", *GATE_V0)
    _b(m, "M1", *GATE_TAB)
    if gate_tie == "bot":
        _b(m, "M1", GATE_BAR[0], -9, GATE_BAR[1], GATE_TAB[3])
    elif gate_tie == "top":
        _b(m, "M1", GATE_BAR[0], GATE_TAB[1], GATE_BAR[1], 279)
    else:
        m.label("M1_PIN", 64 * NM, 135 * NM, gate)

    model = "nmos_rvt" if kind == "n" else "pmos_rvt"
    bulk = rail_bot if kind == "n" else rail_top
    m.devices.append(Device("MM0", model, d=drain, g=gate, s=source, b=bulk,
                            nfin=3 * nf))
    return m
