import klayout.db as db
import pytest

from iolib.connectivity import net_at, nets_by_label
from iolib.layers import NM
from iolib.mos import mos_row


def _esd_n(nf):
    return mos_row("ESD_N", "n", nf, gate="VSS", drain="PAD", source="VSS",
                   rail_bot="VSS", rail_top="VDD", gate_tie="bot")


def _esd_p(nf):
    return mos_row("ESD_P", "p", nf, gate="VDD", drain="PAD", source="VDD",
                   rail_bot="VSS", rail_top="VDD", gate_tie="top")


@pytest.mark.parametrize("make", [_esd_n, _esd_p])
@pytest.mark.parametrize("nf", [1, 2, 8])
def test_esd_labels_are_three_distinct_nets(make, nf):
    nets = nets_by_label(make(nf))
    assert set(nets) == {"PAD", "VDD", "VSS"}
    assert len(set(nets.values())) == 3


@pytest.mark.parametrize("nf", [1, 2, 8])
def test_esd_n_gate_tied_to_vss(nf):
    m = _esd_n(nf)
    nets = nets_by_label(m)
    for k in range(1, nf + 1):          # moi gate that
        x = (27 + 54 * k) * NM
        assert net_at(m, "GATE", x, 200 * NM) == nets["VSS"]


@pytest.mark.parametrize("nf", [1, 2, 8])
def test_esd_p_gate_tied_to_vdd(nf):
    m = _esd_p(nf)
    nets = nets_by_label(m)
    for k in range(1, nf + 1):
        x = (27 + 54 * k) * NM
        assert net_at(m, "GATE", x, 200 * NM) == nets["VDD"]


def test_driver_gate_is_its_own_pin():
    m = mos_row("DRV_N", "n", 4, gate="NG", drain="PAD", source="VSS",
                rail_bot="VSS", rail_top="VDDIO")
    nets = nets_by_label(m)
    assert set(nets) == {"NG", "PAD", "VSS", "VDDIO"}
    assert len(set(nets.values())) == 4


@pytest.mark.parametrize("nf", [1, 8])
def test_metal_min_width_and_spacing(nf):
    m = _esd_n(nf)
    for layer in ("M1", "M2"):
        r = db.Region()
        for b in m.on(layer):
            r.insert(db.Box(b.x0, b.y0, b.x1, b.y1))
        r.merge()
        assert r.width_check(18 * NM).is_empty(), layer
        assert r.space_check(18 * NM).is_empty(), layer
