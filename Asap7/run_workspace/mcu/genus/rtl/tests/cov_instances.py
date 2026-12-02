#!/usr/bin/env python3
"""In code coverage theo instance cho mot block (run_block_sim.sh COV=1).

    python cov_instances.py <cov_report> <thu muc rtl> <manifest .f>

Doc <cov_report>/codeCoverageReport/modules.html cua xcrg.  Chi tinh module co
file nam trong manifest va khong phai testbench (tests/).  Dong cuoi "TONG"
= trung binh cac module DUT (run_block_sim.sh summary doc dong nay).
"""
import html
import os
import re
import sys


def rows(path):
    text = open(path, encoding="utf-8", errors="replace").read()
    for tr in re.findall(r"<tr[^>]*>(.*?)</tr>", text, re.S | re.I):
        cells = [html.unescape(re.sub(r"<[^>]+>", " ", c)).strip()
                 for c in re.findall(r"<td[^>]*>(.*?)</td>", tr, re.S | re.I)]
        if len(cells) >= 9 and cells[0].isdigit():
            yield cells


def num(s):
    try:
        return float(s)
    except ValueError:
        return None


KIND_WORDS = ("Statements", "Branches", "Conditions", "Toggles")


def scores(report_dir, cells):
    """4 diem cua mot dong modules.html; loai module khong co (vd. chi co assign
    trong generate -> mod<ID>.html ghi "No Statements in Module", modules.html
    lai ghi 0) -> None de khong keo trung binh xuong."""
    sc = [num(x) for x in cells[4:8]]
    try:
        page = open(os.path.join(report_dir, "mod%s.html" % cells[0]), encoding="utf-8", errors="replace").read()
    except OSError:
        return sc
    return [None if "No %s in Module" % w in page else v for w, v in zip(KIND_WORDS, sc)]


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    report, rtl, man = sys.argv[1], sys.argv[2], sys.argv[3]
    norm = lambda p: os.path.normcase(os.path.abspath(p))
    dut = set()
    for line in open(man, encoding="utf-8"):
        line = line.strip()
        if line and not line.startswith("#") and not line.startswith("tests/"):
            dut.add(norm(os.path.join(rtl, line)))
    kinds = ("Statements", "Branches", "Conditions", "Toggles")
    got = []
    rdir = os.path.join(report, "codeCoverageReport")
    for c in rows(os.path.join(rdir, "modules.html")):
        # ID, ten, so instance, instance, stmt, branch, cond, toggle, file, file ID
        f = norm(c[8].split(" .. ")[-1].strip())
        if f not in dut:
            continue
        sc = scores(rdir, c)
        got.append(sc)
        print("=" * 72)
        print("=== Instance   : %s" % c[3])
        print("=== Design Unit: %s  (%s)" % (c[1], os.path.relpath(f, norm(rtl)).replace("\\", "/")))
        for k, v in zip(kinds, sc):
            print("    %-12s %s" % (k, "   -" if v is None else "%7.2f%%" % v))
    if not got:
        print("TONG khong tim thay module DUT nao trong report")
        return
    avg = []
    for k in range(4):
        v = [s[k] for s in got if s[k] is not None]
        avg.append(sum(v) / len(v) if v else None)
    print("=" * 72)
    print("TONG %s" % "  ".join("%s %s" % (n, "-" if v is None else "%.1f%%" % v)
                                for n, v in zip(("stmt", "branch", "cond", "toggle"), avg)))


if __name__ == "__main__":
    main()
