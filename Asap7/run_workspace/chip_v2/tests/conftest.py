import importlib.util
import re
from pathlib import Path

import pytest

CHIP_DIR = Path(__file__).resolve().parents[1]


def _load():
    spec = importlib.util.spec_from_file_location("gen_chip_top", CHIP_DIR / "gen_chip_top.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


@pytest.fixture(scope="session")
def g():
    return _load()


@pytest.fixture(scope="session")
def ports(g):
    return g.parse_ports(g.DEFAULT_TOP_SOC.read_text(encoding="utf-8"))


@pytest.fixture(scope="session")
def rows(g):
    return g.read_csv(g.DEFAULT_CSV)


@pytest.fixture(scope="session")
def cports(g):
    return g.cell_ports()


def parse_netlist(text):
    """Parser don gian cua netlist cau truc: -> (ports{name: dir}, insts{name: (cell, {pin: net})})."""
    text = re.sub(r"//[^\n]*", "", text)
    body = text[text.index(");") + 2:text.index("endmodule")]
    pdir = {}
    for d, n in re.findall(r"^\s*(input|output|inout)\s+(\w+)\s*;", body, re.M):
        pdir[n] = d
    insts = {}
    for cell, name, conns in re.findall(r"^\s*(\w+)\s+(\w+)\s*\((.*?)\)\s*;", body, re.M | re.S):
        if cell in ("wire", "input", "output", "inout"):
            continue
        pins = {}
        for pin, net in re.findall(r"\.(\w+)\(([^()]*)\)", conns):
            pins[pin] = net.strip()
        insts[name] = (cell, pins)
    return pdir, insts
