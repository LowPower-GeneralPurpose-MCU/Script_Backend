"""Sinh chip_top.v va chip_top.io tu io_assign.csv + danh sach port cua top_soc.

    python -I Asap7/run_workspace/chip_v2/gen_chip_top.py [--csv F] [--top-soc F] [--out-dir D]

io_assign.csv la nguon duy nhat (spec 2026-12-17 §6, plan 2026-12-18 part2):
moi dong mot pad (side, order, pad_type, signal, inst, y, a, oe).  Port cua
top_soc doc tu RTL golden cua mcu_v2 (hoac netlist Genus non-ANSI), khong viet
cung.  Chan cua cell IO lay tu cells.PORTS (doc bang ast, khong import vi
cells.py can klayout).  Chi dung thu vien chuan, mot file (python -I).

Moi toa do tinh bang so nguyen nm; chi doi sang um khi ghi file.
"""
import argparse
import ast
import csv
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ASAP7 = HERE.parents[1]
DEFAULT_CSV = HERE / "io_assign.csv"
DEFAULT_TOP_SOC = HERE.parent / "mcu_v2" / "genus" / "rtl" / "top_soc.v"
CELLS_PY = ASAP7 / "Script" / "iolib" / "cells.py"
IOLIB_LEF = ASAP7 / "asap7" / "iolib" / "asap7_iolib.lef"

GRID = 4320                     # nm, 4.32 um
DIE = 294 * GRID                # 1270.08 um
PAD_W = 14 * GRID               # 60.48 um
CORNER = 28 * GRID              # 120.96 um
SPAN = DIE - 2 * CORNER         # 1028.16 um = 17 pad
FILLERS = (("IO_FILL4", 4 * GRID), ("IO_FILL2", 2 * GRID), ("IO_FILL1", GRID))

SIDES = ("S", "E", "N", "W")
SIDE_BLOCK = {"S": "bottom", "E": "right", "N": "top", "W": "left"}
SIDE_ORIENT = {"S": "R0", "E": "R90", "N": "R180", "W": "R270"}
CORNERS = (("SW", "bottomleft", "R0"), ("SE", "bottomright", "R90"),
           ("NE", "topright", "R180"), ("NW", "topleft", "R270"))

SIGNAL_TYPES = ("IO_IN", "IO_OUT", "IO_BIDIR")
POWER_TYPES = ("IO_VDD", "IO_VDDIO", "IO_VSS")
SUPPLY_NETS = ("VDD", "VDDIO", "VSS")
PIN_COL = {"Y": "y", "A": "a", "OE": "oe"}
CHIP_DIR = {"IO_IN": "input", "IO_OUT": "output", "IO_BIDIR": "inout"}

SDRAM_PREFIX = "sdram_"
TIELO_CELL = "TIELOx1_ASAP7_75t_R"
TIELO_PIN = "L"
TIELO_INST = "u_tie_sdram_dq"
TIELO_NET = "sdram_tie_lo"
CORE_CELL = "top_soc"
CORE_INST = "u_core"


# --------------------------------------------------------------------------
# Port cua top_soc
# --------------------------------------------------------------------------
def _strip_comments(text):
    text = re.sub(r"/\*.*?\*/", " ", text, flags=re.S)
    return re.sub(r"//[^\n]*", " ", text)


_DECL = re.compile(
    r"^\s*(input|output|inout)\b\s*(?:(?:wire|reg|logic|signed)\b\s*)*"
    r"(?:\[\s*(\d+)\s*:\s*(\d+)\s*\])?\s*(.*)$", re.S)


def _decl_names(rest):
    return [n.strip() for n in rest.split(",") if n.strip()]


def _matching_paren(text, i):
    depth = 0
    for j in range(i, len(text)):
        if text[j] == "(":
            depth += 1
        elif text[j] == ")":
            depth -= 1
            if depth == 0:
                return j
    raise ValueError("ngoac khong can trong header module")


def _int(s):
    return int(s) if s is not None else None


def parse_ports(text, module="top_soc"):
    """-> [(name, direction, msb, lsb)] theo thu tu khai bao; scalar msb=lsb=None."""
    text = _strip_comments(text)
    m = re.search(r"\bmodule\s+" + re.escape(module) + r"\b", text)
    if not m:
        raise ValueError(f"khong thay module {module}")
    k = m.end()
    while text[k].isspace():
        k += 1
    if text[k] == "#":
        k = _matching_paren(text, text.index("(", k)) + 1
    p = text.index("(", k)
    q = _matching_paren(text, p)
    header = text[p + 1:q]
    end = re.compile(r"\bendmodule\b").search(text, q)
    body = text[q + 1:end.start() if end else len(text)]

    ports = []
    if re.search(r"\b(input|output|inout)\b", header):        # ANSI
        cur = None
        for item in header.split(","):
            item = item.strip()
            if not item:
                continue
            d = _DECL.match(item)
            if d:
                cur = (d.group(1), _int(d.group(2)), _int(d.group(3)))
                names = _decl_names(d.group(4))
            elif cur is None:
                raise ValueError(f"port {item} khong co huong")
            else:
                names = [item]
            ports.extend((n,) + cur for n in names)
        return ports

    # non-ANSI: header chi co ten; huong o cac cau lenh muc module.
    order = [n.strip() for n in header.split(",") if n.strip()]
    body = re.sub(r"\bfunction\b.*?\bendfunction\b", " ", body, flags=re.S)
    body = re.sub(r"\btask\b.*?\bendtask\b", " ", body, flags=re.S)
    info = {}
    for stmt in body.split(";"):
        d = _DECL.match(stmt)
        if d:
            for n in _decl_names(d.group(4)):
                info[n] = (d.group(1), _int(d.group(2)), _int(d.group(3)))
    for n in order:
        if n not in info:
            raise ValueError(f"port {n} khong co huong")
        ports.append((n,) + info[n])
    return ports


def bits_of(port):
    name, _, msb, lsb = port
    if msb is None:
        return [name]
    step = -1 if msb >= lsb else 1
    return [f"{name}[{i}]" for i in range(msb, lsb + step, step)]


def expand(ports):
    """-> [(bit, direction)]."""
    return [(b, p[1]) for p in ports for b in bits_of(p)]


def is_sdram(name):
    return name.split("[")[0].startswith(SDRAM_PREFIX)


# --------------------------------------------------------------------------
# Thu vien IO
# --------------------------------------------------------------------------
def cell_ports(path=CELLS_PY):
    """cells.PORTS doc bang ast (cells.py can klayout nen khong import)."""
    tree = ast.parse(Path(path).read_text(encoding="utf-8"))
    for node in tree.body:
        if (isinstance(node, ast.Assign) and len(node.targets) == 1
                and getattr(node.targets[0], "id", None) == "PORTS"):
            return ast.literal_eval(node.value)
    raise ValueError(f"{path}: khong thay PORTS")


def lef_macros(path=IOLIB_LEF):
    """-> {macro: {"size": (w_nm, h_nm), "pins": [..]}} tu LEF."""
    out, cur = {}, None
    for line in Path(path).read_text(encoding="utf-8").splitlines():
        t = line.split()
        if not t:
            continue
        if t[0] == "MACRO":
            cur = out.setdefault(t[1], {"size": None, "pins": []})
        elif t[0] == "END" and cur is not None and len(t) > 1 and t[1] in out:
            cur = None
        elif cur is not None and t[0] == "SIZE":
            cur["size"] = (round(float(t[1]) * 1000), round(float(t[3]) * 1000))
        elif cur is not None and t[0] == "PIN":
            cur["pins"].append(t[1])
    return out


# --------------------------------------------------------------------------
# Bang gan IO
# --------------------------------------------------------------------------
COLUMNS = ("side", "order", "pad_type", "signal", "inst", "y", "a", "oe")


def read_csv(path):
    with open(path, newline="", encoding="utf-8") as f:
        r = csv.DictReader(f)
        if tuple(r.fieldnames or ()) != COLUMNS:
            raise ValueError(f"{path}: cot phai la {','.join(COLUMNS)}")
        rows = []
        for d in r:
            d = {k: (v or "").strip() for k, v in d.items()}
            d["order"] = int(d["order"])
            rows.append(d)
    return rows


def _bit_index(bit):
    m = re.match(r"^(\w+)\[(\d+)\]$", bit)
    return (m.group(1), int(m.group(2))) if m else (bit, None)


def validate(rows, ports, cports):
    """Kiem bang theo spec; raise ValueError voi danh sach loi."""
    err = []
    dirs = dict(expand(ports))
    want = {b for b in dirs if not is_sdram(b)}

    seen_inst, seen_pos, seen_bit = set(), set(), {}
    for r in rows:
        tag = f"{r['side']}{r['order']} {r['inst']}"
        if r["side"] not in SIDES:
            err.append(f"{tag}: side {r['side']} sai")
        if r["pad_type"] not in SIGNAL_TYPES + POWER_TYPES:
            err.append(f"{tag}: pad_type {r['pad_type']} sai")
            continue
        if r["inst"] in seen_inst:
            err.append(f"inst {r['inst']} trung")
        seen_inst.add(r["inst"])
        pos = (r["side"], r["order"])
        if pos in seen_pos:
            err.append(f"vi tri {pos} trung")
        seen_pos.add(pos)
        pins = set(cports[r["pad_type"]])
        for pin, col in PIN_COL.items():
            bit = r[col]
            if (pin in pins) != bool(bit):
                err.append(f"{tag}: cot {col} {'thieu' if pin in pins else 'thua'}")
                continue
            if not bit:
                continue
            if is_sdram(bit):
                err.append(f"{tag}: {bit} la SDRAM, khong ra pad")
            elif bit not in dirs:
                err.append(f"{tag}: top_soc khong co {bit}")
            else:
                need = "input" if col == "y" else "output"
                if dirs[bit] != need:
                    err.append(f"{tag}: {bit} la {dirs[bit]}, cot {col} can {need}")
            if bit in seen_bit:
                err.append(f"{bit} lap o {seen_bit[bit]} va {r['inst']}")
            seen_bit[bit] = r["inst"]
        if r["pad_type"] in SIGNAL_TYPES:
            if not re.match(r"^[A-Za-z_]\w*$", r["signal"]) or r["signal"] in SUPPLY_NETS:
                err.append(f"{tag}: signal {r['signal']} khong dung lam ten port")
        elif r["signal"] != r["pad_type"][3:]:
            err.append(f"{tag}: pad nguon phai co signal {r['pad_type'][3:]}")
        if r["pad_type"] == "IO_BIDIR" and r["y"] and r["a"] and r["oe"]:
            if len({_bit_index(r[c])[1] for c in ("y", "a", "oe")}) != 1:
                err.append(f"{tag}: Y/A/OE khac chi so bit")
    sigs = [r["signal"] for r in rows if r["pad_type"] in SIGNAL_TYPES]
    if len(sigs) != len(set(sigs)):
        err.append("signal (port chip) trung")
    for b in sorted(want - set(seen_bit)):
        err.append(f"bit {b} cua top_soc chua ra pad")
    for s in SIDES:
        orders = sorted(r["order"] for r in rows if r["side"] == s)
        if orders != list(range(len(orders))):
            err.append(f"canh {s}: order khong lien tuc 0..n-1")
        if len(orders) * PAD_W > SPAN:
            err.append(f"canh {s}: {len(orders)} pad khong vua {SPAN / 1000:.2f} um")
    if err:
        raise ValueError("io_assign.csv sai:\n  " + "\n  ".join(err))


def by_side(rows):
    return {s: sorted((r for r in rows if r["side"] == s), key=lambda r: r["order"])
            for s in SIDES}


# --------------------------------------------------------------------------
# Vi tri pad
# --------------------------------------------------------------------------
def gaps(n):
    """n+1 khe (nm, boi cua GRID) chia deu phan du cua mot canh n pad."""
    free = SPAN - n * PAD_W
    if free < 0:
        raise ValueError(f"{n} pad khong vua mot canh ({SPAN / 1000:.2f} um)")
    units = free // GRID
    return [((i + 1) * units // (n + 1) - i * units // (n + 1)) * GRID
            for i in range(n + 1)]


def pad_offsets(n):
    """offset (nm) tu mep die toi mep duoi/trai cua tung pad, gom corner."""
    g, out, x = gaps(n), [], CORNER
    for i in range(n):
        x += g[i]
        out.append(x)
        x += PAD_W
    return out


def fillers(gap_nm):
    """Filler tham lam 4/2/1 lap kin mot khe."""
    out, left = [], gap_nm
    for cell, w in FILLERS:
        while left >= w:
            out.append(cell)
            left -= w
    if left:
        raise ValueError(f"khe {gap_nm} nm khong lap kin bang filler")
    return out


def um(nm):
    return f"{nm / 1000:.3f}"


# --------------------------------------------------------------------------
# File ra
# --------------------------------------------------------------------------
def io_text(rows):
    sides = by_side(rows)
    L = ["# chip_top.io - sinh boi gen_chip_top.py tu io_assign.csv; khong sua tay.",
         f"# Die {um(DIE)} x {um(DIE)} um, pad {um(PAD_W)} um, corner {um(CORNER)} um.",
         "# Filler: addIoFiller -cell {IO_FILL4 IO_FILL2 IO_FILL1} sau khi dat pad.",
         "(globals", "    version = 3", "    io_order = default", ")", "(iopad"]
    corner = {c[0]: c for c in CORNERS}
    for key, side in (("SW", "S"), ("SE", "E"), ("NE", "N"), ("NW", "W")):
        _, block, orient = corner[key]
        L.extend([f"    ({block}",
                  f'        (inst name="u_corner_{key}" orientation={orient} place_status=fixed)',
                  "    )"])
        rs = sides[side]
        L.append(f"    ({SIDE_BLOCK[side]}")
        for r, off in zip(rs, pad_offsets(len(rs))):
            L.append(f'        (inst name="{r["inst"]}" offset={um(off)} '
                     f'orientation={SIDE_ORIENT[side]} place_status=fixed)')
        L.append("    )")
    L.append(")")
    return "\n".join(L) + "\n"


def verilog_text(rows, ports, cports, src="top_soc.v"):
    validate(rows, ports, cports)
    sig = [r for r in rows if r["pad_type"] in SIGNAL_TYPES]
    chip_ports = [r["signal"] for r in sig] + list(SUPPLY_NETS)
    L = ["// chip_top.v - sinh boi gen_chip_top.py tu io_assign.csv + " + src + ";",
         "// khong sua tay.  Pad ring asap7_iolib + core top_soc (mcu_v2).",
         "// SDRAM khong ra pad: output sdram_* de ho, sdram_dq_i buoc 0 bang TIELO.",
         "// Filler khong co trong netlist (Innovus addIoFiller).",
         "module chip_top ("]
    L.append(",\n".join(f"    {p}" for p in chip_ports))
    L.append(");")
    for r in sig:
        L.append(f"    {CHIP_DIR[r['pad_type']]:<6} {r['signal']};")
    for n in SUPPLY_NETS:
        L.append(f"    inout  {n};")
    L.append("")
    L.append("    // Net phia core: trung ten / do rong voi port cua top_soc.")
    for name, _, msb, lsb in ports:
        if not is_sdram(name):
            rng = f"[{msb}:{lsb}] " if msb is not None else ""
            L.append(f"    wire   {rng}{name};")
    L.append(f"    wire   {TIELO_NET};")
    L.append("")

    def inst(cell, name, conns):
        body = ",\n".join(f"        .{pin}({net})" for pin, net in conns)
        L.append(f"    {cell} {name} (\n{body}\n    );")

    for r in rows:
        conns = []
        for pin in cports[r["pad_type"]]:
            if pin == "PAD":
                conns.append((pin, r["signal"]))
            elif pin in PIN_COL:
                conns.append((pin, r[PIN_COL[pin]]))
            else:
                conns.append((pin, pin))
        inst(r["pad_type"], r["inst"], conns)
    for key, _, _ in CORNERS:
        inst("IO_CORNER", f"u_corner_{key}", [(n, n) for n in cports["IO_CORNER"]])
    L.append("")
    L.append(f"    {TIELO_CELL} {TIELO_INST} (.{TIELO_PIN}({TIELO_NET}));")
    L.append("")
    conns = []
    for p in ports:
        name, direction = p[0], p[1]
        if not is_sdram(name):
            conns.append((name, name))
        elif direction == "input":
            n = len(bits_of(p))
            conns.append((name, "{" + ", ".join([TIELO_NET] * n) + "}"
                          if n > 1 else TIELO_NET))
        else:
            conns.append((name, ""))
    inst(CORE_CELL, CORE_INST, conns)
    L.append("endmodule")
    return "\n".join(L) + "\n"


def generate(csv_path=DEFAULT_CSV, top_soc=DEFAULT_TOP_SOC, out_dir=HERE):
    csv_path, top_soc, out_dir = Path(csv_path), Path(top_soc), Path(out_dir)
    rows = read_csv(csv_path)
    ports = parse_ports(top_soc.read_text(encoding="utf-8"))
    try:
        src = top_soc.resolve().relative_to(ASAP7.parent).as_posix()
    except ValueError:
        src = top_soc.name
    v = verilog_text(rows, ports, cell_ports(), src)
    io = io_text(rows)
    out_dir.mkdir(parents=True, exist_ok=True)
    paths = [out_dir / "chip_top.v", out_dir / "chip_top.io"]
    for p, t in zip(paths, (v, io)):
        with open(p, "w", encoding="utf-8", newline="\n") as f:
            f.write(t)
    return paths


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--csv", default=DEFAULT_CSV)
    ap.add_argument("--top-soc", default=DEFAULT_TOP_SOC)
    ap.add_argument("--out-dir", default=HERE)
    a = ap.parse_args(argv)
    try:
        paths = generate(a.csv, a.top_soc, a.out_dir)
    except ValueError as e:
        print(f"FAIL: {e}", file=sys.stderr)
        return 1
    rows = by_side(read_csv(a.csv))
    for s in SIDES:
        n = len(rows[s])
        nf = sum(len(fillers(g)) for g in gaps(n))
        print(f"canh {s}: {n} pad, {nf} filler")
    for p in paths:
        print(f"wrote {p}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
