"""Ba ring nguon M8 (VDDIO, VSS, VDD) chay ngang het chieu rong cell, dai B2
(y 74..92 um) cua cell IO bottom-side.  Dung cho cell IO, corner va filler.

Moi ring = 3 soc M8 ngang, noi voi nhau bang cac dai M9 doc + mang V8 (ring
la mot net).  Hai cell sat nhau (x = 0 va x = W) tu noi qua cho giap vi soc M8
chay tron tu x = 0 den x = W.

Khac plan: plan ghi soc rong 1.6 um (3 soc + 2 khe 0.6 um moi ring), nhung deck
M8.S.8 doi hinh M8 co be rong >= 1 um cach moi M8 khac >= 1 um, ma M8.W.5 cam
be rong > 2 um nen cung khong the noi 3 soc bang mot khoi M8 (be rong 3 um).
Voi 3 ring moi ring 6 um (74..80, 80..86, 86..92): soc 1.0 um, khe 1.0 um,
ring i chiem 74+6i .. 79+6i, khe 1 um toi ring ke.  Dai M9 (rong 0.2 um) noi
3 soc cua tung ring.
"""
from . import vias
from .layers import NM

UM = 4000                      # dbu / um
NETS = ("VDDIO", "VSS", "VDD")  # tu duoi len, y 74, 80, 86 um
BAND_Y0 = 74 * UM
RING_PITCH = 6 * UM
STRIPE_W = 1 * UM              # M8.S.8: hinh rong >= 1 um can khe >= 1 um
STRIPE_STEP = 2 * UM           # soc 1.0 um + khe 1.0 um
STRIPES_PER_RING = 3
TIE_W = 200 * NM               # dai M9 noi cac soc (M9.W.4: day >= 1.8 um can >= 120 nm)
TIE_EVERY = 15 * UM            # moi doan ~15 um mot dai


def draw(m, width_um):
    """Ve ba ring len CellModel m, x = 0 .. width_um (um).  Tra ve
    {net: [(y0, y1), ...]} (dbu) cac soc M8 cua tung net."""
    width = round(width_um * UM)
    out = {}
    n_tie = max(1, round(width / TIE_EVERY))
    for k, net in enumerate(NETS):
        y_base = BAND_Y0 + k * RING_PITCH
        ranges = []
        for s in range(STRIPES_PER_RING):
            y0 = y_base + s * STRIPE_STEP
            ranges.append((y0, y0 + STRIPE_W))
            m.box("M8", 0, y0, width, y0 + STRIPE_W)
        out[net] = ranges
        ring_y0, ring_y1 = ranges[0][0], ranges[-1][1]
        for j in range(n_tie):
            cx = (2 * j + 1) * width // (2 * n_tie)
            tx0, tx1 = cx - TIE_W // 2, cx + TIE_W // 2
            m.box("M9", tx0, ring_y0, tx1, ring_y1)
            for y0, y1 in ranges:
                vias.array(m, (tx0, y0, tx1, y1), "V8", "M8", "M9")
        mid = ranges[len(ranges) // 2]
        m.label("M8_PIN", width // 2, (mid[0] + mid[1]) // 2, net)
    return out
