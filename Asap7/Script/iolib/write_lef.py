"""Mo hinh -> LEF cua iolib (abstract cho Innovus).

Chan lay tu mo hinh, khong co toa do viet cung: moi nhan *_PIN cua cell (sau
flatten) chi ra mot net; hinh cua net do tren lop cua nhan (connectivity) la
hinh chan, cat theo loai chan:
  * M5 (A / OE / Y)   phan hinh M5 cua net trong dai PIN_DEPTH sat mep tren,
                      phai cham y = H (chan phia core)
  * M9 (PAD, va net nguon cua bond pad trong IO_VDD/VDDIO/VSS)
                      hinh M9 cua net chong len lop Pad, cong hinh Pad cua net
  * M8 (VDD / VDDIO / VSS)
                      hinh M8 cua net cham mep cell (soc ring, noi khi dat sat)
Khi M4..M7.AUX.2 duoc sua (track M5 doi 36+48k -> 12+48k) chan M5 tu dich theo.

OBS: moi lop M1..M9, Pad: hinh cua cell (ca std cell trai phang tu GDS PDK)
dong kin bang size(+OBS_CLOSE) roi size(-OBS_CLOSE), tru hinh chan cung lop no
them khoang cach toi thieu cua lop, kep trong bien cell.
"""
from decimal import Decimal

import klayout.db as db

from . import cells, rules
from .connectivity import flatten, net_region
from .layers import DBU_UM, NM, PIN_OF

UM = 4000
PIN_DEPTH = 1080 * NM          # dai chan M5 sat mep tren (1.08 um = 4 hang std cell)
OBS_CLOSE = 500 * NM           # ban kinh dong kin OBS
OBS_LAYERS = ("M1", "M2", "M3", "M4", "M5", "M6", "M7", "M8", "M9", "Pad")
CLASS = {"IO_IN": "PAD INPUT", "IO_OUT": "PAD OUTPUT", "IO_BIDIR": "PAD INOUT",
         "IO_VDD": "PAD POWER", "IO_VDDIO": "PAD POWER", "IO_VSS": "PAD POWER",
         "IO_CORNER": "ENDCAP BOTTOMLEFT", "IO_FILL1": "PAD SPACER",
         "IO_FILL2": "PAD SPACER", "IO_FILL4": "PAD SPACER"}
PAD_DIR = {"IO_IN": "INPUT", "IO_OUT": "OUTPUT", "IO_BIDIR": "INOUT"}
# Pad nguon cap cho core: hinh M8 (soc ring) cua net do la PORT CLASS CORE -
# 'sroute -connect padPin' chi noi chan pad co PORT CLASS CORE vao core ring
# (IMPSR-1256; run chip_v2 2026-12-19 tao 0 day).  VDDIO khong vao core.
CORE_PORT = {"IO_VDD": "VDD", "IO_VSS": "VSS"}
CORE_PORT_LAYER = "M8"
SITE_IO = ("IOSite", cells.GRID, cells.H_IO)
SITE_CORNER = ("CornerSite", cells.W_CORNER, cells.W_CORNER)


def um(d):
    """dbu -> chuoi um chinh xac (khong lam tron): toa do lech luoi 1 nm hien ra
    nhieu hon 3 chu so thap phan de check_iolib bat duoc."""
    q = (Decimal(int(d)) * Decimal(str(DBU_UM))).normalize()
    s = format(q, "f")
    if "." not in s:
        s += ".0"
    whole, frac = s.split(".")
    return f"{whole}.{frac.ljust(3, '0')}"


def _rects(region):
    """Hinh chu nhat (x0, y0, x1, y1) cua region da merge, sap xep."""
    out = []
    for poly in region.merged().each():
        if poly.is_box():
            b = poly.bbox()
            out.append((b.left, b.bottom, b.right, b.top))
        else:
            for t in poly.decompose_trapezoids(db.Polygon.TD_simple):
                b = t.bbox()
                out.append((b.left, b.bottom, b.right, b.top))
    return sorted(out)


def _layer_region(flat, layer):
    r = db.Region()
    for b in flat.on(layer):
        r.insert(db.Box(b.x0, b.y0, b.x1, b.y1))
    return r.merged()


def _flat(models, name, std_gds):
    return flatten(models, name, std_gds, std_labels=False, thin={"V9": 1000})


def macro_shapes(models, name, std_gds, flat=None):
    """{"pins": {chan: [(lop, x0, y0, x1, y1)]}, "obs": [(lop, ...)]} (dbu)."""
    m = models[name]
    flat = flat or _flat(models, name, std_gds)
    w, h = m.width, m.height
    cell_box = db.Region(db.Box(0, 0, w, h))
    frame = cell_box - db.Region(db.Box(1, 1, w - 1, h - 1))
    pad_all = _layer_region(flat, "Pad")
    pins = {}
    for port in m.ports:
        regs = {}
        for t in flat.labels:
            if t.text != port:
                continue
            layer = PIN_OF[t.layer]
            r = net_region(flat, layer, t.x, t.y, layer)
            if layer == "M5":
                r = r & db.Region(db.Box(0, h - PIN_DEPTH, w, h))
                if r.is_empty() or r.bbox().top != h:
                    raise ValueError(f"{name}.{port}: M5 khong cham mep tren")
            elif layer == "M9":
                r = r.interacting(pad_all)
                pad = net_region(flat, layer, t.x, t.y, "Pad")
                regs["Pad"] = regs.get("Pad", db.Region()) + pad
            elif layer == "M8":
                r = r.interacting(frame)
            regs[layer] = regs.get(layer, db.Region()) + r
        shapes = [(la, *b) for la in sorted(regs) for b in _rects(regs[la])]
        if not shapes:
            raise ValueError(f"{name}.{port}: khong co hinh chan")
        pins[port] = shapes
    obs = []
    for layer in OBS_LAYERS:
        allr = _layer_region(flat, layer)
        if allr.is_empty():
            continue
        closed = allr.sized(OBS_CLOSE).sized(-OBS_CLOSE) & cell_box
        keep = db.Region()
        for shapes in pins.values():
            for la, x0, y0, x1, y1 in shapes:
                if la != layer:
                    continue
                s = rules.min_space(la, min(x1 - x0, y1 - y0) // NM) * NM
                keep.insert(db.Box(x0 - s, y0 - s, x1 + s, y1 + s))
        # hinh cua cell co canh lech luoi 1 nm (mang via, mieng stack: xem
        # check_iolib); OBS no ra ngoai len luoi roi tru lai vung chan
        snapped = db.Region()
        for x0, y0, x1, y1 in _rects(closed - keep):
            snapped.insert(db.Box(_floor(x0), _floor(y0), _ceil(x1), _ceil(y1)))
        obs += [(layer, *b) for b in _rects((snapped & cell_box) - keep)]
    return {"pins": pins, "obs": obs}


def _floor(v):
    return (v // NM) * NM


def _ceil(v):
    return -((-v) // NM) * NM


def _use(name, port):
    if port == "VSS":
        return "INOUT", "GROUND"
    if port in ("VDD", "VDDIO"):
        return "INOUT", "POWER"
    if port == "PAD":
        return PAD_DIR[name], "SIGNAL"
    return ("OUTPUT" if port == "Y" else "INPUT"), "SIGNAL"


def _rect_lines(shapes, ind):
    out, cur = [], None
    for la, x0, y0, x1, y1 in shapes:
        if la != cur:
            out.append(f"{ind}LAYER {la} ;")
            cur = la
        out.append(f"{ind}  RECT {um(x0)} {um(y0)} {um(x1)} {um(y1)} ;")
    return out


def macro_text(models, name, shapes):
    m = models[name]
    site = SITE_CORNER[0] if name == "IO_CORNER" else SITE_IO[0]
    out = [f"MACRO {name}", f"  CLASS {CLASS[name]} ;", "  ORIGIN 0 0 ;",
           f"  FOREIGN {name} 0 0 ;", f"  SIZE {um(m.width)} BY {um(m.height)} ;",
           "  SYMMETRY X Y R90 ;", f"  SITE {site} ;"]
    for port in m.ports:
        direction, use = _use(name, port)
        out += [f"  PIN {port}", f"    DIRECTION {direction} ;", f"    USE {use} ;"]
        if use != "SIGNAL":
            out.append("    SHAPE ABUTMENT ;")
        pin_shapes = shapes["pins"][port]
        if CORE_PORT.get(name) == port:
            core = [s for s in pin_shapes if s[0] == CORE_PORT_LAYER]
            rest = [s for s in pin_shapes if s[0] != CORE_PORT_LAYER]
            if not core:
                raise ValueError(f"{name}.{port}: khong co hinh {CORE_PORT_LAYER} cho PORT CLASS CORE")
            out += ["    PORT", "      CLASS CORE ;"]
            out += _rect_lines(core, "      ")
            out.append("    END")
            pin_shapes = rest
        if pin_shapes:
            out.append("    PORT")
            out += _rect_lines(pin_shapes, "      ")
            out.append("    END")
        out.append(f"  END {port}")
    if shapes["obs"]:
        out.append("  OBS")
        out += _rect_lines(shapes["obs"], "    ")
        out.append("  END")
    out += [f"END {name}", ""]
    return out


def lef_text(models, names, std_gds, shapes=None):
    """LEF day du cho `names`.  `shapes`: {ten: macro_shapes(...)} tinh san."""
    shapes = shapes or {}
    out = ["# asap7_iolib.lef - sinh boi Asap7/Script/iolib/write_lef.py tu mo hinh",
           "# cell (cung nguon voi asap7_iolib.gds / .cdl); khong sua tay.",
           "# Doc sau tech LEF 1x (asap7_tech_1x_201209.fixed.lef).",
           "VERSION 5.8 ;", 'BUSBITCHARS "[]" ;', 'DIVIDERCHAR "/" ;', ""]
    for sname, sw, sh in (SITE_IO, SITE_CORNER):
        sym = "Y" if sname == SITE_IO[0] else "X Y R90"
        out += [f"SITE {sname}", "  CLASS PAD ;", f"  SYMMETRY {sym} ;",
                f"  SIZE {um(sw)} BY {um(sh)} ;", f"END {sname}", ""]
    for name in names:
        s = shapes.get(name) or macro_shapes(models, name, std_gds)
        out += macro_text(models, name, s)
    out.append("END LIBRARY")
    return "\n".join(out) + "\n"


def write_lef(path, models, names, std_gds, shapes=None):
    with open(path, "w", newline="\n") as f:
        f.write(lef_text(models, names, std_gds, shapes))
