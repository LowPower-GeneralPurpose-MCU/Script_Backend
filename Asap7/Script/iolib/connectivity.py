"""Noi dien chi qua kim loai / via / LIG (khong qua transistor).

Dung de test generator: hai nhan khac ten khong duoc chung net (chap), va
mot hinh can noi (gate ESD) phai cung net voi rail.  Khong thay Calibre LVS.
"""
import klayout.db as db

from .layers import PIN_OF

# Cap lop noi nhau khi chong len nhau.
CONNECT = {
    ("LISD", "V0"), ("LIG", "V0"), ("GATE", "LIG"),
    ("V0", "M1"), ("M1", "V1"), ("V1", "M2"),
}


def _nodes(model):
    regions = {}
    for b in model.boxes:
        regions.setdefault(b.layer, db.Region()).insert(
            db.Box(b.x0, b.y0, b.x1, b.y1))
    # GCUT cat gate poly: phan GATE nam duoi GCUT khong con dan dien (gate khong
    # cham dai LIG rail o y -8..8 / 262..278).
    if "GATE" in regions and "GCUT" in regions:
        regions["GATE"] = regions["GATE"].merged() - regions["GCUT"].merged()
    nodes = []
    for layer, r in regions.items():
        for poly in r.merged().each():
            nodes.append((layer, poly))
    return nodes


def _union_find(nodes):
    parent = list(range(len(nodes)))

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    for i, (la, pa) in enumerate(nodes):
        ra = db.Region(pa)
        for j in range(i + 1, len(nodes)):
            lb, pb = nodes[j]
            if (la, lb) in CONNECT or (lb, la) in CONNECT:
                if not ra.interacting(db.Region(pb)).is_empty():
                    parent[find(i)] = find(j)
    return find


def _locate(nodes, find, layer, x, y):
    probe = db.Region(db.Box(x - 1, y - 1, x + 1, y + 1))
    for i, (la, poly) in enumerate(nodes):
        if la == layer and not db.Region(poly).interacting(probe).is_empty():
            return find(i)
    raise LookupError(f"khong co hinh {layer} tai ({x}, {y})")


def nets_by_label(model):
    """{ten nhan: so net}; loi neu mot ten roi vao hai net (ho)."""
    nodes = _nodes(model)
    find = _union_find(nodes)
    out = {}
    for t in model.labels:
        net = _locate(nodes, find, PIN_OF[t.layer], t.x, t.y)
        if t.text in out and out[t.text] != net:
            raise AssertionError(f"nhan {t.text} nam tren hai net khac nhau")
        out[t.text] = net
    return out


def net_at(model, layer, x, y):
    nodes = _nodes(model)
    find = _union_find(nodes)
    return _locate(nodes, find, layer, x, y)
