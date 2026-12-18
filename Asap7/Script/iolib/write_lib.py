"""Mo hinh -> Liberty .lib UOC LUONG (ESTIMATED - NOT CHARACTERIZED) cho iolib.

Khong co mo phong SPICE nao.  Timing ghep tu bang NLDM cua std cell ASAP7
(std_timing.json, tach tu thu vien CCS boi extract_std_timing.py) cong mot uoc
luong RC cho tang ra va bond pad.  Khong dung lam ket luan signoff (spec muc 8).

Mo hinh (don vi Liberty cua ASAP7: ps, fF, kohm -> kohm * fF = ps):
  * C_FIN  = C_in(INVx1.A) / so fin cua INVx1 (n + p)       dien dung gate / fin
  * R_FIN  = R_inv * nfin, R_inv = (do doc cell_rise|fall INVx1 theo tai o slew
             nho nhat) / 0.69                                dien tro kenh / fin
  * so fin lay tu CellModel.devices cua chinh cell: drain PAD (ESD + tang ra) cho
    dien dung tiep giap C_J_RATIO * C_FIN / fin, gate PG / NG cho tai cua
    NAND2 / NOR2, fin PMOS (gate PG) / NMOS (gate NG) cho R tang ra
  * bond pad: dien tich lop Pad + M9 cua IO_BONDPAD * C_AREA (fF / um^2)
  * PAD -> Y     : bang BUFx4 A -> Y
  * A -> PAD     : PAD len  = NAND2.cell_fall(slew, C_PG) + 0.69 R_P (C_L + C_self)
                   PAD xuong = NOR2.cell_rise(slew, C_NG) + 0.69 R_N (C_L + C_self)
                   transition = max(2.2 R (C_L + C_self), transition tang truoc)
  * OE -> PAD    : three_state_enable / three_state_disable (IO_BIDIR)
Bang tra ngoai khoang (tai PG ~280 fF >> 46 fF cua NAND2xp5) duoc ngoai suy
tuyen tinh tu hai diem cuoi.
"""
import json
from pathlib import Path

from . import cells
from .layers import DBU_UM

HERE = Path(__file__).resolve().parent
DATA = HERE / "std_timing.json"
CORNERS = ("TT", "SS", "FF")
BANNER = "ESTIMATED - NOT CHARACTERIZED"

K_DELAY = 0.69            # 50 % cua dap ung RC
K_SLEW = 2.2              # 10..90 % cua dap ung RC
C_J_RATIO = 0.5           # uoc luong: C tiep giap drain / fin = 0.5 C gate / fin
C_AREA = 0.01             # fF / um^2, Pad + M9 toi de (uoc luong, chua trich)
PAD_LOADS = (100.0, 500.0, 1000.0, 2000.0, 5000.0, 10000.0, 20000.0)   # fF
MAX_TRANSITION = 320.0
SIGNAL_CELLS = ("IO_IN", "IO_OUT", "IO_BIDIR")
SUPPLY = ("VDD", "VDDIO", "VSS")


# ------------------------------------------------------------------ bang --
def load_data(path=DATA):
    return json.loads(Path(path).read_text())


def _interp(xs, x):
    """(i, t) de gia tri = v[i] + t (v[i+1] - v[i]); t ngoai [0, 1] = ngoai suy."""
    if x <= xs[0]:
        i = 0
    elif x >= xs[-1]:
        i = len(xs) - 2
    else:
        i = max(k for k in range(len(xs) - 1) if xs[k] <= x)
    return i, (x - xs[i]) / (xs[i + 1] - xs[i])


def lookup(tab, slew, load):
    """Tra bang NLDM (index_1 = slew, index_2 = tai), noi suy song tuyen tinh,
    ngoai suy tuyen tinh ngoai khoang."""
    i, s = _interp(tab["index_1"], slew)
    j, t = _interp(tab["index_2"], load)
    v = tab["values"]

    def row(r):
        return v[r][j] + t * (v[r][j + 1] - v[r][j])
    return row(i) + s * (row(i + 1) - row(i))


def _arc(corner, cell, arc):
    return corner["cells"][cell]["arcs"][arc]


def _pin_cap(corner, cell, pin):
    return corner["cells"][cell]["pins"][pin]


def per_fin(data, corner):
    """(C_FIN fF, R_FIN_N kohm*fin, R_FIN_P kohm*fin) tu INVx1 cua corner."""
    c = data["corners"][corner]
    dev = data["devices"]["INVx1"]
    nfin_n = sum(d[4] for d in dev if d[0].startswith("nmos"))
    nfin_p = sum(d[4] for d in dev if d[0].startswith("pmos"))
    c_fin = _pin_cap(c, "INVx1", "A") / (nfin_n + nfin_p)
    arc = _arc(c, "INVx1", "Y<-A")

    def slope(tab):
        x, v = tab["index_2"], tab["values"][0]
        return (v[-1] - v[-2]) / (x[-1] - x[-2])
    r_p = slope(arc["cell_rise"]) / K_DELAY * nfin_p
    r_n = slope(arc["cell_fall"]) / K_DELAY * nfin_n
    return c_fin, r_n, r_p


# ------------------------------------------------------ so lieu tu mo hinh --
def _fins(m, **match):
    return sum(d.nfin for d in m.devices
               if all(getattr(d, k) == v for k, v in match.items()))


def _fins_kind(m, kind, **match):
    return sum(d.nfin for d in m.devices if d.model.startswith(kind)
               and all(getattr(d, k) == v for k, v in match.items()))


def bondpad_area_um2(models):
    """Dien tich lop Pad + M9 cua bond pad (um^2), tinh tu hinh cua mo hinh."""
    pad = models[cells.PADCELL]
    um = 1 / DBU_UM
    return sum((b.x1 - b.x0) * (b.y1 - b.y0) for b in pad.boxes
               if b.layer in ("Pad", "M9")) / (um * um)


def electrical(models, name, data, corner):
    """So lieu dien cua cell tin hieu `name` o `corner`: dict C_self, C_PG, C_NG,
    R_P, R_N (fF / kohm)."""
    m = models[name]
    c_fin, r_n, r_p = per_fin(data, corner)
    out = {"C_FIN": c_fin,
           "C_self": C_AREA * bondpad_area_um2(models)
           + C_J_RATIO * c_fin * _fins(m, d="PAD")}
    pg, ng = _fins(m, g="PG"), _fins(m, g="NG")
    if pg:
        out.update(C_PG=c_fin * pg, C_NG=c_fin * ng,
                   R_P=r_p / _fins_kind(m, "pmos", g="PG"),
                   R_N=r_n / _fins_kind(m, "nmos", g="NG"))
    return out


# --------------------------------------------------------------- cung PAD --
def _out_stage(r, c_self, load, t_pre, tr_pre):
    tau = r * (load + c_self)
    return t_pre + K_DELAY * tau, max(K_SLEW * tau, tr_pre)


def a_to_pad(data, corner, el, slew, load):
    """{"cell_rise", "cell_fall", "rise_transition", "fall_transition"} (ps) cua
    A -> PAD tai (slew vao, tai PAD)."""
    c = data["corners"][corner]
    nand, nor = _arc(c, "NAND2xp5", "Y<-A"), _arc(c, "NOR2xp33", "Y<-A")
    # A len: PG xuong (NAND fall) -> PMOS mo -> PAD len
    t, tr = lookup(nand["cell_fall"], slew, el["C_PG"]), \
        lookup(nand["fall_transition"], slew, el["C_PG"])
    rise, rtr = _out_stage(el["R_P"], el["C_self"], load, t, tr)
    # A xuong: NG len (NOR rise) -> NMOS mo -> PAD xuong
    t, tr = lookup(nor["cell_rise"], slew, el["C_NG"]), \
        lookup(nor["rise_transition"], slew, el["C_NG"])
    fall, ftr = _out_stage(el["R_N"], el["C_self"], load, t, tr)
    return {"cell_rise": rise, "cell_fall": fall,
            "rise_transition": rtr, "fall_transition": ftr}


def oe_to_pad(data, corner, el, slew, load):
    """(enable, disable): enable = dict 4 bang nhu a_to_pad (PAD tu Z ve muc
    cua A); disable = {"cell_rise": 0 -> Z, "cell_fall": 1 -> Z}."""
    c = data["corners"][corner]
    nand_b, nor_b = _arc(c, "NAND2xp5", "Y<-B"), _arc(c, "NOR2xp33", "Y<-B")
    inv = _arc(c, "INVx1", "Y<-A")
    c_nor_b = _pin_cap(c, "NOR2xp33", "B")
    # OE len, A = 1: NAND.B len -> PG xuong -> PAD len
    t, tr = lookup(nand_b["cell_fall"], slew, el["C_PG"]), \
        lookup(nand_b["fall_transition"], slew, el["C_PG"])
    rise, rtr = _out_stage(el["R_P"], el["C_self"], load, t, tr)
    # OE len, A = 0: INV xuong -> OE_n xuong -> NOR.B: NG len -> PAD xuong
    ti = lookup(inv["cell_fall"], slew, c_nor_b)
    si = lookup(inv["fall_transition"], slew, c_nor_b)
    t = ti + lookup(nor_b["cell_rise"], si, el["C_NG"])
    tr = lookup(nor_b["rise_transition"], si, el["C_NG"])
    fall, ftr = _out_stage(el["R_N"], el["C_self"], load, t, tr)
    enable = {"cell_rise": rise, "cell_fall": fall,
              "rise_transition": rtr, "fall_transition": ftr}
    # OE xuong: PMOS tat qua NAND.B (PG len), NMOS tat qua INV -> NOR.B (NG xuong)
    off_p = lookup(nand_b["cell_rise"], slew, el["C_PG"])
    ti = lookup(inv["cell_rise"], slew, c_nor_b)
    si = lookup(inv["rise_transition"], slew, c_nor_b)
    off_n = ti + lookup(nor_b["cell_fall"], si, el["C_NG"])
    disable = {"cell_rise": off_n, "cell_fall": off_p}
    return enable, disable


# ------------------------------------------------------------- van ban --
def _fmt(v):
    return f"{v:.4f}"


def _list(xs):
    return '"' + ", ".join(_fmt(x) for x in xs) + '"'


def _table(kind, template, slews, loads, fn, ind):
    rows = [", ".join(_fmt(fn(s, l)) for l in loads) for s in slews]
    body = (", \\\n" + ind + "  ").join(f'"{r}"' for r in rows)
    return [f"{ind}{kind} ({template}) {{",
            f"{ind}  index_1 ({_list(slews)});",
            f"{ind}  index_2 ({_list(loads)});",
            f"{ind}  values ( \\\n{ind}  {body} \\\n{ind}  );",
            f"{ind}}}"]


def _timing(related, sense, ttype, tables, template, slews, loads, ind):
    out = [f"{ind}timing () {{", f'{ind}  related_pin : "{related}";']
    if sense:
        out.append(f"{ind}  timing_sense : {sense};")
    out.append(f"{ind}  timing_type : {ttype};")
    for kind, fn in tables:
        out += _table(kind, template, slews, loads, fn, ind + "  ")
    out.append(f"{ind}}}")
    return out


def _pg_pins(ind):
    out = []
    for net, typ in (("VDD", "primary_power"), ("VDDIO", "primary_power"),
                     ("VSS", "primary_ground")):
        out += [f"{ind}pg_pin ({net}) {{", f"{ind}  pg_type : {typ};",
                f'{ind}  voltage_name : "{net}";', f"{ind}}}"]
    return out


def _cell(models, name, data, corner):
    m = models[name]
    um = 1 / DBU_UM
    ind = "    "
    out = [f"  cell ({name}) {{",
           f'{ind}comment : "{BANNER}: timing from std-cell NLDM tables + RC estimate";',
           f"{ind}area : {m.width / um * m.height / um:.4f};",
           f"{ind}pad_cell : true;", f"{ind}dont_touch : true;", f"{ind}dont_use : true;"]
    out += _pg_pins(ind)
    if name not in SIGNAL_CELLS:
        return out + ["  }", ""]
    c = data["corners"][corner]
    el = electrical(models, name, data, corner)
    slews = c["cells"]["BUFx4"]["arcs"]["Y<-A"]["cell_rise"]["index_1"]
    has_rx, has_drv = name in ("IO_IN", "IO_BIDIR"), name in ("IO_OUT", "IO_BIDIR")
    buf_a = _pin_cap(c, "BUFx4", "A")
    pad_cap = el["C_self"] + (buf_a if has_rx else 0.0)
    pin_ind = ind + "  "
    # chan phia core
    if has_drv:
        cap_a = _pin_cap(c, "NAND2xp5", "A") + _pin_cap(c, "NOR2xp33", "A")
        out += [f"{ind}pin (A) {{", f"{pin_ind}direction : input;",
                f"{pin_ind}capacitance : {_fmt(cap_a)};",
                f"{pin_ind}max_transition : {_fmt(MAX_TRANSITION)};",
                f"{pin_ind}related_power_pin : VDDIO;", f"{pin_ind}related_ground_pin : VSS;",
                f"{ind}}}"]
    if name == "IO_BIDIR":
        cap_oe = _pin_cap(c, "NAND2xp5", "B") + _pin_cap(c, "INVx1", "A")
        out += [f"{ind}pin (OE) {{", f"{pin_ind}direction : input;",
                f"{pin_ind}capacitance : {_fmt(cap_oe)};",
                f"{pin_ind}max_transition : {_fmt(MAX_TRANSITION)};",
                f"{pin_ind}related_power_pin : VDDIO;", f"{pin_ind}related_ground_pin : VSS;",
                f"{ind}}}"]
    # PAD
    direction = {"IO_IN": "input", "IO_OUT": "output", "IO_BIDIR": "inout"}[name]
    out += [f"{ind}pin (PAD) {{", f"{pin_ind}direction : {direction};",
            f"{pin_ind}is_pad : true;", f"{pin_ind}capacitance : {_fmt(pad_cap)};",
            f"{pin_ind}related_power_pin : VDDIO;", f"{pin_ind}related_ground_pin : VSS;"]
    if has_rx:
        out.append(f"{pin_ind}max_transition : {_fmt(MAX_TRANSITION)};")
    if has_drv:
        out += [f'{pin_ind}function : "A";',
                f"{pin_ind}max_capacitance : {_fmt(PAD_LOADS[-1])};"]
        if name == "IO_BIDIR":
            out.append(f'{pin_ind}three_state : "!OE";')

        def a_fn(kind):
            return lambda s, l: a_to_pad(data, corner, el, s, l)[kind]
        kinds = ("cell_rise", "rise_transition", "cell_fall", "fall_transition")
        out += _timing("A", "positive_unate", "combinational",
                       [(k, a_fn(k)) for k in kinds], "io_pad_out", slews, PAD_LOADS,
                       pin_ind)
        if name == "IO_BIDIR":
            def en_fn(kind):
                return lambda s, l: oe_to_pad(data, corner, el, s, l)[0][kind]

            def dis_fn(kind):
                return lambda s, l: oe_to_pad(data, corner, el, s, l)[1][kind]
            out += _timing("OE", "positive_unate", "three_state_enable",
                           [(k, en_fn(k)) for k in kinds], "io_pad_out", slews,
                           PAD_LOADS, pin_ind)
            out += _timing("OE", "negative_unate", "three_state_disable",
                           [(k, dis_fn(k)) for k in ("cell_rise", "cell_fall")],
                           "io_pad_out", slews, PAD_LOADS, pin_ind)
    out.append(f"{ind}}}")
    # Y (bo nhan BUFx4, mien VDD)
    if has_rx:
        buf = c["cells"]["BUFx4"]["arcs"]["Y<-A"]
        loads = buf["cell_rise"]["index_2"]
        out += [f"{ind}pin (Y) {{", f"{pin_ind}direction : output;",
                f'{pin_ind}function : "PAD";',
                f"{pin_ind}max_capacitance : {_fmt(loads[-1])};",
                f"{pin_ind}related_power_pin : VDD;", f"{pin_ind}related_ground_pin : VSS;"]

        def b_fn(kind):
            return lambda s, l: lookup(buf[kind], s, l)
        out += _timing("PAD", "positive_unate", "combinational",
                       [(k, b_fn(k)) for k in ("cell_rise", "rise_transition",
                                               "cell_fall", "fall_transition")],
                       "io_core_out", slews, loads, pin_ind)
        out.append(f"{ind}}}")
    return out + ["  }", ""]


def lib_text(models, corner="TT", data=None):
    data = data or load_data()
    c = data["corners"][corner]
    v, temp = c["voltage"], c["temperature"]
    slews = c["cells"]["BUFx4"]["arcs"]["Y<-A"]["cell_rise"]["index_1"]
    core_loads = c["cells"]["BUFx4"]["arcs"]["Y<-A"]["cell_rise"]["index_2"]
    src = data["source"]
    c_fin, r_n, r_p = per_fin(data, corner)
    head = [
        "/*",
        f" * asap7_iolib_{corner}.lib - {BANNER}",
        " * Sinh boi Asap7/Script/iolib/write_lib.py tu mo hinh cell; khong sua tay.",
        " * Timing = bang NLDM cua std cell ASAP7 (BUFx4, INVx1, NAND2xp5, NOR2xp33)",
        f" * tu thu vien CCS {src['repo']} @ {src['commit']}",
        " * cong uoc luong RC cua tang ra va bond pad.  Chua characterize (SPICE):",
        " * KHONG dung lam ket luan signoff.",
        f" * Uoc luong o corner nay: C_FIN = {c_fin:.4f} fF, R_FIN_N = {r_n:.2f} kohm*fin,",
        f" * R_FIN_P = {r_p:.2f} kohm*fin, C_J = {C_J_RATIO} C_FIN / fin drain,"
        f" C_AREA = {C_AREA} fF/um^2.",
    ]
    if abs(c.get("simple_file_voltage", v) - v) > 1e-9:
        head.append(f" * Luu y: file SIMPLE cua PDK o corner nay khai nom_voltage "
                    f"{c['simple_file_voltage']} V (khac {v} V) - loi da biet cua PDK.")
    head += [" */", ""]
    lib = [
        f"library (asap7_iolib_{corner}) {{",
        f'  comment : "{BANNER}";',
        "  delay_model : table_lookup;",
        "  capacitive_load_unit (1,ff);",
        '  current_unit : "1mA";',
        '  leakage_power_unit : "1pW";',
        '  pulling_resistance_unit : "1kohm";',
        '  time_unit : "1ps";',
        '  voltage_unit : "1V";',
        f"  voltage_map (VDD, {v});",
        f"  voltage_map (VDDIO, {v});",
        "  voltage_map (VSS, 0);",
        "  input_threshold_pct_fall : 50;",
        "  input_threshold_pct_rise : 50;",
        "  output_threshold_pct_fall : 50;",
        "  output_threshold_pct_rise : 50;",
        "  slew_lower_threshold_pct_fall : 10;",
        "  slew_lower_threshold_pct_rise : 10;",
        "  slew_upper_threshold_pct_fall : 90;",
        "  slew_upper_threshold_pct_rise : 90;",
        "  slew_derate_from_library : 1;",
        "  nom_process : 1;",
        f"  nom_temperature : {temp:g};",
        f"  nom_voltage : {v};",
        f"  operating_conditions (PVT_{corner}) {{",
        "    process : 1;",
        f"    temperature : {temp:g};",
        f"    voltage : {v};",
        "  }",
        f"  default_operating_conditions : PVT_{corner};",
        "  lu_table_template (io_pad_out) {",
        "    variable_1 : input_net_transition;",
        "    variable_2 : total_output_net_capacitance;",
        f"    index_1 ({_list(slews)});",
        f"    index_2 ({_list(PAD_LOADS)});",
        "  }",
        "  lu_table_template (io_core_out) {",
        "    variable_1 : input_net_transition;",
        "    variable_2 : total_output_net_capacitance;",
        f"    index_1 ({_list(slews)});",
        f"    index_2 ({_list(core_loads)});",
        "  }",
        "",
    ]
    for name in cells.PORTS:
        lib += _cell(models, name, data, corner)
    lib.append("}")
    return "\n".join(head + lib) + "\n"


def write_libs(out_dir, models, data=None, corners=CORNERS):
    """Ghi asap7_iolib_<corner>.lib cho moi corner; tra ve danh sach duong dan."""
    data = data or load_data()
    out = []
    for c in corners:
        p = Path(out_dir) / f"asap7_iolib_{c}.lib"
        with open(p, "w", newline="\n") as f:
            f.write(lib_text(models, c, data))
        out.append(p)
    return out
