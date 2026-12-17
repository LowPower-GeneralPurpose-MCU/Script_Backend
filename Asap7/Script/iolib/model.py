"""Mo hinh cell chung: moi writer (GDS, CDL, sau nay LEF/.lib) doc tu day."""
from dataclasses import dataclass, field

from .layers import LAYERS


@dataclass(frozen=True)
class Box:
    layer: str
    x0: int
    y0: int
    x1: int
    y1: int

    def __post_init__(self):
        if self.layer not in LAYERS:
            raise ValueError(f"lop la: {self.layer}")
        if not (self.x0 < self.x1 and self.y0 < self.y1):
            raise ValueError(f"hop rong: {self}")


@dataclass(frozen=True)
class Label:
    layer: str
    x: int
    y: int
    text: str


@dataclass(frozen=True)
class Device:
    name: str
    model: str
    d: str
    g: str
    s: str
    b: str
    nfin: int

    def cdl(self):
        return (f"{self.name} {self.d} {self.g} {self.s} {self.b} {self.model}"
                f" w={27 * self.nfin}n l=20n nfin={self.nfin}")


@dataclass(frozen=True)
class Inst:
    """Instance cell con.  Phep bien doi giong GDS: lat MX (y -> -y quanh y = 0)
    truoc, xoay `rot` do nguoc chieu kim dong ho (boi 90), roi dich (x, y).
    Cell cao H lat MX phai dat o y = mep tren cua no (kieu std cell hang le)."""
    cell: str
    name: str
    x: int
    y: int
    nets: tuple  # ((port, net), ...)
    mirror: bool = False
    rot: int = 0

    def __post_init__(self):
        if self.rot not in (0, 90, 180, 270):
            raise ValueError(f"rot phai la 0/90/180/270: {self.rot}")

    def trans(self):
        import klayout.db as db
        return db.Trans(self.rot // 90, self.mirror, self.x, self.y)

    def net(self, port):
        for p, n in self.nets:
            if p == port:
                return n
        raise KeyError(f"{self.name}: khong noi chan {port}")


@dataclass
class CellModel:
    name: str
    width: int
    height: int
    ports: list
    boxes: list = field(default_factory=list)
    labels: list = field(default_factory=list)
    devices: list = field(default_factory=list)
    insts: list = field(default_factory=list)

    def box(self, layer, x0, y0, x1, y1):
        self.boxes.append(Box(layer, x0, y0, x1, y1))

    def label(self, layer, x, y, text):
        if layer not in LAYERS:
            raise ValueError(f"lop la: {layer}")
        self.labels.append(Label(layer, x, y, text))

    def on(self, layer):
        return [b for b in self.boxes if b.layer == layer]
