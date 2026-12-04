#!/usr/bin/env python3
"""Spectre testbench helper for OpenFinRAM SRAM macros (called by run_spice.sh).

  prep  : clean the OpenFinRAM flat netlist + ASAP7 HSPICE models for Spectre
          (lowercase, a[0] -> a_0_, drop W= on FinFET devices, drop duplicate
          subckts, add .global vdd vss if ctrl_decode has no power ports)
  gen   : write stim.scs (PWL clock/inputs, macro instance, loads, saves)
          and ops.json (operation list = expected memory contents)
  check : read the PSF-ASCII tran result, compare Q with the written data,
          measure clk->Q, energy per write/read/idle cycle and leakage.

Timing of ctrl_decode (OpenFinRAM tech/verilog_sp/sram_control.v): A, ce_n,
we_n, oe_n, sdel are flopped at posedge clk; WL / SAE / precharge are delayed
copies of clk (sdel picks short/long inverter chains); D is NOT flopped, it is
latched in write_driver_sram when wrena rises; Q is a tri-state (TBUF_INV)
driven only while the registered op is a read -> sample Q at the end of the
read cycle.
"""
import argparse
import bisect
import json
import math
import os
import re
import sys

# --------------------------------------------------------------------------
# prep
# --------------------------------------------------------------------------


def logical_lines(path):
    """Yield logical SPICE lines (continuations joined, comments removed)."""
    cur = None
    with open(path, errors="replace") as f:
        for ln in f:
            ln = ln.rstrip("\n")
            i = ln.find("$")
            if i >= 0:
                ln = ln[:i]
            s = ln.strip()
            if not s or s.startswith("*"):
                continue
            if s.startswith("+"):
                if cur is not None:
                    cur += " " + s[1:].strip()
                continue
            if cur is not None:
                yield cur
            cur = s
    if cur is not None:
        yield cur


def wrap(tokens, n=16):
    lines = []
    for i in range(0, len(tokens), n):
        lines.append(("" if i == 0 else "+ ") + " ".join(tokens[i:i + n]))
    return "\n".join(lines) + "\n"


def mangle(s):
    s = s.lower().replace("\\", "")
    return s.replace("[", "_").replace("]", "_")


def cmd_prep(a):
    notes, out, hdrs = [], [], []
    seen, dup = set(), []
    skip = False
    ctrl_ports = None
    for s in logical_lines(a.netlist):
        s = mangle(s)
        tok = s.split()
        kw = tok[0]
        if kw.startswith(".subckt"):
            if tok[1] in seen:
                dup.append(tok[1])
                skip = True
                continue
            seen.add(tok[1])
            hdrs.append(tok)
            if tok[1] == "ctrl_decode":
                ctrl_ports = tok[2:]
        elif kw.startswith(".ends"):
            if skip:
                skip = False
                continue
        elif kw in (".end", ".include", ".inc", ".option", ".options", ".global", ".param"):
            if kw == ".global":
                out.append(s + "\n")
            else:
                notes.append("dropped: " + s[:100])
            continue
        if skip:
            continue
        if kw.startswith("m"):
            # BSIM-CMG (level 72) has no W instance parameter: geometry = L, NFIN
            tok = [t for t in tok if not re.match(r"w=", t)]
        out.append(wrap(tok))
    if ctrl_ports is None:
        notes.append("WARNING: no .subckt ctrl_decode in netlist")
    elif "vdd" in ctrl_ports and "vss" in ctrl_ports:
        notes.append("ctrl_decode has vdd/vss ports")
    else:
        out.insert(0, ".global vdd vss\n")
        notes.append("ctrl_decode has NO vdd/vss port -> added .global vdd vss")
    if dup:
        notes.append("dropped %d duplicate subckt(s): %s" % (len(dup), " ".join(sorted(set(dup))[:40])))
    notes.append("subckts=%d" % len(seen))
    with open(os.path.join(a.out, "netlist.sp"), "w") as f:
        f.write("simulator lang=spice\n")
        f.writelines(out)
    with open(os.path.join(a.out, "subckts.txt"), "w") as f:
        for t in hdrs:
            more = " ..." if len(t) > 62 else ""
            f.write("%s (%d ports): %s%s\n" % (t[1], len(t) - 2, " ".join(t[2:62]), more))
    mout = ["simulator lang=spice\n"]
    for s in logical_lines(a.models):
        s = re.sub(r"\s*=\s*", "=", s.lower())
        mout.append(wrap(s.split(), 8))
    with open(os.path.join(a.out, "models.sp"), "w") as f:
        f.writelines(mout)
    with open(os.path.join(a.out, "prep_notes.txt"), "w") as f:
        f.write("\n".join(notes) + "\n")
    print("\n".join("  prep: " + n for n in notes))


# --------------------------------------------------------------------------
# gen
# --------------------------------------------------------------------------


def top_ports(netlist, cell):
    for s in logical_lines(netlist):
        t = s.split()
        if len(t) >= 2 and t[0] == ".subckt" and t[1] == cell:
            return t[2:]
    sys.exit("gen: .subckt %s not found in %s" % (cell, netlist))


def bus_width(ports, name):
    idx = [int(m.group(1)) for p in ports for m in [re.match(name + r"_(\d+)_$", p)] if m]
    return max(idx) + 1 if idx else 0


def build_ops(na, nd):
    """I = idle (ce_n=1), W = write, R = read, S = standby (clock stopped)."""
    amask, dmask = (1 << na) - 1, (1 << nd) - 1
    addrs = []
    for x in (0, amask, int("01" * 32, 2) & amask, int("10" * 32, 2) & amask):
        if x not in addrs:
            addrs.append(x)
    dat = [int("10" * 32, 2) & dmask, int("01" * 32, 2) & dmask, dmask, 0]
    seq = [("I", None, None)] * 2
    seq += [("W", x, dat[i]) for i, x in enumerate(addrs)]
    seq += [("R", x, None) for x in addrs]
    seq += [("W", addrs[0], ~dat[0] & dmask), ("R", addrs[0], None),
            ("W", addrs[1], ~dat[1] & dmask), ("R", addrs[1], None)]
    seq += [("I", None, None)] * 2 + [("S", None, None)] * 2
    mem, ops = {}, []
    pa, pd = 0, 0
    for k, (op, x, v) in enumerate(seq):
        exp = None
        if op == "W":
            mem[x] = v
            pa, pd = x, v
        elif op == "R":
            pa = x
            exp = mem[x]
        ops.append({"k": k, "op": op, "a": pa, "d": pd, "exp": exp})
    return ops


def pwl(events, tr, v0):
    pts, cur, last = [(0.0, v0)], v0, 0.0
    for t, v in events:
        if v == cur:
            continue
        t = max(t, last + tr * 1.01)
        pts += [(t, cur), (t + tr, v)]
        last, cur = t + tr, v
    return " ".join("%.6gn %.4g" % (t * 1e9, v) for t, v in pts)


def cmd_gen(a):
    ports = top_ports(a.netlist, a.cell)
    na, nd, nq, ns = (bus_width(ports, n) for n in ("a", "d", "q", "sdel"))
    if not (na and nd and nq):
        sys.exit("gen: no a/d/q bus in ports of %s: %s" % (a.cell, " ".join(ports[:30])))
    T, tr, vdd, t0 = a.period * 1e-9, a.slew * 1e-12, a.vdd, 1e-9
    ops = build_ops(na, nd)
    N = len(ops)
    tk = [t0 + k * T for k in range(N)]
    tstop = t0 + N * T + 0.2e-9

    def window(group):
        tsu, thd = T / 2, T / 2
        if a.pins in ("all", group):
            if a.tsu is not None:
                tsu = a.tsu * 1e-12
            if a.thd is not None:
                thd = a.thd * 1e-12
        return tsu, min(thd, T - tsu)

    def events(group, fn):
        # op k value valid in [tk-tsu, tk+thd]; outside: complement (worst case)
        tsu, thd = window(group)
        # Time in integer fs: with tsu = thd = T/2 the end of op k and the start
        # of op k+1 coincide; as floats they differed by ~1e-24 s and sometimes
        # sorted garbage AFTER the valid value, which then overwrote it (run
        # 2026-12-04 21:11: ce_n=1 in cycles 4, 5, 7 -> 3/6 reads "failed").
        # Equal integer times sort (t, 0=garbage) before (t, 1=valid): valid wins.
        ev = []
        for o in ops:
            v = fn(o)
            garb = v if o["op"] in ("I", "S") else 1 - v
            ev += [(round((tk[o["k"]] - tsu) * 1e15), 1, v),
                   (round((tk[o["k"]] + thd) * 1e15), 0, garb)]
        ev.sort()
        res = []
        for t, _, v in ev:
            if res and res[-1][0] == t * 1e-15:
                res[-1] = (t * 1e-15, v * vdd)
            else:
                res.append((t * 1e-15, v * vdd))
        return res

    L = ["// generated by spice_tb.py gen: %s A=%d D=%d Q=%d" % (a.cell, na, nd, nq),
         "simulator lang=spectre",
         "parameters vddv=%g tstop=%gn tempc=%g cload=%gf" % (vdd, tstop * 1e9, a.temp, a.cload)]
    ev = []
    for o in ops:
        if o["op"] != "S":
            ev += [(tk[o["k"]] - tr / 2, vdd), (tk[o["k"]] + T / 2 - tr / 2, 0.0)]
    L.append("vclk (clk 0) vsource type=pwl wave=[%s]" % pwl(ev, tr, 0.0))
    ctrl = (("ce_n", lambda o: 1 if o["op"] in ("I", "S") else 0),
            ("we_n", lambda o: 0 if o["op"] == "W" else 1),
            ("oe_n", lambda o: 0 if o["op"] == "R" else 1))
    for n, fn in ctrl:
        e = events("ctrl", fn)
        L.append("v%s (%s 0) vsource type=pwl wave=[%s]" % (n, n, pwl(e, tr, e[0][1])))
    for i in range(ns):
        L.append("vsdel%d (sdel_%d_ 0) vsource dc=%g" % (i, i, ((a.sdel >> i) & 1) * vdd))
    for i in range(na):
        e = events("addr", lambda o, i=i: (o["a"] >> i) & 1)
        L.append("va%d (a_%d_ 0) vsource type=pwl wave=[%s]" % (i, i, pwl(e, tr, e[0][1])))
    for i in range(nd):
        e = events("data", lambda o, i=i: (o["d"] >> i) & 1)
        L.append("vd%d (d_%d_ 0) vsource type=pwl wave=[%s]" % (i, i, pwl(e, tr, e[0][1])))
    L.append("xsram (%s) %s" % (" ".join(ports), a.cell))
    for i in range(nq):
        L.append("cq%d (q_%d_ 0) capacitor c=cload" % (i, i))
        L.append("rq%d (q_%d_ 0) resistor r=1G" % (i, i))  # keeps tri-stated Q defined
    rowbits = max(na - 3, 0)  # A = {top/bot, col[1:0], row}
    nets = ["sae_0_", "saprechn_0_", "wrena_0_", "blprechtn_0_", "blprechbn_0_", "oe_out_0_"]
    for x in sorted(set(o["a"] for o in ops if o["op"] in "WR")):
        nets.append("%s_%d_" % ("wlt" if (x >> (rowbits + 2)) & 1 else "wlb", x & ((1 << rowbits) - 1)))
    nets = list(dict.fromkeys(nets))
    sv = ["clk", "ce_n", "we_n", "oe_n", "vvdd:p"] + ["q_%d_" % i for i in range(nq)] \
        + ["a_0_", "d_0_"] + ["xsram." + n for n in nets]
    L.append("save " + " ".join(sv))
    with open(os.path.join(a.out, "stim.scs"), "w") as f:
        f.write("\n".join(L) + "\n")
    meta = {"cell": a.cell, "na": na, "nd": nd, "nq": nq, "period": T, "tk": tk, "vdd": vdd,
            "slew": tr, "sdel": format(a.sdel, "04b"), "cload_f": a.cload * 1e-15, "tsu_ps": a.tsu,
            "thd_ps": a.thd, "pins": a.pins, "tstop": tstop, "ops": ops,
            "internal": ["xsram." + n for n in nets]}
    with open(os.path.join(a.out, "ops.json"), "w") as f:
        json.dump(meta, f, indent=1)
    print("  gen: %s A=%d D=%d Q=%d sdel=%s, %d cycles x %g ns, tstop=%.4g ns"
          % (a.cell, na, nd, nq, meta["sdel"], N, a.period, tstop * 1e9))


# --------------------------------------------------------------------------
# check
# --------------------------------------------------------------------------


def find_tran(raw):
    best = None
    for root, _, files in os.walk(raw):
        for fn in files:
            if "tran" not in fn:
                continue
            p = os.path.join(root, fn)
            try:
                with open(p, errors="replace") as f:
                    if not f.read(16).startswith("HEADER"):
                        continue
            except OSError:
                continue
            if best is None or os.path.getsize(p) > os.path.getsize(best):
                best = p
    return best


def read_psfascii(path):
    t, data, cur, sec = [], {}, {}, None

    def flush():
        n = len(t) - 1
        for k, v in cur.items():
            col = data.setdefault(k, [])
            col += [math.nan] * (n - len(col))
            col.append(v)

    with open(path, errors="replace") as f:
        for ln in f:
            s = ln.strip()
            if s in ("HEADER", "TYPE", "SWEEP", "TRACE", "VALUE", "END"):
                sec = s
                continue
            if sec != "VALUE" or not s.startswith('"'):
                continue
            q = s.find('"', 1)
            rest = s[q + 1:].split()
            if not rest:
                continue
            try:
                v = float(rest[0])
            except ValueError:
                continue
            name = s[1:q]
            if name == "time":
                if t:
                    flush()
                t.append(v)
                cur = {}
            else:
                cur[name] = v
    if t:
        flush()
    for k in data:
        data[k] += [math.nan] * (len(t) - len(data[k]))
    return t, data


class Wave:
    def __init__(self, t, v):
        self.t, self.v = t, v

    def at(self, x):
        t, v = self.t, self.v
        i = bisect.bisect_left(t, x)
        if i <= 0:
            return v[0]
        if i >= len(t):
            return v[-1]
        if t[i] == t[i - 1]:
            return v[i]
        return v[i - 1] + (v[i] - v[i - 1]) * (x - t[i - 1]) / (t[i] - t[i - 1])

    def cross(self, lvl, t1, t2, edge=0):
        t, v = self.t, self.v
        i = max(bisect.bisect_left(t, t1), 1)
        while i < len(t) and t[i - 1] <= t2:
            y0, y1 = v[i - 1], v[i]
            if y0 != y1 and (y0 - lvl) * (y1 - lvl) <= 0 and (edge == 0 or (edge > 0) == (y1 > y0)):
                tc = t[i - 1] + (lvl - y0) * (t[i] - t[i - 1]) / (y1 - y0)
                if t1 <= tc <= t2:
                    return tc
            i += 1
        return None

    def integral(self, x1, x2):
        t, v = self.t, self.v
        i, j = bisect.bisect_right(t, x1), bisect.bisect_left(t, x2)
        xs = [x1] + t[i:j] + [x2]
        ys = [self.at(x1)] + v[i:j] + [self.at(x2)]
        return sum((xs[k + 1] - xs[k]) * (ys[k + 1] + ys[k]) / 2 for k in range(len(xs) - 1))


def find_name(data, want):
    for k in data:
        if k.lower() == want:
            return k
    for k in data:
        if k.lower().endswith(want):
            return k
    return None


def finish(a, out, res, code):
    out.append("RESULT: %s" % res.get("result", "FAIL"))
    with open(a.summary, "w") as f:
        f.write("\n".join(out) + "\n")
    with open(a.json, "w") as f:
        json.dump(res, f, indent=1)
    print("\n".join(out))
    sys.exit(code)


def cmd_check(a):
    meta = json.load(open(a.ops))
    out, res = [], {"result": "FAIL"}
    P = out.append
    tf = find_tran(a.raw)
    if not tf:
        P("no PSF-ASCII tran result in %s -> Spectre failed, see spectre.log" % a.raw)
        finish(a, out, res, 2)
    t, data = read_psfascii(tf)
    vdd, T, tk, ops, nq = meta["vdd"], meta["period"], meta["tk"], meta["ops"], meta["nq"]
    P("file %s: %d points, %d signals, t_end=%.4g ns (tstop %.4g)" % (
        os.path.basename(tf), len(t), len(data), t[-1] * 1e9 if t else 0, meta["tstop"] * 1e9))
    full = bool(t) and t[-1] >= meta["tstop"] * 0.999
    W = {k: Wave(t, v) for k, v in data.items()}
    qn = [find_name(data, "q_%d_" % i) for i in range(nq)]
    cn, iname = find_name(data, "clk"), find_name(data, "vvdd:p")
    if cn is None or None in qn:
        P("signals missing: %s" % [("q_%d_" % i) for i, n in enumerate(qn) if n is None])
        finish(a, out, res, 2)
    hi, lo = 0.8 * vdd, 0.2 * vdd
    fails = nread = 0
    prev = None
    cqr, cqf = [], []
    P("== Function: Q sampled 5%% of T before the next clk rise ('1' > %.2f V, '0' < %.2f V)" % (hi, lo))
    for o in ops:
        if o["op"] != "R":
            continue
        k = o["k"]
        if tk[k] + T > t[-1]:
            continue
        nread += 1
        ts = tk[k] + 0.95 * T
        got, xbits = 0, []
        for i in range(nq):
            v = W[qn[i]].at(ts)
            if v >= hi:
                got |= 1 << i
            elif v > lo:
                xbits.append(i)
        exp = o["exp"]
        good = got == exp and not xbits
        fails += not good
        tcq = []
        if prev is not None:
            for i in range(nq):
                b0, b1 = (prev >> i) & 1, (exp >> i) & 1
                if b0 != b1:
                    tc = W[qn[i]].cross(vdd / 2, tk[k], tk[k] + T, 1 if b1 else -1)
                    if tc is not None:
                        tcq.append(tc - tk[k])
                        (cqr if b1 else cqf).append(tc - tk[k])
        prev = exp
        hw = (nq + 3) // 4
        P("  cyc %2d R a=0x%x exp=0x%0*x got=0x%0*x %s%s clk->Q(max)=%s" % (
            k, o["a"], hw, exp, hw, got, "OK  " if good else "FAIL",
            " X-bits=%s" % xbits[:8] if xbits else "",
            "%.1fps" % (max(tcq) * 1e12) if tcq else "-"))
    P("== Internal nets (ps after clk 50% rise; first write / first read cycle)")
    fw = next((o["k"] for o in ops if o["op"] == "W"), None)
    fr = next((o["k"] for o in ops if o["op"] == "R"), None)
    for net in meta["internal"]:
        n = find_name(data, net)
        if n is None:
            P("  %-20s not found" % net)
            continue
        s = []
        for lab, k in (("W", fw), ("R", fr)):
            r = W[n].cross(vdd / 2, tk[k], tk[k] + T, 1)
            f_ = W[n].cross(vdd / 2, tk[k], tk[k] + T, -1)
            s.append("%s rise %s fall %s" % (lab, "%.0f" % ((r - tk[k]) * 1e12) if r else "-",
                                             "%.0f" % ((f_ - tk[k]) * 1e12) if f_ else "-"))
        P("  %-20s %s" % (net, " | ".join(s)))
    if iname:
        P("== Energy per cycle: E = -VDD * integral(I(vvdd:p)) from clk rise to next rise")
        Iw, ecyc = W[iname], {}
        for o in ops:
            k = o["k"]
            if tk[k] + T <= t[-1]:
                ecyc.setdefault(o["op"], []).append(-vdd * Iw.integral(tk[k], tk[k] + T))
        for op, lab in (("W", "write"), ("R", "read"), ("I", "idle")):
            v = ecyc.get(op, [])
            if op == "I" and len(v) > 2:
                v = v[1:]  # first idle cycle still flushes DC-op state
            if v:
                P("  %-6s avg %9.2f fJ  (min %.2f, max %.2f, n=%d)" % (
                    lab, sum(v) / len(v) * 1e15, min(v) * 1e15, max(v) * 1e15, len(v)))
                res["E_%s_fJ" % lab] = round(sum(v) / len(v) * 1e15, 3)
        ks = [o["k"] for o in ops if o["op"] == "S"]
        if ks and tk[ks[-1]] + T <= t[-1]:
            k = ks[-1]
            pl = -vdd * Iw.integral(tk[k] + T / 2, tk[k] + T) / (T / 2)
            P("  leakage (clk stopped, ce_n=1): %.4f uW" % (pl * 1e6))
            res["P_leak_uW"] = round(pl * 1e6, 5)
    P("== clk->Q (clk 50%% -> Q 50%%), Cload=%g fF, toggling bits only" % (meta["cload_f"] * 1e15))
    for lab, v in (("rise", cqr), ("fall", cqf)):
        if v:
            P("  Q %s: max %.1f ps, avg %.1f ps (n=%d)" % (lab, max(v) * 1e12, sum(v) / len(v) * 1e12, len(v)))
            res["tcq_%s_max_ps" % lab] = round(max(v) * 1e12, 2)
    if not full:
        P("WARNING: transient stopped before tstop (see spectre.log)")
    res.update(reads=nread, read_fail=fails, complete=full)
    res["result"] = "PASS" if (full and nread and not fails) else "FAIL"
    out.append("reads correct: %d/%d" % (nread - fails, nread))
    if a.csv:
        keys = [cn] + [find_name(data, n) for n in meta["internal"]] + qn[:4] + [iname]
        keys = [k for k in keys if k]
        with open(a.csv, "w") as f:
            f.write("time_ns," + ",".join(keys) + "\n")
            x = 0.0
            while x <= t[-1]:
                f.write("%.3f," % (x * 1e9) + ",".join("%.4g" % W[k].at(x) for k in keys) + "\n")
                x += 10e-12
    finish(a, out, res, 0 if res["result"] == "PASS" else 1)


def main():
    ap = argparse.ArgumentParser()
    sp = ap.add_subparsers(dest="cmd")
    p = sp.add_parser("prep")
    p.add_argument("--netlist", required=True)
    p.add_argument("--models", required=True)
    p.add_argument("--out", required=True)
    p = sp.add_parser("gen")
    p.add_argument("--netlist", required=True)
    p.add_argument("--cell", required=True)
    p.add_argument("--out", required=True)
    p.add_argument("--period", type=float, default=4.0, help="clock period, ns")
    p.add_argument("--vdd", type=float, default=0.7)
    p.add_argument("--temp", type=float, default=25)
    p.add_argument("--slew", type=float, default=20, help="clk/input transition, ps")
    p.add_argument("--cload", type=float, default=2.0, help="load on each Q, fF")
    p.add_argument("--sdel", type=lambda s: int(s, 2), default=0b1111)
    p.add_argument("--tsu", type=float, default=None, help="ps input valid before clk (default T/2)")
    p.add_argument("--thd", type=float, default=None, help="ps input held after clk (default T/2)")
    p.add_argument("--pins", default="all", choices=["all", "addr", "data", "ctrl"])
    p = sp.add_parser("check")
    p.add_argument("--raw", required=True)
    p.add_argument("--ops", required=True)
    p.add_argument("--summary", required=True)
    p.add_argument("--json", required=True)
    p.add_argument("--csv", default=None)
    a = ap.parse_args()
    if not a.cmd:
        ap.error("need prep|gen|check")
    {"prep": cmd_prep, "gen": cmd_gen, "check": cmd_check}[a.cmd](a)


if __name__ == "__main__":
    main()
