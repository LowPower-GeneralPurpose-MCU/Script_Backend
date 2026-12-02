#!/usr/bin/env python3
"""Sinh chuong trinh kiem tra cho tb_riscv_pipeline.sv / tb_pipeline_stage.sv.

    python gen_riscv_pipeline_mem.py      # ghi riscv_pipeline.mem + riscv_pipeline_sig.mem

Khong co toolchain RISC-V tren may: day la assembler hai luot nho (co nhan)
cho RV32IMAFC + Zicsr, cung kieu gen_irq_pmp_mem.py / gen_amo_mem.py.

Tu kiem tra bang CHU KY: moi ket qua can kiem duoc `sw` vao vung chu ky (con
tro gp tang dan), va script tinh san gia tri mong doi (so hoc 32 bit trong
Python).  Trap handler cung ghi mcause / mtval vao cung dong chu ky, nen thu tu
mong doi = thu tu chuong trinh.  tb so sanh tung o voi riscv_pipeline_sig.mem
(dong dau = so o).

Thanh ghi danh rieng:  gp = con tro chu ky, tp = hop thu tb (0xF000_0000),
t5/t6 = handler, s11 = dem ngat, s9 = chi so vector, s10 = co debugger ghi.

Hop thu (tb dieu khien, xem tb):
  +0x00 DONE        ghi -> ket thuc
  +0x04 IRQ         bit0 meip, bit1 msip, bit2 mtip (muc)
  +0x08 CLIC        {valid[31], shv[30], level[15:8], id[4:0]}, tb ha valid khi clic_ack
  +0x0C DEBUG       chay kich ban debugger so N (tb)
  +0x10 WAKE        1: tb bat mtip khi thay core ngu; 2: tb haltreq khi core ngu
  +0x14 IRQ_ON_LOAD tb bat meip dung luc mot load dang stall o MEM
Vung 0xE000_0000: tb tra icache_error / dcache_error.
"""
import os
import struct

REG = {n: i for i, n in enumerate(
    "zero ra sp gp tp t0 t1 t2 s0 s1 a0 a1 a2 a3 a4 a5 a6 a7 "
    "s2 s3 s4 s5 s6 s7 s8 s9 s10 s11 t3 t4 t5 t6".split())}
for _i in range(32):
    REG["x%d" % _i] = _i
    REG["f%d" % _i] = _i

CSR = {"fflags": 0x001, "frm": 0x002, "fcsr": 0x003,
       "mstatus": 0x300, "misa": 0x301, "mie": 0x304, "mtvec": 0x305,
       "mscratch": 0x340, "mepc": 0x341, "mcause": 0x342, "mtval": 0x343,
       "mip": 0x344, "mintthresh": 0x347, "mintstatus": 0xFB1,
       "pmpcfg0": 0x3A0, "pmpcfg1": 0x3A1, "pmpaddr0": 0x3B0, "pmpaddr1": 0x3B1,
       "pmpaddr2": 0x3B2, "pmpaddr3": 0x3B3,
       "mcycle": 0xB00, "minstret": 0xB02, "mcycleh": 0xB80, "minstreth": 0xB82,
       "cycle": 0xC00, "instret": 0xC02,
       "mvendorid": 0xF11, "marchid": 0xF12, "mimpid": 0xF13, "mhartid": 0xF14,
       "dcsr": 0x7B0, "dpc": 0x7B1, "dscratch0": 0x7B2}

BASE = 0x0001_0000
MEMSZ = 0x1_0000            # 64 KiB, base .. base+0xFFFF
DATA = 0x0001_8000
SIG = 0x0001_C000
PMPR = 0x0001_E000          # vung data bi PMP chan ghi
PMPX = 0x0001_F000          # stub code bi PMP chan thuc thi
MBOX = 0xF000_0000
ERR = 0xE000_0000
M32 = 0xFFFF_FFFF


def u32(v):
    return v & M32


def s32(v):
    v &= M32
    return v - (1 << 32) if v & 0x8000_0000 else v


def s12(v):
    lo = u32(v) & 0xFFF
    return lo - 0x1000 if lo & 0x800 else lo


def r(n):
    return n if isinstance(n, int) else REG[n]


# ---------------------------------------------------------------- ma hoa 32 bit
def e_r(f7, rs2, rs1, f3, rd, op):
    return (f7 << 25) | (r(rs2) << 20) | (r(rs1) << 15) | (f3 << 12) | (r(rd) << 7) | op


def e_i(op, f3, rd, rs1, imm):
    assert -2048 <= imm < 4096, imm
    return ((imm & 0xFFF) << 20) | (r(rs1) << 15) | (f3 << 12) | (r(rd) << 7) | op


def e_s(op, f3, rs2, rs1, imm):
    assert -2048 <= imm < 2048, imm
    return (((imm >> 5) & 0x7F) << 25) | (r(rs2) << 20) | (r(rs1) << 15) | \
           (f3 << 12) | ((imm & 0x1F) << 7) | op


def e_b(f3, rs1, rs2, off):
    assert off % 2 == 0 and -4096 <= off < 4096, off
    o = off & 0x1FFF
    return (((o >> 12) & 1) << 31) | (((o >> 5) & 0x3F) << 25) | (r(rs2) << 20) | \
           (r(rs1) << 15) | (f3 << 12) | (((o >> 1) & 0xF) << 8) | \
           (((o >> 11) & 1) << 7) | 0x63


def e_j(rd, off):
    assert off % 2 == 0 and -(1 << 20) <= off < (1 << 20), off
    o = off & 0x1FFFFF
    return (((o >> 20) & 1) << 31) | (((o >> 1) & 0x3FF) << 21) | \
           (((o >> 11) & 1) << 20) | (((o >> 12) & 0xFF) << 12) | (r(rd) << 7) | 0x6F


def e_u(op, rd, imm20):
    return ((imm20 & 0xFFFFF) << 12) | (r(rd) << 7) | op


def e_csr(f3, rd, csr, src):
    c = CSR[csr] if isinstance(csr, str) else csr
    s = src if isinstance(src, int) else r(src)
    return (c << 20) | (s << 15) | (f3 << 12) | (r(rd) << 7) | 0x73


# ---------------------------------------------------------------- ma hoa 16 bit
def cp(n):
    v = r(n)
    assert 8 <= v <= 15, n
    return v - 8


def c_addi4spn(rd, imm):
    assert imm % 4 == 0 and 0 < imm < 1024
    b = ((imm >> 4) & 3) << 11 | ((imm >> 6) & 0xF) << 7 | ((imm >> 2) & 1) << 6 | ((imm >> 3) & 1) << 5
    return b | (cp(rd) << 2)


def c_lw(rd, rs1, off):
    assert off % 4 == 0 and 0 <= off < 128
    return (2 << 13) | ((off >> 3) & 7) << 10 | (cp(rs1) << 7) | ((off >> 2) & 1) << 6 | \
           ((off >> 6) & 1) << 5 | (cp(rd) << 2)


def c_sw(rs2, rs1, off):
    return c_lw(rs2, rs1, off) | (4 << 13)


def c_ci(f3, rd, imm):
    assert -32 <= imm < 32
    return (f3 << 13) | (((imm >> 5) & 1) << 12) | (r(rd) << 7) | ((imm & 0x1F) << 2) | 1


def c_addi(rd, imm):
    return c_ci(0, rd, imm)


def c_li(rd, imm):
    return c_ci(2, rd, imm)


def c_lui(rd, imm6):
    return c_ci(3, rd, imm6)


def c_addi16sp(imm):
    assert imm % 16 == 0 and -512 <= imm < 512 and imm != 0
    i = imm & 0x3FF
    return (3 << 13) | (((i >> 9) & 1) << 12) | (2 << 7) | (((i >> 4) & 1) << 6) | \
           (((i >> 6) & 1) << 5) | (((i >> 7) & 3) << 3) | (((i >> 5) & 1) << 2) | 1


def c_jimm(off):
    assert off % 2 == 0 and -2048 <= off < 2048
    o = off & 0xFFF
    bits = {12: 11, 11: 4, 10: 9, 9: 8, 8: 10, 7: 6, 6: 7, 5: 3, 4: 2, 3: 1, 2: 5}
    v = 0
    for pos, ob in bits.items():
        v |= ((o >> ob) & 1) << pos
    return v


def c_j(off):
    return (5 << 13) | c_jimm(off) | 1


def c_jal(off):
    return (1 << 13) | c_jimm(off) | 1


def c_br(f3, rs1, off):
    assert off % 2 == 0 and -256 <= off < 256
    o = off & 0x1FF
    v = (((o >> 8) & 1) << 12) | (((o >> 3) & 3) << 10) | (((o >> 6) & 3) << 5) | \
        (((o >> 1) & 3) << 3) | (((o >> 5) & 1) << 2)
    return (f3 << 13) | v | (cp(rs1) << 7) | 1


def c_alu2(sel, rd, imm=0, rs2=None):
    if sel in ("srli", "srai", "andi"):
        k = {"srli": 0, "srai": 1, "andi": 2}[sel]
        return (4 << 13) | (((imm >> 5) & 1) << 12) | (k << 10) | (cp(rd) << 7) | ((imm & 0x1F) << 2) | 1
    k = {"sub": 0, "xor": 1, "or": 2, "and": 3}[sel]
    return (4 << 13) | (3 << 10) | (cp(rd) << 7) | (k << 5) | (cp(rs2) << 2) | 1


def c_slli(rd, sh):
    return (r(rd) << 7) | ((sh & 0x1F) << 2) | 2


def c_lwsp(rd, off):
    assert off % 4 == 0 and 0 <= off < 256
    return (2 << 13) | (((off >> 5) & 1) << 12) | (r(rd) << 7) | (((off >> 2) & 7) << 4) | \
           (((off >> 6) & 3) << 2) | 2


def c_swsp(rs2, off):
    assert off % 4 == 0 and 0 <= off < 256
    return (6 << 13) | (((off >> 2) & 0xF) << 9) | (((off >> 6) & 3) << 7) | (r(rs2) << 2) | 2


def c_jr(rs1):
    return (4 << 13) | (r(rs1) << 7) | 2


def c_mv(rd, rs2):
    return (4 << 13) | (r(rd) << 7) | (r(rs2) << 2) | 2


def c_jalr(rs1):
    return (4 << 13) | (1 << 12) | (r(rs1) << 7) | 2


def c_add(rd, rs2):
    return (4 << 13) | (1 << 12) | (r(rd) << 7) | (r(rs2) << 2) | 2


C_EBREAK = 0x9002
C_NOP = 0x0001


# ---------------------------------------------------------------- assembler
class Asm:
    def __init__(self):
        self.items = []          # (addr, size, fn | int)
        self.pc = BASE
        self.labels = {}
        self.exp = []            # chu ky mong doi
        self.data = {}           # du lieu khoi tao: dia chi -> word

    def label(self, n):
        assert n not in self.labels, n
        self.labels[n] = self.pc

    def org(self, a):
        assert a >= self.pc, (hex(a), hex(self.pc))
        self.pc = a

    def align(self, n):
        while self.pc % n:
            self.h(C_NOP)

    def w(self, v):
        self.items.append((self.pc, 4, v))
        self.pc += 4

    def h(self, v):
        self.items.append((self.pc, 2, v))
        self.pc += 2

    def word(self, addr, v):
        self.data[addr] = u32(v)

    def br(self, f3, rs1, rs2, lab):
        a = self.pc
        self.w(lambda L, a=a: e_b(f3, rs1, rs2, L[lab] - a))

    def beq(self, a, b, l): self.br(0, a, b, l)
    def bne(self, a, b, l): self.br(1, a, b, l)
    def blt(self, a, b, l): self.br(4, a, b, l)

    def jal(self, rd, lab):
        a = self.pc
        self.w(lambda L, a=a: e_j(rd, L[lab] - a))

    def j(self, lab): self.jal("zero", lab)
    def call(self, lab): self.jal("ra", lab)

    def cj(self, lab):
        a = self.pc
        self.h(lambda L, a=a: c_j(L[lab] - a))

    def cjal(self, lab):
        a = self.pc
        self.h(lambda L, a=a: c_jal(L[lab] - a))

    def cbeqz(self, rs, lab):
        a = self.pc
        self.h(lambda L, a=a: c_br(6, rs, L[lab] - a))

    def cbnez(self, rs, lab):
        a = self.pc
        self.h(lambda L, a=a: c_br(7, rs, L[lab] - a))

    def la(self, rd, lab):
        def val(L):
            return L[lab] if isinstance(lab, str) else lab
        self.w(lambda L: e_u(0x37, rd, (val(L) + 0x800) >> 12))
        self.w(lambda L: e_i(0x13, 0, rd, rd, s12(val(L))))

    def li(self, rd, v):
        v = s32(v)
        if -2048 <= v < 2048:
            self.w(e_i(0x13, 0, rd, "zero", v))
        else:
            self.w(e_u(0x37, rd, (u32(v) + 0x800) >> 12))
            lo = s12(v)
            if lo:
                self.w(e_i(0x13, 0, rd, rd, lo))

    def op(self, name, rd, a, b):
        f7, f3 = ROPS[name]
        self.w(e_r(f7, b, a, f3, rd, 0x33))

    def opi(self, name, rd, a, imm):
        f3 = IOPS[name]
        if name in ("slli", "srli"):
            imm &= 31
        if name == "srai":
            imm = (imm & 31) | 0x400
        self.w(e_i(0x13, f3, rd, a, imm))

    def addi(self, rd, a, imm): self.opi("addi", rd, a, imm)
    def mv(self, rd, a): self.addi(rd, a, 0)
    def nop(self): self.w(0x13)

    def ld(self, name, rd, rs1, off):
        self.w(e_i(0x03, LOPS[name], rd, rs1, off))

    def st(self, name, rs2, rs1, off):
        self.w(e_s(0x23, SOPS[name], rs2, rs1, off))

    def jalr(self, rd, rs1, off=0):
        self.w(e_i(0x67, 0, rd, rs1, off))

    def csrrw(self, rd, c, rs): self.w(e_csr(1, rd, c, rs))
    def csrrs(self, rd, c, rs): self.w(e_csr(2, rd, c, rs))
    def csrrc(self, rd, c, rs): self.w(e_csr(3, rd, c, rs))
    def csrrwi(self, rd, c, u): self.w(e_csr(5, rd, c, u))
    def csrrsi(self, rd, c, u): self.w(e_csr(6, rd, c, u))
    def csrrci(self, rd, c, u): self.w(e_csr(7, rd, c, u))
    def csrr(self, rd, c): self.csrrs(rd, c, "zero")
    def csrw(self, c, rs): self.csrrw("zero", c, rs)

    def amo(self, f5, rd, rs2, rs1):
        self.w(e_r(f5 << 2, rs2, rs1, 2, rd, 0x2F))

    def fop(self, f7, rd, rs1, rs2, rm=0):
        self.w(e_r(f7, rs2, rs1, rm, rd, 0x53))

    def flw(self, fd, rs1, off): self.w(e_i(0x07, 2, fd, rs1, off))
    def fsw(self, fs, rs1, off): self.w(e_s(0x27, 2, fs, rs1, off))

    def fr4(self, op, rd, a, b, c, rm=0):
        self.w((r(c) << 27) | (r(b) << 20) | (r(a) << 15) | (rm << 12) | (r(rd) << 7) | op)

    def sig(self, reg, exp):
        self.st("sw", reg, "gp", 0)
        self.addi("gp", "gp", 4)
        self.exp.append(u32(exp))

    def expect(self, *vals):
        """Gia tri ma HANDLER se ghi vao chu ky (mcause, mtval)."""
        for v in vals:
            self.exp.append(u32(v))

    def mbox(self, off, val):
        self.li("t0", val)
        self.st("sw", "t0", "tp", off)

    def build(self):
        L = self.labels
        mem = {}
        for a, sz, v in self.items:
            val = v(L) if callable(v) else v
            for k in range(sz):
                assert a + k not in mem, hex(a)
                mem[a + k] = (val >> (8 * k)) & 0xFF
        for a, v in self.data.items():
            for k in range(4):
                assert a + k not in mem, hex(a)
                mem[a + k] = (v >> (8 * k)) & 0xFF
        top = max(mem) + 1
        return [sum(mem.get(wa + k, 0) << (8 * k) for k in range(4))
                for wa in range(BASE, (top + 3) & ~3, 4)]


ROPS = {"add": (0, 0), "sub": (0x20, 0), "sll": (0, 1), "slt": (0, 2), "sltu": (0, 3),
        "xor": (0, 4), "srl": (0, 5), "sra": (0x20, 5), "or": (0, 6), "and": (0, 7),
        "mul": (1, 0), "mulh": (1, 1), "mulhsu": (1, 2), "mulhu": (1, 3),
        "div": (1, 4), "divu": (1, 5), "rem": (1, 6), "remu": (1, 7)}
IOPS = {"addi": 0, "slli": 1, "slti": 2, "sltiu": 3, "xori": 4, "srli": 5, "srai": 5,
        "ori": 6, "andi": 7}
LOPS = {"lb": 0, "lh": 1, "lw": 2, "lbu": 4, "lhu": 5}
SOPS = {"sb": 0, "sh": 1, "sw": 2}


def ref(name, a, b):
    a, b = u32(a), u32(b)
    sa, sb = s32(a), s32(b)
    if name in ("add", "addi"): return a + b
    if name == "sub": return a - b
    if name in ("sll", "slli"): return a << (b & 31)
    if name in ("slt", "slti"): return int(sa < sb)
    if name in ("sltu", "sltiu"): return int(a < b)
    if name in ("xor", "xori"): return a ^ b
    if name in ("srl", "srli"): return a >> (b & 31)
    if name in ("sra", "srai"): return sa >> (b & 31)
    if name in ("or", "ori"): return a | b
    if name in ("and", "andi"): return a & b
    if name == "mul": return sa * sb
    if name == "mulh": return (sa * sb) >> 32
    if name == "mulhsu": return (sa * b) >> 32
    if name == "mulhu": return (a * b) >> 32
    if name == "div":
        if b == 0: return -1
        if sa == -(1 << 31) and sb == -1: return sa
        q = abs(sa) // abs(sb)
        return q if (sa < 0) == (sb < 0) else -q
    if name == "divu": return M32 if b == 0 else a // b
    if name == "rem":
        if b == 0: return sa
        if sa == -(1 << 31) and sb == -1: return 0
        rr = abs(sa) % abs(sb)
        return -rr if sa < 0 else rr
    if name == "remu": return a if b == 0 else a % b
    raise KeyError(name)


def f2u(x):
    return struct.unpack("<I", struct.pack("<f", x))[0]


# =============================================================================
def program():
    A = Asm()
    A.label("reset")
    A.la("gp", SIG)
    A.li("tp", MBOX)
    A.li("sp", BASE + MEMSZ - 16)
    A.li("s11", 0)
    A.li("s9", 0)
    A.li("s10", 0)
    A.la("t0", "trap")
    A.csrw("mtvec", "t0")
    A.j("main")

    A.org(BASE + 0x100)
    A.label("vtab")                       # mtvec vectored / CLIC shv: base + 4*k
    for k in range(32):
        A.jal("zero", "vec%d" % k)
    for k in range(32):
        A.label("vec%d" % k)
        A.li("s9", k + 1)
        A.j("trap")

    A.label("trap")
    A.csrr("t6", "mcause")
    A.st("sw", "t6", "gp", 0)
    A.addi("gp", "gp", 4)
    A.blt("t6", "zero", "trap_irq")
    A.csrr("t6", "mtval")
    A.st("sw", "t6", "gp", 0)
    A.addi("gp", "gp", 4)
    A.csrr("t6", "mcause")
    A.li("t5", 1)
    A.beq("t6", "t5", "trap_fetch")
    A.csrr("t6", "mepc")
    A.ld("lhu", "t5", "t6", 0)
    A.opi("andi", "t5", "t5", 3)
    A.addi("t6", "t6", 2)
    A.addi("t5", "t5", -3)
    A.bne("t5", "zero", "trap_ret")
    A.addi("t6", "t6", 2)
    A.label("trap_ret")
    A.csrw("mepc", "t6")
    A.w(0x30200073)                       # mret
    A.label("trap_fetch")
    A.csrw("mepc", "ra")
    A.w(0x30200073)
    A.label("trap_irq")
    A.st("sw", "zero", "tp", 4)           # ha meip/msip/mtip
    A.addi("s11", "s11", 1)
    A.w(0x30200073)

    A.label("main")
    sec_alu(A)
    sec_hazard(A)
    sec_branch(A)
    sec_loadstore(A)
    sec_muldiv(A)
    sec_csr(A)
    sec_trap(A)
    sec_rvc(A)
    sec_amo(A)
    sec_fp(A)
    sec_irq(A)
    sec_debug(A)
    sec_wfi(A)
    sec_pmp(A)                            # cuoi cung: entry khoa giu toi reset
    A.label("done")
    A.st("sw", "gp", "tp", 0)
    A.label("spin")
    A.j("spin")

    A.org(PMPX)
    A.label("pmpx_stub")
    A.li("a0", 0x55)
    A.jalr("zero", "ra", 0)
    return A


VALS = [0, 1, 2, 0x7FFF_FFFF, 0x8000_0000, M32, 0xFFFF_FFFE, 0x1234_5678,
        0x8765_4321, 31, 32, 0x5555_5555, 0xAAAA_AAAA, 7, 0xFFFF_FFF9]


def sec_alu(A):
    A.label("sec_alu")
    pairs = [(VALS[i], VALS[(i * 7 + 3) % len(VALS)]) for i in range(len(VALS))]
    for name in ("add", "sub", "sll", "slt", "sltu", "xor", "srl", "sra", "or", "and"):
        for a, b in pairs[:6]:
            A.li("a0", a)
            A.li("a1", b)
            A.op(name, "a2", "a0", "a1")
            A.sig("a2", ref(name, a, b))
    for name in ("addi", "slti", "sltiu", "xori", "ori", "andi", "slli", "srli", "srai"):
        for a, imm in ((0x8000_0001, 5), (0x7FFF_FFFF, -1), (3, 2047), (M32, -2048), (0x1234_5678, 31)):
            A.li("a0", a)
            A.opi(name, "a2", "a0", imm)
            b = imm & 31 if name in ("slli", "srli", "srai") else u32(imm)
            A.sig("a2", ref(name, a, b))
    A.w(e_u(0x37, "a3", 0xABCDE))
    A.sig("a3", 0xABCDE000)
    A.label("auipc_pt")
    A.w(e_u(0x17, "a4", 0x00001))
    A.la("a5", "auipc_pt")
    A.op("sub", "a4", "a4", "a5")
    A.sig("a4", 0x1000)
    A.li("a0", 0x1234)
    A.op("add", "zero", "a0", "a0")       # ghi x0 bi bo
    A.op("add", "a1", "zero", "zero")
    A.sig("a1", 0)


def sec_hazard(A):
    A.label("sec_hazard")
    A.li("a0", 5)
    A.addi("a1", "a0", 1)
    A.op("add", "a2", "a1", "a0")
    A.op("add", "a3", "a0", "a2")
    A.op("add", "a4", "a1", "a3")
    A.nop()
    A.op("sub", "a5", "a4", "a3")
    A.sig("a2", 11); A.sig("a3", 16); A.sig("a4", 22); A.sig("a5", 6)
    A.li("a0", 1)
    A.li("a0", 2)
    A.op("add", "a1", "a0", "a0")
    A.sig("a1", 4)
    A.li("a0", 77)
    A.nop(); A.nop()
    A.op("add", "a1", "a0", "zero")
    A.sig("a1", 77)
    A.la("s0", DATA)
    A.li("a0", 0x1111)
    A.st("sw", "a0", "s0", 0)
    A.li("a0", 0x40)
    A.st("sw", "a0", "s0", 4)
    A.ld("lw", "a1", "s0", 0)
    A.addi("a2", "a1", 1)           # load-use rs1
    A.sig("a2", 0x1112)
    A.ld("lw", "a1", "s0", 0)
    A.op("add", "a2", "zero", "a1") # load-use rs2
    A.sig("a2", 0x1111)
    A.ld("lw", "a1", "s0", 0)
    A.st("sw", "a1", "s0", 8)       # load-use du lieu store
    A.ld("lw", "a2", "s0", 8)
    A.sig("a2", 0x1111)
    A.li("a3", 0)
    A.ld("lw", "a1", "s0", 0)
    A.bne("a1", "zero", "hz_b1")    # load-use nhanh
    A.li("a3", 0xBAD)
    A.label("hz_b1")
    A.ld("lw", "zero", "s0", 0)     # rd = x0: khong interlock
    A.addi("a3", "a3", 9)
    A.sig("a3", 9)
    A.la("a1", "hz_jt")
    A.st("sw", "a1", "s0", 12)
    A.ld("lw", "a2", "s0", 12)
    A.jalr("ra", "a2", 0)           # load-use jalr
    A.li("a4", 0xBAD)
    A.label("hz_jt")
    A.ld("lw", "a5", "s0", 4)
    A.csrw("mscratch", "a5")        # load-use SYSTEM (F2)
    A.csrr("a6", "mscratch")
    A.sig("a6", 0x40)
    A.ld("lw", "a5", "s0", 4)
    A.csrrwi("zero", "mscratch", 3) # csrrwi: KHONG doc rs1 -> khong stall
    A.csrr("a6", "mscratch")
    A.sig("a6", 3)
    A.li("a0", 0xCAFE)
    A.st("sw", "a0", "s0", 16)
    A.ld("lw", "a1", "s0", 16)
    A.sig("a1", 0xCAFE)


def sec_branch(A):
    A.label("sec_branch")
    cases = [(0, 0), (1, 2), (2, 1), (M32, 1), (1, M32), (0x8000_0000, 0x7FFF_FFFF)]
    k = 0
    for f3 in (0, 1, 4, 5, 6, 7):
        for a, b in cases:
            sa, sb = s32(a), s32(b)
            taken = {0: a == b, 1: a != b, 4: sa < sb, 5: sa >= sb, 6: a < b, 7: a >= b}[f3]
            A.li("a0", a)
            A.li("a1", b)
            A.li("a2", 0)
            A.br(f3, "a0", "a1", "bt%d" % k)
            A.li("a2", 1)
            A.label("bt%d" % k)
            A.sig("a2", 0 if taken else 1)
            k += 1
    A.li("a0", 0)
    A.li("a1", 20)
    A.label("loop1")
    A.addi("a0", "a0", 1)
    A.bne("a0", "a1", "loop1")
    A.sig("a0", 20)
    A.li("a2", 0)
    A.li("a3", 0)
    A.label("lo")
    A.li("a4", 0)
    A.label("li_")
    A.addi("a4", "a4", 1)
    A.addi("a2", "a2", 1)
    A.li("a5", 3)
    A.blt("a4", "a5", "li_")
    A.addi("a3", "a3", 1)
    A.li("a5", 6)
    A.blt("a3", "a5", "lo")
    A.sig("a2", 18)
    A.li("a0", 0)
    A.li("a1", 0)
    A.label("alt")
    A.opi("andi", "a2", "a0", 1)
    A.beq("a2", "zero", "alt_s")
    A.addi("a1", "a1", 10)
    A.label("alt_s")
    A.addi("a0", "a0", 1)
    A.li("a3", 9)
    A.blt("a0", "a3", "alt")
    A.sig("a1", 40)
    A.call("fn1")
    A.sig("a0", 0x77)
    A.la("a1", "fn2")
    A.jalr("ra", "a1", 0)
    A.sig("a0", 0x88)
    A.li("a0", 0)
    A.la("a1", "fn2")
    A.addi("a1", "a1", 1)           # bit 0 bi xoa
    A.jalr("ra", "a1", 0)
    A.sig("a0", 0x88)
    A.li("a0", 1)
    A.beq("a0", "zero", "nowhere")
    A.j("jj1")
    A.label("nowhere")
    A.li("a0", 0xBAD)
    A.label("jj1")
    A.j("jj2")
    A.label("jj2")
    A.sig("a0", 1)
    A.j("br_end")
    A.label("fn1")
    A.li("a0", 0x77)
    A.jalr("zero", "ra", 0)
    A.label("fn2")
    A.li("a0", 0x88)
    A.jalr("zero", "ra", 0)
    A.label("br_end")


def sec_loadstore(A):
    A.label("sec_ls")
    A.la("s0", DATA + 0x100)
    A.li("a0", 0x8899_AABB)
    A.st("sw", "a0", "s0", 0)
    for nm in ("lb", "lbu"):
        for off in range(4):
            A.ld(nm, "a1", "s0", off)
            byte = (0x8899AABB >> (8 * off)) & 0xFF
            A.sig("a1", (byte - 256 if (nm == "lb" and byte & 0x80) else byte))
    for nm in ("lh", "lhu"):
        for off in (0, 2):
            A.ld(nm, "a1", "s0", off)
            hw = (0x8899AABB >> (8 * off)) & 0xFFFF
            A.sig("a1", (hw - 65536 if (nm == "lh" and hw & 0x8000) else hw))
    A.li("a0", 0)
    A.st("sw", "a0", "s0", 4)
    A.li("a0", 0x1234_56C7)
    A.st("sb", "a0", "s0", 5)
    A.st("sh", "a0", "s0", 6)
    A.ld("lw", "a1", "s0", 4)
    A.sig("a1", 0x56C7_C700)
    A.st("sb", "a0", "s0", 4)
    A.st("sb", "a0", "s0", 7)
    A.ld("lw", "a1", "s0", 4)
    A.sig("a1", 0xC7C7_C7C7)
    A.st("sh", "a0", "s0", 4)
    A.ld("lw", "a1", "s0", 4)
    A.sig("a1", 0xC7C7_56C7)
    A.ld("lw", "a1", "s0", -256)    # offset am
    A.sig("a1", 0x1111)
    A.w(0x0FF0000F)                 # fence
    A.ld("lw", "a1", "s0", 0)
    A.sig("a1", 0x8899_AABB)


def sec_muldiv(A):
    A.label("sec_md")
    vals = [(7, 3), (M32, M32), (0x8000_0000, M32), (0x8000_0000, 1), (0x7FFF_FFFF, 0x7FFF_FFFF),
            (0x1234_5678, 0), (0, 0), (0xFFFF_FFF9, 2), (100, 0xFFFF_FFF9), (0x8765_4321, 0x1234_5678)]
    for nm in ("mul", "mulh", "mulhsu", "mulhu", "div", "divu", "rem", "remu"):
        for a, b in vals:
            A.li("a0", a)
            A.li("a1", b)
            A.op(nm, "a2", "a0", "a1")
            A.sig("a2", ref(nm, a, b))
    A.li("a0", 6)
    A.li("a1", 7)
    A.op("mul", "a2", "a0", "a1")
    A.op("div", "a3", "a2", "a0")
    A.op("add", "a4", "a3", "a2")
    A.sig("a4", 49)
    A.la("s0", DATA)
    A.ld("lw", "a5", "s0", 4)        # 0x40
    A.op("mul", "a6", "a5", "a5")
    A.sig("a6", 0x1000)


def sec_csr(A):
    A.label("sec_csr")
    A.li("a0", 0xF0F0_0000)
    A.csrrw("a1", "mscratch", "a0")
    A.sig("a1", 3)
    A.li("a0", 0x0000_00FF)
    A.csrrs("a1", "mscratch", "a0")
    A.sig("a1", 0xF0F0_0000)
    A.li("a0", 0xF000_000F)
    A.csrrc("a1", "mscratch", "a0")
    A.sig("a1", 0xF0F0_00FF)
    A.csrr("a1", "mscratch")
    A.sig("a1", 0x00F0_00F0)
    A.csrrwi("a1", "mscratch", 0x15)
    A.csrrsi("a1", "mscratch", 0x0A)
    A.sig("a1", 0x15)
    A.csrrci("a1", "mscratch", 0x01)
    A.sig("a1", 0x1F)
    A.csrrs("a1", "mscratch", "zero")
    A.sig("a1", 0x1E)
    A.csrrsi("a1", "mscratch", 0)
    A.sig("a1", 0x1E)
    A.li("a0", 0x1357)
    A.csrw("mscratch", "a0")
    A.csrr("a1", "mscratch")
    A.sig("a1", 0x1357)
    A.csrw("mepc", "a0")
    A.csrr("a2", "mepc")
    A.sig("a2", 0x1357)
    A.li("a0", 0xABC)
    A.csrw("mtval", "a0")
    A.csrr("a2", "mtval")
    A.sig("a2", 0xABC)
    A.li("a0", 0x8000_0011)
    A.csrw("mcause", "a0")
    A.csrr("a2", "mcause")
    A.sig("a2", 0x8000_0011)
    A.li("a0", 0xFFFF_FFFF)
    A.csrw("mie", "a0")
    A.csrr("a2", "mie")
    A.sig("a2", 0x888)
    A.csrw("mie", "zero")
    A.li("a0", 0x47)
    A.csrw("mintthresh", "a0")
    A.csrr("a2", "mintthresh")
    A.sig("a2", 0x47)
    A.csrw("mintthresh", "zero")
    A.csrr("a2", "misa")
    A.sig("a2", (1 << 30) | (1 << 8) | (1 << 12) | (1 << 2) | (1 << 5))
    A.csrr("a2", "mimpid")
    A.sig("a2", 0x0100_0000)
    A.csrr("a2", "mhartid")
    A.sig("a2", 0)
    A.csrr("a2", "mstatus")
    A.sig("a2", 0x0000_3800)
    # dscratch0 chi ton tai trong debug mode -> tu M-mode la illegal (dac ta Debug)
    w = e_csr(2, "a2", "dscratch0", "zero")
    A.w(w); A.expect(2, w)
    # hai lenh CHI DOC cung CSR lien tiep (csrr; csrr) va doc ngay sau ghi
    A.li("a0", 0x2468)
    A.csrw("mscratch", "a0")
    A.csrr("a1", "mscratch")
    A.csrr("a2", "mscratch")
    A.sig("a1", 0x2468)
    A.sig("a2", 0x2468)
    A.csrr("a1", "mcycle")
    A.csrr("a2", "mcycle")
    A.op("sltu", "a3", "a2", "a1")          # lan doc sau >= lan doc truoc
    A.sig("a3", 0)
    A.opi("sltiu", "a3", "a2", 1)           # lan doc sau khac 0
    A.sig("a3", 0)
    A.csrr("a2", "mip")
    A.sig("a2", 0)
    A.csrr("a2", "mintstatus")
    A.sig("a2", 0)
    A.csrw("mcycleh", "zero")
    A.csrw("minstreth", "zero")
    A.csrr("a2", "mcycleh")
    A.sig("a2", 0)
    A.csrw("minstret", "zero")
    A.nop(); A.nop(); A.nop()
    A.csrr("a2", "minstret")
    A.opi("sltiu", "a3", "a2", 3)          # >= 3 lenh da retire
    A.sig("a3", 0)
    A.csrr("a2", "cycle")
    A.csrr("a3", "mcycle")
    A.op("sltu", "a4", "a3", "a2")
    A.sig("a4", 0)
    A.csrr("a2", "instret")
    A.csrr("a2", "minstreth")
    A.sig("a2", 0)
    A.la("a0", "trap")
    A.opi("ori", "a1", "a0", 2)            # mode 10 -> bit1 xoa (WARL)
    A.csrw("mtvec", "a1")
    A.csrr("a2", "mtvec")
    A.op("sub", "a2", "a2", "a0")
    A.sig("a2", 0)
    A.csrw("mtvec", "a0")
    A.li("a0", 0xFF)
    A.csrw("fcsr", "a0")
    A.csrr("a2", "fcsr")
    A.sig("a2", 0xFF)
    A.csrr("a2", "frm")
    A.sig("a2", 7)
    A.csrrwi("a2", "fflags", 0)
    A.sig("a2", 0x1F)
    A.csrrwi("zero", "frm", 0)
    A.csrr("a2", "fcsr")
    A.sig("a2", 0)


def sec_trap(A):
    A.label("sec_trap")
    A.la("s0", DATA + 0x200)
    A.li("a0", 0x11)
    A.st("sw", "a0", "s0", 0)
    A.w(0x00000073); A.expect(11, 0)
    A.w(0x00100073); A.expect(3, 0)
    A.w(0xFFFF_FFFF); A.expect(2, 0xFFFF_FFFF)
    w = e_csr(1, "zero", "mhartid", "a0")
    A.w(w); A.expect(2, w)
    w = e_csr(2, "a1", 0x7C0, "zero")
    A.w(w); A.expect(2, w)
    A.li("a1", 0x99)
    A.sig("a1", 0x99)
    A.ld("lw", "a1", "s0", 1); A.expect(4, DATA + 0x201)
    A.ld("lh", "a1", "s0", 3); A.expect(4, DATA + 0x203)
    A.ld("lhu", "a1", "s0", 1); A.expect(4, DATA + 0x201)
    A.st("sw", "a0", "s0", 2); A.expect(6, DATA + 0x202)
    A.st("sh", "a0", "s0", 1); A.expect(6, DATA + 0x201)
    A.ld("lw", "a1", "s0", 0)
    A.sig("a1", 0x11)
    A.li("s1", ERR)
    A.ld("lw", "a1", "s1", 8); A.expect(5, ERR + 8)
    A.st("sw", "a0", "s1", 12); A.expect(7, ERR + 12)
    A.la("ra", "fe_ret")
    A.jalr("zero", "s1", 0x40); A.expect(1, ERR + 0x40)
    A.label("fe_ret")
    A.li("a0", 0)
    A.st("sw", "a0", "s0", 4)
    A.ld("lw", "a1", "s0", 4)
    A.addi("a1", "a1", 1)
    A.st("sw", "a1", "s0", 4)
    A.w(0x00000073); A.expect(11, 0)
    A.ld("lw", "a1", "s0", 4)
    A.sig("a1", 1)
    A.la("a0", "vtab")
    A.opi("ori", "a0", "a0", 1)
    A.csrw("mtvec", "a0")
    A.li("s9", 0)
    A.w(0x00000073); A.expect(11, 0)
    A.sig("s9", 1)                          # ngoai le -> base -> vec0
    A.la("a0", "trap")
    A.csrw("mtvec", "a0")


def sec_rvc(A):
    A.label("sec_rvc")
    A.mv("s1", "sp")
    A.la("sp", DATA + 0x380)
    A.la("s0", DATA + 0x300)
    A.align(4)
    A.h(c_li("a0", 13))
    A.h(c_addi("a0", -3))                   # 10
    A.li("a1", 0x1234)                      # 32 bit vat bien
    A.h(c_mv("a2", "a0"))
    A.h(c_add("a2", "a1"))                  # 0x123E
    A.sig("a2", 0x123E)
    A.h(c_lui("a3", -1))                    # imm6 = -1 -> 0xFFFFF000
    A.sig("a3", 0xFFFF_F000)
    A.h(c_li("a4", 21))
    A.h(c_mv("a5", "a4"))
    A.h(c_alu2("sub", "a4", rs2="a5"))
    A.sig("a4", 0)
    A.li("a4", 0xF0); A.li("a5", 0x3C)
    A.h(c_alu2("xor", "a4", rs2="a5")); A.sig("a4", 0xCC)
    A.h(c_alu2("or", "a4", rs2="a5")); A.sig("a4", 0xFC)
    A.h(c_alu2("and", "a4", rs2="a5")); A.sig("a4", 0x3C)
    A.li("a4", 0x8000_0010)
    A.h(c_alu2("srli", "a4", imm=4)); A.sig("a4", 0x0800_0001)
    A.li("a4", 0x8000_0010)
    A.h(c_alu2("srai", "a4", imm=4)); A.sig("a4", 0xF800_0001)
    A.h(c_alu2("andi", "a4", imm=-15)); A.sig("a4", 0xF800_0001)
    A.h(c_slli("a4", 3)); A.sig("a4", 0xC000_0008)
    A.li("a0", 0xDEAD)
    A.h(c_sw("a0", "s0", 8))
    A.h(c_lw("a1", "s0", 8))
    A.sig("a1", 0xDEAD)
    A.h(c_swsp("a0", 12))
    A.h(c_lwsp("a2", 12))
    A.sig("a2", 0xDEAD)
    A.h(c_addi4spn("a3", 16))
    A.la("a4", DATA + 0x390)
    A.op("sub", "a3", "a3", "a4")
    A.sig("a3", 0)
    A.h(c_addi16sp(-32))
    A.la("a4", DATA + 0x360)
    A.op("sub", "a3", "sp", "a4")
    A.sig("a3", 0)
    A.h(c_li("a0", 0))
    A.cbeqz("a0", "cb1")
    A.h(c_li("a0", 9))
    A.label("cb1")
    A.cbnez("a0", "cb2")
    A.h(c_li("a0", 5))
    A.label("cb2")
    A.sig("a0", 5)
    A.cj("cj1")
    A.h(c_li("a0", 7))
    A.label("cj1")
    A.cjal("cfn")
    A.sig("a0", 0x33)
    A.li("a0", 0)
    A.la("a5", "cfn")
    A.h(c_jalr("a5"))
    A.sig("a0", 0x33)
    A.h(c_li("a0", 0))
    A.h(c_li("a1", 6))
    A.label("cloop")
    A.h(c_addi("a0", 1))
    A.bne("a0", "a1", "cloop")              # lenh 32 bit vat bien trong vong lap
    A.sig("a0", 6)
    A.align(4)
    A.j("odd32")
    A.h(C_NOP)
    A.label("odd32")
    assert A.pc % 4 == 2
    A.li("a0", 0x5678)
    A.sig("a0", 0x5678)
    A.h(C_EBREAK); A.expect(3, 0)           # mepc + 2
    A.h(C_NOP)
    A.mv("sp", "s1")
    A.j("rvc_end")
    A.label("cfn")
    A.li("a0", 0x33)
    A.h(c_jr("ra"))
    A.label("rvc_end")
    A.align(4)


def sec_amo(A):
    A.label("sec_amo")
    A.la("s0", DATA + 0x400)
    ops = [(0x00, "add"), (0x01, "swap"), (0x04, "xor"), (0x0C, "and"), (0x08, "or"),
           (0x10, "min"), (0x14, "max"), (0x18, "minu"), (0x1C, "maxu")]
    for f5, nm in ops:
        for old, src in ((0x10, 0xFFFF_FFF0), (0x8000_0000, 5)):
            A.li("a0", old)
            A.st("sw", "a0", "s0", 0)
            A.li("a1", src)
            A.amo(f5, "a2", "a1", "s0")
            A.ld("lw", "a3", "s0", 0)
            so, ss = s32(old), s32(src)
            new = {"add": old + src, "swap": src, "xor": old ^ src, "and": old & src,
                   "or": old | src, "min": old if so < ss else src, "max": old if so > ss else src,
                   "minu": min(old, src), "maxu": max(old, src)}[nm]
            A.sig("a2", old)
            A.sig("a3", new)
    A.li("a0", 1)
    A.st("sw", "a0", "s0", 0)
    A.amo(0, "a2", "a0", "s0")              # mem 2, a2 = 1
    A.amo(0, "a3", "a2", "s0")              # mem 3, a3 = 2
    A.op("add", "a4", "a3", "a2")
    A.sig("a4", 3)
    A.li("a0", 0x2468)
    A.st("sw", "a0", "s0", 4)
    A.addi("s1", "s0", 4)
    A.amo(0x02, "a1", "zero", "s1")         # lr.w
    A.addi("a1", "a1", 1)
    A.amo(0x03, "a2", "a1", "s1")           # sc.w -> 0
    A.bne("a2", "zero", "sc_bad")           # sc.w -> bne: interlock G4
    A.label("sc_bad")
    A.ld("lw", "a3", "s1", 0)
    A.sig("a2", 0)
    A.sig("a3", 0x2469)
    A.amo(0x03, "a2", "a1", "s1")           # khong reservation -> 1
    A.sig("a2", 1)
    A.amo(0x02, "a1", "zero", "s1")
    A.st("sw", "a1", "s0", 8)               # store thuong xoa reservation
    A.amo(0x03, "a2", "a1", "s1")
    A.sig("a2", 1)
    A.amo(0x02, "a1", "zero", "s1")
    A.amo(0x03, "a2", "a1", "s0")           # dia chi khac -> that bai
    A.sig("a2", 1)


def sec_fp(A):
    A.label("sec_fp")
    A.la("s0", DATA + 0x500)
    for k, v in enumerate((1.5, 2.25, -4.0, 0.5)):
        A.word(DATA + 0x500 + 4 * k, f2u(v))
    A.flw("f1", "s0", 0)
    A.flw("f2", "s0", 4)
    A.fop(0x00, "f3", "f1", "f2")           # fadd 3.75 (flw -> dung ngay)
    A.fsw("f3", "s0", 16)
    A.ld("lw", "a0", "s0", 16)
    A.sig("a0", f2u(3.75))
    A.fop(0x04, "f4", "f3", "f1")           # fsub 2.25
    A.fop(0x08, "f5", "f4", "f3")           # fmul 8.4375
    A.fop(0x70, "a0", "f5", "f0", 0)        # fmv.x.w
    A.sig("a0", f2u(8.4375))
    A.flw("f6", "s0", 8)                    # -4.0
    A.flw("f7", "s0", 12)                   # 0.5
    A.fr4(0x43, "f8", "f6", "f7", "f1")     # fmadd: -4*0.5+1.5 = -0.5
    A.fop(0x70, "a1", "f8", "f0", 0)
    A.sig("a1", f2u(-0.5))
    A.li("a2", 7)
    A.fop(0x68, "f9", "a2", "f0", 0)        # fcvt.s.w 7.0
    A.fop(0x10, "f10", "f9", "f6", 1)       # fsgnjn: dau = !dau(-4) = + -> 7.0
    A.fop(0x60, "a3", "f10", "f0", 1)       # fcvt.w.s rtz
    A.sig("a3", 7)
    A.fop(0x50, "a4", "f1", "f1", 2)        # feq 1
    A.sig("a4", 1)
    A.li("a5", f2u(2.0))
    A.fop(0x78, "f11", "a5", "f0", 0)       # fmv.w.x
    A.fop(0x0C, "f12", "f11", "f7", 0)      # fdiv 4.0
    A.fop(0x2C, "f13", "f12", "f0", 0)      # fsqrt 2.0
    A.fsw("f13", "s0", 20)
    A.ld("lw", "a0", "s0", 20)
    A.sig("a0", f2u(2.0))
    A.fop(0x00, "f0", "f1", "f1")           # f0 la thanh ghi that
    A.fop(0x00, "f14", "f0", "f0")
    A.fop(0x70, "a0", "f14", "f0", 0)
    A.sig("a0", f2u(6.0))
    A.csrw("fflags", "zero")
    A.li("a0", f2u(3.0))
    A.fop(0x78, "f15", "a0", "f0", 0)
    A.fop(0x0C, "f16", "f11", "f15", 7)     # 2/3, rm dong -> NX
    A.csrr("a1", "fflags")
    A.sig("a1", 1)
    A.csrr("a1", "mstatus")
    A.opi("srli", "a1", "a1", 13)
    A.opi("andi", "a1", "a1", 3)
    A.sig("a1", 3)                          # FS = Dirty
    A.flw("f17", "s0", 0)
    A.fsw("f17", "s0", 24)                  # flw -> fsw du lieu
    A.ld("lw", "a0", "s0", 24)
    A.sig("a0", f2u(1.5))
    A.li("a0", 0x6000)
    A.csrrc("zero", "mstatus", "a0")        # FS = Off -> lenh F illegal
    # LOI MO (vplan riscv_pipeline): decoder doc fs_off to hop o ID, CSR ghi o MEM
    # -> lenh F NGAY SAU csrrc chua thay FS = Off. 3 nop de kiem duong illegal.
    A.nop(); A.nop(); A.nop()
    w = e_r(0x00, 1, 1, 0, 3, 0x53)
    A.w(w); A.expect(2, w)
    A.li("a0", 0x2000)
    A.csrrs("zero", "mstatus", "a0")


def sec_irq(A):
    A.label("sec_irq")
    for bit, cause, mask in ((1, 0x8000_0003, 0x8), (2, 0x8000_0007, 0x80), (0, 0x8000_000B, 0x800)):
        A.li("a0", mask)
        A.csrw("mie", "a0")
        A.li("s11", 0)
        A.csrrsi("zero", "mstatus", 8)
        A.mbox(4, 1 << bit)
        A.label("wirq%d" % bit)
        A.beq("s11", "zero", "wirq%d" % bit)
        A.expect(cause)
        A.csrrci("zero", "mstatus", 8)
    A.csrw("mie", "zero")                   # bi che: khong vao trap
    A.csrrsi("zero", "mstatus", 8)
    A.mbox(4, 7)
    A.nop(); A.nop(); A.nop(); A.nop()
    A.csrr("a1", "mip")
    A.sig("a1", 0x888)
    A.st("sw", "zero", "tp", 4)
    A.csrrci("zero", "mstatus", 8)
    A.la("a0", "vtab")                      # vectored
    A.opi("ori", "a0", "a0", 1)
    A.csrw("mtvec", "a0")
    A.li("a0", 0x80)
    A.csrw("mie", "a0")
    A.li("s11", 0)
    A.li("s9", 0)
    A.csrrsi("zero", "mstatus", 8)
    A.mbox(4, 4)
    A.label("wvec")
    A.beq("s11", "zero", "wvec")
    A.expect(0x8000_0007)
    A.csrrci("zero", "mstatus", 8)
    A.sig("s9", 8)                          # vec7
    A.la("a0", "trap")
    A.csrw("mtvec", "a0")
    A.li("a0", 0x800)                       # ngat khi load dang stall o MEM
    A.csrw("mie", "a0")
    A.li("s11", 0)
    A.la("s0", DATA + 0x600)
    A.csrrsi("zero", "mstatus", 8)
    A.mbox(0x14, 1)
    A.label("ldloop")
    A.ld("lw", "a1", "s0", 0)
    A.st("sw", "a1", "s0", 4)
    A.beq("s11", "zero", "ldloop")
    A.expect(0x8000_000B)
    A.csrrci("zero", "mstatus", 8)
    A.csrw("mie", "zero")
    A.la("a0", "vtab")                      # CLIC: mtvec mode 11
    A.opi("ori", "a0", "a0", 3)
    A.csrw("mtvec", "a0")
    A.csrr("a1", "mie")
    A.sig("a1", 0)
    A.li("s9", 0)
    A.csrrsi("zero", "mstatus", 8)
    A.mbox(8, (1 << 31) | (1 << 30) | (0x80 << 8) | 5)
    A.label("wclic")
    A.beq("s9", "zero", "wclic")
    A.expect(0xB800_0005)
    A.sig("s9", 6)                          # shv -> vec5
    A.csrr("a1", "mintstatus")
    A.sig("a1", 0)
    A.li("a0", 0x90)
    A.csrw("mintthresh", "a0")
    A.li("s9", 0)
    A.mbox(8, (1 << 31) | (0x90 << 8) | 3)  # level <= nguong: khong nhan
    A.nop(); A.nop(); A.nop(); A.nop(); A.nop(); A.nop()
    A.sig("s9", 0)
    A.csrw("mintthresh", "zero")
    A.label("wclic2")
    A.beq("s9", "zero", "wclic2")
    A.expect(0xB800_0003)
    A.sig("s9", 1)                          # khong shv -> base -> vec0
    A.csrrci("zero", "mstatus", 8)
    A.li("a0", 0x0842_0007)
    A.csrw("mcause", "a0")
    A.csrr("a1", "mcause")
    A.sig("a1", 0x3842_0007)
    A.la("a0", "trap")
    A.csrw("mtvec", "a0")
    A.csrr("a1", "mcause")
    A.sig("a1", 0x0000_0007)


def sec_debug(A):
    A.label("sec_debug")
    A.li("a0", 0x1234_5678)
    A.li("s10", 0)
    A.li("a1", f2u(1.5))
    A.fop(0x78, "f20", "a1", "f0", 0)
    A.mbox(0x0C, 1)                         # tb: halt, doc/ghi thanh ghi, step, resume
    A.label("wdbg")
    A.beq("s10", "zero", "wdbg")
    A.sig("s10", 0xCAFE)
    A.fop(0x70, "a1", "f21", "f0", 0)
    A.sig("a1", 0x4040_0000)                # debugger ghi f21 = 3.0
    A.mbox(0x0C, 2)                         # tb: halt + resume khong step
    A.nop(); A.nop()
    A.li("a2", 0x42)
    A.sig("a2", 0x42)


def sec_wfi(A):
    A.label("sec_wfi")
    A.li("a0", 0x80)
    A.csrw("mie", "a0")
    A.li("s11", 0)
    A.mbox(0x10, 1)
    A.w(0x10500073)                         # wfi, MIE = 0 -> thuc day khong trap
    A.nop()
    A.st("sw", "zero", "tp", 4)
    A.sig("s11", 0)
    A.csrw("mie", "zero")
    A.mbox(0x10, 2)
    A.w(0x10500073)                         # wfi -> haltreq danh thuc
    A.nop()
    A.li("a1", 0x99)
    A.sig("a1", 0x99)


def sec_pmp(A):
    A.label("sec_pmp")
    napot = (PMPR >> 2) | ((0x1000 >> 3) - 1)
    A.li("a0", napot)
    A.csrw("pmpaddr0", "a0")
    A.li("a0", PMPX >> 2)
    A.csrw("pmpaddr1", "a0")
    A.li("a0", (PMPX + 0x1000) >> 2)
    A.csrw("pmpaddr2", "a0")
    A.li("a0", 0x008B_0099)                 # cfg0 L|NAPOT|R, cfg1 OFF, cfg2 L|TOR|R|W
    A.csrw("pmpcfg0", "a0")
    A.csrr("a1", "pmpcfg0")
    A.sig("a1", 0x008B_0099)
    A.la("s0", PMPR)
    A.ld("lw", "a1", "s0", 0)
    A.sig("a1", 0)
    A.st("sw", "a1", "s0", 0); A.expect(7, PMPR)
    A.st("sb", "a1", "s0", 5); A.expect(7, PMPR + 5)
    A.la("ra", "pmp_fret")
    A.la("a1", "pmpx_stub")
    A.li("a0", 0)
    A.jalr("zero", "a1", 0); A.expect(1, PMPX)
    A.label("pmp_fret")
    A.sig("a0", 0)
    A.csrw("pmpaddr0", "zero")              # entry khoa: ghi bi bo qua
    A.csrr("a1", "pmpaddr0")
    A.sig("a1", napot)
    A.csrrw("a1", "pmpcfg0", "zero")
    A.sig("a1", 0x008B_0099)
    A.csrr("a1", "pmpcfg0")
    A.sig("a1", 0x008B_0099)


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    A = program()
    words = A.build()
    assert A.labels["done"] < DATA, "code qua dai"
    with open(os.path.join(here, "riscv_pipeline.mem"), "w") as f:
        f.write("// sinh boi gen_riscv_pipeline_mem.py - nap tai 0x%08x\n" % BASE)
        for wv in words:
            f.write("%08x\n" % wv)
    with open(os.path.join(here, "riscv_pipeline_sig.mem"), "w") as f:
        f.write("%08x\n" % len(A.exp))
        for v in A.exp:
            f.write("%08x\n" % v)
    print("code %d word, chu ky %d o, done @ %08x" % (len(words), len(A.exp), A.labels["done"]))


if __name__ == "__main__":
    main()
