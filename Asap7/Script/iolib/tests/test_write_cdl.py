import pytest

from iolib.model import CellModel, Inst
from iolib.mos import mos_row
from iolib.write_cdl import cdl_text

TAP = "TAPCELL_ASAP7_75t_R"


def _models():
    row = mos_row("ESD_N2", "n", 2, gate="VSS", drain="PAD", source="VSS",
                  rail_bot="VSS", rail_top="VDD", gate_tie="bot")
    top = CellModel("ESD_N_TEST", 432 + row.width, row.height,
                    ports=["PAD", "VDD", "VSS"])
    top.insts.append(Inst(TAP, "tap0", 0, 0, (("VSS", "VSS"), ("VDD", "VDD"))))
    top.insts.append(Inst("ESD_N2", "esd0", 432, 0,
                          (("PAD", "PAD"), ("VSS", "VSS"), ("VDD", "VDD"))))
    return {"ESD_N2": row, "ESD_N_TEST": top}


def test_cdl_children_first_ports_in_child_order():
    text = cdl_text(_models(), "ESD_N_TEST", stubs={TAP: ["VDD", "VSS"]})
    lines = [l for l in text.splitlines() if l and not l.startswith("*")]
    assert lines == [
        f".SUBCKT {TAP} VDD VSS",
        ".ENDS",
        ".SUBCKT ESD_N2 PAD VSS VDD",
        "MM0 PAD VSS VSS VSS nmos_rvt w=162n l=20n nfin=6",
        ".ENDS",
        ".SUBCKT ESD_N_TEST PAD VDD VSS",
        f"Xtap0 VDD VSS {TAP}",
        "Xesd0 PAD VSS VDD ESD_N2",
        ".ENDS",
    ]


def test_missing_port_connection_fails():
    models = _models()
    models["ESD_N_TEST"].insts[1] = Inst("ESD_N2", "esd0", 432, 0,
                                         (("PAD", "PAD"),))
    with pytest.raises(KeyError):
        cdl_text(models, "ESD_N_TEST", stubs={TAP: ["VDD", "VSS"]})
