import pytest

from iolib.model import Box, CellModel, Device, Inst


def test_box_rejects_unknown_layer_and_empty_box():
    with pytest.raises(ValueError):
        Box("NOPE", 0, 0, 1, 1)
    with pytest.raises(ValueError):
        Box("M1", 0, 0, 0, 5)


def test_cell_model_collects_shapes():
    m = CellModel("X", 100, 200, ports=["A", "VSS"])
    m.box("M1", 0, 0, 10, 20)
    m.box("M2", 0, 0, 10, 20)
    m.label("M1_PIN", 5, 5, "A")
    assert [b.layer for b in m.on("M1")] == ["M1"]
    assert m.labels[0].text == "A"


def test_device_cdl_line_matches_asap7_style():
    d = Device("MM0", "nmos_rvt", d="Y", g="A", s="VSS", b="VSS", nfin=3)
    assert d.cdl() == "MM0 Y A VSS VSS nmos_rvt w=81n l=20n nfin=3"


def test_inst_net_lookup():
    i = Inst("TAPCELL_ASAP7_75t_R", "tap0", 0, 0, (("VDD", "VDD"), ("VSS", "G")))
    assert i.net("VSS") == "G"
    with pytest.raises(KeyError):
        i.net("A")
