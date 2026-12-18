import pytest

from iolib import drc_lite, mosarray
from iolib.connectivity import flatten, net_at, nets_by_label
from iolib.layers import NM
from iolib.mosarray import H_DBU, TAP, TAP_W
from iolib.write_cdl import cdl_text
from iolib.pdk import std_gds

# (ten, kind, nf, rows, gate, drain, low, high, gate_tie)
CASES = {
    "ESD_N": ("n", 400, 2, "VSS", "PAD", "VSS", "VDDIO", "low"),
    "ESD_P": ("p", 400, 2, "VDDIO", "PAD", "VSS", "VDDIO", "high"),
    "DRV_N": ("n", 300, 2, "NG", "PAD", "VSS", "VDDIO", None),
    "DRV_P": ("p", 300, 3, "PG", "PAD", "VSS", "VDDIO", None),
    "CLAMP": ("n", 400, 4, "VSS", "VDD", "VSS", "VDD", "low"),
}
_CACHE = {}


def _arr(case):
    if case not in _CACHE:
        kind, nf, rows, gate, drain, low, high, tie = CASES[case]
        _CACHE[case] = mosarray.build(case, kind, nf, rows, gate=gate,
                                      drain=drain, rail_low=low,
                                      rail_high=high, gate_tie=tie)
    return _CACHE[case]


def _flat(case):
    m, _ = _arr(case)
    key = case + "_flat"
    if key not in _CACHE:
        _CACHE[key] = flatten({case: m}, case, std_gds("R"))
    return _CACHE[key]


@pytest.mark.parametrize("case", CASES)
def test_cdl_rows_devices_and_total_nfin(case):
    kind, nf, rows = CASES[case][:3]
    m, _ = _arr(case)
    text = cdl_text({case: m}, case, stubs={TAP: ["VDD", "VSS"]})
    devs = [l for l in text.splitlines() if l.startswith("MM")]
    assert len(devs) == rows
    total = sum(int(l.split("nfin=")[1]) for l in devs)
    assert total == 3 * nf * rows
    assert all((" nmos_rvt " if kind == "n" else " pmos_rvt ") in l for l in devs)
    # TAPCELL khong linh kien: layout bi Calibre gop vao cha -> khong co dong X
    assert not [l for l in text.splitlines() if l.startswith("X")]


@pytest.mark.parametrize("case", CASES)
def test_rows_stacked_with_taps_and_mirror(case):
    kind, nf, rows = CASES[case][:3]
    m, _ = _arr(case)
    assert m.height == rows * H_DBU
    assert m.width == 2 * TAP_W + (nf + 2) * 54 * NM
    taps = [i for i in m.insts if i.cell == TAP]
    assert len(taps) == 2 * rows
    for i in taps:
        r = int(i.name[3])
        assert i.mirror == bool(r % 2)
        assert i.y == (r + 1) * H_DBU if r % 2 else i.y == r * H_DBU
        assert i.x == (0 if i.name.endswith("L") else m.width - TAP_W)


@pytest.mark.parametrize("case", CASES)
def test_distinct_net_count_and_gate_tie(case):
    kind, nf, rows, gate, drain, low, high, tie = CASES[case]
    flat = _flat(case)
    nets = nets_by_label(flat)
    names = {drain, low, high} | ({gate} if tie is None else set())
    assert set(nets) == names | {gate}
    # drain == rail_high (CLAMP) duoc noi that: so net = so ten khac nhau
    assert len(set(nets.values())) == len(names)
    if tie is None:
        assert nets[gate] not in (nets[drain], nets[low], nets[high])
    else:
        # gate tie nam cung net voi rail tuong ung, kiem tai moi gate that
        want = nets[low if tie == "low" else high]
        for r in range(rows):
            y = r * H_DBU + 200 * NM        # giua hang, doi xung qua lat
            for k in (1, nf // 2, nf):
                x = TAP_W + (27 + 54 * k) * NM
                assert net_at(flat, "GATE", x, y) == want, (r, k)
    assert nets[drain] != nets[low]
    if drain != high:
        assert nets[drain] != nets[high]
    else:
        assert nets[drain] == nets[high]


@pytest.mark.parametrize("case", ["DRV_N", "DRV_P"])
def test_gate_pin_joins_all_rows(case):
    """Chan gate cua moi hang la mot net duy nhat; net nay khong noi gi khac."""
    kind, nf, rows, gate, drain, low, high, tie = CASES[case]
    flat = _flat(case)
    nets = nets_by_label(flat)
    n_gate_labels = [t for t in flat.labels if t.text == gate]
    assert len(n_gate_labels) == rows
    assert len({net_at(flat, "M1", t.x, t.y) for t in n_gate_labels}) == 1
    assert len({nets[gate], nets[drain], nets[low], nets[high]}) == 4


@pytest.mark.parametrize("case", CASES)
def test_shared_rail_between_odd_rows_is_one_net(case):
    kind, nf, rows, gate, drain, low, high, tie = CASES[case]
    flat = _flat(case)
    nets = nets_by_label(flat)
    _, land = _arr(case)
    for k in range(rows + 1):
        net = low if k % 2 == 0 else high
        for x in (TAP_W + 40 * NM, TAP_W + 7000 * NM, flat.width // 2):
            assert net_at(flat, "M1", x, k * H_DBU) == nets[net], (k, x)
        assert any(y == k * H_DBU for _, y in land["rails"][net])
    # hai hang ke nhau: rail giua hai hang la mot rail (tap trai, giua)
    for k in range(1, rows):
        net = low if k % 2 == 0 else high
        assert net_at(flat, "M1", 100 * NM, k * H_DBU + 5 * NM) == nets[net]


@pytest.mark.parametrize("case", CASES)
def test_landing_points_sit_on_their_nets(case):
    kind, nf, rows, gate, drain, low, high, tie = CASES[case]
    flat = _flat(case)
    nets = nets_by_label(flat)
    _, land = _arr(case)
    assert land["drain"]
    for x, y in land["drain"]:
        assert net_at(flat, "M3", x, y) == nets[drain]
    for net, pts in land["rails"].items():
        assert pts
        for x, y in pts:
            assert net_at(flat, "M3", x, y) == nets[net]
    if tie is None:
        assert len(land["gate"]) == rows
        for x, y in land["gate"]:
            assert net_at(flat, "M3", x, y) == nets[gate]
    else:
        assert land["gate"] == []


@pytest.mark.parametrize("case", CASES)
def test_m1_m2_m3_width_and_space(case):
    flat = _flat(case)
    assert drc_lite.check_model(flat, layers=("M1", "M2", "M3")) == {}


def test_invalid_arguments():
    with pytest.raises(ValueError):
        mosarray.build("X", "n", 4, 0, gate="NG", drain="PAD",
                       rail_low="VSS", rail_high="VDD")
    with pytest.raises(ValueError):
        mosarray.build("X", "n", 4, 2, gate="VSS", drain="PAD",
                       rail_low="VSS", rail_high="VDD", gate_tie="bogus")
    with pytest.raises(ValueError):    # gate_tie='low' nhung gate khac rail_low
        mosarray.build("X", "n", 4, 2, gate="NG", drain="PAD",
                       rail_low="VSS", rail_high="VDD", gate_tie="low")


@pytest.mark.parametrize("case", CASES)
def test_every_v0_obeys_v0_m1_aux3_and_en1(case):
    """Calibre 2026-12-18 (ESD_N_TEST): gate strap 28 nm -> V0.M1.AUX.3/EN.1.
    Kiem moi V0 cua mang (moi hang, ca hang lat)."""
    from iolib.tests.test_mos_feol import _v0_m1_violations
    m, _ = _arr(case)
    assert m.on("V0")
    assert _v0_m1_violations(m) == []


@pytest.mark.parametrize("rows", [1, 2, 3])
def test_rail_bars_obey_m3_tip_to_side(rows):
    """M3.S.2: voi 2 hang thanh rail_high chi dai 34 nm (dau day); thanh 36 / 72
    cu cach than thanh rail_low 18 nm -> Calibre bao (ESD_N / ESD_P / DRV_N
    2026-12-18).  Thanh 27 / 81 cach nhau 36 nm."""
    m, _ = mosarray.build("A", "n", 8, rows, gate="G", drain="D",
                          rail_low="VSS", rail_high="VDDIO", gate_tie=None)
    assert drc_lite.check_aux(m) == {}
