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
    "SDT": (88, 0),
    "BOUNDARY": (100, 0),
    "M1_PIN": (19, 251),
    "M2_PIN": (20, 251),
}

# Lop nhan -> lop kim loai ma nhan gan vao.
PIN_OF = {"M1_PIN": "M1", "M2_PIN": "M2"}
