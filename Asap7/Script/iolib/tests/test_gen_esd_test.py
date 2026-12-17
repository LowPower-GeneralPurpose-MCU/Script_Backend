import klayout.db as db

from iolib.connectivity import nets_by_label
from iolib.gen_esd_test import NF, build, generate


def test_build_top_has_tap_then_row_and_three_ports():
    for kind in ("n", "p"):
        models, top = build(kind, NF)
        t = models[top]
        assert t.ports == ["PAD", "VDD", "VSS"]
        assert t.insts[0].cell == "TAPCELL_ASAP7_75t_R"
        assert t.insts[1].x == 108 * 4
        row = models[t.insts[1].cell]
        assert len(set(nets_by_label(row).values())) == 3


def test_generate_writes_gds_and_cdl(tmp_path):
    written = generate(tmp_path)
    assert sorted(p.name for p in written) == [
        "ESD_N_TEST.cdl", "ESD_N_TEST.gds", "ESD_P_TEST.cdl", "ESD_P_TEST.gds"]
    ly = db.Layout()
    ly.read(str(tmp_path / "ESD_N_TEST.gds"))
    assert ly.top_cell().name == "ESD_N_TEST"
    cdl = (tmp_path / "ESD_P_TEST.cdl").read_text()
    assert f"pmos_rvt w={27 * 3 * NF}n l=20n nfin={3 * NF}" in cdl
