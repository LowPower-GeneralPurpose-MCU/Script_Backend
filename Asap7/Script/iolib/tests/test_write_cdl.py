import pytest

from iolib.model import CellModel, Inst
from iolib.mos import mos_row
from iolib.write_cdl import cdl_text, deviceless_cells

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
        ".SUBCKT ESD_N2 PAD VSS VDD",
        "MM0 PAD VSS VSS VSS nmos_rvt w=162n l=20n nfin=6",
        ".ENDS",
        ".SUBCKT ESD_N_TEST PAD VDD VSS",
        "Xesd0 PAD VSS VDD ESD_N2",
        ".ENDS",
    ]


def test_stub_cells_get_no_instance_and_no_subckt():
    """Calibre 2026-12-18: layout TAPCELL khong co linh kien nen bi gop vao
    cell cha; dong Xtap0 trong source thanh "missing instance"."""
    text = cdl_text(_models(), "ESD_N_TEST", stubs={TAP: ["VDD", "VSS"]})
    assert TAP not in text


def _empty(name, ports=("VDD", "VSS")):
    return CellModel(name, 100, 100, ports=list(ports))


def test_deviceless_model_cells_are_dropped_recursively():
    models = _models()
    models["FILL"] = _empty("FILL")
    wrap = _empty("WRAP")            # chi chua FILL + TAPCELL -> cung rong
    wrap.insts.append(Inst("FILL", "f0", 0, 0, (("VDD", "VDD"), ("VSS", "VSS"))))
    wrap.insts.append(Inst(TAP, "t0", 0, 0, (("VDD", "VDD"), ("VSS", "VSS"))))
    models["WRAP"] = wrap
    top = models["ESD_N_TEST"]
    top.insts.append(Inst("WRAP", "w0", 0, 0, (("VDD", "VDD"), ("VSS", "VSS"))))
    stubs = {TAP: ["VDD", "VSS"]}
    assert deviceless_cells(models, stubs) == {TAP, "FILL", "WRAP"}
    text = cdl_text(models, "ESD_N_TEST", stubs=stubs)
    assert "FILL" not in text and "WRAP" not in text and TAP not in text
    assert "Xesd0 PAD VSS VDD ESD_N2" in text


def test_deviceless_cell_keeps_subckt_when_it_is_a_top():
    models = _models()
    models["FILL"] = _empty("FILL")
    text = cdl_text(models, ["ESD_N_TEST", "FILL"], stubs={TAP: ["VDD", "VSS"]})
    assert ".SUBCKT FILL VDD VSS" in text
    assert "Xtap0" not in text


def test_cell_with_only_skipped_children_is_deviceless():
    models = _models()
    pad = _empty("PADC", ports=("PAD",))
    host = _empty("HOST")
    host.insts.append(Inst("PADC", "p0", 0, 0, (("PAD", "VSS"),)))
    models.update(PADC=pad, HOST=host)
    assert "HOST" in deviceless_cells(models, {}, skip={"PADC"})
    assert "PADC" not in deviceless_cells(models, {}, skip={"PADC"})


def test_missing_port_connection_fails():
    models = _models()
    models["ESD_N_TEST"].insts[1] = Inst("ESD_N2", "esd0", 432, 0,
                                         (("PAD", "PAD"),))
    with pytest.raises(KeyError):
        cdl_text(models, "ESD_N_TEST", stubs={TAP: ["VDD", "VSS"]})
