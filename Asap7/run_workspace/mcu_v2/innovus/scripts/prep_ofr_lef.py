#!/usr/bin/env python3
"""Chuan bi LEF macro OpenFinRAM cho flow mcu_v2.

  python3 prep_ofr_lef.py <in.lef> <out.lef> [--grid 0.001] [--scale 1|4]

- Snap moi toa do RECT ve manufacturing grid (mac dinh 0.001 um, tech LEF 1x
  1000 dbu/um): RECT cua PIN co lai vao trong, RECT cua OBS no ra ngoai, SIZE
  lam tron len.  LEF OpenFinRAM xuat tu GDS 4000 dbu/um nen co toa do 0.25 nm
  ma soc_require_sram_lef_clean (KHOI 16) se chan.
- Them 'CLASS BLOCK ;' va 'SYMMETRY X Y ;' neu thieu (floorplan dung MY).
- --scale 4 nhan moi toa do x4 (cho MCU_SCALE=4).
- In bao cao: SIZE, chan theo layer, khoang x cua M5 (soc_body_tap_layout can),
  co OBS hay khong, so toa do da snap.
Chi doc/ghi file LEF, khong goi cong cu nao.
"""
import math
import re
import sys
from collections import defaultdict


def snap(v, grid, mode):
    q = v / grid
    if mode == "down":
        q = math.floor(q + 1e-6)
    elif mode == "up":
        q = math.ceil(q - 1e-6)
    else:
        q = round(q)
    return round(q * grid, 6)


def fmt(v):
    s = ("%.6f" % v).rstrip("0").rstrip(".")
    return s if s not in ("-0", "") else "0"


def main(argv):
    if len(argv) < 3:
        print(__doc__)
        return 2
    src, dst = argv[1], argv[2]
    grid, scale = 0.001, 1.0
    if "--grid" in argv:
        grid = float(argv[argv.index("--grid") + 1])
    if "--scale" in argv:
        scale = float(argv[argv.index("--scale") + 1])
    grid_s = grid  # grid is applied after scaling (4x tech LEF: 0.004 -> pass --grid 0.004)

    lines = open(src, encoding="utf-8", errors="replace").read().splitlines()
    out = []
    ctx = None          # None | ("PIN", name) | ("OBS",)
    layer = None
    macro = None
    has_class = has_sym = False
    snapped = 0
    pin_layers = defaultdict(set)
    layer_x = defaultdict(lambda: [None, None])
    obs_layers = set()
    pg = {}
    size = None
    cur_use = None

    for line in lines:
        t = line.strip()
        m = re.match(r"MACRO\s+(\S+)", t)
        if m:
            macro = m.group(1)
        if re.match(r"CLASS\s", t) and ctx is None:
            has_class = True
        if t.startswith("SYMMETRY"):
            has_sym = True
        m = re.match(r"PIN\s+(\S+)", t)
        if m:
            ctx = ("PIN", m.group(1))
            cur_use = None
        elif t == "OBS":
            ctx = ("OBS",)
        elif re.match(r"END\s+(\S+)", t) and ctx and ctx[0] == "PIN" and t.split()[1] == ctx[1]:
            if cur_use in ("POWER", "GROUND"):
                pg[ctx[1]] = cur_use
            ctx = None
        elif t == "END" and ctx and ctx[0] == "OBS":
            ctx = None
        m = re.match(r"USE\s+(\S+)\s*;", t)
        if m and ctx and ctx[0] == "PIN":
            cur_use = m.group(1)
        m = re.match(r"LAYER\s+(\S+)", t)
        if m:
            layer = m.group(1)

        m = re.match(r"(\s*)SIZE\s+([-0-9.eE]+)\s+BY\s+([-0-9.eE]+)\s*;", line)
        if m:
            w = snap(float(m.group(2)) * scale, grid_s, "up")
            h = snap(float(m.group(3)) * scale, grid_s, "up")
            size = (w, h)
            out.append("%sSIZE %s BY %s ;" % (m.group(1), fmt(w), fmt(h)))
            if not has_sym:
                out.append("%sSYMMETRY X Y ;" % m.group(1))
                has_sym = True
            continue

        m = re.match(r"(\s*)RECT\s+(.*?)([-0-9.eE]+)\s+([-0-9.eE]+)\s+([-0-9.eE]+)\s+([-0-9.eE]+)\s*;(.*)$", line)
        if m and ctx:
            x0, y0, x1, y1 = [float(m.group(i)) * scale for i in range(3, 7)]
            x0, x1 = min(x0, x1), max(x0, x1)
            y0, y1 = min(y0, y1), max(y0, y1)
            if ctx[0] == "PIN":
                n = (snap(x0, grid_s, "up"), snap(y0, grid_s, "up"),
                     snap(x1, grid_s, "down"), snap(y1, grid_s, "down"))
                if n[2] <= n[0] or n[3] <= n[1]:   # too thin to shrink: round
                    n = (snap(x0, grid_s, "near"), snap(y0, grid_s, "near"),
                         snap(x1, grid_s, "near"), snap(y1, grid_s, "near"))
                pin_layers[ctx[1]].add(layer)
            else:
                n = (snap(x0, grid_s, "down"), snap(y0, grid_s, "down"),
                     snap(x1, grid_s, "up"), snap(y1, grid_s, "up"))
                obs_layers.add(layer)
            if any(abs(a - b) > 1e-9 for a, b in zip(n, (x0, y0, x1, y1))):
                snapped += 1
            lx = layer_x[layer]
            lx[0] = n[0] if lx[0] is None else min(lx[0], n[0])
            lx[1] = n[2] if lx[1] is None else max(lx[1], n[2])
            out.append("%sRECT %s%s %s %s %s ;%s" % (m.group(1), m.group(2),
                                                     *[fmt(v) for v in n], m.group(7)))
            continue

        if scale != 1.0:
            m = re.match(r"(\s*)ORIGIN\s+([-0-9.eE]+)\s+([-0-9.eE]+)\s*;", line)
            if m:
                out.append("%sORIGIN %s %s ;" % (m.group(1), fmt(float(m.group(2)) * scale),
                                                 fmt(float(m.group(3)) * scale)))
                continue
        out.append(line)

    if not has_class and macro:
        for i, l in enumerate(out):
            if re.match(r"\s*MACRO\s+", l):
                out.insert(i + 1, "  CLASS BLOCK ;")
                break

    open(dst, "w", encoding="utf-8", newline="\n").write("\n".join(out) + "\n")

    print("== %s -> %s" % (src, dst))
    print("MACRO %s  SIZE %s" % (macro, size))
    print("RECT da snap ve luoi %g: %d" % (grid_s, snapped))
    print("PG pin USE: %s" % (pg or "(khong co)"))
    by_layer = defaultdict(list)
    for p, ls in pin_layers.items():
        for l in ls:
            by_layer[l].append(p)
    for l in sorted(by_layer):
        names = sorted(set(re.sub(r"\[\d+\]", "[*]", p) for p in by_layer[l]))
        print("chan tren %-4s: %3d  %s" % (l, len(by_layer[l]), " ".join(names)))
    print("OBS layer: %s" % (" ".join(sorted(obs_layers)) or "(khong co OBS)"))
    for l in sorted(layer_x):
        print("x-range %-4s: %s .. %s" % (l, fmt(layer_x[l][0]), fmt(layer_x[l][1])))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
