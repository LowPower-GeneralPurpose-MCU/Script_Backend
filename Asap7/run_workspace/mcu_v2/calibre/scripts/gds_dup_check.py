#!/usr/bin/env python3
"""Kiem tra trung ten cau truc GDS giua thu vien std cell va macro SRAM.

LVS mcu_v2 2026-12-07: 86 std cell INCORRECT (VSS nhap vao VDD ben trong cell),
cung cell do CORRECT o mcu.  Khac biet: mcu_v2 merge GDS THAT cua OpenFinRAM,
ma ctrl_decode cua macro dung chinh std cell ASAP7.  Neu GDS macro co cau truc
trung ten (NOR2xp33_ASAP7_75t_R ...) thi streamOut -merge chi giu MOT ban.

Script nay (chi doc file):
  1. liet ke cau truc cua tung GDS (std lib, macro, top);
  2. ten nao vua co trong lib vua co trong macro, hai ban co giong nhau khong;
  3. trong top_soc.gds moi std cell la ban cua lib hay cua macro (hay khac ca hai).
So sanh hinh hoc sau khi doi toa do ve cung don vi (dbu/um moi file khac nhau)
va sap xep cac element, nen thu tu ghi hay timestamp khong anh huong.

    python3 -I gds_dup_check.py --top top.gds --lib R.gds L.gds --macro a.gds b.gds
        [--lvs-summary reports/lvs_summary.rpt] [--out reports/gds_dup_check.rpt]
"""
import argparse
import hashlib
import mmap
import struct
import sys

COMMON_DBU = 20000  # dbu/um chung de so (boi cua 4000 va 2000)

# Ban ghi bo qua khi so: thuoc tinh, co element, timestamp cau truc
SKIP = {0x2B02, 0x2C06, 0x2601, 0x2F03}
XY, WIDTH, BGNSTR, STRNAME, ENDSTR, ENDEL, UNITS, SNAME = (
    0x1003, 0x0F03, 0x0502, 0x0606, 0x0700, 0x1100, 0x0305, 0x1206)


def real8(b):
    """GDS excess-64 real8 -> float."""
    if b == b"\0" * 8:
        return 0.0
    sign = -1.0 if b[0] & 0x80 else 1.0
    exp = (b[0] & 0x7F) - 64
    mant = int.from_bytes(b[1:8], "big") / float(1 << 56)
    return sign * mant * (16.0 ** exp)


def parse(path, want=None):
    """Tra ve (dbu_per_um, {ten: (hash, so element, [ten SREF])}).

    want(name) -> bool: chi bam hash cho cau truc can (top_soc rat lon)."""
    out = {}
    with open(path, "rb") as f:
        d = mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ)
    n = len(d)
    i = 0
    scale = 1.0
    dbu = None
    name = None
    keep = False
    elems = []
    cur = []
    refs = set()
    while i + 4 <= n:
        ln, rt = struct.unpack_from(">HH", d, i)
        if ln < 4:
            break
        body = d[i + 4:i + ln]
        i += ln
        if rt == UNITS:
            m_per_dbu = real8(body[8:16])
            dbu = round(1e-6 / m_per_dbu)
            scale = COMMON_DBU / dbu
            continue
        if rt == BGNSTR:
            name, elems, cur, refs = None, [], [], set()
            continue
        if rt == STRNAME:
            name = bytes(body).rstrip(b"\0").decode("latin-1")
            keep = want is None or want(name)
            continue
        if name is None:
            continue
        if rt == ENDSTR:
            h = None
            if keep:
                hh = hashlib.sha1()
                for e in sorted(elems):
                    hh.update(e)
                h = hh.hexdigest()
            out[name] = (h, len(elems), sorted(refs))
            name = None
            continue
        if rt == SNAME:
            refs.add(bytes(body).rstrip(b"\0").decode("latin-1"))
        if not keep:
            if rt == ENDEL:
                elems.append(b"")
            continue
        if rt in SKIP:
            continue
        if rt in (XY, WIDTH):
            vals = struct.unpack(">%di" % (len(body) // 4), body)
            vals = [round(v * scale) for v in vals]
            body = struct.pack(">%di" % len(vals), *vals)
        cur.append(struct.pack(">H", rt) + bytes(body))
        if rt == ENDEL:
            elems.append(b"|".join(cur))
            cur = []
    d.close()
    return dbu, out


def is_std(name):
    return "_ASAP7_75t_" in name


def lvs_bad_cells(path):
    bad = {}
    try:
        for line in open(path, encoding="latin-1"):
            w = line.split()
            if len(w) >= 2 and w[0] == "INCORRECT":
                bad[w[1]] = "INCORRECT"
            elif len(w) >= 3 and w[0] == "NOT" and w[1] == "COMPARED":
                bad[w[2]] = "NOT COMPARED"
    except OSError:
        pass
    return bad


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--top", required=True)
    ap.add_argument("--lib", nargs="+", required=True)
    ap.add_argument("--macro", nargs="+", required=True)
    ap.add_argument("--lvs-summary", default="")
    ap.add_argument("--out", default="")
    a = ap.parse_args()

    lines = []

    def say(s=""):
        print(s)
        lines.append(s)

    lib = {}
    for p in a.lib:
        dbu, s = parse(p)
        say("lib   %s: %s dbu/um, %d cau truc" % (p, dbu, len(s)))
        for k, v in s.items():
            lib.setdefault(k, v)

    macro = {}
    for p in a.macro:
        dbu, s = parse(p)
        std = [k for k in s if is_std(k)]
        say("macro %s: %s dbu/um, %d cau truc, %d ten std cell" %
            (p, dbu, len(s), len(std)))
        for k, v in s.items():
            macro.setdefault(k, v)

    dup = sorted(k for k in macro if k in lib)
    diff = [k for k in dup if macro[k][0] != lib[k][0]]
    say()
    say("== 1. Ten trung giua macro va lib: %d (khac hinh hoc: %d)" %
        (len(dup), len(diff)))
    for k in dup:
        say("  %-32s %-5s (element macro %d / lib %d)" %
            (k, "KHAC" if k in diff else "giong", macro[k][1], lib[k][1]))

    # top: hash std cell + cau truc cua macro; top_soc chi dem (rat lon)
    dbu, top = parse(a.top, lambda nm: is_std(nm) or nm in macro)
    say()
    say("top   %s: %s dbu/um, %d cau truc" % (a.top, dbu, len(top)))
    say("== 2. Std cell trong top_soc.gds la ban nao")
    kinds = ["lib", "macro", "KHAC CA HAI", "khong co trong lib"]
    count = dict.fromkeys(kinds, 0)
    who = {}
    for k in sorted(x for x in top if is_std(x)):
        h = top[k][0]
        if k not in lib:
            w = "khong co trong lib"
        elif h == lib[k][0]:
            w = "lib"
        elif k in macro and h == macro[k][0]:
            w = "macro"
        else:
            w = "KHAC CA HAI"
        who[k] = w
        count[w] += 1
    say("  " + ", ".join("%s %d" % (k, count[k]) for k in kinds))
    for k, w in sorted(who.items()):
        if w != "lib":
            say("  %-32s %s%s" % (k, w, "  (trung ten macro)" if k in macro else ""))

    bad = lvs_bad_cells(a.lvs_summary) if a.lvs_summary else {}
    if bad:
        say()
        say("== 3. Doi chieu voi LVS (%s: %d cell khong CORRECT duoc liet ke)" %
            (a.lvs_summary, len(bad)))
        tab = {}
        for k, st in bad.items():
            key = (st, who.get(k, "khong thay trong top"),
                   "trung-macro" if k in macro else "-")
            tab[key] = tab.get(key, 0) + 1
        for key in sorted(tab):
            say("  %-13s ban=%-20s %-12s %d cell" % (key + (tab[key],)))

    say()
    if diff or count["macro"] or count["KHAC CA HAI"]:
        say("KET LUAN: co std cell trong top_soc.gds KHONG phai ban cua lib "
            "(hoac macro mang ban khac) -> doi ten cell trong GDS macro "
            "truoc khi merge.")
    elif dup:
        say("KET LUAN: co trung ten nhung hinh hoc giong lib -> trung ten "
            "KHONG phai nguyen nhan LVS.")
    else:
        say("KET LUAN: khong trung ten -> tim nguyen nhan khac.")
    if a.out:
        with open(a.out, "w") as f:
            f.write("\n".join(lines) + "\n")
        print("da ghi %s" % a.out)


if __name__ == "__main__":
    sys.exit(main())
