"""check_iolib tren output that (PASS) va tren ban sao bi pha tung cho (FAIL)."""
import re
import shutil

import klayout.db as db

from iolib import check_iolib
from iolib.layers import LAYERS
from iolib.tests.test_gen_iolib import _gen

FILES = ("asap7_iolib.lef", "asap7_iolib.gds", "asap7_iolib.cdl",
         "asap7_iolib_TT.lib", "asap7_iolib_SS.lib", "asap7_iolib_FF.lib")


def _copy(tmp_path):
    d, _ = _gen("a")
    for f in FILES:
        shutil.copy(d / f, tmp_path / f)
    return tmp_path


def _edit(path, old, new, count=1):
    t = path.read_text()
    assert old in t, old
    path.write_text(t.replace(old, new, count), newline="\n")


def _macro_span(text, name):
    i = text.index(f"MACRO {name}\n")
    return i, text.index(f"END {name}\n", i)


def test_generated_library_passes():
    d, _ = _gen("a")
    assert check_iolib.check(d) == []


def test_grid_warnings_only_on_non_lef_layers():
    d, _ = _gen("a")
    w = check_iolib.grid_warnings(d)
    for cell, layers in w.items():
        assert not set(layers) & set(check_iolib.STRICT_LAYERS), cell


def test_missing_lef_pin_is_caught(tmp_path):
    d = _copy(tmp_path)
    p = d / "asap7_iolib.lef"
    t = p.read_text()
    a, b = _macro_span(t, "IO_IN")
    body = re.sub(r"  PIN Y\n.*?  END Y\n", "", t[a:b], flags=re.S)
    assert body != t[a:b]
    p.write_text(t[:a] + body + t[b:], newline="\n")
    errs = check_iolib.check(d)
    assert any(e.startswith("IO_IN:") and "LEF" in e for e in errs), errs


def test_off_grid_lef_number_is_caught(tmp_path):
    d = _copy(tmp_path)
    p = d / "asap7_iolib.lef"
    t = p.read_text()
    a, b = _macro_span(t, "IO_IN")
    body = t[a:b].replace(" 119.880 ", " 119.8805 ", 1)
    assert body != t[a:b]
    p.write_text(t[:a] + body + t[b:], newline="\n")
    errs = check_iolib.check(d)
    assert any("119.8805" in e and "luoi" in e for e in errs), errs


def test_moved_ring_stripe_is_caught(tmp_path):
    d = _copy(tmp_path)
    p = d / "asap7_iolib.lef"
    t = p.read_text()
    a, b = _macro_span(t, "IO_FILL2")
    old = "RECT 0.000 74.000 8.640 75.000 ;"
    assert old in t[a:b]
    body = t[a:b].replace(old, "RECT 0.000 74.100 8.640 75.100 ;")
    p.write_text(t[:a] + body + t[b:], newline="\n")
    errs = check_iolib.check(d)
    assert any(e.startswith("IO_FILL2: ring LEF") for e in errs), errs


def test_half_ring_stripe_is_caught_in_lef(tmp_path):
    """Soc chi dai toi giua cell: mep phai thieu mot doan."""
    d = _copy(tmp_path)
    p = d / "asap7_iolib.lef"
    t = p.read_text()
    a, b = _macro_span(t, "IO_FILL4")
    old = "RECT 0.000 80.000 17.280 81.000 ;"
    assert old in t[a:b]
    body = t[a:b].replace(old, "RECT 0.000 80.000 8.640 81.000 ;")
    p.write_text(t[:a] + body + t[b:], newline="\n")
    errs = check_iolib.check(d)
    assert any(e.startswith("IO_FILL4:") and "mep trai" in e for e in errs), errs


def test_renamed_cdl_port_is_caught(tmp_path):
    d = _copy(tmp_path)
    _edit(d / "asap7_iolib.cdl", ".SUBCKT IO_OUT PAD A ", ".SUBCKT IO_OUT PAD AX ")
    errs = check_iolib.check(d)
    assert any(e.startswith("IO_OUT: port CDL") for e in errs), errs


def test_missing_lib_pin_is_caught(tmp_path):
    d = _copy(tmp_path)
    p = d / "asap7_iolib_SS.lib"
    t = p.read_text()
    i = t.index("cell (IO_IN)")
    j = t.index("pin (Y)", i)
    p.write_text(t[:j] + "pin (Y_GONE)" + t[j + len("pin (Y)"):], newline="\n")
    errs = check_iolib.check(d)
    assert any(e.startswith("IO_IN:") and "asap7_iolib_SS.lib" in e for e in errs), errs


def _rewrite_gds(d, fn):
    p = d / "asap7_iolib.gds"
    ly = db.Layout()
    ly.read(str(p))
    fn(ly)
    opts = db.SaveLayoutOptions()
    opts.format = "GDS2"
    ly.write(str(p), opts)


def test_missing_gds_label_and_cut_gds_ring_are_caught(tmp_path):
    d = _copy(tmp_path)

    def mutate(ly):
        cell = ly.cell("IO_BIDIR")
        li = ly.find_layer(*LAYERS["M5_PIN"])
        for s in list(cell.shapes(li).each(db.Shapes.STexts)):
            if s.text_string == "OE":
                s.delete()
        fill = ly.cell("IO_FILL1")
        m8 = ly.find_layer(*LAYERS["M8"])
        victims = [s for s in fill.shapes(m8).each() if s.bbox().bottom == 74 * 4000]
        assert len(victims) == 1
        b = victims[0].bbox()
        victims[0].box = db.Box(b.left, b.bottom, b.right // 2, b.top)
    _rewrite_gds(d, mutate)
    errs = check_iolib.check(d)
    assert any(e.startswith("IO_BIDIR: nhan GDS") for e in errs), errs
    assert any(e.startswith("IO_FILL1: M8 GDS") for e in errs), errs


def test_cli_exit_code(tmp_path, capsys):
    d, _ = _gen("a")
    assert check_iolib.main(["check_iolib", str(d)]) == 0
    assert "PASS" in capsys.readouterr().out
    bad = _copy(tmp_path)
    _edit(bad / "asap7_iolib.cdl", ".SUBCKT IO_OUT PAD A ", ".SUBCKT IO_OUT PAD AX ")
    assert check_iolib.main(["check_iolib", str(bad)]) == 1
