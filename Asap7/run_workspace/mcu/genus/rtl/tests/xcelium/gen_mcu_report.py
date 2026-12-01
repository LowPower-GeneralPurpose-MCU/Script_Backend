#!/usr/bin/env python3
"""Bang doi chieu vplan MCU -> mode (testbench) -> PASS/FAIL -> code coverage module.

  --map  vplan_mcu.csv  (id|feature|mode|modules|goal)
  --logs out/logs       (<mode>.result do run_xcelium.sh ghi)
  --rpt  out/reports    (summary_by_module.txt / summary.txt, code_holes.txt tu IMC)
  --out  out/reports/mcu_vplan_coverage_report.md

Coverage cua module lay tu dong dau tien trong summary_by_module.txt (neu khong co
thi summary.txt) chua ten module, % dau tien tren dong = overall/average.
Dinh dang IMC khac nhau tung ban: o nao "n/a" thi xem file report bang tay va
gui file len de sua parser.
"""
import argparse
import csv
import os
import re

PCT = re.compile(r"(\d+(?:\.\d+)?)\s*%")


def read(p):
    if not os.path.isfile(p):
        return ""
    with open(p, errors="replace") as f:
        return f.read()


def module_pct(txt, mod):
    for line in txt.splitlines():
        if re.search(r"(^|[\s./:(])%s($|[\s)])" % re.escape(mod), line):
            m = PCT.search(line)
            if m:
                return float(m.group(1))
    return None


def main():
    ap = argparse.ArgumentParser()
    for a in ("--map", "--logs", "--rpt", "--out"):
        ap.add_argument(a, required=True)
    a = ap.parse_args()
    with open(a.map) as f:
        rows = list(csv.DictReader(f, delimiter="|"))
    cov_txt = read(os.path.join(a.rpt, "summary_by_module.txt")) or read(os.path.join(a.rpt, "summary.txt"))
    holes = read(os.path.join(a.rpt, "code_holes.txt"))

    md = ["# MCU - vplan vs. testbench vs. coverage (Xcelium)\n",
          "Database merge: `out/cov_work/mcu/all`. Goal theo cot goal cua vplan_mcu.csv (code coverage, %).\n",
          "| ID | Feature | Mode | Result | Code coverage module (merged) | Goal | Dat |",
          "|---|---|---|---|---|---|---|"]
    below = []
    for r in rows:
        res = read(os.path.join(a.logs, r["mode"] + ".result")).strip() or "NOT_RUN"
        goal = float(r["goal"])
        cells, ok = [], res == "PASS"
        for mod in [m for m in r["modules"].split(";") if m]:
            p = module_pct(cov_txt, mod)
            if p is None:
                cells.append("%s=n/a" % mod)
                ok = False
            else:
                cells.append("%s=%.1f%%" % (mod, p))
                if p < goal:
                    ok = False
                    below.append((r["id"], mod, p, goal))
        md.append("| %s | %s | %s | %s | %s | %.0f%% | %s |" % (
            r["id"], r["feature"], r["mode"], res, "<br>".join(cells), goal, "YES" if ok else "NO"))

    md.append("\n## Module duoi goal\n")
    md += ["- vplan %s: %s = %.1f%% (goal %.0f%%)" % b for b in below] or ["- khong co (hoac chua parse duoc)"]
    md.append("\n## Tom tat IMC (reports/summary.txt)\n")
    md.append("```\n" + ("\n".join(read(os.path.join(a.rpt, "summary.txt")).splitlines()[:100]) or "(thieu)") + "\n```")
    md.append("\n## Hole code (reports/code_holes.txt, 150 dong dau)\n")
    md.append("```\n" + ("\n".join(holes.splitlines()[:150]) or "(thieu)") + "\n```")
    os.makedirs(os.path.dirname(a.out), exist_ok=True)
    with open(a.out, "w") as f:
        f.write("\n".join(md) + "\n")
    print("written", a.out)


if __name__ == "__main__":
    main()
