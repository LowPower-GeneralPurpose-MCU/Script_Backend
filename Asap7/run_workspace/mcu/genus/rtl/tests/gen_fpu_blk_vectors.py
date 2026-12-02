#!/usr/bin/env python3
"""Sinh tests/fpu_blk_vectors.mem - vector BO SUNG cho tb_floating_point_unit.sv.

fpu_vectors.mem (gen_fpu_vectors.py) chi phu cac phep so hoc + chuyen doi voi
rm 0..4. File nay them:
  * moi lenh con lai: FSGNJ/FSGNJN/FSGNJX, FMV.X.W/FMV.W.X, FCLASS, FEQ/FLT/FLE,
    FMIN/FMAX (NaN, sNaN, +-0, +-inf, subnormal ...)
  * rm = DYN (7) voi moi fcsr.frm, va rm cam (5/6, frm=5/6/7) - RTL coi nhu RNE
  * corner co huong: FMA moi to hop dau + trieu tieu chinh xac, tran tren/duoi,
    subnormal vao/ra, FDIV/FSQRT dac biet, FCVT bao hoa quanh +-2^31 / 2^32
  * ngau nhien moi phep toan x moi rm (ke ca DYN)

Mo hinh tham chieu so hoc (Fraction, chinh xac tuyet doi) LAY NGUYEN tu
gen_fpu_vectors.py: chi exec phan dinh nghia ham (truoc "# Sinh vector") de
KHONG chay lai phan sinh file cua script do (khong ghi de fpu_vectors.mem).

Dinh dang dong:  op rm frm a b c ket_qua fflags   (hex)

    python gen_fpu_blk_vectors.py      # ghi fpu_blk_vectors.mem canh script
"""
import os
import random
import struct

HERE = os.path.dirname(os.path.abspath(__file__))
_src = open(os.path.join(HERE, "gen_fpu_vectors.py"), encoding="utf-8").read()
_cut = _src.index("# Sinh vector")
_cut = _src.rindex("# ====", 0, _cut)
_ns = {"__name__": "gen_fpu_ref"}
exec(compile(_src[:_cut], "gen_fpu_vectors.py(ref)", "exec"), _ns)

FPOP = _ns["FPOP"]
ref_arith = _ns["ref_arith"]
ref_convert = _ns["ref_convert"]
is_snan = _ns["is_snan"]
NX, UF, OF, DZ, NV = 1, 2, 4, 8, 16
QNAN = 0x7FC00000

ARITH = ["add", "sub", "mul", "div", "sqrt", "madd", "msub", "nmsub", "nmadd"]
CONV = ["cvt_w_s", "cvt_wu_s", "cvt_s_w", "cvt_s_wu"]
BITOPS = ["sgnj", "sgnjn", "sgnjx", "mv_x_w", "mv_w_x", "class"]
CMPOPS = ["eq", "lt", "le", "min", "max"]


def is_nan(b):
    return ((b >> 23) & 0xFF) == 0xFF and (b & 0x7FFFFF) != 0


def fval(b):
    return struct.unpack("<f", struct.pack("<I", b))[0]


def ref_class(a):
    s = a >> 31
    e = (a >> 23) & 0xFF
    m = a & 0x7FFFFF
    if e == 0xFF:
        if m:
            return 1 << (9 if (m >> 22) else 8)
        return 1 << (0 if s else 7)
    if e == 0:
        if m == 0:
            return 1 << (3 if s else 4)
        return 1 << (2 if s else 5)
    return 1 << (1 if s else 6)


def ref_other(name, a, b):
    if name == "sgnj":
        return ((b & 0x80000000) | (a & 0x7FFFFFFF), 0)
    if name == "sgnjn":
        return ((~b & 0x80000000) | (a & 0x7FFFFFFF), 0)
    if name == "sgnjx":
        return (((a ^ b) & 0x80000000) | (a & 0x7FFFFFFF), 0)
    if name in ("mv_x_w", "mv_w_x"):
        return (a, 0)
    if name == "class":
        return (ref_class(a), 0)
    anynan = is_nan(a) or is_nan(b)
    sn = is_snan(a) or is_snan(b)
    if name == "eq":
        if anynan:
            return (0, NV if sn else 0)
        return (1 if fval(a) == fval(b) else 0, 0)
    if name in ("lt", "le"):
        if anynan:
            return (0, NV)
        if name == "lt":
            return (1 if fval(a) < fval(b) else 0, 0)
        return (1 if fval(a) <= fval(b) else 0, 0)
    # min / max
    fl = NV if sn else 0
    if is_nan(a) and is_nan(b):
        return (QNAN, fl)
    if is_nan(a):
        return (b, fl)
    if is_nan(b):
        return (a, fl)
    va, vb = fval(a), fval(b)
    if va == 0 and vb == 0:
        neg_a, neg_b = a >> 31, b >> 31
        if name == "min":
            return (a if neg_a else b, fl) if (neg_a or neg_b) else (a, fl)
        return (b if neg_a else a, fl) if (neg_a or neg_b) else (a, fl)
    if name == "min":
        return (a if va < vb else b, fl)
    return (b if va < vb else a, fl)


def eff_rm(rm, frm):
    r = frm if rm == 7 else rm
    # rm cam (5/6/7 sau phan giai): round_inc nhanh default = RNE, va moi so
    # sanh `rm == RDN/RTZ/RUP` trong RTL deu sai -> hanh vi RNE
    return r if r <= 4 else 0


vectors = []


def add(name, rm, a, b=0, c=0, frm=0, note=None):
    a &= 0xFFFFFFFF
    b &= 0xFFFFFFFF
    c &= 0xFFFFFFFF
    op = FPOP[name]
    r = eff_rm(rm, frm)
    if name in CONV:
        res, fl = ref_convert(op, a, r)
    elif name in ARITH:
        res, fl = ref_arith(op, a, b, c, r)
    else:
        res, fl = ref_other(name, a, b)
    vectors.append((op, rm, frm, a, b, c, res & 0xFFFFFFFF, fl, note or name))


random.seed(int(os.environ.get("FPU_BLK_SEED", "20261201")))
NRAND = int(os.environ.get("FPU_BLK_N", "60"))

PZ, NZ = 0x00000000, 0x80000000
PINF, NINF = 0x7F800000, 0xFF800000
QN, QN_NEG, QN_PAY = 0x7FC00000, 0xFFC00000, 0x7FC12345
SN, SN_NEG, SN_PAY = 0x7F800001, 0xFF800001, 0x7FA00000
SUBMIN, SUBMAX, NSUBMIN = 0x00000001, 0x007FFFFF, 0x80000001
NRMMIN, NNRMMIN, MAXF, NMAXF = 0x00800000, 0x80800000, 0x7F7FFFFF, 0xFF7FFFFF
ONE, NONE, TWO, HALF = 0x3F800000, 0xBF800000, 0x40000000, 0x3F000000

SPEC = [PZ, NZ, PINF, NINF, QN, QN_NEG, QN_PAY, SN, SN_NEG, SN_PAY,
        SUBMIN, SUBMAX, NSUBMIN, 0x80400000, NRMMIN, NNRMMIN, MAXF, NMAXF,
        ONE, NONE, TWO, HALF, 0x40490FDB, 0xC0490FDB, 0x00012345, 0x3F7FFFFF,
        0x4B800000, 0x4F000000, 0xCF000000, 0x4F800000, 0x5F800000]

ALL_RM = [(0, 0), (1, 0), (2, 0), (3, 0), (4, 0),
          (7, 0), (7, 1), (7, 2), (7, 3), (7, 4)]
BAD_RM = [(5, 0), (6, 0), (7, 5), (7, 6), (7, 7)]


def rand_f32():
    r = random.random()
    if r < 0.25:
        return random.choice(SPEC)
    if r < 0.40:
        return (random.getrandbits(1) << 31) | random.getrandbits(23)
    if r < 0.60:
        e = random.randint(110, 140)
        return (random.getrandbits(1) << 31) | (e << 23) | random.getrandbits(23)
    if r < 0.70:          # so mu cuc tri -> tran tren / duoi
        e = random.choice([1, 2, 3, 250, 252, 253, 254])
        return (random.getrandbits(1) << 31) | (e << 23) | random.getrandbits(23)
    return random.getrandbits(32)


# ---- 1. thao tac bit / so sanh: tich Descartes cac gia tri dac biet ----------
for name in BITOPS + CMPOPS:
    for a in SPEC:
        for b in SPEC:
            if name in ("mv_x_w", "mv_w_x", "class") and b != PZ:
                continue
            add(name, random.choice([0, 1, 2, 3, 4, 7]), a, b, 0,
                frm=random.randint(0, 4))
# cung gia tri, khac bit; so am thu tu dao; can nhau 1 ulp
for name in CMPOPS:
    for a, b in [(PZ, NZ), (NZ, PZ), (NZ, NZ), (PZ, PZ),
                 (0xBF800000, 0xBF800001), (0xBF800001, 0xBF800000),
                 (0x3F800000, 0x3F800001), (0x3F800001, 0x3F800000),
                 (0xC0000000, 0x40000000), (0x40000000, 0xC0000000),
                 (NSUBMIN, SUBMIN), (SUBMIN, NSUBMIN), (NSUBMIN, NZ),
                 (PINF, MAXF), (NINF, NMAXF), (NINF, PINF), (PINF, PINF),
                 (QN, ONE), (ONE, QN), (SN, ONE), (ONE, SN), (QN, SN), (SN, QN),
                 (QN, QN), (SN, SN)]:
        add(name, 0, a, b)
# FCLASS moi lop + FMV/FSGNJ voi NaN payload
for a in [NINF, NONE, 0x80000010, NZ, PZ, 0x00000010, ONE, PINF, SN, QN,
          SN_PAY, QN_PAY, SN_NEG, QN_NEG, 0xFFFFFFFF, 0x7FFFFFFF]:
    add("class", 0, a)
    add("mv_x_w", 0, a)
    add("mv_w_x", 0, a)
    for b in [PZ, NZ, SN_NEG, QN]:
        for name in ("sgnj", "sgnjn", "sgnjx"):
            add(name, 0, a, b)

# ---- 2. FMA: moi to hop dau x moi rm, trieu tieu chinh xac ------------------
for name in ("madd", "msub", "nmsub", "nmadd", "add", "sub", "mul"):
    for (rm, frm) in ALL_RM:
        for sa in (0, 1):
            for sb in (0, 1):
                for sc in (0, 1):
                    A = 0x40400000 | (sa << 31)        # 3.0
                    B = 0x40000000 | (sb << 31)        # 2.0
                    C = 0x40C00000 | (sc << 31)        # 6.0 -> a*b-c = 0
                    add(name, rm, A, B, C, frm)
                    add(name, rm, A, B, 0x3F800000 | (sc << 31), frm)
                    add(name, rm, PZ | (sa << 31), B, PZ | (sc << 31), frm)  # 0*b+-0
                    add(name, rm, A, PZ | (sb << 31), PZ | (sc << 31), frm)
                    add(name, rm, PINF | (sa << 31), B, PINF | (sc << 31), frm)
                    add(name, rm, A, B, PINF | (sc << 31), frm)
                    add(name, rm, PINF | (sa << 31), PZ | (sb << 31), ONE, frm)
                    add(name, rm, A, PZ, SUBMIN | (sc << 31), frm)  # tich 0 -> c
        # tran tren / duoi / NaN canonical / sNaN o tung vi tri
        for a, b, c in [(MAXF, MAXF, ONE), (MAXF, TWO, NMAXF), (NMAXF, MAXF, MAXF),
                        (MAXF, ONE, MAXF), (NMAXF, ONE, NMAXF),
                        (SUBMIN, SUBMIN, PZ), (SUBMIN, SUBMIN, NZ),
                        (SUBMIN, HALF, PZ), (SUBMIN, 0x3F400000, PZ),
                        (NRMMIN, HALF, SUBMIN), (NRMMIN, 0x3F7FFFFF, PZ),
                        (0x3F800001, 0x3F7FFFFF, NONE), (0x3F800001, 0x3F800001, NONE),
                        (ONE, ONE, NSUBMIN), (0x4B800000, ONE, SUBMIN),
                        (SN, ONE, ONE), (ONE, SN, ONE), (ONE, ONE, SN),
                        (QN, ONE, SN), (QN, SN, QN), (ONE, ONE, QN),
                        (0x1F800000, 0x1F800000, PZ), (0x0FFFFFFF, 0x2FFFFFFF, NSUBMIN)]:
            add(name, rm, a, b, c, frm)

# ---- 3. FDIV / FSQRT -------------------------------------------------------
for (rm, frm) in ALL_RM:
    for a, b in [(ONE, PZ), (NONE, PZ), (ONE, NZ), (PZ, PZ), (PINF, PINF),
                 (PINF, ONE), (NINF, TWO), (ONE, PINF), (PZ, ONE), (NZ, TWO),
                 (SN, ONE), (ONE, SN), (QN, PZ), (ONE, 0x40400000),
                 (MAXF, HALF), (SUBMIN, TWO), (SUBMIN, 0x40400000), (NRMMIN, 0x3F7FFFFF),
                 (SUBMAX, MAXF), (MAXF, SUBMIN), (SUBMIN, SUBMAX), (0x3F7FFFFF, ONE),
                 (ONE, 0x3F7FFFFF), (0xC0490FDB, 0x402DF854)]:
        add("div", rm, a, b, 0, frm)
    for a in [PZ, NZ, PINF, NINF, QN, SN, SN_NEG, NONE, NSUBMIN, SUBMIN, SUBMAX,
              NRMMIN, MAXF, TWO, 0x40400000, 0x3F7FFFFF, 0x40800000, 0x00000004]:
        add("sqrt", rm, a, 0, 0, frm)

# ---- 4. chuyen doi: bao hoa + moi rm ------------------------------------------
CVT_IN = [PZ, NZ, PINF, NINF, QN, SN, SN_NEG, HALF, 0xBF000000, 0x3FC00000,
          0xBFC00000, 0x40200000, 0xC0200000, 0x3F400000, 0xBF400000, 0x3E800000,
          0xBE800000, SUBMIN, NSUBMIN, NONE, ONE,
          0x4EFFFFFF, 0x4F000000, 0x4F000001, 0xCF000000, 0xCF000001, 0xCEFFFFFF,
          0x4F7FFFFF, 0x4F800000, 0x4F800001, 0x5F000000, 0xDF000000, 0x7F7FFFFF,
          0xFF7FFFFF, 0x59800000, 0xD9800000, 0x5A000000, 0xDA000000, 0x5B000000,
          0x0E000000, 0x8E000000, 0x20000000, 0xA0000000, 0x4B7FFFFF, 0x4B000001]
CVT_INT = [0, 1, 0xFFFFFFFF, 0x7FFFFFFF, 0x80000000, 0x80000001, 0x00FFFFFF,
           0x01000001, 0x01000003, 0xFEFFFFFF, 0xFF000001, 0x12345678, 0xEDCBA988,
           0x0000FFFF, 0x7FFFFFC0, 0x7FFFFF80, 0xFFFFFF80, 0x02000003, 0x02000002]
for (rm, frm) in ALL_RM + BAD_RM:
    for a in CVT_IN:
        add("cvt_w_s", rm, a, 0, 0, frm)
        add("cvt_wu_s", rm, a, 0, 0, frm)
    for a in CVT_INT:
        add("cvt_s_w", rm, a, 0, 0, frm)
        add("cvt_s_wu", rm, a, 0, 0, frm)

# ---- 5. rm cam (nhanh default) cho duong so hoc ------------------------------
for (rm, frm) in BAD_RM:
    for name in ARITH:
        for _ in range(12):
            add(name, rm, rand_f32(), rand_f32(), rand_f32(), frm)
        add(name, rm, MAXF, MAXF, ONE, frm)
        add(name, rm, 0x3F800001, 0x3F800001, NONE, frm)

# ---- 6. ngau nhien moi phep toan x moi rm ------------------------------------
for name in ARITH + CONV:
    for (rm, frm) in ALL_RM:
        for _ in range(NRAND):
            a = rand_f32()
            if name in ("cvt_s_w", "cvt_s_wu"):
                a = random.getrandbits(random.choice([8, 16, 24, 25, 31, 32]))
                if random.random() < 0.5:
                    a = -a
            add(name, rm, a, rand_f32(), rand_f32(), frm)
for name in BITOPS + CMPOPS:
    for _ in range(4 * NRAND):
        a = rand_f32()
        b = a if random.random() < 0.15 else rand_f32()
        add(name, random.choice([0, 1, 2, 3, 4, 7]), a, b, rand_f32(),
            random.randint(0, 4))
# FMA gan trieu tieu: c ~ -(a*b)
for name in ("madd", "msub", "nmsub", "nmadd"):
    for (rm, frm) in ALL_RM:
        for _ in range(NRAND // 2):
            a, b = rand_f32(), rand_f32()
            p = fval(a) * fval(b)
            try:
                c = struct.unpack("<I", struct.pack("<f", p))[0] ^ random.choice([0, 0x80000000])
            except OverflowError:
                c = rand_f32()
            c ^= random.getrandbits(2)
            add(name, rm, a, b, c, frm)

path = os.path.join(HERE, "fpu_blk_vectors.mem")
with open(path, "w", encoding="utf-8", newline="\n") as fh:
    fh.write("// tests/fpu_blk_vectors.mem - SINH TU DONG boi gen_fpu_blk_vectors.py.\n")
    fh.write("// op rm frm a b c ket_qua fflags\n")
    for op, rm, frm, a, b, c, res, fl, note in vectors:
        fh.write("%02x %01x %01x %08x %08x %08x %08x %02x // %s\n"
                 % (op, rm, frm, a, b, c, res, fl, note))
print("wrote %s (%d vector)" % (path, len(vectors)))
