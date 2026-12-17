"""Duong dan PDK ASAP7 dung chung cho iolib."""
import os
from pathlib import Path

HERE = Path(__file__).resolve().parent
ASAP7 = HERE.parents[1]  # .../Script_Backend/Asap7


def std_gds(vt="R"):
    """GDS std cell ASAP7 (vt = "R" hoac "L").

    Thu lan luot: bien moi truong IOLIB_STD_GDS_<vt>, submodule tren may Linux
    (Asap7/asap7/asap7sc7p5t_28/GDS), ban clone tren may Windows.
    """
    name = f"asap7sc7p5t_28_{vt}_220121a.gds"
    candidates = [
        os.environ.get(f"IOLIB_STD_GDS_{vt}", ""),
        str(ASAP7 / "asap7" / "asap7sc7p5t_28" / "GDS" / name),
        str(Path("D:/GITHUB_PROJECT/asap7sc7p5t_28/GDS") / name),
    ]
    for c in candidates:
        if c and Path(c).is_file():
            return Path(c)
    raise FileNotFoundError(
        f"khong thay {name}; dat IOLIB_STD_GDS_{vt}=<duong dan>. Da thu: "
        + ", ".join(c for c in candidates if c))


def std_cdl(vt="R"):
    """CDL LVS cua std cell ASAP7 (vt = "R" hoac "L"); thu lan luot: bien moi
    truong IOLIB_STD_CDL_<vt>, submodule, ban clone tren may Windows."""
    name = f"asap7sc7p5t_28_{vt}.cdl"
    candidates = [
        os.environ.get(f"IOLIB_STD_CDL_{vt}", ""),
        str(ASAP7 / "asap7" / "asap7sc7p5t_28" / "CDL" / "LVS" / name),
        str(Path("D:/GITHUB_PROJECT/asap7sc7p5t_28/CDL/LVS") / name),
    ]
    for c in candidates:
        if c and Path(c).is_file():
            return Path(c)
    raise FileNotFoundError(
        f"khong thay {name}; dat IOLIB_STD_CDL_{vt}=<duong dan>. Da thu: "
        + ", ".join(c for c in candidates if c))
