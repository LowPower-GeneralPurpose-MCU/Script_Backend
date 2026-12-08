#!/usr/bin/env python3
"""Kiem tra connectivity GDS macro OpenFinRAM khong can Calibre (KLayout).

Trich phang M1..M5 + V1..V4 (+ LISD/LIG/V0 neu --low), roi xem cac nhan chan
top-level (texttype 251) co roi vao cung mot net khong.  Hai ten chan khac nhau
tren mot net = chap (giong Calibre "Different names on one net").

  pip install --user klayout
  python3 check_macro_short.py macros/sram_x256x32x1/sram_x256x32x1.gds --low
  python3 check_macro_short.py X.gds -x dummy_vertical_6t122   # thu bo 1 cell

Exit 1 neu co chap.  Polygon tren datatype 251 (chan Innovus stream ra) cung
tinh la kim loai.  Day KHONG thay LVS: khong so thiet bi, khong so netlist.
"""
import argparse
import collections
import sys

try:
    import klayout.db as db
except ImportError:
    # thieu module klayout -> ma 3 (export_macros.sh chi canh bao, khong bao chap)
    print("CANH BAO: khong co module klayout (pip install --user klayout)", file=sys.stderr)
    sys.exit(3)

MET = (19, 20, 30, 40, 50)
VIA = ((19, 21, 20), (20, 25, 30), (30, 35, 40), (40, 45, 50))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("gds")
    ap.add_argument("-x", action="append", default=[], help="bo cell nay (thu nghiem)")
    ap.add_argument("--low", action="store_true", help="them LISD/LIG/V0")
    ap.add_argument("--diff", action="store_true", help="them active S/D (can --low)")
    a = ap.parse_args()
    if a.diff:
        a.low = True

    ly = db.Layout()
    ly.read(a.gds)
    top = ly.top_cell()
    for nm in a.x:
        c = ly.cell(nm)
        if c is None:
            print("khong co cell", nm)
        else:
            ly.delete_cell(c.cell_index())

    # Nhan chan top-level, lay TRUOC khi flatten (sau flatten nhan cua std cell
    # cung len top va A/Y... se bao chap gia)
    labels = []
    for k in MET:
        li = ly.find_layer(k, 251)
        if li is None:
            continue
        for s in top.shapes(li).each():
            if s.is_text():
                t = s.text
                labels.append((k, t.string, t.x * ly.dbu, t.y * ly.dbu))
    if not labels:
        print("KHONG co nhan chan top-level trong", a.gds)
        return 2

    top.flatten(-1, True)

    # gop datatype 0 + 251 (bo text) vao mot lop tam
    def merged(n):
        tmp = ly.layer(n, 1000)
        for d in (0, 251):
            li = ly.find_layer(n, d)
            if li is None:
                continue
            for s in top.shapes(li).each():
                if not s.is_text():
                    top.shapes(tmp).insert(s)
        return tmp

    l2n = db.LayoutToNetlist(db.RecursiveShapeIterator(ly, top, []))
    m = {k: l2n.make_layer(merged(k), "m%d" % k) for k in MET}
    for k in m:
        l2n.connect(m[k])
    for lo, v, hi in VIA:
        vl = l2n.make_layer(merged(v), "v%d" % v)
        l2n.connect(vl)
        l2n.connect(m[lo], vl)
        l2n.connect(vl, m[hi])
    if a.low:
        lisd = l2n.make_layer(merged(17), "lisd")
        lig = l2n.make_layer(merged(16), "lig")
        v0 = l2n.make_layer(merged(18), "v0")
        for q in (lisd, lig, v0):
            l2n.connect(q)
        l2n.connect(v0, m[19])
        l2n.connect(v0, lisd)
        l2n.connect(v0, lig)
        l2n.connect(lig, lisd)
        if a.diff:
            # source/drain = Active - Gate, noi voi LISD (Calibre noi nhu vay;
            # active lien mach khong co gate cat = chap vdd/vss duoi M1)
            act = db.Region(top.begin_shapes_rec(merged(11)))
            gate = db.Region(top.begin_shapes_rec(merged(7)))
            sdl = ly.layer(11, 1001)
            top.shapes(sdl).insert(act - gate)
            sd = l2n.make_layer(sdl, "sd")
            l2n.connect(sd)
            l2n.connect(sd, lisd)
    l2n.extract_netlist()

    bynet = collections.defaultdict(list)
    floating = []
    for k, name, x, y in labels:
        n = l2n.probe_net(m[k], db.DPoint(x, y))
        if n is None:
            floating.append("%s(L%d @%.3f,%.3f)" % (name, k, x, y))
        else:
            bynet[n.cluster_id].append((name, x, y))

    shorts = 0
    for lst in bynet.values():
        if len(set(n.lower() for n, _, _ in lst)) > 1:
            shorts += 1
            print("CHAP: " + ", ".join("%s@(%.3f,%.3f)" % t for t in lst[:8]))
    print("%s: %d nhan chan, %d net, %d net chap, %d nhan khong nam tren kim loai"
          % (top.name, len(labels), len(bynet), shorts, len(floating)))
    if floating:
        print("  khong noi:", " ".join(floating[:20]))
    return 1 if shorts else 0


if __name__ == "__main__":
    sys.exit(main())
