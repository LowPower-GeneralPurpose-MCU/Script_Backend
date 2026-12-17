import klayout.db as db
import pytest

from iolib.layers import DBU_UM, LAYERS
from iolib.model import CellModel, Inst
from iolib.mos import mos_row
from iolib.pdk import std_gds
from iolib.write_gds import write_gds

TAP = "TAPCELL_ASAP7_75t_R"


def test_roundtrip_with_std_cell_instance(tmp_path):
    row = mos_row("ROW", "n", 2, gate="VSS", drain="PAD", source="VSS",
                  rail_bot="VSS", rail_top="VDD", gate_tie="bot")
    top = CellModel("TOP", 432 + row.width, row.height, ports=["PAD"])
    top.insts.append(Inst(TAP, "tap0", 0, 0, (("VDD", "VDD"), ("VSS", "VSS"))))
    top.insts.append(Inst("ROW", "r0", 432, 0, ()))
    out = tmp_path / "t.gds"
    write_gds(out, "TOP", {"ROW": row, "TOP": top}, std_gds("R"))

    ly = db.Layout()
    ly.read(str(out))
    assert abs(ly.dbu - DBU_UM) < 1e-12
    names = {c.name for c in ly.each_cell()}
    assert {"TOP", "ROW", TAP} <= names
    assert ly.top_cell().name == "TOP"
    li = ly.find_layer(*LAYERS["M2_PIN"])
    texts = [s.text_string for s in ly.cell("ROW").shapes(li).each()]
    assert texts == ["PAD"]
    # TAPCELL chep nguyen tu PDK: cung so hinh tren M1
    ref = db.Layout()
    ref.read(str(std_gds("R")))
    m1 = ly.find_layer(*LAYERS["M1"])
    m1r = ref.find_layer(*LAYERS["M1"])
    assert ly.cell(TAP).shapes(m1).size() == ref.cell(TAP).shapes(m1r).size()


def test_unknown_cell_without_std_gds_fails(tmp_path):
    top = CellModel("TOP", 10, 10, ports=[])
    top.insts.append(Inst("NOPE", "x", 0, 0, ()))
    with pytest.raises(KeyError):
        write_gds(tmp_path / "t.gds", "TOP", {"TOP": top}, None)
