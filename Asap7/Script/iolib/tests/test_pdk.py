import klayout.db as db

from iolib.layers import DBU_UM, LAYERS, NM
from iolib.pdk import std_cdl, std_gds


def test_std_gds_found_and_unit_matches():
    path = std_gds("R")
    ly = db.Layout()
    ly.read(str(path))
    assert abs(ly.dbu - DBU_UM) < 1e-12
    assert NM == 4
    assert ly.cell("INVx1_ASAP7_75t_R") is not None


def test_layer_numbers_match_invx1():
    ly = db.Layout()
    ly.read(str(std_gds("R")))
    cell = ly.cell("INVx1_ASAP7_75t_R")
    used = set()
    for li in ly.layer_indices():
        if not cell.shapes(li).is_empty():
            info = ly.get_info(li)
            used.add((info.layer, info.datatype))
    for name in ("WELL", "FIN", "GATE", "GCUT", "ACTIVE", "NSELECT",
                 "PSELECT", "LIG", "LISD", "V0", "M1", "SDT", "BOUNDARY",
                 "M1_PIN"):
        assert LAYERS[name] in used, name


def test_std_cdl_found_and_has_subckts():
    text = std_cdl("R").read_text()
    assert ".SUBCKT INVx1_ASAP7_75t_R A VDD VSS Y" in text
