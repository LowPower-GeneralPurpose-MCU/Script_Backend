"""Bond pad: lop Pad 50 x 50 um, duoi no la cac soc M9 noi vao Pad bang mang V9.

Toa do cell IO bottom-side: y = 0 la mep die; Pad x 5..55, y 5..55 um; soc M9
keo xuong toi y = 72 um de cac stack via (Task sau) ha tu M9 xuong cac mang MOS.

Khac plan: plan ghi soc rong 2.0 um, khe 0.5 um (chu ky 2.5 um, 20 soc), nhung
deck M9.S.8 doi hinh M9 co be rong >= 1 um cach moi M9 khac >= 1 um.  Dung khe
1.0 um (chu ky 3.0 um) thi 17 soc phu dung 50 um be rong Pad (5..55).
"""
from . import rules, vias
from .layers import NM

UM = 4000                      # dbu / um
PAD = (5 * UM, 5 * UM, 55 * UM, 55 * UM)
STRIPE_W = 2000 * NM           # M9.W.5: toi da 2.0 um
STRIPE_GAP = 1000 * NM         # M9.S.8
STRIPE_Y = (5 * UM, 72 * UM)


def draw(m, net="PAD"):
    """Ve bond pad len CellModel m.  Tra ve danh sach soc M9 (x0, y0, x1, y1)."""
    assert rules.min_space("M9", STRIPE_W // NM) * NM <= STRIPE_GAP
    m.box("Pad", *PAD)
    stripes = []
    x = PAD[0]
    while x + STRIPE_W <= PAD[2]:
        s = (x, STRIPE_Y[0], x + STRIPE_W, STRIPE_Y[1])
        m.box("M9", *s)
        stripes.append(s)
        # V9 chi trong phan M9 chong Pad
        vias.array(m, (s[0], PAD[1], s[2], PAD[3]), "V9", "M9", "Pad")
        x += STRIPE_W + STRIPE_GAP
    first = stripes[0]
    m.label("M9_PIN", (first[0] + first[2]) // 2, (first[1] + first[3]) // 2, net)
    return stripes
