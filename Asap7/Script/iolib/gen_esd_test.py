"""Sinh hai cell ESD thu cho Calibre (spec muc 7, buoc 1):
  ESD_N_TEST = TAPCELL + GGNMOS NF finger (gate/source = VSS, drain = PAD)
  ESD_P_TEST = TAPCELL + GDPMOS NF finger (gate/source = VDD, drain = PAD)
Chay:  python -I Asap7/Script/iolib/gen_esd_test.py [thu_muc_ra]
Mac dinh ghi vao Asap7/asap7/iolib/test/.
"""
import sys
from pathlib import Path

if __package__ in (None, ""):
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
    from iolib.layers import NM
    from iolib.model import CellModel, Inst
    from iolib.mos import mos_row
    from iolib.pdk import ASAP7, std_gds
    from iolib.write_cdl import write_cdl
    from iolib.write_gds import write_gds
else:
    from .layers import NM
    from .model import CellModel, Inst
    from .mos import mos_row
    from .pdk import ASAP7, std_gds
    from .write_cdl import write_cdl
    from .write_gds import write_gds

NF = 8
TAP = "TAPCELL_ASAP7_75t_R"
TAP_W = 108 * NM
OUT = ASAP7 / "asap7" / "iolib" / "test"


def build(kind, nf):
    if kind == "n":
        row = mos_row(f"ESD_N{nf}", "n", nf, gate="VSS", drain="PAD",
                      source="VSS", rail_bot="VSS", rail_top="VDD",
                      gate_tie="bot")
    else:
        row = mos_row(f"ESD_P{nf}", "p", nf, gate="VDD", drain="PAD",
                      source="VDD", rail_bot="VSS", rail_top="VDD",
                      gate_tie="top")
    name = f"ESD_{kind.upper()}_TEST"
    top = CellModel(name, TAP_W + row.width, row.height,
                    ports=["PAD", "VDD", "VSS"])
    top.insts.append(Inst(TAP, "tap0", 0, 0, (("VDD", "VDD"), ("VSS", "VSS"))))
    top.insts.append(Inst(row.name, "esd0", TAP_W, 0,
                          tuple((p, p) for p in row.ports)))
    for t in row.labels:  # nhan o top de LVS co ten port
        top.label(t.layer, t.x + TAP_W, t.y, t.text)
    return {row.name: row, name: top}, name


def generate(out_dir=OUT):
    out_dir = Path(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    written = []
    for kind in ("n", "p"):
        models, top = build(kind, NF)
        gds = out_dir / f"{top}.gds"
        cdl = out_dir / f"{top}.cdl"
        write_gds(gds, top, models, std_gds("R"))
        write_cdl(cdl, models, top, stubs={TAP: ["VDD", "VSS"]})
        written += [gds, cdl]
    return written


if __name__ == "__main__":
    for p in generate(sys.argv[1] if len(sys.argv) > 1 else OUT):
        print(p)
