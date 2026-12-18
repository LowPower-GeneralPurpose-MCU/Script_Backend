"""Mo hinh -> CDL.  `stubs` = cell std khong co .SUBCKT trong CDL cua PDK
(vd TAPCELL): cell chi co hinh, khong co linh kien.
`extern` = {cell: [chan theo .SUBCKT]} cua cell nam trong CDL khac (std cell
cua PDK): chi dung de sap thu tu chan, khong sinh .SUBCKT.

Cell khong linh kien (stub, hoac model khong co Device va moi con cung khong
linh kien: IO_CORNER, IO_FILL*, IO_VSS ...) KHONG duoc goi bang dong X: Calibre
LVS bo cell layout khong co linh kien (hinh cua no gop vao cell cha), con dong
X tro toi .SUBCKT rong thi o lai trong source -> "missing instance" (Calibre
2026-12-18, Xtap0 TAPCELL cua ESD_N_TEST).  .SUBCKT cua cell khong linh kien
chi con khi chinh no la cell goc duoc yeu cau (thu vien liet ke moi cell)."""


def deviceless_cells(models, stubs=None, skip=()):
    """Tap ten cell khong co linh kien nao (ke ca trong cac con): moi stub, va
    moi model khong co Device ma moi con (tru `skip`) cung khong linh kien.
    Cell `extern` (std cell PDK) va cell la khong co trong `models` coi la co
    linh kien."""
    empty = set(stubs or {})
    skip = set(skip)
    memo = {}

    def is_empty(name):
        if name in empty:
            return True
        if name not in models:
            return False
        if name not in memo:
            m = models[name]
            memo[name] = not m.devices and all(
                i.cell in skip or is_empty(i.cell) for i in m.insts)
        return memo[name]

    return empty | {n for n in models if n not in skip and is_empty(n)}


def cdl_text(models, top, stubs=None, extern=None, skip=()):
    """`top`: ten cell hoac danh sach ten (nhieu cell goc, moi .SUBCKT mot lan).
    `skip`: cell chi co hinh (vd bond pad): khong sinh .SUBCKT va bo cac dong X
    tro toi no, LVS coi la hinh phang cua cell cha."""
    stubs = stubs or {}
    skip = set(skip)
    ports_of = {name: m.ports for name, m in models.items()}
    ports_of.update(extern or {})
    ports_of.update(stubs)
    order = []

    def visit(name):
        if name in order or name not in models or name in skip:
            return
        for i in models[name].insts:
            visit(i.cell)
        order.append(name)

    tops = [top] if isinstance(top, str) else list(top)
    for t in tops:
        visit(t)
    empty = deviceless_cells(models, stubs, skip)

    out = ["* asap7_iolib - sinh boi Asap7/Script/iolib, khong sua tay"]
    for name in order:
        if name in empty and name not in tops:
            continue
        m = models[name]
        out.append(f".SUBCKT {m.name} {' '.join(m.ports)}")
        for d in m.devices:
            out.append(d.cdl())
        for i in m.insts:
            if i.cell in skip or i.cell in empty:
                continue
            if i.cell not in ports_of:
                raise KeyError(f"{i.name}: khong biet chan cua cell {i.cell}")
            nets = [i.net(p) for p in ports_of[i.cell]]
            out.append(f"X{i.name} {' '.join(nets)} {i.cell}")
        out += [".ENDS", ""]
    return "\n".join(out)


def write_cdl(path, models, top, stubs=None, extern=None, skip=()):
    with open(path, "w", newline="\n") as f:
        f.write(cdl_text(models, top, stubs, extern, skip))
