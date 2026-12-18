"""Noi dien chi qua kim loai / via / LIG (khong qua transistor).

Dung de test generator: hai nhan khac ten khong duoc chung net (chap), va
mot hinh can noi (gate ESD) phai cung net voi rail.  Khong thay Calibre LVS.

Trich net bang klayout LayoutToNetlist (C++), nen chay nhanh ca khi cell co
hang tram nghin via (mang V9 duoi bond pad).  `flatten` tra ve mot CellModel
phang gom ca hinh std cell lay tu GDS cua PDK, de kiem noi dien cell co
instance.
"""
import klayout.db as db

from .layers import DBU_UM, LAYERS, PIN_OF
from .model import CellModel

# Cap lop noi nhau khi chong len nhau.
CONNECT = {
    ("LISD", "V0"), ("LIG", "V0"), ("GATE", "LIG"),
    ("V0", "M1"), ("M1", "V1"), ("V1", "M2"),
    ("M2", "V2"), ("V2", "M3"), ("M3", "V3"), ("V3", "M4"),
    ("M4", "V4"), ("V4", "M5"), ("M5", "V5"), ("V5", "M6"),
    ("M6", "V6"), ("V6", "M7"), ("M7", "V7"), ("V7", "M8"),
    ("M8", "V8"), ("V8", "M9"), ("M9", "V9"), ("V9", "Pad"),
}

_REV = {v: k for k, v in LAYERS.items()}
_STD_LAYOUTS = {}
_STD_SHAPES = {}


# ---------------------------------------------------------------- flatten --
def _std_layout(path):
    path = str(path)
    if path not in _STD_LAYOUTS:
        ly = db.Layout()
        ly.read(path)
        _STD_LAYOUTS[path] = ly
    return _STD_LAYOUTS[path]


def _std_shapes(path, name):
    """({lop: [(x0, y0, x1, y1)]}, [(lop nhan, x, y, text)]) cua std cell, toa do
    cell, da trai phang."""
    key = (str(path), name)
    if key in _STD_SHAPES:
        return _STD_SHAPES[key]
    ly = _std_layout(path)
    cell = ly.cell(name)
    if cell is None:
        raise KeyError(f"cell {name} khong co trong models va GDS std cell")
    boxes, texts = {}, []
    for li in ly.layer_indexes():
        info = ly.get_info(li)
        lname = _REV.get((info.layer, info.datatype))
        if lname is None:
            continue
        if lname in PIN_OF:
            it = cell.begin_shapes_rec(li)
            while not it.at_end():
                s = it.shape()
                if s.is_text():
                    p = it.trans() * db.Point(s.text_trans.disp)
                    texts.append((lname, p.x, p.y, s.text_string))
                it.next()
            continue
        out = []
        for poly in db.Region(cell.begin_shapes_rec(li)).each():
            if poly.is_box():
                b = poly.bbox()
                out.append((b.left, b.bottom, b.right, b.top))
            else:
                for t in poly.decompose_trapezoids(db.Polygon.TD_simple):
                    b = t.bbox()
                    out.append((b.left, b.bottom, b.right, b.top))
        if out:
            boxes[lname] = out
    _STD_SHAPES[key] = (boxes, texts)
    return boxes, texts


def flatten(models, top, std_gds_path=None, *, std_labels=True, thin=None):
    """CellModel phang cua models[top]: moi hinh / nhan cua cell con duoc doi
    sang he toa do top (co lat / xoay), cell khong co trong `models` duoc lay
    tu GDS std cell.  Ten nhan cua cell con: chan duoc noi (Inst.nets) doi
    thanh ten net cua cha, ten con lai them tien to `ten_inst/`.

    std_labels=False: bo nhan cua std cell / TAPCELL lay tu GDS PDK (chi con
    nhan cua cell trong `models`), de tap nhan cua cell phang bang tap port.
    thin: {lop: n}: chi giu hinh thu 0, n, 2n, ... cua lop do trong moi cell
    (vd {"V9": 1000}: mang ~10k via V9 duoi moi soc bond pad con ~10 via, van
    noi M9 voi Pad) de thu vong nhieu cell khong phai trai hang trieu hinh."""
    thin = thin or {}
    t = models[top]
    out = CellModel(top, t.width, t.height, list(t.ports))

    def put(layer, x0, y0, x1, y1, trans):
        b = db.Box(x0, y0, x1, y1).transformed(trans)
        out.box(layer, b.left, b.bottom, b.right, b.top)

    def walk(name, trans, mapping, prefix):
        if name in models:
            m = models[name]
            seen = {}
            for b in m.boxes:
                n = seen[b.layer] = seen.get(b.layer, -1) + 1
                if b.layer not in thin or n % thin[b.layer] == 0:
                    put(b.layer, b.x0, b.y0, b.x1, b.y1, trans)
            for lb in m.labels:
                p = trans * db.Point(lb.x, lb.y)
                out.label(lb.layer, p.x, p.y, mapping.get(lb.text, prefix + lb.text))
            for i in m.insts:
                child = {port: mapping.get(net, prefix + net) for port, net in i.nets}
                walk(i.cell, trans * i.trans(), child, prefix + i.name + "/")
            return
        if std_gds_path is None:
            raise KeyError(f"cell {name} khong co trong models va khong co GDS std cell")
        boxes, texts = _std_shapes(std_gds_path, name)
        for layer, rects in boxes.items():
            for r in rects:
                put(layer, *r, trans)
        for layer, x, y, text in (texts if std_labels else ()):
            p = trans * db.Point(x, y)
            out.label(layer, p.x, p.y, mapping.get(text, prefix + text))

    walk(top, db.Trans(), {}, "")
    return out


# ------------------------------------------------------------- extraction --
class _Extraction:
    """Trich net mot lan cho mot model (cache theo model)."""

    def __init__(self, model):
        ly = db.Layout()
        ly.dbu = DBU_UM
        cell = ly.create_cell("X")
        self.li = {}
        needed = {la for pair in CONNECT for la in pair} | {"GCUT"}
        for name in needed:
            self.li[name] = ly.layer(*LAYERS[name])
        for b in model.boxes:
            if b.layer not in self.li:
                continue
            cell.shapes(self.li[b.layer]).insert(db.Box(b.x0, b.y0, b.x1, b.y1))
        self.ly = ly   # giu song: cell/region tro vao layout nay
        self.cell = cell
        l2n = db.LayoutToNetlist(db.RecursiveShapeIterator(ly, cell, []))
        self.regions = {n: l2n.make_layer(i, n) for n, i in self.li.items()}
        # GCUT cat gate poly: phan GATE nam duoi GCUT khong con dan dien (gate
        # khong cham dai LIG rail o y -8..8 / 262..278).
        gate = self.regions["GATE"] - self.regions["GCUT"]
        l2n.register(gate, "GATE_CUT")
        self.regions["GATE"] = gate
        for layer in {la for pair in CONNECT for la in pair}:
            l2n.connect(self.regions[layer])     # hinh cung lop cham nhau thi noi
        for a, b in CONNECT:
            l2n.connect(self.regions[a], self.regions[b])
        l2n.extract_netlist()
        self.l2n = l2n
        self._iso = {}
        self._on = {}

    def _nets_on(self, layer):
        """[(cluster id, bbox, Region)] cac net co hinh tren `layer`.  Khong dung
        LayoutToNetlist.probe_net: no tra None cho nhieu diem nam trong hinh."""
        if layer not in self._on:
            reg = self.regions[layer]
            items = []
            for n in self.l2n.netlist().top_circuit().each_net():
                r = self.l2n.shapes_of_net(n, reg, True)
                if not r.is_empty():
                    items.append((n.cluster_id, r.bbox(), r))
            self._on[layer] = items
        return self._on[layer]

    def net_at(self, layer, x, y):
        if layer not in self.regions:
            raise LookupError(f"lop {layer} khong tham gia noi dien")
        pt = db.Box(x - 1, y - 1, x + 1, y + 1)
        probe = db.Region(pt)
        for cid, bb, r in self._nets_on(layer):
            if bb.overlaps(pt) or bb.touches(pt):
                if not r.interacting(probe).is_empty():
                    return cid
        # Hinh co lap (khong cham gi): LayoutToNetlist khong tao net cho no.
        flat = db.Region(self.cell.shapes(self.li[layer])).merged()
        if layer == "GATE":
            flat = flat - db.Region(self.cell.shapes(self.li["GCUT"])).merged()
        hits = flat.interacting(probe)
        if hits.is_empty():
            raise LookupError(f"khong co hinh {layer} tai ({x}, {y})")
        key = (layer, str(next(hits.each()).bbox()))
        return self._iso.setdefault(key, 10 ** 9 + len(self._iso))


_CACHE = []   # [(model, so box, so nhan, _Extraction)], toi da 4 muc


def _extract(model):
    sig = (len(model.boxes), len(model.labels))
    for m, s, ext in _CACHE:
        if m is model and s == sig:
            return ext
    ext = _Extraction(model)
    _CACHE.append((model, sig, ext))
    del _CACHE[:-4]
    return ext


def nets_by_label(model):
    """{ten nhan: so net}; loi neu mot ten roi vao hai net (ho)."""
    ext = _extract(model)
    out = {}
    for t in model.labels:
        net = ext.net_at(PIN_OF[t.layer], t.x, t.y)
        if t.text in out and out[t.text] != net:
            raise AssertionError(f"nhan {t.text} nam tren hai net khac nhau")
        out[t.text] = net
    return out


def net_at(model, layer, x, y):
    return _extract(model).net_at(layer, x, y)


def net_region(model, probe_layer, x, y, layer):
    """db.Region (da merge) cac hinh tren `layer` cua net chua diem (x, y) tren
    `probe_layer` (vd nhan M5_PIN -> lop M5).  Dung de lay hinh chan cho LEF."""
    ext = _extract(model)
    cid = ext.net_at(probe_layer, x, y)
    for n in ext.l2n.netlist().top_circuit().each_net():
        if n.cluster_id == cid:
            return ext.l2n.shapes_of_net(n, ext.regions[layer], True).merged()
    # hinh co lap (khong cham gi): chi chinh no, va chi khi cung lop
    if probe_layer != layer:
        return db.Region()
    flat = db.Region(ext.cell.shapes(ext.li[layer])).merged()
    return flat.interacting(db.Region(db.Box(x - 1, y - 1, x + 1, y + 1)))
