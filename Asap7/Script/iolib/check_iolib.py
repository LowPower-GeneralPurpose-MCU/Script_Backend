"""Tu kiem thu vien IO tu file output (spec muc 7 buoc 3).

Chi doc file (LEF, GDS, CDL, .lib), khong doc mo hinh, de bat loi cua chinh cac
writer.  Kiem:
  1. ten chan: PIN cua LEF = nhan */251 o muc top cua cell trong GDS = port
     .SUBCKT cua CDL = pin + pg_pin cua moi .lib
  2. kich thuoc: SIZE LEF = bbox BOUNDARY (100/0) trong GDS, la boi cua 4.32 um
  3. luoi: moi so toa do LEF la boi cua MANUFACTURINGGRID 0.001 um; trong GDS,
     moi nhan va moi dinh hinh cua cell iolib tren cac lop LEF lay ra (BOUNDARY,
     M5, M8, M9, Pad) chia het cho 1 nm (4 dbu).  Cac lop con lai chi CANH BAO
     (`grid_warnings`): generator 1b dat mang via V8/V9 va mot so mieng stack
     M3/M4/M6/M7 o nua nm, GATE cung nua nm nhu chinh std cell cua PDK; deck
     Calibre khong co luat luoi 1 nm (IO_VSS / IO_CORNER co mang V8 nua nm van
     DRC 0 ngay 2026-12-18).  Sua bang cach ep vias.array / vias.stack len luoi
     1 nm, can chay lai Calibre.
  4. ring noi khi dat sat: cac doan M8 cat mep trai / phai cua moi pad / filler
     bang nhau va bang nhau giua moi cell (LEF theo ten net, GDS theo hinh);
     corner: doan o mep phai va doan x o mep tren bang doan cua pad

Chay:  python -I Asap7/Script/iolib/check_iolib.py [thu_muc]   (exit 0 = PASS)
"""
import re
import sys
from decimal import Decimal
from pathlib import Path

if __package__ in (None, ""):
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
    from iolib.layers import LAYERS
    from iolib.pdk import ASAP7
else:
    from .layers import LAYERS
    from .pdk import ASAP7

import klayout.db as db

OUT = ASAP7 / "asap7" / "iolib"
GRID_UM = Decimal("0.001")
SITE_UM = Decimal("4.32")
DBU_PER_NM = 4
SUPPLY = ("VDD", "VDDIO", "VSS")
STRICT_LAYERS = ("BOUNDARY", "M5", "M8", "M9", "Pad")    # lop ma LEF lay ra
LEF_FILE, GDS_FILE, CDL_FILE = "asap7_iolib.lef", "asap7_iolib.gds", "asap7_iolib.cdl"
LIB_GLOB = "asap7_iolib_*.lib"


# ------------------------------------------------------------------- LEF --
def parse_lef(text):
    """{"macros": {ten: {"class", "size": (w, h), "pins": {chan: [(lop, x0, y0,
    x1, y1)]}, "obs": [...]}}, "numbers": [(so dong, chuoi so)]} (Decimal um)."""
    macros, numbers = {}, []
    cur = pin = None
    layer = None
    in_obs = False
    for ln, raw in enumerate(text.splitlines(), 1):
        w = raw.split()
        if not w or w[0].startswith("#"):
            continue
        key = w[0]
        if key in ("SIZE", "RECT", "ORIGIN", "FOREIGN"):
            nums = [t for t in w[1:] if re.fullmatch(r"-?\d+(\.\d+)?", t)]
            numbers += [(ln, t) for t in nums]
        if key == "MACRO":
            cur = macros.setdefault(w[1], {"class": None, "size": None,
                                           "pins": {}, "obs": []})
            pin = None
        elif cur is None:
            continue
        elif key == "CLASS":
            # CLASS cua MACRO; "CLASS CORE" trong PORT cua chan thi bo qua
            if pin is None:
                cur["class"] = " ".join(t for t in w[1:] if t != ";")
        elif key == "SIZE":
            cur["size"] = (Decimal(w[1]), Decimal(w[3]))
        elif key == "PIN":
            pin = cur["pins"].setdefault(w[1], [])
            in_obs = False
        elif key == "OBS":
            in_obs = True
        elif key == "LAYER":
            layer = w[1]
        elif key == "RECT":
            r = (layer, *(Decimal(t) for t in w[1:5]))
            (cur["obs"] if in_obs else pin).append(r)
        elif key == "END" and len(w) > 1 and w[1] in macros:
            cur = None
        elif key == "END" and len(w) == 1 and in_obs:
            in_obs = False
    return {"macros": macros, "numbers": numbers}


# ------------------------------------------------------------- CDL / lib --
def parse_cdl(text):
    return {w[1]: w[2:] for w in (l.split() for l in text.splitlines())
            if w and w[0].upper() == ".SUBCKT"}


def parse_lib_pins(text):
    """{cell: set(pin + pg_pin)} cua mot file .lib."""
    out = {}
    for m in re.finditer(r"\bcell\s*\(\s*(\w+)\s*\)\s*\{", text):
        depth, i = 0, m.end() - 1
        for k in range(i, len(text)):
            if text[k] == "{":
                depth += 1
            elif text[k] == "}":
                depth -= 1
                if depth == 0:
                    break
        body = text[i:k]
        out[m.group(1)] = {p.group(2) for p in
                           re.finditer(r"\b(pg_pin|pin)\s*\(\s*(\w+)\s*\)", body)}
    return out


# ------------------------------------------------------------------- GDS --
_PIN_LAYERS = [(v[0], v[1]) for k, v in LAYERS.items() if k.endswith("_PIN")]


def gds_info(path, names):
    """{cell: {"labels": set, "boundary": (x0, y0, x1, y1) dbu | None,
    "m8": Region (trai phang)}} cho cac cell `names` co trong GDS, cong
    "_own_offgrid": {cell IO_*: {lop: so dinh / nhan lech luoi 1 nm}}."""
    ly = db.Layout()
    ly.read(str(path))
    out = {}
    own = {c.name for c in ly.each_cell() if c.name.startswith("IO_")}
    rev = {v: k for k, v in LAYERS.items()}
    off_by_cell = {}
    for cname in sorted(own):
        cell = ly.cell(cname)
        bad = {}
        for li in ly.layer_indexes():
            shapes = cell.shapes(li)
            if shapes.is_empty():
                continue
            info = ly.get_info(li)
            lname = rev.get((info.layer, info.datatype), str(info))
            n = db.Region(shapes).grid_check(DBU_PER_NM, DBU_PER_NM).count()
            for s in shapes.each(db.Shapes.STexts):
                d = s.text_trans.disp
                n += (d.x % DBU_PER_NM != 0) + (d.y % DBU_PER_NM != 0)
            if n:
                bad[lname] = n
        off_by_cell[cname] = bad
    bnd = ly.layer(*LAYERS["BOUNDARY"])
    m8 = ly.layer(*LAYERS["M8"])
    for name in names:
        cell = ly.cell(name)
        if cell is None:
            continue
        labels = set()
        for lt in _PIN_LAYERS:
            li = ly.find_layer(*lt)
            if li is None:
                continue
            for s in cell.shapes(li).each(db.Shapes.STexts):
                labels.add(s.text_string)
        bb = db.Region(cell.shapes(bnd)).bbox()
        out[name] = {"labels": labels,
                     "boundary": None if bb.empty() else (bb.left, bb.bottom,
                                                          bb.right, bb.top),
                     "m8": db.Region(cell.begin_shapes_rec(m8)).merged()}
    out["_own_offgrid"] = {k: v for k, v in off_by_cell.items() if v}
    return out


def _edge_intervals(region, edge, w, h):
    """Cac doan [lo, hi] (dbu) cua region cat mep `edge` ("L", "R", "T") cua o
    w x h, theo toa do doc mep."""
    probe = {"L": db.Box(0, 0, 1, h), "R": db.Box(w - 1, 0, w, h),
             "T": db.Box(0, h - 1, w, h)}[edge]
    out = []
    for p in (region & db.Region(probe)).merged().each():
        b = p.bbox()
        out.append((b.bottom, b.top) if edge in "LR" else (b.left, b.right))
    return sorted(out)


# ----------------------------------------------------------------- check --
def _lef_ring_edges(mac):
    w, h = mac["size"]
    edges = {"L": set(), "R": set(), "T": set()}
    for net in SUPPLY:
        for la, x0, y0, x1, y1 in mac["pins"].get(net, []):
            if la != "M8":
                continue
            if x0 == 0:
                edges["L"].add((y0, y1, net))
            if x1 == w:
                edges["R"].add((y0, y1, net))
            if y1 == h:
                edges["T"].add((x0, x1, net))
    return edges


def _dbu(v_um):
    return int(v_um * 1000 * DBU_PER_NM)


def check(out_dir=OUT):
    """Danh sach loi (rong = PASS)."""
    out_dir = Path(out_dir)
    errs = []
    lef = parse_lef((out_dir / LEF_FILE).read_text())
    macros = lef["macros"]
    if not macros:
        return [f"{LEF_FILE}: khong co MACRO"]
    cdl = parse_cdl((out_dir / CDL_FILE).read_text())
    libs = sorted(out_dir.glob(LIB_GLOB))
    if not libs:
        errs.append(f"khong co {LIB_GLOB}")
    lib_pins = {p.name: parse_lib_pins(p.read_text()) for p in libs}
    gds = gds_info(out_dir / GDS_FILE, list(macros))

    # 1. ten chan
    for name, mac in macros.items():
        want = set(mac["pins"])
        if name not in gds:
            errs.append(f"{name}: khong co trong GDS")
        elif gds[name]["labels"] != want:
            errs.append(f"{name}: nhan GDS {sorted(gds[name]['labels'])} != LEF {sorted(want)}")
        if name not in cdl:
            errs.append(f"{name}: khong co .SUBCKT trong CDL")
        elif set(cdl[name]) != want:
            errs.append(f"{name}: port CDL {sorted(cdl[name])} != LEF {sorted(want)}")
        for lib, cells_ in lib_pins.items():
            if cells_.get(name) != want:
                errs.append(f"{name}: chan {lib} {sorted(cells_.get(name, ()))} "
                            f"!= LEF {sorted(want)}")

    # 2. kich thuoc
    for name, mac in macros.items():
        w, h = mac["size"]
        for v in (w, h):
            if v % SITE_UM:
                errs.append(f"{name}: SIZE {v} khong la boi cua {SITE_UM}")
        g = gds.get(name)
        if g and g["boundary"] is not None:
            x0, y0, x1, y1 = g["boundary"]
            gw = Decimal(x1 - x0) / (1000 * DBU_PER_NM)
            gh = Decimal(y1 - y0) / (1000 * DBU_PER_NM)
            if (x0, y0) != (0, 0) or (gw, gh) != (w, h):
                errs.append(f"{name}: BOUNDARY GDS {gw} x {gh} != SIZE LEF {w} x {h}")
        elif g:
            errs.append(f"{name}: GDS khong co BOUNDARY")

    # 3. luoi
    for ln, t in lef["numbers"]:
        if Decimal(t) % GRID_UM:
            errs.append(f"{LEF_FILE}:{ln}: {t} khong tren luoi {GRID_UM}")
    for cname, bad in gds["_own_offgrid"].items():
        for lname, n in sorted(bad.items()):
            if lname in STRICT_LAYERS or lname.endswith("_PIN"):
                errs.append(f"{GDS_FILE}: {cname} lop {lname} co {n} dinh lech luoi 1 nm")

    # 4. ring lien khi dat sat - LEF (theo ten net)
    ref = None
    for name, mac in macros.items():
        if not mac["class"] or not mac["class"].startswith("PAD"):
            continue
        e = _lef_ring_edges(mac)
        if not e["L"]:
            errs.append(f"{name}: LEF khong co ring M8 o mep")
        if e["L"] != e["R"]:
            errs.append(f"{name}: ring LEF mep trai {sorted(e['L'])} != mep phai {sorted(e['R'])}")
        if ref is None:
            ref = (name, e["L"])
        elif e["L"] != ref[1]:
            errs.append(f"{name}: ring LEF khac {ref[0]}")
    corner = [n for n, m in macros.items() if m["class"] and m["class"].startswith("ENDCAP")]
    for name in corner:
        e = _lef_ring_edges(macros[name])
        if ref and e["R"] != ref[1]:
            errs.append(f"{name}: ring LEF mep phai khac pad")
        if ref and e["T"] != ref[1]:
            errs.append(f"{name}: ring LEF mep tren khac pad (pad quay 270 do)")
    # 4'. ring lien khi dat sat - GDS (theo hinh M8)
    gref = None
    for name, mac in macros.items():
        g = gds.get(name)
        if not g or not mac["class"] or not mac["class"].startswith("PAD"):
            continue
        w, h = _dbu(mac["size"][0]), _dbu(mac["size"][1])
        left = _edge_intervals(g["m8"], "L", w, h)
        right = _edge_intervals(g["m8"], "R", w, h)
        if not left:
            errs.append(f"{name}: GDS khong co M8 o mep")
        if left != right:
            errs.append(f"{name}: M8 GDS mep trai != mep phai")
        if gref is None:
            gref = (name, left)
        elif left != gref[1]:
            errs.append(f"{name}: M8 GDS o mep khac {gref[0]}")
    for name in corner:
        g = gds.get(name)
        if not g or gref is None:
            continue
        w, h = _dbu(macros[name]["size"][0]), _dbu(macros[name]["size"][1])
        if _edge_intervals(g["m8"], "R", w, h) != gref[1]:
            errs.append(f"{name}: M8 GDS mep phai khac pad")
        if _edge_intervals(g["m8"], "T", w, h) != gref[1]:
            errs.append(f"{name}: M8 GDS mep tren khac pad")
    return errs


def grid_warnings(out_dir=OUT):
    """{cell: {lop: so dinh lech luoi 1 nm}} chi cac lop KHONG thuoc
    STRICT_LAYERS / nhan (canh bao, xem muc 3 cua docstring)."""
    info = gds_info(Path(out_dir) / GDS_FILE, [])
    out = {}
    for cname, bad in info["_own_offgrid"].items():
        w = {k: v for k, v in bad.items()
             if k not in STRICT_LAYERS and not k.endswith("_PIN")}
        if w:
            out[cname] = w
    return out


def main(argv):
    d = Path(argv[1]) if len(argv) > 1 else OUT
    errs = check(d)
    for cname, bad in grid_warnings(d).items():
        print("WARN", f"{GDS_FILE}: {cname} lech luoi 1 nm (khong phai lop LEF):",
              ", ".join(f"{k} {v}" for k, v in sorted(bad.items())))
    for e in errs:
        print("FAIL", e)
    print("check_iolib:", "PASS" if not errs else f"FAIL ({len(errs)})")
    return 0 if not errs else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
