"""Plan 2026-12-18 part2, Task 2-4: parse_ports, chip_top.v, chip_top.io."""
import copy
import re

import pytest

from conftest import parse_netlist


# ---------------------------------------------------------------- Task 2
def test_real_top_soc_ports(g, ports):
    d = {p[0]: p for p in ports}
    assert len(ports) == 28
    bits = g.expand(ports)
    assert len(bits) == 174
    assert sum(g.is_sdram(b) for b, _ in bits) == 56
    assert d["pad_in"] == ("pad_in", "input", 31, 0)
    assert d["sdram_dq_i"] == ("sdram_dq_i", "input", 15, 0)
    assert d["tdo"] == ("tdo", "output", None, None)


ANSI = """
module top_soc (
    input  wire        clk,   // input wire fake
    input  wire [3:0]  a, b,
    /* output wire fake2, */
    output wire        y,
    output wire [7:0]  z
);
endmodule
"""
NON_ANSI = """
module top_soc ( clk, a, b, y, z );
  input clk;
  input [3:0] a;
  input [3:0] b;
  output y;
  output [7:0] z;
  function f; input q; begin f = q; end endfunction
  wire w;
endmodule
"""


def test_non_ansi_equals_ansi_and_comments_ignored(g):
    pa = g.parse_ports(ANSI)
    assert pa == g.parse_ports(NON_ANSI)
    assert [p[0] for p in pa] == ["clk", "a", "b", "y", "z"]
    assert ("a", "input", 3, 0) in pa and ("b", "input", 3, 0) in pa


def test_parameterised_module_and_missing_module(g):
    t = ("module top_soc #(parameter W = 8, parameter H = (2)) "
         "(input wire k, output wire [1:0] o);\nendmodule")
    assert g.parse_ports(t) == [("k", "input", None, None), ("o", "output", 1, 0)]
    with pytest.raises(ValueError):
        g.parse_ports("module other (input a); endmodule")


# ---------------------------------------------------------------- Task 3
@pytest.fixture(scope="module")
def net(g, rows, ports, cports):
    return parse_netlist(g.verilog_text(rows, ports, cports))


def test_every_non_sdram_bit_on_exactly_one_pad_pin_and_core_by_name(g, ports, net):
    _, insts = net
    on_pads = [n for cell, pins in insts.values() if cell.startswith("IO_")
               for p, n in pins.items() if p in ("Y", "A", "OE")]
    want = [b for b, _ in g.expand(ports) if not g.is_sdram(b)]
    assert sorted(on_pads) == sorted(want)
    cell, core = insts["u_core"]
    assert cell == "top_soc"
    for name, *_ in ports:
        if not g.is_sdram(name):
            assert core[name] == name


def test_sdram_outputs_open_and_dq_i_tied_low(g, ports, net):
    _, insts = net
    core = insts["u_core"][1]
    cell, tie = insts[g.TIELO_INST]
    assert cell == "TIELOx1_ASAP7_75t_R" and set(tie) == {"L"}
    lo = tie["L"]
    for name, d, *_ in ports:
        if g.is_sdram(name) and d == "output":
            assert core[name] == ""
    dq = core["sdram_dq_i"].strip("{}").split(",")
    assert [x.strip() for x in dq] == [lo] * 16


def test_io_instances_have_exact_cell_pins_and_counts(g, rows, cports, net):
    _, insts = net
    io = {n: v for n, v in insts.items() if v[0].startswith("IO_")}
    for n, (cell, pins) in io.items():
        assert set(pins) == set(cports[cell]), n
        for s in g.SUPPLY_NETS:
            assert pins[s] == s
    cnt, want = {}, {"IO_CORNER": 4}
    for cell, _ in io.values():
        cnt[cell] = cnt.get(cell, 0) + 1
    for r in rows:
        want[r["pad_type"]] = want.get(r["pad_type"], 0) + 1
    assert cnt == want


def test_csv_and_netlist_agree(g, rows, net):
    pdir, insts = net
    for r in rows:
        cell, pins = insts[r["inst"]]
        assert cell == r["pad_type"]
        if "PAD" in pins:
            assert pins["PAD"] == r["signal"]
        for pin, col in g.PIN_COL.items():
            assert pins.get(pin, "") == r[col]
    sig = {r["signal"]: g.CHIP_DIR[r["pad_type"]] for r in rows
           if r["pad_type"] in g.SIGNAL_TYPES}
    sig.update({s: "inout" for s in g.SUPPLY_NETS})
    assert pdir == sig


@pytest.mark.parametrize("change", ["dup_bit", "missing_bit", "sdram_bit", "y_is_output", "dup_inst"])
def test_bad_csv_raises(g, rows, ports, cports, change):
    rs = copy.deepcopy(rows)
    bidir = [i for i, r in enumerate(rs) if r["pad_type"] == "IO_BIDIR"]
    i, j = bidir[0], bidir[1]
    if change == "dup_bit":
        rs[j]["y"] = rs[i]["y"]
    elif change == "missing_bit":
        k = next(k for k, r in enumerate(rs) if r["pad_type"] == "IO_IN")
        gone = rs.pop(k)
        for r in rs:
            if r["side"] == gone["side"] and r["order"] > gone["order"]:
                r["order"] -= 1
    elif change == "sdram_bit":
        rs[i]["y"] = "sdram_dq_i[0]"
    elif change == "y_is_output":
        rs[i]["y"] = rs[i]["a"]
    elif change == "dup_inst":
        rs[j]["inst"] = rs[i]["inst"]
    with pytest.raises(ValueError):
        g.verilog_text(rs, ports, cports)


# ---------------------------------------------------------------- Task 4
@pytest.mark.parametrize("n", range(0, 18))
def test_offsets_fit_die_with_fillers(g, n):
    offs = g.pad_offsets(n)
    gaps = g.gaps(n)
    assert len(gaps) == n + 1
    edges = [g.CORNER] + [x for o in offs for x in (o, o + g.PAD_W)] + [g.DIE - g.CORNER]
    assert edges == sorted(edges)
    for o in offs:
        assert o % g.GRID == 0
        assert g.CORNER <= o and o + g.PAD_W <= g.DIE - g.CORNER
    width = {"IO_FILL4": 4 * g.GRID, "IO_FILL2": 2 * g.GRID, "IO_FILL1": g.GRID}
    total = n * g.PAD_W + sum(width[c] for gp in gaps for c in g.fillers(gp))
    assert total == g.SPAN == 1028160
    if n == 17:
        assert all(gp == 0 for gp in gaps)


def test_eighteen_pads_on_a_side_raises(g, rows, ports, cports):
    with pytest.raises(ValueError):
        g.pad_offsets(18)
    rs = copy.deepcopy(rows)
    k = next(k for k, r in enumerate(rs) if r["side"] == "E" and r["pad_type"] == "IO_BIDIR")
    gone = rs[k]
    for r in rs:
        if r["side"] == "E" and r["order"] > gone["order"]:
            r["order"] -= 1
    gone["side"], gone["order"] = "S", 17
    with pytest.raises(ValueError, match="khong vua"):
        g.verilog_text(rs, ports, cports)


def test_io_file_blocks_orientation_and_order(g, rows):
    text = g.io_text(rows)
    assert "version = 3" in text and "io_order = default" in text
    blocks = dict(re.findall(r"^    \((\w+)\n(.*?)^    \)", text, re.M | re.S))
    insts = re.findall(r'name="(\w+)"', text)
    assert len(insts) == 70 and len(set(insts)) == 70
    for key, block, orient in g.CORNERS:
        assert re.findall(r'name="(\w+)" orientation=(\w+)', blocks[block]) == \
            [(f"u_corner_{key}", orient)]
    for side, rs in g.by_side(rows).items():
        got = re.findall(r'name="(\w+)" offset=([\d.]+) orientation=(\w+)',
                         blocks[g.SIDE_BLOCK[side]])
        assert [x[0] for x in got] == [r["inst"] for r in rs]
        assert {x[2] for x in got} == {g.SIDE_ORIENT[side]}
        assert [round(float(x[1]) * 1000) for x in got] == g.pad_offsets(len(rs))


def test_generate_deterministic_and_committed_outputs_current(g, tmp_path):
    a = g.generate(out_dir=tmp_path / "a")
    b = g.generate(out_dir=tmp_path / "b")
    for pa, pb in zip(a, b):
        assert pa.read_bytes() == pb.read_bytes()
        committed = g.HERE / pa.name
        # autocrlf co the doi ban checkout sang CRLF: so sanh sau khi bo \r
        assert committed.read_bytes().replace(b"\r\n", b"\n") == pa.read_bytes(), \
            f"{pa.name} trong repo cu: chay lai gen_chip_top.py"


def test_iolib_lef_matches_cells_ports_and_sizes(g, cports):
    lef = g.lef_macros()
    assert set(lef) == set(cports)
    for name, pins in cports.items():
        assert sorted(lef[name]["pins"]) == sorted(pins), name
    assert lef["IO_CORNER"]["size"] == (g.CORNER, g.CORNER)
    for name in ("IO_IN", "IO_OUT", "IO_BIDIR", "IO_VDD", "IO_VDDIO", "IO_VSS"):
        assert lef[name]["size"] == (g.PAD_W, g.CORNER)
    for cell, w in (("IO_FILL1", 1), ("IO_FILL2", 2), ("IO_FILL4", 4)):
        assert lef[cell]["size"] == (w * g.GRID, g.CORNER)
