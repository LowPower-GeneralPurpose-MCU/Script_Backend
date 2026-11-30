#!/usr/bin/env python3
"""Truy nguoc X tren netlist tu VCD cua cua so NS_XWIN.

    make func NS_XWIN=380:440          # tb ghi run_func/xwin.vcd (+ xwin.shm)
    python3 scripts/xtrace.py func     # -> reports/func_xtrace.rpt

Bat dau o mot net (mac dinh cong pad_out[0] cua top_soc, dung chan tb_netsim
bat X), lay thoi diem no thanh X, roi lap:
  1. tim cell la (std cell / model SRAM) dang lai net do,
  2. trong cac chan vao cua cell, chon chan X MOI NHAT ma khong muon hon thoi
     diem do (chan X luc do; neu khong co thi chan tung X trong LOOKBACK ps truoc
     do - flop chot D = X o canh clock),
  3. sang net cua chan do, thoi diem = luc chan do thanh X.
Dung khi: cell ra X ma moi chan vao sach (= NGUON X: flop/latch khong reset,
model SRAM doc o chua ghi...), net khong co driver (cong vao top), hoac X co tu
truoc cua so (mo rong NS_XWIN som hon).

Chi doc: run_<che do>/netsim.f (model cell, -v model SRAM, netlist), VCD.
Khong can SimVision.  Chay duoc voi VCD cua simulator khac (vd. XSim).
"""
import argparse
import bisect
import os
import re
import sys
import time

TOKEN = re.compile(r"\\\S+|[A-Za-z_][A-Za-z0-9_$]*|\d+'[sS]?[bBoOdDhH][0-9a-fA-FxXzZ_?]+|\d+|[(){}\[\]:;,.#=@*]|\S")
DIRS = ("input", "output", "inout")


def log(msg):
    print("[xtrace] %s" % msg, flush=True)


def norm(name):
    """Ten escaped \\abc[0].x -> abc[0].x (bo dau \\ va khoang trang cuoi)."""
    return name[1:] if name.startswith("\\") else name


def tokenize(path):
    with open(path, errors="replace") as f:
        text = f.read()
    text = re.sub(r"/\*.*?\*/", " ", text, flags=re.S)
    text = re.sub(r"//[^\n]*", " ", text)
    text = re.sub(r"^\s*`[^\n]*", " ", text, flags=re.M)   # `ifdef/`define/`timescale...
    return TOKEN.findall(text)


def skip_parens(toks, i):
    """toks[i] == '(' -> chi so sau ')' tuong ung."""
    depth = 0
    while True:
        if toks[i] == "(":
            depth += 1
        elif toks[i] == ")":
            depth -= 1
            if depth == 0:
                return i + 1
        i += 1


# --------------------------------------------------------------------------
# Netlist + thu vien
# --------------------------------------------------------------------------
class Module:
    __slots__ = ("name", "ports", "widths", "dirs", "insts", "leaf")

    def __init__(self, name, leaf):
        self.name = name
        self.ports = []        # thu tu header
        self.widths = {}       # ten -> (msb, lsb) cho vector
        self.dirs = {}         # ten cong -> input/output/inout
        self.insts = []        # (kieu, ten, {chan: [token ...]})
        self.leaf = leaf

    def bits(self, name):
        if name in self.widths:
            msb, lsb = self.widths[name]
            step = -1 if msb >= lsb else 1
            return ["%s[%d]" % (name, i) for i in range(msb, lsb + step, step)]
        return [name]


def parse_range(toks, i):
    """toks[i] == '[' -> (msb, lsb, chi so sau ']')."""
    msb = int(toks[i + 1])
    if toks[i + 2] == ":":
        return msb, int(toks[i + 3]), i + 5
    return msb, msb, i + 3


def parse_file(path, modules, leaf):
    toks = tokenize(path)
    i, n = 0, len(toks)
    while i < n:
        t = toks[i]
        if t == "primitive":
            while i < n and toks[i] != "endprimitive":
                i += 1
            i += 1
            continue
        if t not in ("module", "macromodule"):
            i += 1
            continue
        m = Module(norm(toks[i + 1]), leaf)
        i += 2
        if toks[i] == "#":                       # #(parameter ...)
            i = skip_parens(toks, i + 1)
        # Header: non-ANSI (ten) hoac ANSI (input [7:0] a, ...)
        if toks[i] == "(":
            i += 1
            cur_dir, cur_w = None, None
            while toks[i] != ")":
                t = toks[i]
                if t in DIRS:
                    cur_dir, cur_w = t, None
                    i += 1
                elif t in ("wire", "reg", "logic", "signed"):
                    i += 1
                elif t == "[":
                    msb, lsb, i = parse_range(toks, i)
                    cur_w = (msb, lsb)
                elif t == ",":
                    i += 1
                else:
                    name = norm(t)
                    m.ports.append(name)
                    if cur_dir:
                        m.dirs[name] = cur_dir
                        if cur_w:
                            m.widths[name] = cur_w
                    i += 1
            i += 1
        if toks[i] == ";":
            i += 1
        # Than module: tung cau lenh toi ';'
        while i < n and toks[i] != "endmodule":
            t = toks[i]
            if t in ("specify", "table", "function", "task", "generate"):
                end = "end" + t
                while i < n and toks[i] != end:
                    i += 1
                i += 1
                continue
            if t in DIRS or t in ("wire", "reg", "tri", "tri1", "tri0", "supply0", "supply1", "logic"):
                kind = t
                i += 1
                w = None
                while toks[i] in ("wire", "reg", "signed", "logic"):
                    i += 1
                if toks[i] == "[":
                    msb, lsb, i = parse_range(toks, i)
                    w = (msb, lsb)
                while toks[i] != ";":
                    if toks[i] in ("=", "["):             # wire a = b; / reg [..] mem [0:N];
                        while toks[i] not in (",", ";"):
                            i += 1
                        continue
                    if toks[i] != ",":
                        name = norm(toks[i])
                        if w:
                            m.widths[name] = w
                        if kind in DIRS:
                            m.dirs[name] = kind
                    i += 1
                i += 1
                continue
            if leaf:
                # Than cell thu vien: chi can khai bao cong o tren.
                while i < n and toks[i] not in (";", "endmodule"):
                    i += 1
                if i < n and toks[i] == ";":
                    i += 1
                continue
            if t == "assign":
                # assign lhs = rhs;  -> cell gia "assign" (A -> Y) tung bit; hang -> khong co A
                j = toks.index("=", i)
                k = toks.index(";", j)
                m.insts.append(("assign", "assign_%d" % len(m.insts), {"Y": toks[i + 1:j], "A": toks[j + 1:k]}))
                i = k + 1
                continue
            # Instance: KIEU [#(...)] TEN ( .chan(expr), ... ) ;
            ctype = norm(t)
            i += 1
            if toks[i] == "#":
                i = skip_parens(toks, i + 1)
            iname = norm(toks[i])
            i += 1
            if toks[i] != "(":
                while toks[i] != ";":
                    i += 1
                i += 1
                continue
            i += 1
            conns = {}
            while toks[i] != ")":
                if toks[i] == ".":
                    pin = norm(toks[i + 1])
                    j = skip_parens(toks, i + 2)
                    conns[pin] = toks[i + 3:j - 1]
                    i = j
                else:
                    i += 1                                # ',' (noi theo vi tri: khong ho tro)
            i += 1
            if toks[i] == ";":
                i += 1
            m.insts.append((ctype, iname, conns))
        i += 1
        if m.name not in modules or not leaf:
            modules[m.name] = m


def expr_bits(mod, toks):
    """Danh sach bit (MSB truoc) cua bieu thuc ket noi; bit hang so -> None."""
    out, i = [], 0
    while i < len(toks):
        t = toks[i]
        if t in ("{", "}", ","):
            i += 1
            continue
        if t[0].isdigit():
            m = re.match(r"(\d+)'", t)
            out.extend([None] * (int(m.group(1)) if m else 1))
            i += 1
            continue
        name = norm(t)
        if i + 1 < len(toks) and toks[i + 1] == "[":
            msb, lsb, i = parse_range(toks, i + 1)
            step = -1 if msb >= lsb else 1
            out.extend("%s[%d]" % (name, b) for b in range(msb, lsb + step, step))
            continue
        out.extend(mod.bits(name))
        i += 1
    return out


class Design:
    """Netlist phang hoa: moi net bit = 1 so nguyen; cong con = bi danh cua net cha."""

    def __init__(self, modules, top):
        self.modules = modules
        self.scope_path = []       # scope id -> duong dan ('' = top)
        self.scope_names = []      # scope id -> {ten bit cuc bo: net id}
        self.net_scope = []        # net id -> scope id noi tao
        self.net_name = []         # net id -> ten bit cuc bo
        self.leaves = []           # (duong dan, kieu, [(chan, huong, [net id])])
        self.driver = {}           # net id -> [chi so leaf]
        self.missing = {}
        self._elab(top, "", {})
        for li, (_, _, pins) in enumerate(self.leaves):
            for _, d, nets in pins:
                if d != "input":
                    for nid in nets:
                        if nid is not None:
                            self.driver.setdefault(nid, []).append(li)

    def _elab(self, mname, path, bind):
        mod = self.modules[mname]
        sid = len(self.scope_path)
        self.scope_path.append(path)
        names = dict(bind)
        self.scope_names.append(names)

        def net(bit):
            nid = names.get(bit)
            if nid is None:
                nid = len(self.net_name)
                self.net_name.append(bit)
                self.net_scope.append(sid)
                names[bit] = nid
            return nid

        for p in mod.ports:                      # cong top / cong khong noi
            for b in mod.bits(p):
                net(b)
        for ctype, iname, conns in mod.insts:
            child = self.modules.get(ctype)
            ipath = path + "." + iname if path else iname
            if ctype == "assign":
                ys, as_ = expr_bits(mod, conns["Y"]), expr_bits(mod, conns["A"])
                k = min(len(ys), len(as_))
                for y, a in zip(ys[len(ys) - k:], as_[len(as_) - k:]):
                    if y:
                        self.leaves.append(("%s(%s)" % (ipath, y), "assign",
                                            [("Y", "output", [net(y)]), ("A", "input", [net(a) if a else None])]))
                continue
            if child is None:
                self.missing[ctype] = self.missing.get(ctype, 0) + 1
                continue
            if child.leaf:
                pins = []
                for pin, expr in conns.items():
                    d = child.dirs.get(pin)
                    if d is None:
                        continue
                    pins.append((pin, d, [net(b) if b else None for b in expr_bits(mod, expr)]))
                self.leaves.append((ipath, ctype, pins))
            else:
                cb = {}
                for pin, expr in conns.items():
                    pbits = child.bits(pin)
                    ebits = expr_bits(mod, expr)
                    k = min(len(pbits), len(ebits))
                    for pb, eb in zip(pbits[len(pbits) - k:], ebits[len(ebits) - k:]):
                        if eb:
                            cb[pb] = net(eb)
                self._elab(ctype, ipath, cb)

    def full(self, nid):
        p = self.scope_path[self.net_scope[nid]]
        return (p + "." if p else "") + self.net_name[nid]


# --------------------------------------------------------------------------
# VCD: chi giu luc moi bit VAO / RA khoi X (0 <-> 1 khong luu)
# --------------------------------------------------------------------------
class XWave:
    def __init__(self):
        self.toggles = {}     # net id -> [t ...] luc trang thai X doi
        self.first = {}       # net id -> (t dau, X luc t dau?)
        self.t0 = None
        self.t_end = 0

    def is_x(self, nid, t):
        if nid not in self.first:
            return None
        t_first, x0 = self.first[nid]
        if t < t_first:
            return None
        k = bisect.bisect_right(self.toggles.get(nid, []), t)
        return x0 if k % 2 == 0 else not x0

    def onset(self, nid, t):
        """Luc net thanh X lan cuoi <= t (dang X tai t), None neu khong X."""
        if not self.is_x(nid, t):
            return None
        tg = self.toggles.get(nid, [])
        k = bisect.bisect_right(tg, t)
        return tg[k - 1] if k else self.first[nid][0]

    def x_in(self, nid, a, b):
        """Onset X moi nhat trong [a, b] (ke ca X keo tu truoc a)."""
        if nid not in self.first:
            return None
        best = self.onset(nid, a)
        tg = self.toggles.get(nid, [])
        k = bisect.bisect_right(tg, a)
        while k < len(tg) and tg[k] <= b:
            if self.is_x(nid, tg[k]):
                best = tg[k]
            k += 1
        return best


def read_vcd(path, design, root_scope):
    """root_scope: scope VCD ung voi top, vd. 'tb_netsim.uut'."""
    unit_ps = {"s": 10 ** 12, "ms": 10 ** 9, "us": 10 ** 6, "ns": 10 ** 3, "ps": 1}
    wave = XWave()
    code_nets = {}         # ma -> [[net id (MSB truoc)] ...]
    scope = []
    root = root_scope.split(".")
    scale = 1
    mapped = unmapped = 0
    scope_ids = {p: s for s, p in enumerate(design.scope_path)}

    f = open(path, errors="replace")
    buf = []
    for line in f:
        buf.extend(line.split())
        done = "$enddefinitions" in buf
        while "$end" in buf:
            k = buf.index("$end")
            cmd, buf = buf[:k], buf[k + 1:]
            if not cmd:
                continue
            if cmd[0] == "$timescale":
                m = re.match(r"(\d+)([munp]?s)", "".join(cmd[1:]))
                scale = int(m.group(1)) * unit_ps[m.group(2)]
            elif cmd[0] == "$scope":
                scope.append(norm(cmd[2]))
            elif cmd[0] == "$upscope":
                scope.pop()
            elif cmd[0] == "$var":
                width, code, name = int(cmd[2]), cmd[3], norm(cmd[4])
                rng = "".join(cmd[5:])
                if scope[:len(root)] != root:
                    continue
                sid = scope_ids.get(".".join(scope[len(root):]))
                if sid is None:
                    continue               # scope ben trong cell la
                names = design.scope_names[sid]
                m = re.match(r"\[(\d+):(\d+)\]$", rng)
                if m:
                    msb, lsb = int(m.group(1)), int(m.group(2))
                    step = -1 if msb >= lsb else 1
                    bits = ["%s[%d]" % (name, b) for b in range(msb, lsb + step, step)]
                elif width == 1:
                    bits = [name + rng]
                else:
                    continue
                nets = [names.get(b) for b in bits]
                if any(x is not None for x in nets):
                    code_nets.setdefault(code, []).append(nets)
                    mapped += 1
                else:
                    unmapped += 1
        if done:
            break
    log("VCD: %d bien khop netlist, %d bien khong khop" % (mapped, unmapped))

    cur = {}                # net id -> dang X?
    t = 0
    first, toggles = wave.first, wave.toggles

    def setv(code, val):
        for nets in code_nets.get(code, ()):
            w = len(nets)
            v = val.lower()
            if len(v) < w:
                v = (v[0] if v[0] in "xz" else "0") * (w - len(v)) + v
            for nid, c in zip(nets, v[-w:]):
                if nid is None:
                    continue
                x = c in "xz"
                old = cur.get(nid)
                if old is None:
                    first.setdefault(nid, (t, x))
                    cur[nid] = x
                elif old != x:
                    cur[nid] = x
                    toggles.setdefault(nid, []).append(t)

    for line in f:
        line = line.strip()
        if not line:
            continue
        c = line[0]
        if line.startswith("$dumpoff"):
            break                    # $dumpoff ghi moi bien = x: khong phai X that
        if c == "#":
            t = int(line[1:]) * scale
            if wave.t0 is None:
                wave.t0 = t
        elif c in "01xXzZ":
            setv(line[1:], c)
        elif c in "bB":
            v, code = line[1:].split()
            setv(code, v)
    wave.t_end = t
    f.close()
    return wave


# --------------------------------------------------------------------------
def trace(design, wave, start, t_at, lookback, max_steps):
    out = []
    nid, t = start, t_at
    seen = set()
    for step in range(max_steps):
        name = design.full(nid)
        drv = design.driver.get(nid, [])
        if not drv:
            out.append("%3d  t=%-9s %s  <- KHONG CO DRIVER (cong vao top / net tha noi)" % (step, t, name))
            return out, "net khong co driver: %s" % name
        li = drv[0]
        ipath, ctype, pins = design.leaves[li]
        opin = next((p for p, d, nets in pins if d != "input" and nid in nets), "?")
        cands = []
        for pin, d, nets in pins:
            if d == "output":
                continue
            for bi, n2 in enumerate(nets):
                if n2 is None:
                    continue
                o = wave.onset(n2, t)
                strict = o is not None
                if o is None:
                    o = wave.x_in(n2, t - lookback, t)
                if o is not None:
                    lbl = pin if len(nets) == 1 else "%s[%d]" % (pin, len(nets) - 1 - bi)
                    cands.append((strict, o, lbl, n2))
        cands.sort(key=lambda c: (c[0], c[1]), reverse=True)    # X dung luc t truoc, roi moi nhat
        x_list = ", ".join("%s@%d%s" % (l, o, "" if s else "~") for s, o, l, _ in cands[:12])
        if len(cands) > 12:
            x_list += ", ... (%d chan)" % len(cands)
        out.append("%3d  t=%-9s %s\n       <- %s.%s  (%s)\n          chan vao X: %s" % (
            step, t, name, ipath, opin, ctype, x_list or "KHONG"))
        if (li, t) in seen:
            return out, "vong lap tai %s" % ipath
        seen.add((li, t))
        if not cands:
            why = "NGUON X: %s (%s) ra X o t=%s ps, moi chan vao sach" % (ipath, ctype, t)
            if t <= wave.t0:
                why += " - nhung X co tu dau cua so: chay lai voi NS_XWIN bat dau som hon"
            return out, why
        strict, o, lbl, n2 = cands[0]
        if o <= wave.t0:
            out.append("     -> %s.%s da X tu dau cua so (t0=%d ps)" % (ipath, lbl, wave.t0))
            return out, ("X co tu truoc cua so tai %s.%s (net %s): chay lai voi NS_XWIN bat dau som hon"
                         % (ipath, lbl, design.full(n2)))
        nid, t = n2, o
    return out, "dung sau %d buoc" % max_steps


def read_netsim_f(path):
    vlibs, srcs = [], []
    with open(path) as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith("//"):
                continue
            if line.startswith("-v "):
                vlibs.append(line[3:].strip())
            elif line[0] not in "-+" and line.endswith((".v", ".sv")):
                srcs.append(line)
    return srcs, vlibs


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("mode", help="che do netsim (func, sdf_max, sdf_min, syn) - doc run_<mode>/")
    ap.add_argument("--run-dir", help="mac dinh run_<mode>")
    ap.add_argument("--vcd", help="mac dinh <run-dir>/xwin.vcd")
    ap.add_argument("--netlist", help="mac dinh dong 'netlist' cua <run-dir>/inputs.txt")
    ap.add_argument("--top", default="top_soc")
    ap.add_argument("--scope", default="tb_netsim.uut", help="scope VCD cua top")
    ap.add_argument("--signal", default="pad_out[0]", help="net bat dau (ten trong top)")
    ap.add_argument("--at", type=int, help="thoi diem (ps); mac dinh = lan dau net thanh X trong cua so")
    ap.add_argument("--lookback", type=int, default=4000, help="ps (mac dinh 1 chu ky clk)")
    ap.add_argument("--max-steps", type=int, default=300)
    ap.add_argument("--out", help="mac dinh reports/<mode>_xtrace.rpt")
    a = ap.parse_args()

    ns_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    run_dir = a.run_dir or os.path.join(ns_root, "run_" + a.mode)
    vcd = a.vcd or os.path.join(run_dir, "xwin.vcd")
    out_path = a.out or os.path.join(ns_root, "reports", a.mode + "_xtrace.rpt")
    srcs, vlibs = read_netsim_f(os.path.join(run_dir, "netsim.f"))
    netlist = a.netlist
    if not netlist:
        with open(os.path.join(run_dir, "inputs.txt")) as f:
            for line in f:
                p = line.rstrip("\n").split("\t")
                if p[0] == "netlist":
                    netlist = p[1]
    if not netlist:
        sys.exit("xtrace: khong biet netlist (--netlist)")
    if not os.path.isfile(vcd):
        sys.exit("xtrace: khong co %s - chay make %s NS_XWIN=<a>:<b> truoc" % (vcd, a.mode))

    t_start = time.time()
    modules = {}
    same = lambda x, y: os.path.normcase(os.path.abspath(x)) == os.path.normcase(os.path.abspath(y))
    leaf_files = [s for s in srcs if not same(s, netlist) and not s.endswith(("tb_netsim.sv", "spi_flash_model.v"))]
    for p in leaf_files + vlibs:
        parse_file(p, modules, leaf=True)
    n_leaf = len(modules)
    parse_file(netlist, modules, leaf=False)
    log("thu vien: %d cell; netlist %s: %d module (%.0fs)" % (
        n_leaf, os.path.basename(netlist), len(modules) - n_leaf, time.time() - t_start))
    design = Design(modules, a.top)
    for ctype, cnt in sorted(design.missing.items()):
        log("CANH BAO: %d instance kieu '%s' khong co dinh nghia - bo qua" % (cnt, ctype))
    log("phang hoa: %d net bit, %d cell la (%.0fs)" % (len(design.net_name), len(design.leaves), time.time() - t_start))
    wave = read_vcd(vcd, design, a.scope)
    log("VCD %s: cua so %s-%s ps, %d net theo doi (%.0fs)" % (
        os.path.basename(vcd), wave.t0, wave.t_end, len(wave.first), time.time() - t_start))

    start = design.scope_names[0].get(a.signal)
    if start is None:
        sys.exit("xtrace: khong co net '%s' trong %s" % (a.signal, a.top))
    t_at = a.at
    if t_at is None:
        if wave.is_x(start, wave.t0):
            t_at = wave.t0
        else:
            t_at = next((x for x in wave.toggles.get(start, []) if wave.is_x(start, x)), None)
        if t_at is None:
            sys.exit("xtrace: %s khong X trong cua so %s-%s ps" % (a.signal, wave.t0, wave.t_end))

    steps, verdict = trace(design, wave, start, t_at, a.lookback, a.max_steps)
    lines = [
        verdict,
        "che do   : %s" % a.mode,
        "netlist  : %s" % netlist,
        "vcd      : %s (cua so %s-%s ps)" % (vcd, wave.t0, wave.t_end),
        "bat dau  : %s thanh X o t=%s ps" % (a.signal, t_at),
        "doc      : moi buoc = net <- cell lai net do; 'chan vao X' = chan@luc thanh X (ps),",
        "           '~' = khong X dung luc do nhung tung X trong %d ps truoc (flop chot o canh truoc)" % a.lookback,
        "",
    ] + steps
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    with open(out_path, "w", newline="\n") as f:
        f.write("\n".join(lines) + "\n")
    print("\n".join(lines))
    log("ghi %s (%.0fs)" % (out_path, time.time() - t_start))


if __name__ == "__main__":
    main()
