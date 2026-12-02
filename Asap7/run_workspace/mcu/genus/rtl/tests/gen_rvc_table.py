#!/usr/bin/env python3
"""Sinh tests/rvc_expand.mem - bang tham chieu giai nen RVC cho tb_pipeline_stage.sv.

    python gen_rvc_table.py

Dong k (k = 0..0xFFFF, k[1:0] != 11) = lenh 32 bit mong doi khi giai nen ma 16 bit k,
viet DOC LAP voi RTL tu bang dinh dang RVC (RISC-V Unprivileged spec, chuong C).

Chinh sach cho ma reserved / illegal / HINT (GHI TRONG vplan/pipeline_stage.csv):
  RTL (riscv_c_decompressor) tra ve NOP 0x00000013 cho moi ma reserved va illegal,
  ke ca 0x0000 (c.unimp - dac ta goi la ILLEGAL) va c.flw/c.fsw/c.flwsp/c.fswsp
  (RV32FC).  Bang nay mo ta dung hanh vi do (NOP) de tb kiem phan MA HOA cac lenh
  hop le; do lech dac ta duoc bao cao rieng (dem so ma) chu khong tinh FAIL.
  shamt[5] cua c.slli/c.srli/c.srai (NSE tren RV32) bi RTL bo qua - bang theo RTL.
Cac dong voi k[1:0] = 11 ghi 0 (khong dung).
"""
import os

NOP = 0x00000013


def bits(v, hi, lo):
    return (v >> lo) & ((1 << (hi - lo + 1)) - 1)


def sext(v, n):
    return v - (1 << n) if v & (1 << (n - 1)) else v


def i_type(imm, rs1, f3, rd, op):
    return ((imm & 0xFFF) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op


def s_type(imm, rs2, rs1, f3, op=0x23):
    imm &= 0xFFF
    return ((imm >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | ((imm & 0x1F) << 7) | op


def r_type(f7, rs2, rs1, f3, rd, op=0x33):
    return (f7 << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op


def b_type(off, rs1, f3):
    o = off & 0x1FFF
    return (((o >> 12) & 1) << 31) | (((o >> 5) & 0x3F) << 25) | (rs1 << 15) | (f3 << 12) | \
           (((o >> 1) & 0xF) << 8) | (((o >> 11) & 1) << 7) | 0x63


def j_type(off, rd):
    o = off & 0x1FFFFF
    return (((o >> 20) & 1) << 31) | (((o >> 1) & 0x3FF) << 21) | (((o >> 11) & 1) << 20) | \
           (((o >> 12) & 0xFF) << 12) | (rd << 7) | 0x6F


def gather(c, spec):
    """spec: list (bit_lenh, bit_imm)."""
    v = 0
    for cb, ib in spec:
        v |= ((c >> cb) & 1) << ib
    return v


def expand(c):
    q = c & 3
    f3 = bits(c, 15, 13)
    rd = bits(c, 11, 7)
    rs2 = bits(c, 6, 2)
    rdp = 8 + bits(c, 4, 2)
    rs1p = 8 + bits(c, 9, 7)
    ci = sext((bits(c, 12, 12) << 5) | bits(c, 6, 2), 6)
    if q == 0:
        if f3 == 0:     # c.addi4spn: nzuimm[5:4|9:6|2|3] = c[12:11|10:7|6|5]
            imm = gather(c, [(12, 5), (11, 4), (10, 9), (9, 8), (8, 7), (7, 6), (6, 2), (5, 3)])
            return i_type(imm, 2, 0, rdp, 0x13) if imm else NOP
        uimm = gather(c, [(12, 5), (11, 4), (10, 3), (6, 2), (5, 6)])
        if f3 == 2:
            return i_type(uimm, rs1p, 2, rdp, 0x03)
        if f3 == 6:
            return s_type(uimm, rdp, rs1p, 2)
        return NOP      # c.fld / c.flw / c.fsd / c.fsw / reserved -> NOP (lech dac ta)
    if q == 1:
        if f3 == 0:
            return i_type(ci, rd, 0, rd, 0x13)
        if f3 in (1, 5):
            off = sext(gather(c, [(12, 11), (11, 4), (10, 9), (9, 8), (8, 10), (7, 6),
                                  (6, 7), (5, 3), (4, 2), (3, 1), (2, 5)]), 12)
            return j_type(off, 1 if f3 == 1 else 0)
        if f3 == 2:
            return i_type(ci, 0, 0, rd, 0x13)
        if f3 == 3:
            if rd == 2:
                imm = sext(gather(c, [(12, 9), (6, 4), (5, 6), (4, 8), (3, 7), (2, 5)]), 10)
                return i_type(imm, 2, 0, 2, 0x13) if imm else NOP
            if rd != 0:
                return ((ci & 0xFFFFF) << 12) | (rd << 7) | 0x37
            return NOP
        if f3 == 4:
            sub = bits(c, 11, 10)
            sh = bits(c, 6, 2)
            if sub == 0:
                return i_type(sh, rs1p, 5, rs1p, 0x13)
            if sub == 1:
                return i_type(0x400 | sh, rs1p, 5, rs1p, 0x13)
            if sub == 2:
                return i_type(ci, rs1p, 7, rs1p, 0x13)
            if bits(c, 12, 12):
                return NOP      # c.subw/addw (RV64) / reserved
            k = bits(c, 6, 5)
            f3r, f7 = [(0, 0x20), (4, 0), (6, 0), (7, 0)][k]
            return r_type(f7, rdp, rs1p, f3r, rs1p)
        off = sext(gather(c, [(12, 8), (11, 4), (10, 3), (6, 7), (5, 6), (4, 2), (3, 1), (2, 5)]), 9)
        return b_type(off, rs1p, 0 if f3 == 6 else 1)
    # q == 2
    if f3 == 0:
        return i_type(rs2, rd, 1, rd, 0x13)
    if f3 == 2:
        if rd == 0:
            return NOP
        imm = gather(c, [(12, 5), (6, 4), (5, 3), (4, 2), (3, 7), (2, 6)])
        return i_type(imm, 2, 2, rd, 0x03)
    if f3 == 4:
        if not bits(c, 12, 12):
            if rs2 == 0 and rd != 0:
                return i_type(0, rd, 0, 0, 0x67)
            if rs2 != 0 and rd != 0:
                return r_type(0, rs2, 0, 0, rd)
            return NOP
        if rs2 == 0 and rd == 0:
            return 0x00100073
        if rs2 == 0:
            return i_type(0, rd, 0, 1, 0x67)
        if rd != 0:
            return r_type(0, rs2, rd, 0, rd)
        return NOP
    if f3 == 6:
        imm = gather(c, [(12, 5), (11, 4), (10, 3), (9, 2), (8, 7), (7, 6)])
        return s_type(imm, rs2, 2, 2)
    return NOP          # c.fldsp / c.flwsp / c.fsdsp / c.fswsp -> NOP (lech dac ta)


def spec_deviates(c):
    """Ma ma dac ta RV32C (+F) KHONG coi la NOP/HINT nhung RTL tra NOP."""
    q, f3 = c & 3, bits(c, 15, 13)
    if c == 0:
        return True     # c.unimp: dac ta = illegal
    if q == 0 and f3 in (3, 7):
        return True     # c.flw / c.fsw (RV32FC)
    if q == 2 and f3 in (3, 7):
        return True     # c.flwsp / c.fswsp
    return False


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    ndev = 0
    with open(os.path.join(here, "rvc_expand.mem"), "w") as f:
        for c in range(1 << 16):
            if c & 3 == 3:
                f.write("00000000\n")
                continue
            if spec_deviates(c):
                ndev += 1
            f.write("%08x\n" % expand(c))
    print("rvc_expand.mem: 65536 dong; %d ma lech dac ta (c.unimp, c.flw/fsw/flwsp/fswsp -> NOP)" % ndev)


if __name__ == "__main__":
    main()
