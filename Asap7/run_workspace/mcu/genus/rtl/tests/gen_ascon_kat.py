#!/usr/bin/env python3
"""Mo hinh tham chieu ASCON-128 v1.2 (AEAD) va ASCON-Hash, sinh vector KAT cho
tb_ascon_core.sv / tb_apb_ascon.sv.

    python gen_ascon_kat.py            # tu kiem voi KAT NIST roi in vector SV

Tu kiem truoc khi sinh (khop KAT chinh thuc NIST LWC):
  Ascon128 Count=1 (K=000102..0F, N=000102..0F, AD="", PT="")
      CT = E355159F292911F794CB1432A0103A8A
  Ascon-Hash Msg=""  = 7346BC14F036E87AE03D0997913088F5F68411434B3CF8B54FA796A80D251F91
  va 2 vector cua tb_ascon_apb.sv (SoC test).

Moi vector in ra la chuoi lenh khoi 64-bit da padding (phan mem lam padding)
dung giao dien ascon_core: cmd 0=AD 1=AD_LAST 2=PT 3=PT_LAST 4=HASH
5=HASH_LAST 6=EMPTY_AD.
"""
import random

M = (1 << 64) - 1
IV_AEAD = 0x80400C0600000000
IV_HASH = 0x00400C0000000100


def rotr(x, n):
    return ((x >> n) | (x << (64 - n))) & M


def perm(s, rounds):
    for r in range(12 - rounds, 12):
        s[2] ^= ((0xF - r) << 4) | r
        s[0] ^= s[4]; s[4] ^= s[3]; s[2] ^= s[1]
        t = [(~s[i] & M) & s[(i + 1) % 5] for i in range(5)]
        for i in range(5):
            s[i] ^= t[(i + 1) % 5]
        s[1] ^= s[0]; s[0] ^= s[4]; s[3] ^= s[2]; s[2] = ~s[2] & M
        s[0] ^= rotr(s[0], 19) ^ rotr(s[0], 28)
        s[1] ^= rotr(s[1], 61) ^ rotr(s[1], 39)
        s[2] ^= rotr(s[2], 1) ^ rotr(s[2], 6)
        s[3] ^= rotr(s[3], 10) ^ rotr(s[3], 17)
        s[4] ^= rotr(s[4], 7) ^ rotr(s[4], 41)


def blocks(msg):
    """padding 10* thanh cac khoi 64-bit (big endian)"""
    m = msg + b"\x80" + b"\x00" * ((7 - len(msg)) % 8)
    return [int.from_bytes(m[i:i + 8], "big") for i in range(0, len(m), 8)]


def aead(key, nonce, ad, pt):
    k0, k1 = int.from_bytes(key[:8], "big"), int.from_bytes(key[8:], "big")
    n0, n1 = int.from_bytes(nonce[:8], "big"), int.from_bytes(nonce[8:], "big")
    s = [IV_AEAD, k0, k1, n0, n1]
    perm(s, 12)
    s[3] ^= k0; s[4] ^= k1
    cmds = []
    if ad:
        ab = blocks(ad)
        for i, a in enumerate(ab):
            s[0] ^= a
            perm(s, 6)
            cmds.append((1 if i == len(ab) - 1 else 0, a, None))
    else:
        cmds.append((6, 0, None))
    s[4] ^= 1
    pb = blocks(pt)
    ct = b""
    for i, p in enumerate(pb):
        s[0] ^= p
        c = s[0]
        last = i == len(pb) - 1
        nbytes = len(pt) - 8 * i if last else 8
        ct += c.to_bytes(8, "big")[:nbytes]
        cmds.append((3 if last else 2, p, c))
        if not last:
            perm(s, 6)
    s[1] ^= k0; s[2] ^= k1
    perm(s, 12)
    tag = ((s[3] ^ k0) << 64) | (s[4] ^ k1)
    return cmds, ct, tag


def ascon_hash(msg):
    s = [IV_HASH, 0, 0, 0, 0]
    perm(s, 12)
    mb = blocks(msg)
    cmds = []
    for i, b in enumerate(mb):
        s[0] ^= b
        last = i == len(mb) - 1
        cmds.append((5 if last else 4, b, None))
        if not last:
            perm(s, 12)
    out = 0
    for _ in range(4):
        perm(s, 12)
        out = (out << 64) | s[0]
    return cmds, out


def selftest():
    k = bytes(range(16))
    _, ct, tag = aead(k, bytes(range(16)), b"", b"")
    assert ct == b"" and tag == 0xE355159F292911F794CB1432A0103A8A, hex(tag)
    _, h = ascon_hash(b"")
    assert h == 0x7346BC14F036E87AE03D0997913088F5F68411434B3CF8B54FA796A80D251F91, hex(h)
    _, ct, tag = aead(k, bytes(range(16, 32)), bytes.fromhex("4142434445464748"),
                      bytes.fromhex("00112233445566778899aabb"))
    assert ct.hex() == "ea6ba66348113df6984f4ce52c807298"[:24] and tag == 0x36969ABD80F491042D4200D3700C0867
    _, h = ascon_hash(bytes.fromhex("0011223344556677"))
    assert h == 0xB52F717D7E1778A28C5A390DD17C8DD9DED78FD2C48F80E2358404F627185A63


def main():
    selftest()
    rnd = random.Random(20261201)
    vec = []   # (mode, key, nonce, cmds, tag/hash)
    k = bytes(range(16))
    # NIST Count=1, AD/PT rong
    vec.append(("aead", k, bytes(range(16)), b"", b""))
    # tb_ascon_apb vector
    vec.append(("aead", k, bytes(range(16, 32)), bytes.fromhex("4142434445464748"),
                bytes.fromhex("00112233445566778899aabb")))
    # do dai AD / PT bien thien (0, bien 8, nhieu khoi), du lieu ngau nhien
    for adl, ptl in [(0, 1), (1, 0), (7, 8), (8, 7), (16, 16), (3, 23), (24, 5), (0, 32)]:
        vec.append(("aead", bytes(rnd.getrandbits(8) for _ in range(16)),
                    bytes(rnd.getrandbits(8) for _ in range(16)),
                    bytes(rnd.getrandbits(8) for _ in range(adl)),
                    bytes(rnd.getrandbits(8) for _ in range(ptl))))
    # khoa / nonce toan 1 (toggle)
    vec.append(("aead", b"\xff" * 16, b"\xff" * 16, b"\xff" * 9, b"\xff" * 9))
    for ml in [0, 8, 1, 7, 15, 16, 31]:
        vec.append(("hash", None, None, bytes(rnd.getrandbits(8) for _ in range(ml)), None))
    vec.append(("hash", None, None, b"\xff" * 24, None))

    lines = []
    nb = 0
    for v in vec:
        if v[0] == "aead":
            cmds, ct, tag = aead(v[1], v[2], v[3], v[4])
            lines.append("        new_vec(0, 128'h%s, 128'h%s, 256'h%064x); // AD %d B, PT %d B" %
                         (v[1].hex(), v[2].hex(), tag, len(v[3]), len(v[4])))
        else:
            cmds, h = ascon_hash(v[3])
            lines.append("        new_vec(1, 128'h0, 128'h0, 256'h%064x); // MSG %d B" % (h, len(v[3])))
        for c, d, o in cmds:
            lines.append("        add_blk(3'd%d, 64'h%016x, 64'h%016x);" % (c, d, o if o is not None else 0))
            nb += 1
    print("        // ---- sinh boi gen_ascon_kat.py: %d vector, %d khoi ----" % (len(vec), nb))
    print("\n".join(lines))


if __name__ == "__main__":
    main()
