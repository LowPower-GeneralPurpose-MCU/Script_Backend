#!/usr/bin/env python3
"""LEF abstract chi tiet cho macro OpenFinRAM, sinh tu GDS that.

  python3 ofr_lef_abstract.py <macro.lef> <macro.gds> <out.lef> [--grid 0.001]

LEF goc cua OpenFinRAM (native export) dat OBS = CA hop macro tren M1..M5.
Trong khi do GDS that chi co ~940 hinh M4 va ~60 hinh M5 (256x32), nen:
  - chan D/Q (M3, giua than) bi OBS M3/M4/M5 phu kin -> router khong vao duoc;
  - cap M5 nguon tren than SRAM (soc_island_pg) khong dat duoc;
  - chan vdd/vss chi la hai soi M3 18 nm o mep trai.
Script nay giu nguyen header + chan tin hieu cua LEF goc va:
  - OBS M1, M2: giu nguyen ca hop (day dac, khong route qua);
  - OBS M3, M4, M5, V3, V4: hop bao tung hinh THAT trong GDS (da flatten),
    tru phan trung voi hinh chan, no ra luoi --grid;
  - them vao PIN vdd / vss MOI rail M4 o cell top (rail ngang het be rong do
    OpenFinRAM them, 1.08 um mot cap): duoi ctrl_decode rail duoi la VDD, tren
    ctrl_decode rail duoi la VSS (log OpenFinRAM "Added M4 (VDD|VSS)", run
    64x20 2026-12-03 19:32 kiem tung cap).
Toa do LEF = GDS + FOREIGN offset (OpenFinRAM ghi FOREIGN <m> 0.054 0).
Can module gdstk (pip install gdstk).
"""
import math
import re
import sys

import gdstk

LAYERS = {30: "M3", 40: "M4", 50: "M5", 35: "V3", 45: "V4"}
EPS = 1e-6


def fl(v, g):
    return round(math.floor(v / g + 1e-6) * g, 6)


def ce(v, g):
    return round(math.ceil(v / g - 1e-6) * g, 6)


def fmt(v):
    s = ("%.4f" % v).rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def rect_minus(r, cut):
    """r - cut, ca hai la (x0,y0,x1,y1); tra ve list hinh chu nhat."""
    x0, y0, x1, y1 = r
    a0, b0, a1, b1 = cut
    if a1 <= x0 + EPS or a0 >= x1 - EPS or b1 <= y0 + EPS or b0 >= y1 - EPS:
        return [r]
    out = []
    if b0 > y0 + EPS:
        out.append((x0, y0, x1, b0))
    if b1 < y1 - EPS:
        out.append((x0, b1, x1, y1))
    m0, m1 = max(y0, b0), min(y1, b1)
    if a0 > x0 + EPS:
        out.append((x0, m0, a0, m1))
    if a1 < x1 - EPS:
        out.append((a1, m0, x1, m1))
    return out


def parse_lef(text):
    """-> (header_lines, pins{name: (block_lines, rects{layer: [...]})}, order)"""
    lines = text.splitlines()
    i = 0
    header = []
    while i < len(lines) and not re.match(r"\s*PIN\s", lines[i]):
        header.append(lines[i])
        i += 1
    pins = {}
    order = []
    while i < len(lines):
        m = re.match(r"\s*PIN\s+(\S+)", lines[i])
        if not m:
            break
        name = m.group(1)
        block = []
        rects = {}
        layer = None
        while i < len(lines):
            block.append(lines[i])
            t = lines[i].strip()
            lm = re.match(r"LAYER\s+(\S+)", t)
            if lm:
                layer = lm.group(1)
            rm = re.match(r"RECT\s+([-0-9.]+)\s+([-0-9.]+)\s+([-0-9.]+)\s+([-0-9.]+)", t)
            if rm:
                rects.setdefault(layer, []).append(tuple(float(rm.group(k)) for k in range(1, 5)))
            i += 1
            if t == "END %s" % name:
                break
        pins[name] = (block, rects)
        order.append(name)
    return header, pins, order


def main(argv):
    if len(argv) < 4:
        print(__doc__)
        return 2
    lef_in, gds_in, lef_out = argv[1:4]
    g = float(argv[argv.index("--grid") + 1]) if "--grid" in argv else 0.001
    text = open(lef_in, encoding="utf-8").read()
    macro = re.search(r"MACRO\s+(\S+)", text).group(1)
    w, h = [float(v) for v in re.search(r"SIZE\s+([0-9.]+)\s+BY\s+([0-9.]+)", text).groups()]
    fm = re.search(r"FOREIGN\s+\S+\s+([-0-9.]+)\s+([-0-9.]+)", text)
    dx, dy = (float(fm.group(1)), float(fm.group(2))) if fm else (0.0, 0.0)
    header, pins, order = parse_lef(text)
    for need in ("vdd", "vss"):
        if need not in pins:
            raise SystemExit("LEF thieu PIN %s" % need)

    lib = gdstk.read_gds(gds_in)
    top = [c for c in lib.cells if c.name == macro][0]
    dec = [r for r in top.references
           if not isinstance(r.cell, str) and r.cell.name.startswith("ctrl_decode")]
    dec_y = dec[0].origin[1] + dy if dec else h / 2

    # Rail M4 ngang het be rong o cell top
    rails = []
    for p in top.polygons:
        if p.layer != 40:
            continue
        (x0, y0), (x1, y1) = p.bounding_box()
        if x1 - x0 > 0.9 * w:
            rails.append((max(x0 + dx, 0.0), y0 + dy, min(x1 + dx, w), y1 + dy))
    rails.sort(key=lambda r: r[1])
    pg = {"vdd": [], "vss": []}
    k = 0
    while k + 1 < len(rails):
        lo, hi = rails[k], rails[k + 1]
        if abs(hi[1] - lo[1] - 0.12) > 0.01:
            raise SystemExit("Rail M4 y=%.3f khong co cap 0.12 um phia tren" % lo[1])
        if lo[1] < dec_y:
            pg["vdd"].append(lo)
            pg["vss"].append(hi)
        else:
            pg["vss"].append(lo)
            pg["vdd"].append(hi)
        k += 2
    if k != len(rails):
        raise SystemExit("So rail M4 le: %d" % len(rails))

    flat = top.copy(macro + "__flat").flatten()
    obs = {n: set() for n in LAYERS.values()}
    for p in flat.polygons:
        n = LAYERS.get(p.layer)
        if n is None or p.datatype != 0:
            continue
        (x0, y0), (x1, y1) = p.bounding_box()
        r = (fl(x0 + dx, g), fl(y0 + dy, g), ce(x1 + dx, g), ce(y1 + dy, g))
        r = (max(r[0], 0.0), max(r[1], 0.0), min(r[2], w), min(r[3], h))
        if r[2] - r[0] > EPS and r[3] - r[1] > EPS:
            obs[n].add(r)

    # Tru hinh chan (tin hieu + PG) khoi OBS cung layer
    cuts = {}
    for name, (_, rects) in pins.items():
        for layer, rs in rects.items():
            cuts.setdefault(layer, []).extend(rs)
    cuts.setdefault("M4", []).extend(pg["vdd"] + pg["vss"])
    for layer, cs in cuts.items():
        if layer not in obs:
            continue
        cur = list(obs[layer])
        for c in cs:
            nxt = []
            for r in cur:
                nxt.extend(rect_minus(r, c))
            cur = nxt
        obs[layer] = set(r for r in cur if r[2] - r[0] > EPS and r[3] - r[1] > EPS)

    out = ["# ABSTRACT CHI TIET tu GDS (ofr_lef_abstract.py) - KHONG sua tay.",
           "# Nguon: %s + %s" % (lef_in.replace("\\", "/").split("/")[-1],
                                 gds_in.replace("\\", "/").split("/")[-1])]
    out += [l for l in header if not l.startswith("# Generated")]
    for name in order:
        block, _ = pins[name]
        if name in pg:
            # Rail M4 vao CUNG PORT voi soi M3 goc, khong phai PORT moi.  Trong
            # GDS soi M3 noi rail M4 bang V3 (vdd y 16.86/33.444, vss
            # 16.98/33.324) nhung doan noi va V3 nam trong OBS -> hai PORT rieng
            # thi verifyConnectivity bao soi M3 la terminal ho: KHOI 10 run
            # 2026-12-03 22:05, 168 loi = 84 macro x vdd/vss.
            port_end = len(block) - 2
            if block[port_end].strip() != "END":
                raise SystemExit("PIN %s: khong thay END cua PORT" % name)
            add = ["      LAYER M4 ;"]
            for r in pg[name]:
                add.append("        RECT %s %s %s %s ;" % tuple(
                    fmt(v) for v in (ce(r[0], g), ce(r[1], g), fl(r[2], g), fl(r[3], g))))
            block = block[:port_end] + add + block[port_end:]
        out.extend(block)
    out.append("  OBS")
    for layer in ("M1", "M2"):
        out.append("    LAYER %s ;" % layer)
        out.append("      RECT 0 0 %s %s ;" % (fmt(w), fmt(h)))
    for layer in ("M3", "V3", "M4", "V4", "M5"):
        if not obs[layer]:
            continue
        out.append("    LAYER %s ;" % layer)
        for r in sorted(obs[layer]):
            out.append("      RECT %s %s %s %s ;" % tuple(fmt(v) for v in r))
    out.append("  END")
    out.append("END %s" % macro)
    out.append("")
    out.append("END LIBRARY")
    open(lef_out, "w", encoding="utf-8", newline="\n").write("\n".join(out) + "\n")

    print("%s: SIZE %s x %s, FOREIGN offset (%s, %s), ctrl_decode y0 %.3f"
          % (macro, w, h, dx, dy, dec_y))
    print("  rail M4 -> vdd %d, vss %d" % (len(pg["vdd"]), len(pg["vss"])))
    for layer in ("M3", "V3", "M4", "V4", "M5"):
        print("  OBS %-3s %6d rect" % (layer, len(obs[layer])))
    m5 = list(obs["M5"])
    for n in order:
        m5 += pins[n][1].get("M5", [])
    if m5:
        print("  M5 (OBS+chan) x %.3f..%.3f, y %.3f..%.3f" % (
            min(r[0] for r in m5), max(r[2] for r in m5),
            min(r[1] for r in m5), max(r[3] for r in m5)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
