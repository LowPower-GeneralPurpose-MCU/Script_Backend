#!/usr/bin/env python3
"""Annotate an OpenFinRAM estimated Liberty file with Spectre-measured numbers.

Reads results_main.json of the newest PASS run in sram_gen/spice_runs/<cell>_<CORNER>_<ts>/
(no SWEEP runs) and rewrites <cell>.lib:
  * cell_leakage_power    = P_leak_uW (clamped >= 0), in leakage_power_unit
  * internal_power on clk = E_read / E_write / E_idle per cycle (rise_power), with
    when "!ce_n & we_n" / "!ce_n & !we_n" / "ce_n"; energy unit = voltage_unit^2 *
    capacitive_load_unit (1 V^2 * 1 pF = 1 pJ for these libs)
  * Q cell_rise / cell_fall tables scaled so the smallest-load entry equals the
    measured max clk->Q (tcq_rise_max_ps / tcq_fall_max_ps, Cload 2 fF)

The untouched OpenFinRAM lib is kept next to it as <cell>.lib.est and is always the
source, so the script can be re-run after every new Spectre run.

Usage:  python3 annotate_lib.py <cell>.lib [more.lib ...] [--runs DIR] [--corner TT] [--run DIR]
"""
import argparse
import json
import os
import re
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
RUNS_DEFAULT = os.path.join(os.path.dirname(HERE), "spice_runs")
MARK = "SPECTRE-ANNOTATED"


def newest_pass_run(runs_dir, cell, corner):
    pat = re.compile(r"^%s_%s_(\d{8}_\d{6})$" % (re.escape(cell), re.escape(corner)))
    cands = []
    for d in os.listdir(runs_dir) if os.path.isdir(runs_dir) else []:
        m = pat.match(d)
        if m:
            cands.append((m.group(1), os.path.join(runs_dir, d)))
    for _, d in sorted(cands, reverse=True):
        f = os.path.join(d, "results_main.json")
        if not os.path.isfile(f):
            continue
        with open(f) as fp:
            r = json.load(fp)
        if r.get("result") == "PASS" and r.get("complete", True) and not r.get("read_fail"):
            return d, r
    return None, None


def unit_scale(text, key, base):
    """time_unit : "1ns" -> value in base units (s, W, V)."""
    m = re.search(r'%s\s*:\s*"?\s*([0-9.eE+-]*)\s*([a-zA-Z]+)' % key, text)
    if not m:
        sys.exit("lib has no %s" % key)
    num = float(m.group(1) or 1)
    pre = {"f": 1e-15, "p": 1e-12, "n": 1e-9, "u": 1e-6, "m": 1e-3, "": 1.0}
    unit = m.group(2)
    p = unit[:-len(base)] if unit.endswith(base) else unit
    return num * pre[p]


def cap_unit(text):
    m = re.search(r"capacitive_load_unit\s*\(\s*([0-9.]+)\s*,\s*(\w+)\s*\)", text)
    pre = {"ff": 1e-15, "pf": 1e-12, "nf": 1e-9}
    return float(m.group(1)) * pre[m.group(2).lower()]


def scale_table(block, kind, target):
    """Scale values() of `kind (...) { ... }` so its first entry == target."""
    m = re.search(r"(%s\s*\([^)]*\)\s*\{.*?values\s*\()([^)]*)(\))" % kind, block, re.S)
    if not m:
        sys.exit("no %s table on Q" % kind)
    rows = re.findall(r'"([^"]*)"', m.group(2))
    vals = [[float(v) for v in r.split(",")] for r in rows]
    k = target / vals[0][0]
    new = ", ".join('"%s"' % ", ".join("%.4f" % (v * k) for v in r) for r in vals)
    return block[:m.start(2)] + new + block[m.end(2):], k


def annotate(lib, runs_dir, corner, run_dir=None):
    est = lib + ".est"
    if not os.path.isfile(est):
        shutil.copyfile(lib, est)
    with open(est) as fp:
        text = fp.read()
    if MARK in text:
        sys.exit("%s already annotated - restore the OpenFinRAM original" % est)
    cell = re.search(r"\bcell\s*\(\s*(\w+)\s*\)", text).group(1)
    if run_dir:
        with open(os.path.join(run_dir, "results_main.json")) as fp:
            r = json.load(fp)
        if r.get("result") != "PASS":
            sys.exit("%s is not PASS" % run_dir)
    else:
        run_dir, r = newest_pass_run(runs_dir, cell, corner)
    if not r:
        print("SKIP %s: no PASS run %s_%s_* in %s" % (lib, cell, corner, runs_dir))
        return False

    t_unit = unit_scale(text, "time_unit", "s")
    v_unit = unit_scale(text, "voltage_unit", "V")
    p_unit = unit_scale(text, "leakage_power_unit", "W")
    e_unit = v_unit * v_unit * cap_unit(text)          # internal_power energy unit (J)

    leak = max(0.0, float(r["P_leak_uW"])) * 1e-6 / p_unit
    e = {k: float(r[k]) * 1e-15 / e_unit for k in ("E_read_fJ", "E_write_fJ", "E_idle_fJ")}
    tcq_r = float(r["tcq_rise_max_ps"]) * 1e-12 / t_unit
    tcq_f = float(r["tcq_fall_max_ps"]) * 1e-12 / t_unit
    run_name = os.path.basename(run_dir.rstrip("/\\"))

    # header
    text = re.sub(r'revision\s*:\s*"[^"]*"\s*;',
                  'revision : "OpenFinRAM estimated-1 + %s %s";' % (MARK, run_name), text, count=1)
    note = ("%s from Spectre run %s (pre-layout, %s corner, Cload 2 fF): leakage, "
            "internal_power on clk (read/write/idle energy per cycle), Q clk->Q scaled to "
            "measured max. Setup/hold and slews still ESTIMATED." % (MARK, run_name, corner))
    text = re.sub(r'(\n\s*comment\s*:\s*")[^"]*(")', lambda m: m.group(1) + note + m.group(2),
                  text, count=1)

    # leakage
    text = re.sub(r"(\bcell_leakage_power\s*:\s*)[0-9.eE+-]+",
                  lambda m: m.group(1) + "%.6g" % leak, text, count=1)

    # internal_power on clk (one rising edge = one memory cycle)
    m = re.search(r"(\n(\s*)pin\s*\(\s*clk\s*\)\s*\{)(.*?)(\n\2\})", text, re.S)
    if not m:
        sys.exit("no pin(clk) block")
    ind = m.group(2) + "  "
    ip = ""
    for when, key, what in (("!ce_n & we_n", "E_read_fJ", "read"),
                            ("!ce_n & !we_n", "E_write_fJ", "write"),
                            ("ce_n", "E_idle_fJ", "idle")):
        ip += ('\n{i}internal_power () {{  /* {w}: {fj:.1f} fJ per cycle */\n'
               '{i}  when : "{c}";\n'
               '{i}  related_pg_pin : vdd;\n'
               '{i}  rise_power (scalar) {{ values ("{e:.6g}"); }}\n'
               '{i}  fall_power (scalar) {{ values ("0"); }}\n'
               '{i}}}').format(i=ind, w=what, fj=float(r[key]), c=when, e=e[key])
    text = text[:m.end(3)] + ip + text[m.end(3):]

    # Q timing
    m = re.search(r"(\n(\s*)bus\s*\(\s*Q\s*\)\s*\{)(.*?)(\n\2\})", text, re.S)
    if not m:
        sys.exit("no bus(Q) block")
    q = m.group(3)
    q, kr = scale_table(q, "cell_rise", tcq_r)
    q, kf = scale_table(q, "cell_fall", tcq_f)
    text = text[:m.start(3)] + q + text[m.end(3):]

    with open(lib, "w", newline="\n") as fp:
        fp.write(text)
    print("%s <- %s: leak %.4g uW, E read/write/idle %.4g/%.4g/%.4g (unit %.3g J), "
          "clk->Q rise %.4g fall %.4g (x%.2f / x%.2f)"
          % (lib, run_name, leak * p_unit / 1e-6, e["E_read_fJ"], e["E_write_fJ"],
             e["E_idle_fJ"], e_unit, tcq_r, tcq_f, kr, kf))
    return True


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("libs", nargs="+")
    ap.add_argument("--runs", default=RUNS_DEFAULT)
    ap.add_argument("--corner", default="TT")
    ap.add_argument("--run", help="use this run dir instead of the newest PASS")
    a = ap.parse_args()
    ok = [annotate(l, a.runs, a.corner, a.run) for l in a.libs]
    sys.exit(0 if all(ok) else 2)


if __name__ == "__main__":
    main()
