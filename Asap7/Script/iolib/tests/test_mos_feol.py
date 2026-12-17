import klayout.db as db
import pytest

from iolib.layers import LAYERS, NM
from iolib.mos import mos_row
from iolib.pdk import std_gds

FULL = ("FIN", "GATE", "GCUT", "NSELECT", "PSELECT", "WELL", "LIG", "BOUNDARY")
HALF = ("ACTIVE", "LISD", "SDT")


def _ref_region(cell_name, layer):
    ly = db.Layout()
    ly.read(str(std_gds("R")))
    li = ly.find_layer(*LAYERS[layer])
    return db.Region(ly.cell(cell_name).begin_shapes_rec(li)).merged()


def _model_region(model, layer):
    r = db.Region()
    for b in model.on(layer):
        r.insert(db.Box(b.x0, b.y0, b.x1, b.y1))
    return r.merged()


def _row(kind):
    if kind == "n":
        return mos_row("T", "n", 1, gate="A", drain="Y", source="VSS",
                       rail_bot="VSS", rail_top="VDD")
    return mos_row("T", "p", 1, gate="A", drain="Y", source="VDD",
                   rail_bot="VSS", rail_top="VDD")


@pytest.mark.parametrize("layer", FULL)
@pytest.mark.parametrize("kind", ["n", "p"])
def test_full_layers_match_invx1(kind, layer):
    got = _model_region(_row(kind), layer)
    ref = _ref_region("INVx1_ASAP7_75t_R", layer)
    assert (got ^ ref).is_empty(), f"{layer}: {got ^ ref}"


@pytest.mark.parametrize("layer", HALF)
@pytest.mark.parametrize("kind", ["n", "p"])
def test_half_layers_match_invx1(kind, layer):
    half = (db.Box(-400, -400, 2000, 135 * NM) if kind == "n"
            else db.Box(-400, 135 * NM, 2000, 2000))
    got = _model_region(_row(kind), layer) & db.Region(half)
    ref = _ref_region("INVx1_ASAP7_75t_R", layer) & db.Region(half)
    assert (got ^ ref).is_empty(), f"{layer}: {got ^ ref}"


def test_only_one_device_type_has_active():
    r = _model_region(_row("n"), "ACTIVE")
    assert (r & db.Region(db.Box(-400, 135 * NM, 2000, 2000))).is_empty()


@pytest.mark.parametrize("nf", [1, 2, 8])
def test_width_and_nfin(nf):
    m = mos_row("T", "n", nf, gate="A", drain="Y", source="VSS",
                rail_bot="VSS", rail_top="VDD")
    assert m.width == (nf + 2) * 54 * NM
    assert m.height == 270 * NM
    assert [d.nfin for d in m.devices] == [3 * nf]


def test_rejects_bad_arguments():
    with pytest.raises(ValueError):
        mos_row("T", "x", 1, gate="A", drain="Y", source="VSS",
                rail_bot="VSS", rail_top="VDD")
    with pytest.raises(ValueError):
        mos_row("T", "n", 0, gate="A", drain="Y", source="VSS",
                rail_bot="VSS", rail_top="VDD")
    with pytest.raises(ValueError):  # source NMOS phai la rail duoi
        mos_row("T", "n", 1, gate="A", drain="Y", source="VDD",
                rail_bot="VSS", rail_top="VDD")
