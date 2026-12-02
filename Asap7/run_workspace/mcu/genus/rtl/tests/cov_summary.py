#!/usr/bin/env python3
"""Tom tat code coverage XSim (xcrg) theo file RTL.

    python cov_summary.py <cov_report> <thu muc rtl>

Doc moi <cov_report>/<mode>/codeCoverageReport/modules.html (hoac mot report
<cov_report>/codeCoverageReport), giu module co file duoi <thu muc rtl> nhung
KHONG thuoc tests/ (bo testbench + model SRAM).  Moi file lay diem CAO NHAT
qua cac mode cho tung loai (statement / branch / condition / toggle) - chan
duoi cua coverage hop that, vi xcrg 2025.1 segfault khi gop nhieu database.
In tu thap len cao; cuoi bang la file RTL khong mode nao cham toi.
"""
import glob
import html
import os
import re
import sys

KINDS = ("stmt", "branch", "cond", "toggle")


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


def main():
    report, rtl = sys.argv[1], os.path.normcase(os.path.abspath(sys.argv[2]))
    reports = glob.glob(os.path.join(report, "codeCoverageReport", "modules.html")) + \
        sorted(glob.glob(os.path.join(report, "*", "codeCoverageReport", "modules.html")))
    if not reports:
        sys.exit("cov_summary: khong co modules.html duoi %s" % report)
    tests = os.path.join(rtl, "tests")

    # file -> {"mods": set, "best": [(diem, mode) x4]}
    per_file = {}
    for path in reports:
        mode = os.path.basename(os.path.dirname(os.path.dirname(path)))
        for c in rows(path):
            # ID, ten, so instance, instance, stmt, branch, cond, toggle, file, file ID
            fn = os.path.normcase(os.path.abspath(c[8].split(" .. ")[-1].strip()))
            if not fn.startswith(rtl) or fn.startswith(tests):
                continue
            e = per_file.setdefault(fn, {"mods": set(), "best": [(None, "")] * 4})
            e["mods"].add(re.sub(r"_default$", "", c[1]))
            # Loai khong co trong module ("No Statements in Module" o mod<ID>.html) -> bo qua
            try:
                page = open(os.path.join(os.path.dirname(path), "mod%s.html" % c[0]),
                            encoding="utf-8", errors="replace").read()
            except OSError:
                page = ""
            vals = [None if "No %s in Module" % w in page else num(x)
                    for w, x in zip(("Statements", "Branches", "Conditions", "Toggles"), c[4:8])]
            for k, v in enumerate(vals):
                if v is not None and (e["best"][k][0] is None or v > e["best"][k][0]):
                    e["best"][k] = (v, mode)

    table = sorted(((e["best"], os.path.relpath(fn, rtl).replace("\\", "/"), ",".join(sorted(e["mods"])))
                    for fn, e in per_file.items()),
                   key=lambda r: r[0][0][0] if r[0][0][0] is not None else -1)

    fmt = lambda v: "   -  " if v is None else "%5.1f%%" % v
    print("%d report (mode): %s" % (len(reports), " ".join(
        os.path.basename(os.path.dirname(os.path.dirname(p))) for p in reports)))
    print("%-6s %-6s %-6s %-6s  %-10s %s" % (KINDS + ("mode stmt", "file RTL (module)")))
    for best, rel, names in table:
        print("%s %s %s %s  %-10s %s (%s)" % (tuple(fmt(b[0]) for b in best) + (best[0][1], rel, names)))

    def avg(k):
        v = [t[0][k][0] for t in table if t[0][k][0] is not None]
        return sum(v) / len(v) if v else None

    all_rtl = [os.path.normcase(os.path.abspath(p))
               for p in glob.glob(os.path.join(rtl, "**", "*.v"), recursive=True)]
    untouched = sorted(os.path.relpath(p, rtl).replace("\\", "/") for p in all_rtl
                       if not p.startswith(tests) and "core.bak" not in p and p not in per_file)
    print("\nTrung binh %d file co chay: %s" % (len(table), "  ".join(
        "%s %s" % (KINDS[k], fmt(avg(k)).strip()) for k in range(4))))
    print("File RTL KHONG mode nao cham toi (%d):" % len(untouched))
    for p in untouched:
        print("    " + p)


if __name__ == "__main__":
    main()
