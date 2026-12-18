import klayout.db as db
import pytest

from iolib import cells, drc_lite, gen_iolib
from iolib.connectivity import flatten, net_at, nets_by_label
from iolib.layers import NM
from iolib.model import CellModel
from iolib.pdk import std_gds

UM = 4000
_C = {}


def _gen(tag="a"):
    """Sinh vao mot thu muc tam, tra ve (thu muc, danh sach file)."""
    import tempfile
    from pathlib import Path
    if tag not in _C:
        d = Path(tempfile.mkdtemp(prefix=f"iolib_{tag}_"))
        _C[tag] = (d, gen_iolib.generate(d))
    return _C[tag]


LIB_FILES = ("asap7_iolib.gds", "asap7_iolib.cdl", "asap7_iolib.lef",
             "asap7_iolib_TT.lib", "asap7_iolib_SS.lib", "asap7_iolib_FF.lib",
             "test/iolib_ring_test.gds", "test/iolib_ring_test.cdl")


def test_files_written_and_library_has_all_ten_cells():
    d, files = _gen("a")
    for rel in LIB_FILES:
        p = d / rel
        assert p.is_file() and p.stat().st_size > 1000, p
    assert sorted(files) == sorted(d / rel for rel in LIB_FILES)
    ly = db.Layout()
    ly.read(str(d / "asap7_iolib.gds"))
    have = {c.name for c in ly.each_cell()}
    assert set(cells.PORTS) <= have
    assert cells.PADCELL in have
    tops = {c.name for c in ly.top_cells()}
    assert tops == set(cells.PORTS)              # khong co top chung
    text = (d / "asap7_iolib.cdl").read_text()
    for n, ports in cells.PORTS.items():
        assert f".SUBCKT {n} {' '.join(ports)}" in text
    assert cells.TAP not in text          # TAPCELL khong linh kien: khong X, khong .SUBCKT
    assert ".SUBCKT INVx1_ASAP7_75t_R" not in text         # std cell khac khong chep
    assert cells.PADCELL not in text


def _ring_flat():
    if "ring" not in _C:
        models, _ = cells.build_all()
        gen_iolib.ring_test_model(models)
        # thua V9 duoi bond pad (16 pad x ~170k via): giu ~10 via moi soc, van noi
        # M9 voi Pad
        _C["ring"] = flatten(models, gen_iolib.RING, std_gds("R"), std_labels=False,
                             thin={"V9": 1000})
    return _C["ring"]


def test_supply_rings_are_each_one_net_around_the_loop():
    flat = _ring_flat()
    nets = nets_by_label(flat)       # loi neu mot ten roi vao hai net
    names = {"VDD", "VDDIO", "VSS"} | {f"{p}{i}" for p in ("PAD", "A", "OE", "Y")
                                       for i in range(4)}
    assert set(nets) == names
    assert len({nets[n] for n in ("VDD", "VDDIO", "VSS")}) == 3
    D = gen_iolib.DIE
    from iolib import rings
    for k, net in enumerate(rings.NETS):
        for s in range(3):
            d = rings.BAND_Y0 + k * rings.RING_PITCH + s * rings.STRIPE_STEP + rings.STRIPE_W // 2
            probes = [(200 * UM, d), (D - d, 200 * UM), (D - 200 * UM, D - d),
                      (d, D - 200 * UM),                       # giua 4 canh
                      (125 * UM, d), (D - 125 * UM, d),         # sat corner
                      (d, d)]                                    # dinh chu L
            for x, y in probes:
                assert net_at(flat, "M8", x, y) == nets[net], (net, x, y)


def test_four_bidir_pads_are_four_different_nets_and_pins_are_distinct():
    flat = _ring_flat()
    nets = nets_by_label(flat)
    pads = {nets[f"PAD{i}"] for i in range(4)}
    assert len(pads) == 4
    assert len({nets[f"{p}{i}"] for p in ("PAD", "A", "OE", "Y") for i in range(4)}) == 16
    # PAD khong cham ring nao
    assert not pads & {nets[n] for n in ("VDD", "VDDIO", "VSS")}


def test_cutting_the_loop_twice_splits_a_ring():
    """Doi chung: bo hai corner doi dien thi ring dut thanh hai cung."""
    models, _ = cells.build_all()
    m = gen_iolib.ring_test_model(models)
    m.insts[:] = [i for i in m.insts if i.name not in ("c_bl", "c_tr")]
    flat = flatten(models, gen_iolib.RING, std_gds("R"), std_labels=False,
                   thin={"V9": 1000})
    D = gen_iolib.DIE
    y = 74 * UM + UM // 2
    assert net_at(flat, "M8", 200 * UM, y) != net_at(flat, "M8", D - y, 200 * UM) \
        or net_at(flat, "M8", 200 * UM, y) != net_at(flat, "M8", 200 * UM, D - y)


def test_ring_test_metal_drc_clean_and_geometry_inside_die():
    flat = _ring_flat()
    # M7 chi kiem trong tests/test_cells.py: cell quay 90 do co day M7 nam ngang va
    # drc_lite (xac dinh dau day theo huong uu tien cua lop) bao gia M7.S.tip cho
    # hai day cach nhau 32 nm (= M7.S.1), nen o day chi kiem M8 / M9 cua ring.
    assert drc_lite.check_model(flat, ("M8", "M9")) == {}
    for b in flat.boxes:
        assert -22 * NM <= b.x0 and b.x1 <= gen_iolib.DIE + 22 * NM
        assert -22 * NM <= b.y0 and b.y1 <= gen_iolib.DIE + 22 * NM


def test_generator_is_deterministic_byte_for_byte():
    d1, _ = _gen("a")
    d2, _ = _gen("b")
    for rel in LIB_FILES:
        assert (d1 / rel).read_bytes() == (d2 / rel).read_bytes(), rel


def test_ring_test_side_is_a_multiple_of_4_32_um_and_cells_fill_it():
    D = gen_iolib.DIE
    assert D % (4320 * NM) == 0
    side = sum(w for _, w in gen_iolib.SIDE_CELLS)
    assert 2 * cells.W_CORNER + side == D


def test_ring_test_cdl_has_one_instance_per_cell_with_devices_and_bidir_nets():
    d, _ = _gen("a")
    lines = (d / "test" / "iolib_ring_test.cdl").read_text().splitlines()
    top = [l for l in lines if l.startswith(f".SUBCKT {gen_iolib.RING} ")][0]
    assert top.split()[2:5] == ["VDD", "VDDIO", "VSS"]
    start = lines.index(top)
    body = lines[start + 1:lines.index(".ENDS", start)]
    xs = [l.split() for l in body if l.startswith("X")]
    # IO_CORNER, IO_FILL4, IO_VSS khong co linh kien -> khong co dong X (layout
    # cua chung bi Calibre gop vao cell cha); con 4 canh x BIDIR/VDD/VDDIO.
    assert len(xs) == 4 * 3
    assert {x[-1] for x in xs} == {"IO_BIDIR", "IO_VDD", "IO_VDDIO"}
    for gone in ("IO_CORNER", "IO_FILL4", "IO_VSS", cells.TAP):
        assert gone not in "\n".join(lines)
    bidir = [x for x in xs if x[-1] == "IO_BIDIR"]
    assert len(bidir) == 4
    assert {x[1] for x in bidir} == {f"PAD{i}" for i in range(4)}
