"""Mo hinh -> CDL.  `stubs` = cell std khong co .SUBCKT trong CDL cua PDK
(vd TAPCELL): sinh .SUBCKT rong de LVS khop, nhu v2lvs.tcl cua mcu_v2.
`extern` = {cell: [chan theo .SUBCKT]} cua cell nam trong CDL khac (std cell
cua PDK): chi dung de sap thu tu chan, khong sinh .SUBCKT."""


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

    for t in ([top] if isinstance(top, str) else top):
        visit(t)
    used_stubs = []
    for name in order:
        for i in models[name].insts:
            if i.cell in stubs and i.cell not in used_stubs:
                used_stubs.append(i.cell)

    out = ["* asap7_iolib - sinh boi Asap7/Script/iolib, khong sua tay"]
    for s in used_stubs:
        out += [f".SUBCKT {s} {' '.join(stubs[s])}", ".ENDS", ""]
    for name in order:
        m = models[name]
        out.append(f".SUBCKT {m.name} {' '.join(m.ports)}")
        for d in m.devices:
            out.append(d.cdl())
        for i in m.insts:
            if i.cell in skip:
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
