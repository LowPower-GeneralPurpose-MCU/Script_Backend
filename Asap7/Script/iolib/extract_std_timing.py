"""Tach so lieu timing std cell can cho .lib uoc luong cua iolib -> std_timing.json.

Nguon (nguoi dung dung CCS, 2026-12-18): repo The-OpenROAD-Project/asap7sc7p5t_28
commit f970bd3c3292b79ae4d022a3ec80533534614066, LIB/CCS/
asap7sc7p5t_{INVBUF,SIMPLE}_RVT_{TT,SS,FF}_ccs_*.lib.7z (giai nen truoc).  Chi doc
phan NLDM co san trong file CCS (cell_rise/cell_fall/rise_transition/
fall_transition, capacitance); bang dong CCS khong dung.

File CCS nang (SIMPLE ~15 MB / corner) va khong co trong repo, nen so lieu can
dung duoc tach mot lan ra std_timing.json (dua vao repo); generator chi doc JSON.

Chay:  python -I Asap7/Script/iolib/extract_std_timing.py <thu_muc_ccs> [<cdl>]
  <thu_muc_ccs>  chua 6 file .lib da giai nen
  <cdl>          CDL LVS cua PDK (mac dinh pdk.std_cdl("R")), de lay nfin
"""
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE / "std_timing.json"
SOURCE_REPO = "The-OpenROAD-Project/asap7sc7p5t_28"
SOURCE_COMMIT = "f970bd3c3292b79ae4d022a3ec80533534614066"
FILES = {
    "INVBUF": "asap7sc7p5t_INVBUF_RVT_{c}_ccs_220122.lib",
    "SIMPLE": "asap7sc7p5t_SIMPLE_RVT_{c}_ccs_211120.lib",
}
CELLS = {  # ten ngan -> (ten cell PDK, file)
    "BUFx4": ("BUFx4_ASAP7_75t_R", "INVBUF"),
    "INVx1": ("INVx1_ASAP7_75t_R", "INVBUF"),
    "NAND2xp5": ("NAND2xp5_ASAP7_75t_R", "SIMPLE"),
    "NOR2xp33": ("NOR2xp33_ASAP7_75t_R", "SIMPLE"),
}
CORNERS = ("TT", "SS", "FF")
TABLES = ("cell_rise", "cell_fall", "rise_transition", "fall_transition")

# ------------------------------------------------------------ Liberty parser --
_TOKEN = re.compile(r'\s+|\\\n|/\*.*?\*/|"(?:[^"\\]|\\.)*"|[A-Za-z_][\w.\[\]]*'
                    r'|[-+]?\d[\w.+-]*|[(){}:;,]|\S', re.S)


def _tokens(text):
    """Token Liberty; xuong dong thanh token "\\n" vi PDK co thuoc tinh thieu
    dau ";" (vd `area : 0.10206` cua BUFx4 trong file CCS)."""
    out = []
    for m in _TOKEN.finditer(text):
        t = m.group(0)
        if t == "\\\n" or t.startswith("/*"):
            continue
        if t.isspace():
            if "\n" in t and out and out[-1] != "\n":
                out.append("\n")
            continue
        out.append(t)
    return out


def _parse(tokens, i=0):
    """(danh sach muc, vi tri sau "}") cua mot group: ("attr", ten, gia tri),
    ("complex", ten, [doi so]), ("group", ten, [doi so], [muc con])."""
    out = []
    n = len(tokens)

    def skip_nl(k):
        while k < n and tokens[k] == "\n":
            k += 1
        return k

    while True:
        i = skip_nl(i)
        if i >= n or tokens[i] == "}":
            return out, i + 1
        name = tokens[i]
        i = skip_nl(i + 1)
        nxt = tokens[i]
        i += 1
        if nxt == ":":
            val = []
            while i < n and tokens[i] not in (";", "\n", "}"):
                val.append(tokens[i])
                i += 1
            if i < n and tokens[i] == ";":
                i += 1
            out.append(("attr", name, " ".join(val).strip('"')))
        elif nxt == "(":
            args, cur = [], []
            while tokens[i] != ")":
                v = tokens[i]
                i += 1
                if v == "\n":
                    continue
                if v == ",":
                    args.append(" ".join(cur))
                    cur = []
                else:
                    cur.append(v)
            i += 1
            if cur:
                args.append(" ".join(cur))
            args = [a.strip('"') for a in args]
            j = skip_nl(i)
            if j < n and tokens[j] == "{":
                body, i = _parse(tokens, j + 1)
                out.append(("group", name, args, body))
            else:   # complex attribute, ";" co the thieu
                if i < n and tokens[i] == ";":
                    i += 1
                out.append(("complex", name, args))
        else:
            raise ValueError(f"Liberty: khong hieu '{name} {nxt}'")


def _numbers(args):
    """("1, 2", "3, 4") -> [[1, 2], [3, 4]]."""
    return [[float(x) for x in a.split(",") if x.strip()] for a in args]


def _block(text, cell):
    i = text.find(f"cell ({cell})")
    if i < 0:
        raise KeyError(f"khong co cell {cell}")
    j = text.index("{", i)
    depth = 0
    for k in range(j, len(text)):
        if text[k] == "{":
            depth += 1
        elif text[k] == "}":
            depth -= 1
            if depth == 0:
                return text[i:k + 1]
    raise ValueError(f"cell {cell}: thieu dau }}")


def parse_cell(text, cell):
    """{"area", "pins": {chan vao: capacitance}, "arcs": {"Y<-A": {bang:
    {"index_1", "index_2", "values"}}}} cua `cell` trong van ban Liberty."""
    items, _ = _parse(_tokens(_block(text, cell)))
    (_, _, _, body), = items
    out = {"area": None, "pins": {}, "arcs": {}}
    for kind, name, *rest in body:
        if kind == "attr" and name == "area":
            out["area"] = float(rest[0])
        if kind != "group" or name != "pin":
            continue
        pin, children = rest[0][0], rest[1]
        attrs = {c[1]: c[2] for c in children if c[0] == "attr"}
        if attrs.get("direction") == "input":
            out["pins"][pin] = float(attrs["capacitance"])
        for c in children:
            if c[0] != "group" or c[1] != "timing":
                continue
            tattrs = {x[1]: x[2] for x in c[3] if x[0] == "attr"}
            key = f"{pin}<-{tattrs['related_pin']}"
            if key in out["arcs"] or "when" in tattrs:
                continue
            arc = {}
            for x in c[3]:
                if x[0] == "group" and x[1] in TABLES:
                    cx = {y[1]: y[2] for y in x[3] if y[0] == "complex"}
                    arc[x[1]] = {"index_1": _numbers(cx["index_1"])[0],
                                 "index_2": _numbers(cx["index_2"])[0],
                                 "values": _numbers(cx["values"])}
            out["arcs"][key] = arc
    return out


def _header(text):
    def grab(key):
        m = re.search(rf"^\s*{key}\s*:\s*([-\d.]+)\s*;", text, re.M)
        return float(m.group(1))
    return {"voltage": grab("nom_voltage"), "temperature": grab("nom_temperature")}


def cdl_devices(cdl_text, cell):
    """[(model, d, g, s, nfin)] cua .SUBCKT `cell`."""
    out, inside = [], False
    for line in cdl_text.splitlines():
        w = line.split()
        if not w:
            continue
        if w[0].upper() == ".SUBCKT":
            inside = w[1] == cell
            continue
        if inside and w[0].upper() == ".ENDS":
            break
        if inside and w[0].upper().startswith("M"):
            nfin = int(re.search(r"nfin=(\d+)", line).group(1))
            out.append([w[5], w[1], w[2], w[3], nfin])
    if not out:
        raise KeyError(f"CDL: khong co {cell}")
    return out


def extract(ccs_dir, cdl_path):
    ccs_dir = Path(ccs_dir)
    data = {"source": {"repo": SOURCE_REPO, "commit": SOURCE_COMMIT,
                       "files": {k: v.format(c="<corner>") for k, v in FILES.items()},
                       "note": "NLDM tables read from the CCS libraries"},
            "corners": {}, "devices": {}}
    for c in CORNERS:
        texts = {k: (ccs_dir / v.format(c=c)).read_text() for k, v in FILES.items()}
        corner = dict(_header(texts["INVBUF"]))
        corner["simple_file_voltage"] = _header(texts["SIMPLE"])["voltage"]
        corner["cells"] = {short: parse_cell(texts[f], full)
                           for short, (full, f) in CELLS.items()}
        data["corners"][c] = corner
    cdl = Path(cdl_path).read_text()
    data["devices"] = {short: cdl_devices(cdl, full) for short, (full, _) in CELLS.items()}
    return data


def main(argv):
    if len(argv) < 2:
        print(__doc__)
        return 2
    if len(argv) > 2:
        cdl = argv[2]
    else:
        sys.path.insert(0, str(HERE.parent))
        from iolib.pdk import std_cdl
        cdl = std_cdl("R")
    data = extract(argv[1], cdl)
    with open(OUT, "w", newline="\n") as f:
        f.write(json.dumps(data, indent=1, sort_keys=True) + "\n")
    print(OUT)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
