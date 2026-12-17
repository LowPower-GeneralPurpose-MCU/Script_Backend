"""Lop GDS cua ASAP7 (asap7_TechLib_08.layermap, calibreDRC.rul dong 45-80).

GDS std cell ASAP7 1x ghi dbu = 0.00025 um, tuc 4 dbu = 1 nm.  Moi toa do
trong iolib la so nguyen dbu theo dung don vi do, nen GDS iolib merge voi GDS
std cell ma khong doi ti le.
"""

DBU_UM = 0.00025
NM = 4  # dbu / nm

LAYERS = {
    "WELL": (1, 0),
    "FIN": (2, 0),
    "GATE": (7, 0),
    "GCUT": (10, 0),
    "ACTIVE": (11, 0),
    "NSELECT": (12, 0),
    "PSELECT": (13, 0),
    "LIG": (16, 0),
    "LISD": (17, 0),
    "V0": (18, 0),
    "M1": (19, 0),
    "M2": (20, 0),
    "V1": (21, 0),
    "V2": (25, 0),
    "M3": (30, 0),
    "V3": (35, 0),
    "M4": (40, 0),
    "V4": (45, 0),
    "M5": (50, 0),
    "V5": (55, 0),
    "M6": (60, 0),
    "V6": (65, 0),
    "M7": (70, 0),
    "V7": (75, 0),
    "M8": (80, 0),
    "V8": (85, 0),
    "M9": (90, 0),
    "V9": (95, 0),
    "Pad": (96, 0),
    "SDT": (88, 0),
    "BOUNDARY": (100, 0),
    "M1_PIN": (19, 251),
    "M2_PIN": (20, 251),
    "M3_PIN": (30, 251),
    "M4_PIN": (40, 251),
    "M5_PIN": (50, 251),
    "M6_PIN": (60, 251),
    "M7_PIN": (70, 251),
    "M8_PIN": (80, 251),
    "M9_PIN": (90, 251),
}

# Lop nhan -> lop kim loai ma nhan gan vao.
PIN_OF = {f"M{i}_PIN": f"M{i}" for i in range(1, 10)}
