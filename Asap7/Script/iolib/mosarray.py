"""Mang MOS nhieu hang: `rows` hang `mos_row` chong nhau kieu std cell (hang le
lat MX de dung chung rail), moi hang co TAPCELL o hai dau.

Hinh cua cac hang duoc chep thang vao mot CellModel (khong tao cell con) nen
mang chi con instance TAPCELL va CDL cua mang co dung `rows` thiet bi.

Quy uoc rail: rail o y = k * 270 nm; k chan = rail_low, k le = rail_high (hang
le lat nen rail giua hai hang la cung mot net).  NMOS co source = rail_low,
PMOS co source = rail_high.

Noi dien (M2/M3, dung chung toa do mang):
  * drain  : bus M2 moi hang (mos.py) -> V2 -> thanh M3 doc o dau trai va dau
             phai bus (mac dinh), tuy chon them thanh o giua (`strap_every`);
  * rail   : M1 rail -> V1 -> M2 -> V2 -> thanh M3 doc trong vung TAPCELL o hai
             dau, noi moi rail cung net;
  * gate   : (khong tie) chan M1 moi hang -> V1 -> M2 -> V2 -> thanh M3 doc.
Neu drain trung ten rail_high (CLAMP: drain la net nguon) thi drain duoc noi
that voi rail_high bang mot dai M2 o rail dau tien.
"""
from . import vias
from .layers import NM
from .model import CellModel, Device, Inst
from .mos import H, mos_row

TAP = "TAPCELL_ASAP7_75t_R"
TAP_W = 108 * NM
H_DBU = H * NM
BAR_W = 18 * NM            # be rong thanh M3
BAR_EXT = 17 * NM          # thanh keo qua tam via dau/cuoi: du cho V3 (24 nm) + enc 5
# x trong vung TAPCELL (108 nm).  Hai thanh cach nhau 36 nm: voi 2 hang, thanh
# rail_high chi dai 34 nm (<= 36 la "dau day") nen phai cach than thanh rail_low
# >= 25 nm (M3.S.2); ban 36 / 72 (khe 18) bi Calibre bao 2026-12-18.
RAIL_BAR_X = {"low": 27 * NM, "high": 81 * NM}
GATE_X = 64 * NM           # tam V0/V1 gate trong hang (mos.py: V0 x 55..73, tab M1 x 18..78)
GATE_Y = 135 * NM          # tam chan gate M1 (doi xung qua lat MX)
V = 9 * NM                 # nua canh via 18 nm
ENC = 14 * NM              # nua do dai M2 quanh via (V1/V2 18 nm, enc 5)


def _flip(y0, y1, base, mirror):
    """(y0, y1) trong hang -> toa do mang; hang lat: y' = base + H - y."""
    if mirror:
        return base + H_DBU - y1, base + H_DBU - y0
    return base + y0, base + y1


def _via(m, layer, cx, cy):
    m.box(layer, cx - V, cy - V, cx + V, cy + V)


def _bar(m, x, ys, layer="M3", extra=()):
    """Thanh doc `layer` rong 18 nm tai x phu cac y trong ys (dbu)."""
    ys = list(ys) + list(extra)
    m.box(layer, x - BAR_W // 2, min(ys) - BAR_EXT, x + BAR_W // 2, max(ys) + BAR_EXT)


def build(name, kind, nf_per_row, rows, *, gate, drain, rail_low, rail_high,
          gate_tie=None, strap_every=None):
    """Mang MOS `rows` hang x `nf_per_row` finger.

    gate_tie: None (chan gate rieng), "low" / "bot" (gate = rail_low) hoac
    "high" / "top" (gate = rail_high).  strap_every: neu co, them thanh M3
    drain moi `strap_every` ngon drain (them vao hai dau).

    Tra ve (model, landing).  Moi toa do la dbu trong he toa do mang
    (x = 0 o mep trai TAPCELL, y = 0 o rail duoi cung); moi diem nam tren mot
    thanh M3 de ha via stack "M3" -> lop tren:
      landing["drain"] = [(x, y)]            moi thanh drain x moi bus (y = tam bus)
      landing["gate"]  = [(x, y)]            nhu tren, chi khi gate khong tie
      landing["rails"] = {net: [(x, y)]}     moi thanh rail x moi rail cua net
      landing["bars"]  = {ten: [(x, y0, y1)]} tam va khoang y cua tung thanh M3
      landing["rail_y"] = {net: [y]}         y cua tung rail (mep hang)
    """
    if rows < 1:
        raise ValueError(f"rows phai >= 1: {rows}")
    tie = {None: None, "low": "bot", "bot": "bot", "high": "top", "top": "top"}
    if gate_tie not in tie:
        raise ValueError(f"gate_tie la None/low/high: {gate_tie}")
    if drain == rail_low:
        raise ValueError("drain khong duoc trung rail_low")
    if kind == "p" and drain == rail_high:
        raise ValueError("PMOS: drain khong duoc trung rail_high (source)")
    source = rail_low if kind == "n" else rail_high
    row = mos_row(f"{name}_ROW", kind, nf_per_row, gate=gate, drain=drain,
                  source=source, rail_bot=rail_low, rail_top=rail_high,
                  gate_tie=tie[gate_tie])
    width = 2 * TAP_W + row.width
    xr = TAP_W + row.width            # x dau phai cua hang MOS
    m = CellModel(name, width, rows * H_DBU, ports=list(row.ports))

    # ---- chep cac hang va dat TAPCELL ------------------------------------
    bus_y, gate_y = [], []
    for r in range(rows):
        base, mirror = r * H_DBU, bool(r % 2)
        for b in row.boxes:
            y0, y1 = _flip(b.y0, b.y1, base, mirror)
            m.box(b.layer, b.x0 + TAP_W, y0, b.x1 + TAP_W, y1)
            if b.layer == "M2":
                bus_y.append((y0 + y1) // 2)
        for lb in row.labels:
            y = base + H_DBU - lb.y if mirror else base + lb.y
            m.label(lb.layer, lb.x + TAP_W, y, lb.text)
        d = row.devices[0]
        m.devices.append(Device(f"MM{r}", d.model, d.d, d.g, d.s, d.b, d.nfin))
        gate_y.append(base + GATE_Y)
        ty = base + H_DBU if mirror else base
        nets = (("VDD", rail_high), ("VSS", rail_low))
        m.insts.append(Inst(TAP, f"tap{r}L", 0, ty, nets, mirror=mirror))
        m.insts.append(Inst(TAP, f"tap{r}R", xr, ty, nets, mirror=mirror))

    # ---- rail: M1 -> M2 -> M3 o hai dau ----------------------------------
    rail_y = {rail_low: [], rail_high: []}
    for k in range(rows + 1):
        rail_y[rail_low if k % 2 == 0 else rail_high].append(k * H_DBU)
    rails = {rail_low: [], rail_high: []}
    bars = {}
    for side, x_end in (("L", 0), ("R", xr)):
        for which, net in (("low", rail_low), ("high", rail_high)):
            bx = x_end + RAIL_BAR_X[which]
            for y in rail_y[net]:
                vias.stack(m, bx, y, "M1", "M3")
                rails[net].append((bx, y))
            _bar(m, bx, rail_y[net])
            bars.setdefault(net, []).append(
                (bx, min(rail_y[net]) - BAR_EXT, max(rail_y[net]) + BAR_EXT))

    # ---- drain: bus M2 -> V2 -> thanh M3 ---------------------------------
    drains = [(k * 54) * NM for k in range(2, nf_per_row + 2, 2)]
    xs = {drains[0], drains[-1]}
    if strap_every:
        xs |= set(drains[::strap_every])
    xs = [TAP_W + x for x in sorted(xs)]
    jumper_y = rail_y[rail_high][0] if drain == rail_high else None
    drain_land, drain_bars = [], []
    for x in xs:
        for y in bus_y:
            _via(m, "V2", x, y)
            drain_land.append((x, y))
        extra = [jumper_y] if jumper_y is not None else []
        _bar(m, x, bus_y, extra=extra)
        drain_bars.append((x, min(bus_y + extra) - BAR_EXT, max(bus_y + extra) + BAR_EXT))
    if jumper_y is not None:
        # CLAMP: drain = net nguon -> noi that voi rail_high o rail dau tien
        x_hi = RAIL_BAR_X["high"]
        m.box("M2", x_hi - ENC, jumper_y - V, xs[0] + ENC, jumper_y + V)
        _via(m, "V2", xs[0], jumper_y)
    bars.setdefault(drain, []).extend(drain_bars)

    # ---- gate rieng: M1 -> V1 -> M2 -> V2 -> thanh M3 --------------------
    gate_land = []
    if gate_tie is None:
        gx = TAP_W + GATE_X
        for y in gate_y:
            _via(m, "V1", gx, y)
            m.box("M2", gx - ENC, y - V, gx + ENC, y + V)
            _via(m, "V2", gx, y)
            gate_land.append((gx, y))
        _bar(m, gx, gate_y)
        bars.setdefault(gate, []).append(
            (gx, min(gate_y) - BAR_EXT, max(gate_y) + BAR_EXT))

    landing = {"drain": drain_land, "gate": gate_land, "rails": rails,
               "bars": bars, "rail_y": rail_y}
    return m, landing
