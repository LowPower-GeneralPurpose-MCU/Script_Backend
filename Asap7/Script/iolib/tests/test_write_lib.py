import copy
import dataclasses
import re

import pytest

from iolib import cells, extract_std_timing as ext, write_lib
from iolib.check_iolib import parse_lib_pins

_C = {}


def _lib():
    if "lib" not in _C:
        _C["lib"] = cells.build_all()
    return _C["lib"]


def _data():
    if "data" not in _C:
        _C["data"] = write_lib.load_data()
    return _C["data"]


def _text(corner="TT"):
    key = ("text", corner)
    if key not in _C:
        _C[key] = write_lib.lib_text(_lib()[0], corner, _data())
    return _C[key]


# ------------------------------------------------------ Task 1: extract --
SAMPLE = """
library (x) {
  cell (FOO_R) {
area : 0.5
    pin (Y) {
      direction : output;
      function : "!A";
      timing () {
        related_pin : "A";
        timing_type : combinational;
        cell_rise (t) {
          index_1 ("5, 10");
          index_2 ("1, 2, 4");
          values ( \\
            "1.0, 2.0, 3.0", \\
            "4.0, 5.0, 6.5" \\
          );
        }
      }
    }
    pin (A) {
      direction : input;
      capacitance : 0.62;
    }
  }
}
"""


def test_parse_cell_reads_index_values_and_input_cap():
    c = ext.parse_cell(SAMPLE, "FOO_R")
    assert c["area"] == 0.5                         # thuoc tinh thieu ";" (nhu PDK)
    assert c["pins"] == {"A": 0.62}
    t = c["arcs"]["Y<-A"]["cell_rise"]
    assert t["index_1"] == [5.0, 10.0]
    assert t["index_2"] == [1.0, 2.0, 4.0]
    assert t["values"] == [[1.0, 2.0, 3.0], [4.0, 5.0, 6.5]]


def test_cdl_devices_reads_nfin():
    cdl = ".SUBCKT INVx1_ASAP7_75t_R A VDD VSS Y\nMM0 Y A VSS VSS nmos_rvt w=81.0n l=20n nfin=3\n" \
          "MM1 Y A VDD VDD pmos_rvt w=81.0n l=20n nfin=3\n.ENDS\n"
    assert ext.cdl_devices(cdl, "INVx1_ASAP7_75t_R") == [
        ["nmos_rvt", "Y", "A", "VSS", 3], ["pmos_rvt", "Y", "A", "VDD", 3]]


def test_std_timing_json_has_three_corners_four_cells_7x7_monotonic():
    d = _data()
    assert d["source"]["commit"] == ext.SOURCE_COMMIT
    assert set(d["corners"]) == {"TT", "SS", "FF"}
    for c in d["corners"].values():
        assert set(c["cells"]) == {"BUFx4", "INVx1", "NAND2xp5", "NOR2xp33"}
        for cell in c["cells"].values():
            for arc in cell["arcs"].values():
                assert set(arc) == set(ext.TABLES)
                for tab in arc.values():
                    assert len(tab["index_1"]) == 7 and len(tab["index_2"]) == 7
                    assert len(tab["values"]) == 7
                    assert all(len(r) == 7 for r in tab["values"])
                    row = tab["values"][0]
                    assert all(a < b for a, b in zip(row, row[1:]))
    assert set(d["corners"]["TT"]["cells"]["NAND2xp5"]["arcs"]) == {"Y<-A", "Y<-B"}


def test_ss_slower_than_tt_slower_than_ff():
    d = _data()

    def v(c):
        return d["corners"][c]["cells"]["BUFx4"]["arcs"]["Y<-A"]["cell_rise"]["values"][3][3]
    assert v("SS") > v("TT") > v("FF")


# --------------------------------------------------------- Task 2: .lib --
def test_lookup_interpolates_and_extrapolates_linearly():
    tab = {"index_1": [0.0, 10.0], "index_2": [0.0, 10.0],
           "values": [[0.0, 10.0], [100.0, 110.0]]}
    assert write_lib.lookup(tab, 5, 5) == pytest.approx(55.0)
    assert write_lib.lookup(tab, 0, 20) == pytest.approx(20.0)      # ngoai suy tai
    assert write_lib.lookup(tab, 20, 0) == pytest.approx(200.0)     # ngoai suy slew


@pytest.mark.parametrize("corner", ["TT", "SS", "FF"])
def test_lib_marked_estimated_balanced_all_cells_with_pg_pins(corner):
    t = _text(corner)
    head = t[:600]
    assert "ESTIMATED - NOT CHARACTERIZED" in head
    assert t.count("{") == t.count("}")
    assert t.count("(") == t.count(")")
    pins = parse_lib_pins(t)
    assert set(pins) == set(cells.PORTS)
    for name in cells.PORTS:
        body = _cell_body(t, name)
        assert "ESTIMATED" in body
        for net in ("VDD", "VDDIO", "VSS"):
            assert f"pg_pin ({net})" in body


def test_lib_signal_pins_equal_ports_minus_supplies():
    pins = parse_lib_pins(_text())
    for name, ports in cells.PORTS.items():
        assert pins[name] == set(ports)          # pin + pg_pin = moi port
        sig = {p for p in pins[name] if p not in write_lib.SUPPLY}
        assert sig == set(ports) - set(write_lib.SUPPLY)


def _cell_body(t, name):
    body = t[t.index(f"cell ({name})"):]
    return body[:body.index("\n  }\n")]


def _pin_body(cell_body, pin):
    i = cell_body.index(f"pin ({pin})")
    depth = 0
    for k in range(cell_body.index("{", i), len(cell_body)):
        depth += {"{": 1, "}": -1}.get(cell_body[k], 0)
        if depth == 0:
            return cell_body[i:k]


def test_pad_directions_three_state_and_y_function():
    t = _text()
    bidir = _pin_body(_cell_body(t, "IO_BIDIR"), "PAD")
    assert "direction : inout;" in bidir and 'three_state : "!OE";' in bidir
    assert "timing_type : three_state_enable;" in bidir
    assert "timing_type : three_state_disable;" in bidir
    assert re.search(r'related_pin : "OE";', bidir)
    assert "is_pad : true;" in bidir
    assert "direction : output;" in _pin_body(_cell_body(t, "IO_OUT"), "PAD")
    assert "direction : input;" in _pin_body(_cell_body(t, "IO_IN"), "PAD")
    for n in ("IO_IN", "IO_BIDIR"):
        y = _pin_body(_cell_body(t, n), "Y")
        assert 'function : "PAD";' in y and "related_power_pin : VDD;" in y
    assert "pad_cell : true;" in _cell_body(t, "IO_CORNER")


def test_a_to_pad_monotonic_in_load_and_slew_and_slower_than_bare_nand():
    models, _ = _lib()
    d = _data()
    el = write_lib.electrical(models, "IO_BIDIR", d, "TT")
    slews = [5, 20, 80, 320]
    for kind in ("cell_rise", "cell_fall"):
        for s in slews:
            row = [write_lib.a_to_pad(d, "TT", el, s, c)[kind] for c in write_lib.PAD_LOADS]
            assert all(a < b for a, b in zip(row, row[1:])), (kind, s)
        col = [write_lib.a_to_pad(d, "TT", el, s, 1000)[kind] for s in slews]
        assert all(a < b for a, b in zip(col, col[1:])), kind
    nand = d["corners"]["TT"]["cells"]["NAND2xp5"]["arcs"]["Y<-A"]["cell_fall"]
    bare = write_lib.lookup(nand, 20, nand["index_2"][-1])
    assert write_lib.a_to_pad(d, "TT", el, 20, 0)["cell_rise"] > bare


def test_driver_fins_come_from_the_model():
    """Nhan doi nfin cua PMOS tang ra (gate PG) trong mo hinh -> R_P giam mot
    nua, C_PG tang gap doi: so lieu lay tu mo hinh, khong viet cung."""
    models, _ = _lib()
    d = _data()
    m2 = copy.copy(models["IO_BIDIR"])
    m2.devices = [dataclasses.replace(x, nfin=2 * x.nfin) if x.g == "PG" else x
                  for x in models["IO_BIDIR"].devices]
    models2 = dict(models, IO_BIDIR=m2)
    el1 = write_lib.electrical(models, "IO_BIDIR", d, "TT")
    el2 = write_lib.electrical(models2, "IO_BIDIR", d, "TT")
    assert el2["R_P"] == pytest.approx(el1["R_P"] / 2)
    assert el2["C_PG"] == pytest.approx(el1["C_PG"] * 2)
    assert el2["R_N"] == pytest.approx(el1["R_N"])
    a = write_lib.a_to_pad(d, "TT", el1, 20, 20000)["cell_rise"]
    b = write_lib.a_to_pad(d, "TT", el2, 20, 20000)["cell_rise"]
    assert a != pytest.approx(b)

    def stage(el):      # phan cua tang ra o tai 20 pF
        return write_lib.K_DELAY * el["R_P"] * 20000
    assert stage(el2) == pytest.approx(stage(el1) / 2)


def test_lib_text_is_deterministic():
    assert write_lib.lib_text(_lib()[0], "TT", _data()) == _text("TT")
