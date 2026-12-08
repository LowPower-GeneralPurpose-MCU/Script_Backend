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
    ap.add_argument("--diff", action="store_true",
                    help="them FEOL + substrate theo calibreLVS.rul (tu bat --low)")
    ap.add_argument("--nosub", action="store_true", help="bo noi substrate (de khoanh vung)")
    a = ap.parse_args()
    if a.diff:
        a.low = True

    ly = db.Layout()
    ly.read(a.gds)
    # GDS OpenFinRAM co the co nhieu top cell (cell thua) -> lay cell trung ten
    # file, khong thi top cell lon nhat
    import os
    stem = os.path.splitext(os.path.basename(a.gds))[0]
    top = ly.cell(stem)
    if top is None:
        top = max(ly.top_cells(), key=lambda c: c.bbox().area())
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
            # Chep dung calibreLVS.rul (asap7sc7p5t_28/rul) dong 147-187:
            # S/D, gate (Gate NOT GCut, Dummy bo gate), substrate psub/nsub.
            R = lambda n: db.Region(top.begin_shapes_rec(merged(n)))
            act, psel, nsel = R(11), R(13), R(12)
            well, sdt, dummy = R(1), R(88), R(8)
            gate1 = R(7) - R(10)
            pdif, ndif = act & psel, act & nsel
            n_sd = ndif - ((gate1 & ndif) - dummy)
            p_sd = pdif - ((gate1 & pdif) - dummy)
            bulk = db.Region(top.bbox())
            nsub = bulk & well
            psub = bulk - well
            n_cont1 = act.not_interacting(psel) & nsub
            p_cont1 = act.not_interacting(nsel) & psub
            mp_cont = p_sd & psub          # PMOS S/D ngoai well -> psub
            mn_cont = n_sd & nsub          # NMOS S/D trong well -> nsub
            mk = {}
            for i, (nm, rg) in enumerate((("gate1", gate1), ("n_sd", n_sd), ("p_sd", p_sd),
                                           ("sdt", sdt), ("nsub", nsub), ("psub", psub),
                                           ("n_cont1", n_cont1), ("p_cont1", p_cont1),
                                           ("mp_cont", mp_cont), ("mn_cont", mn_cont))):
                li = ly.layer(500 + i, 0)
                top.shapes(li).insert(rg)
                mk[nm] = l2n.make_layer(li, nm)
                l2n.connect(mk[nm])
            if a.nosub:
                skip = {"mp_cont", "mn_cont", "n_cont1", "p_cont1"}
            else:
                skip = set()
            l2n.connect(mk["gate1"], lig)
            for d in ("n_sd", "p_sd", "n_cont1", "p_cont1"):
                if d in skip:
                    continue
                l2n.connect(lisd, mk["sdt"])      # gan dung "connect LISD x by SDT"
                l2n.connect(mk["sdt"], mk[d])
            for c, d, s in (("mp_cont", "p_sd", "psub"), ("mn_cont", "n_sd", "nsub"),
                            ("n_cont1", "n_cont1", "nsub"), ("p_cont1", "p_cont1", "psub")):
                if c in skip:
                    continue
                l2n.connect(mk[c], mk[d])
                l2n.connect(mk[c], mk[s])
            sub_dbg = (mp_cont, mn_cont)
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
    try:
        sys.exit(main())
    except SystemExit:
        raise
    except Exception as e:
        # loi cua chinh script -> ma 3 (export_macros.sh chi canh bao, khong bao chap)
        print("CANH BAO: check_macro_short.py loi: %s" % e, file=sys.stderr)
        sys.exit(3)
