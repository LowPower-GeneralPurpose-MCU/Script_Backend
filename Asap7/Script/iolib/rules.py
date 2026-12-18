"""Bang luat thiet ke M1..M9 / V1..V9 / Pad, don vi nm (nhan NM de ra dbu).

Nguon: tech LEF 1x (asap7_tech_1x_201209.fixed.lef) va deck Calibre
(asap7sc7p5t_28/rul/calibreDRC.rul).  Moi so co ten luat deck o ben canh.
Luat AUX (V*.M*.AUX.2: via phai rong dung bang kim loai, M4..M7 AUX.1/2: ep
vao track) khong kiem duoc bang klayout width/space: drc_lite.check_aux gia lap
chung.  M4..M7 duoc tuan thu bang cach dat tam mieng len dung track (xem
`track`); V7 cao bang M8 (40 nm o stack, ca soc 1 um o ring - cells._riser).
"""

# ---- kim loai ---------------------------------------------------------------
# dir: "V" doc / "H" ngang (tech LEF DIRECTION).  pitch/offset: track (nm),
# offset chi co luat deck cho M4..M7, voi VAR_M4_YOFFSET... = 0 (cell o goc):
# M*.AUX.1 doi canh vuong goc chieu day nam tren luoi w_min (24 / 32 nm),
# M*.AUX.2 doi tam day w_min nam tren 2*w_min*k - w_min/2, tuc M4/M5 tam =
# 36 + 48k, M6/M7 tam = 48 + 64k.  (Ban truoc dat M4 = 3 + 48k, M5..M7 = 0:
# Calibre IO_BIDIR 2026-12-18 bao 396 loi M4..M7.AUX.1/2.)  s_min: khoang cach canh-canh (side-to-side).
# tip_s: tip-to-tip (M4..M7: M*.S.2 / S.3 / S.4 = 40 nm).  len_min: do dai
# toi thieu cua mot hinh (M4..M7: M*.W.5 = 44 nm; M8/M9: M*.L.1 = 40 nm).
# area: nm^2.  M1..M3 = M*.A.1 (504); M4..M7 deck khong co luat dien tich nen
# lay AREA cua tech LEF; M8/M9 = M*.A.1 (7520).
# w_max: M4..M7 = M*.W.2 (20 x w_min; M6/M7 20 x 32 = 640); M8/M9 = M*.W.5
# (2000, nghiem ngat > 2000 la loi).
# w_table: chi cac be rong rong cho phep (M*.W.3 / W.4: boi le cua w_min, bo
# 3, 7, 11, 15, 19 lan) - tuong ung WIDTHTABLE trong tech LEF.
RULES = {
    "M1": dict(w_min=18, s_min=18, w_max=None, pitch=36, offset=0, dir="V",
               area=504, len_min=18, tip_s=25),                  # M1.W.1 S.1 A.1
    "M2": dict(w_min=18, s_min=18, w_max=None, pitch=36, offset=18, dir="H",
               area=504, len_min=18, tip_s=27),                  # M2.W.1 S.1 A.1
    "M3": dict(w_min=18, s_min=18, w_max=None, pitch=36, offset=0, dir="V",
               area=504, len_min=18, tip_s=27),                  # M3.W.1 S.1 A.1
    "M4": dict(w_min=24, s_min=24, w_max=480, pitch=48, offset=36, dir="H",
               area=2000, len_min=44, tip_s=40,                  # M4.W.1 S.1 W.5 S.2
               w_table=(24, 120, 216, 312, 408)),
    "M5": dict(w_min=24, s_min=24, w_max=480, pitch=48, offset=36, dir="V",
               area=2000, len_min=44, tip_s=40,                  # M5.W.1 S.1 W.5 S.2
               w_table=(24, 120, 216, 312, 408, 504, 600, 696, 792, 888, 984)),
    "M6": dict(w_min=32, s_min=32, w_max=640, pitch=64, offset=48, dir="H",
               area=2188, len_min=44, tip_s=40,                  # M6.W.1 S.1 W.5 S.2
               w_table=(32, 160, 288, 416, 544)),
    "M7": dict(w_min=32, s_min=32, w_max=640, pitch=64, offset=48, dir="V",
               area=2188, len_min=44, tip_s=40,                  # M7.W.1 S.1 W.5 S.2
               w_table=(32, 160, 288, 416, 544)),
    # M8/M9: khoang cach phu thuoc be rong (M*.S.4 ... S.8): hinh co be rong
    # >= nguong trong bang cach moi M8 khac it nhat gia tri tuong ung.
    "M8": dict(w_min=40, s_min=40, w_max=2000, pitch=80, offset=0, dir="H",
               area=7520, len_min=40, tip_s=46,                  # M8.W.1 S.1 S.3 A.1 L.1
               s_by_width=((60, 60), (80, 80), (120, 120), (500, 500),
                           (1000, 1000)),
               w_by_len=((400, 60), (1200, 80), (1800, 120))),   # M8.W.2/3/4
    "M9": dict(w_min=40, s_min=40, w_max=2000, pitch=80, offset=0, dir="V",
               area=7520, len_min=40, tip_s=46,                  # M9.W.1 S.1 S.3 A.1 L.1
               s_by_width=((60, 60), (80, 80), (120, 120), (500, 500),
                           (1000, 1000)),
               w_by_len=((400, 60), (1200, 80), (1800, 120))),   # M9.W.2/3/4
}
# Pad: khong gioi han be rong (V9.PAD.EN.2: V9 cach mep Pad >= 20 nm).
RULES["Pad"] = dict(w_min=40, s_min=40, w_max=None, pitch=None, offset=0,
                    dir="H", area=0, len_min=40)

LAYER_ORDER = ["M1", "M2", "M3", "M4", "M5", "M6", "M7", "M8", "M9", "Pad"]

# ---- via --------------------------------------------------------------------
# size = (rong x, cao y) nm cua mot cut.  enc_* = (ex, ey): vien kim loai bao
# cut theo x va theo y.  Chieu vien bat buoc theo deck nam doc theo chieu dai
# day (V*.M*.EN.*: >= vien o hai canh doi dien); chieu con lai de 0 (kim loai
# rong dung bang cut, V*.M*.AUX.2) - rieng V7: M8 min rong 40 > 32 nen cut V7
# cao 40 (bang M8, V7.M8.AUX.2; V7.W.1 chi doi 32 nm theo chieu dai M8).  s_min: khoang cach cut-cut (V*.S.*).
VIA = {
    # V1.W.1 V1.S.1 V1.M1.EN.1 (5 & 2, lay 5 de doi xung) V1.M2.EN.2
    "V1": dict(size=(18, 18), below="M1", above="M2",
               enc_below=(0, 5), enc_above=(5, 0), s_min=18),
    # V2.W.1 V2.S.1 V2.M2.EN.1 V2.M3.EN.2
    "V2": dict(size=(18, 18), below="M2", above="M3",
               enc_below=(5, 0), enc_above=(0, 5), s_min=18),
    # V3.W.1 (18 x 24) V3.S.1 V3.M3.EN.1 V3.M4.EN.2 (11)
    "V3": dict(size=(18, 24), below="M3", above="M4",
               enc_below=(0, 5), enc_above=(11, 0), s_min=18),
    # V4.W.1 V4.S.1 (33) V4.M4.EN.1 V4.M5.EN.2 (11)
    "V4": dict(size=(24, 24), below="M4", above="M5",
               enc_below=(11, 0), enc_above=(0, 11), s_min=33),
    # V5: 24 x 32 (24 doc theo M6), V5.S.1 (33), enc 11
    "V5": dict(size=(24, 32), below="M5", above="M6",
               enc_below=(0, 11), enc_above=(11, 0), s_min=33),
    # V6.W.1 (32) V6.S.1 (45) V6.M6.EN.1 V6.M7.EN.2 (11)
    "V6": dict(size=(32, 32), below="M6", above="M7",
               enc_below=(11, 0), enc_above=(0, 11), s_min=45),
    # V7.W.1 (32 theo chieu dai M8) V7.S.1 (45) V7.M7.EN.1 V7.M8.EN.2 (11);
    # V7.M8.AUX.2: cao dung bang M8 (40) -> ey = 0.  Tren soc M8 rong (ring)
    # V7 phai cao bang ca soc: xem cells._riser.
    "V7": dict(size=(32, 40), below="M7", above="M8",
               enc_below=(0, 11), enc_above=(11, 0), s_min=45),
    # V8.W.1 (40 x 40) V8.S.1 (57) V8.M8.EN.1 V8.M9.EN.2 (20)
    "V8": dict(size=(40, 40), below="M8", above="M9",
               enc_below=(20, 0), enc_above=(0, 20), s_min=57),
    # V9.W.1 (40 x 40) V9.S.1 (57) V9.M9.EN.1 V9.PAD.EN.2 (20)
    "V9": dict(size=(40, 40), below="M9", above="Pad",
               enc_below=(0, 20), enc_above=(20, 20), s_min=57),
}


def via_between(lo, hi):
    """Ten cac via noi lop kim loai lo len hi, vi du ("M2", "M5") -> V2 V3 V4."""
    i, j = LAYER_ORDER.index(lo), LAYER_ORDER.index(hi)
    if i >= j:
        raise ValueError(f"lo phai thap hon hi: {lo} {hi}")
    return [f"V{k}" for k in range(i + 1, j + 1)]


def track(layer, v_nm):
    """Toa do tam track gan v_nm nhat (nm, nguyen) cua lop M4..M7; cac lop
    khac khong ep track thi tra ve v_nm (lam tron nm)."""
    r = RULES[layer]
    if layer not in ("M4", "M5", "M6", "M7"):
        return int(round(v_nm))
    p, o = r["pitch"], r["offset"]
    return int((v_nm - o + p // 2) // p) * p + o


def min_space(layer, poly_width_nm):
    """Khoang cach toi thieu cua mot hinh co be rong poly_width_nm toi hinh
    khac cung lop (nm).  M1..M7: s_min; M8/M9: bang s_by_width."""
    r = RULES[layer]
    s = r["s_min"]
    for wth, sp in r.get("s_by_width", ()):
        if poly_width_nm >= wth:
            s = sp
    return s
