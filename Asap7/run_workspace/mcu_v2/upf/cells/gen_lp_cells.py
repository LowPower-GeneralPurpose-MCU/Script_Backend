#!/usr/bin/env python3
"""Sinh Liberty (TT/SS/FF) + LEF 1x cho 3 cell low-power TU LAM cua mcu_v2.

ASAP7 7.5T (asap7sc7p5t_28) KHONG co cell power switch, isolation hay
always-on, nen mien PD_ACC (upf/top_soc.upf) dung 3 cell mo hinh nay:

  HDRSWx1_ASAP7_75t_R  header switch PMOS VDD -> VDDV, kem buffer chuoi
                       NSLEEPIN -> NSLEEPOUT (ack).  NSLEEPIN = 1 la DONG.
  ISOLOx1_ASAP7_75t_R  isolation clamp 0 : Y = A & !ISO
  ISOHIx1_ASAP7_75t_R  isolation clamp 1 : Y = A | ISO

DAY LA MO HINH VIET TAY, KHONG DAC TRUNG TU SPICE:
  - bang tre la cong thuc tuyen tinh (d0 + a*slew + R*C) nhan he so goc,
    cung bac voi AND2x2 / BUFx2 cua ASAP7, du de Genus/Innovus chay va de
    timing qua 71 cell isolation + chuoi ack co y nghia dinh huong;
  - khong co internal_power, khong co dc_current / bang Ron cho Voltus;
  - LEF chi co chan (khong OBS, khong GDS): Calibre DRC/LVS se coi chung la
    hop den.  Muon tape-out phai ve layout that va dac trung lai.

Chay lai sau khi sua thong so:
    python3 gen_lp_cells.py            (ghi vao thu muc chua script)
Cac file sinh ra nam trong git; project_config.tcl doc thang.
"""

import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))

# ---------------------------------------------------------------------------
# Hinh hoc ASAP7 7.5T, don vi um, ti le 1x (tech LEF 1000 dbu/um)
# ---------------------------------------------------------------------------
SITE = "asap7sc7p5t"      # ten site trong asap7sc7p5t_28_R_1x_220121a.lef
SITE_W = 0.054
ROW_H = 0.270
RAIL_HW = 0.009           # rail M1 rong 0.018, tam o y = 0 va y = ROW_H
PIN_W = 0.018             # M1 min width
PIN_Y0, PIN_Y1 = 0.063, 0.207   # chan M1 doc, dai 0.144 (> AREA 0.000666)

# Goc: ten, P/V/T, he so tre so voi TT.  Ten file khop mcu_corner_lib_list
# (project_config.tcl thay "_TT_ccs_" -> "_SS_ccs_" / "_FF_ccs_").
CORNERS = [
    ("TT", 1.0, 0.70, 25, 1.00),
    ("SS", 1.0, 0.63, 100, 1.40),
    ("FF", 1.0, 0.77, 0, 0.75),
]
LIB_BASE = "asap7_lp_cells_RVT_{c}_ccs_hand"

SLEW_IDX = [5, 10, 20, 40, 80, 160, 320]                       # ps
LOAD_IDX = [0.72, 1.44, 2.88, 5.76, 11.52, 23.04, 46.08]       # fF

# so site, ham, cung thoi gian (chan vao, sense), d0 ps, R ps/fF, cap fF, leak nW
CELLS = {
    "ISOLOx1_ASAP7_75t_R": dict(
        sites=6, kind="iso", func="(A & !ISO)",
        arcs=[("A", "positive_unate"), ("ISO", "negative_unate")],
        d0=14.0, r=2.4, cap={"A": 0.55, "ISO": 0.60}, leak=0.020),
    "ISOHIx1_ASAP7_75t_R": dict(
        sites=6, kind="iso", func="(A | ISO)",
        arcs=[("A", "positive_unate"), ("ISO", "positive_unate")],
        d0=15.0, r=2.6, cap={"A": 0.55, "ISO": 0.60}, leak=0.020),
    "HDRSWx1_ASAP7_75t_R": dict(
        sites=16, kind="switch", func="NSLEEPIN",
        arcs=[("NSLEEPIN", "positive_unate")],
        d0=18.0, r=3.2, cap={"NSLEEPIN": 0.60}, leak=0.050),
}


def fmt_row(vals):
    return ", ".join("%.4f" % v for v in vals)


def table(name, d0, slope, r, k):
    rows = []
    for s in SLEW_IDX:
        rows.append(fmt_row([k * (d0 + slope * s + r * c) for c in LOAD_IDX]))
    body = ', \\\n            '.join('"%s"' % row for row in rows)
    return ("        %s (tmpl_7x7) {\n"
            "          values ( \\\n            %s);\n"
            "        }\n" % (name, body))


def timing_group(pin, sense, d0, r, k):
    out = ["      timing () {\n",
           '        related_pin : "%s";\n' % pin,
           "        timing_sense : %s;\n" % sense,
           "        timing_type : combinational;\n"]
    out.append(table("cell_rise", d0, 0.30, r, k))
    out.append(table("rise_transition", 6.0, 0.10, 2.0 * r, k))
    out.append(table("cell_fall", d0 * 0.9, 0.28, 0.9 * r, k))
    out.append(table("fall_transition", 5.0, 0.10, 1.8 * r, k))
    out.append("      }\n")
    return "".join(out)


def pg_pins_std():
    return ("    pg_pin (VDD) {\n      pg_type : primary_power;\n"
            "      voltage_name : VDD;\n    }\n"
            "    pg_pin (VSS) {\n      pg_type : primary_ground;\n"
            "      voltage_name : VSS;\n    }\n")


def cell_lib(name, c, k):
    w = c["sites"] * SITE_W
    out = ["  cell (%s) {\n" % name,
           "    area : %.5f;\n" % (w * ROW_H),
           "    cell_leakage_power : %.4f;\n" % c["leak"]]
    if c["kind"] == "iso":
        out.append("    is_isolation_cell : true;\n")
        out.append(pg_pins_std())
        for pin in ("A", "ISO"):
            attr = ("isolation_cell_data_pin" if pin == "A"
                    else "isolation_cell_enable_pin")
            out.append("    pin (%s) {\n      direction : input;\n"
                       "      capacitance : %.4f;\n"
                       "      related_power_pin : VDD;\n"
                       "      related_ground_pin : VSS;\n"
                       "      %s : true;\n    }\n" % (pin, c["cap"][pin], attr))
        out.append("    pin (Y) {\n      direction : output;\n"
                   '      function : "%s";\n'
                   '      power_down_function : "!VDD + VSS";\n'
                   "      related_power_pin : VDD;\n"
                   "      related_ground_pin : VSS;\n"
                   "      max_capacitance : %.2f;\n" % (c["func"], LOAD_IDX[-1]))
    else:
        # Header switch.  switch_function = dieu kien switch MO (mien bi cat
        # nguon) theo Liberty: NSLEEPIN = 0 -> mo.
        out.append("    switch_cell_type : coarse_grain;\n"
                   "    dont_use : true;\n"
                   "    dont_touch : true;\n")
        out.append("    pg_pin (VDD) {\n      pg_type : primary_power;\n"
                   "      voltage_name : VDD;\n      direction : input;\n    }\n"
                   "    pg_pin (VDDV) {\n      pg_type : internal_power;\n"
                   "      voltage_name : VDDV;\n      direction : output;\n"
                   '      switch_function : "!NSLEEPIN";\n'
                   '      pg_function : "VDD";\n    }\n'
                   "    pg_pin (VSS) {\n      pg_type : primary_ground;\n"
                   "      voltage_name : VSS;\n    }\n")
        out.append("    pin (NSLEEPIN) {\n      direction : input;\n"
                   "      switch_pin : true;\n"
                   "      capacitance : %.4f;\n"
                   "      related_power_pin : VDD;\n"
                   "      related_ground_pin : VSS;\n    }\n" % c["cap"]["NSLEEPIN"])
        out.append("    pin (NSLEEPOUT) {\n      direction : output;\n"
                   '      function : "%s";\n'
                   '      power_down_function : "!VDD + VSS";\n'
                   "      related_power_pin : VDD;\n"
                   "      related_ground_pin : VSS;\n"
                   "      max_capacitance : %.2f;\n" % (c["func"], LOAD_IDX[-1]))
    for pin, sense in c["arcs"]:
        out.append(timing_group(pin, sense, c["d0"], c["r"], k))
    out.append("    }\n  }\n")
    return "".join(out)


def write_lib(corner, proc, volt, temp, k):
    lib = LIB_BASE.format(c=corner)
    opc = "PVT_%sV_%dC" % (("%.2f" % volt).replace(".", "P"), temp)
    head = """/*
 * %(lib)s
 * MO HINH VIET TAY (upf/cells/gen_lp_cells.py) - KHONG dac trung tu SPICE.
 * Header switch + 2 cell isolation cho mien PD_ACC cua mcu_v2. Xem README.md.
 */
library (%(lib)s) {
  comment : "hand-made low-power cell models for ASAP7 7.5T, not characterized";
  delay_model : table_lookup;
  technology (cmos);
  time_unit : "1ps";
  voltage_unit : "1V";
  current_unit : "1mA";
  pulling_resistance_unit : "1kohm";
  leakage_power_unit : "1nW";
  capacitive_load_unit (1, ff);
  input_threshold_pct_rise : 50;
  input_threshold_pct_fall : 50;
  output_threshold_pct_rise : 50;
  output_threshold_pct_fall : 50;
  slew_lower_threshold_pct_rise : 10;
  slew_upper_threshold_pct_rise : 90;
  slew_lower_threshold_pct_fall : 10;
  slew_upper_threshold_pct_fall : 90;
  slew_derate_from_library : 1.0;
  nom_process : %(proc).1f;
  nom_voltage : %(volt).2f;
  nom_temperature : %(temp)d;
  operating_conditions (%(opc)s) {
    process : %(proc).1f;
    voltage : %(volt).2f;
    temperature : %(temp)d;
  }
  default_operating_conditions : %(opc)s;
  voltage_map (VDD, %(volt).2f);
  voltage_map (VDDV, %(volt).2f);
  voltage_map (VSS, 0.00);
  default_max_transition : 320;
  default_input_pin_cap : 0.5;
  default_output_pin_cap : 0;
  default_inout_pin_cap : 0.5;
  default_leakage_power_density : 0;
  default_cell_leakage_power : 0;
  default_fanout_load : 1;
  lu_table_template (tmpl_7x7) {
    variable_1 : input_net_transition;
    variable_2 : total_output_net_capacitance;
    index_1 ("%(si)s");
    index_2 ("%(li)s");
  }
""" % dict(lib=lib, proc=proc, volt=volt, temp=temp, opc=opc,
           si=", ".join(str(s) for s in SLEW_IDX),
           li=", ".join(str(l) for l in LOAD_IDX))
    body = "".join(cell_lib(n, c, k) for n, c in CELLS.items())
    path = os.path.join(HERE, lib + ".lib")
    with open(path, "w", newline="\n") as f:
        f.write(head + body + "}\n")
    return path


def rect(x0, y0, x1, y1):
    return "        RECT %.3f %.3f %.3f %.3f ;\n" % (x0, y0, x1, y1)


def lef_pin(name, direction, use, layer_rects, shape=None):
    out = ["  PIN %s\n" % name,
           "    DIRECTION %s ;\n" % direction,
           "    USE %s ;\n" % use]
    if shape:
        out.append("    SHAPE %s ;\n" % shape)
    out.append("    PORT\n")
    for layer, rects in layer_rects:
        out.append("      LAYER %s ;\n" % layer)
        out.extend(rects)
    out.append("    END\n  END %s\n" % name)
    return "".join(out)


def sig_rect(xc):
    return rect(xc - PIN_W / 2, PIN_Y0, xc + PIN_W / 2, PIN_Y1)


def write_lef():
    out = ["# asap7_lp_cells_1x.lef - MO HINH VIET TAY (gen_lp_cells.py), chi co\n"
           "# chan, khong OBS, khong GDS.  SITE %s cua std cell ASAP7 7.5T.\n" % SITE,
           "VERSION 5.8 ;\nBUSBITCHARS \"[]\" ;\nDIVIDERCHAR \"/\" ;\n\n"]
    for name, c in CELLS.items():
        w = c["sites"] * SITE_W
        out.append("MACRO %s\n  CLASS CORE ;\n  ORIGIN 0 0 ;\n"
                   "  FOREIGN %s 0 0 ;\n  SIZE %.3f BY %.3f ;\n"
                   "  SYMMETRY X Y ;\n  SITE %s ;\n" % (name, name, w, ROW_H, SITE))
        top_rail = [rect(0.0, ROW_H - RAIL_HW, w, ROW_H + RAIL_HW)]
        bot_rail = [rect(0.0, -RAIL_HW, w, RAIL_HW)]
        if c["kind"] == "iso":
            # chan M1 doc o x = 0.081 / 0.162 / 0.243 (cach nhau 0.081)
            out.append(lef_pin("A", "INPUT", "SIGNAL", [("M1", [sig_rect(0.081)])]))
            out.append(lef_pin("ISO", "INPUT", "SIGNAL", [("M1", [sig_rect(0.162)])]))
            out.append(lef_pin("Y", "OUTPUT", "SIGNAL", [("M1", [sig_rect(0.243)])]))
            out.append(lef_pin("VDD", "INOUT", "POWER", [("M1", top_rail)], "ABUTMENT"))
            out.append(lef_pin("VSS", "INOUT", "GROUND", [("M1", bot_rail)], "ABUTMENT"))
        else:
            # Rail M1 tren = VDDV (noi voi rail VDD_ACC cua row trong mien),
            # rail M1 duoi = VSS.  VDD luon song: thanh M2 ngang giua cell, noi
            # len stripe M3 VDD dat doc theo cot switch (Innovus KHOI 8B).
            # Chan enable o hai mep, thanh VDD tranh x cua chung.
            ym = ROW_H / 2.0
            out.append(lef_pin("NSLEEPIN", "INPUT", "SIGNAL", [("M1", [sig_rect(0.081)])]))
            out.append(lef_pin("NSLEEPOUT", "OUTPUT", "SIGNAL", [("M1", [sig_rect(w - 0.081)])]))
            out.append(lef_pin("VDD", "INOUT", "POWER",
                               [("M2", [rect(0.162, ym - 0.009, w - 0.162, ym + 0.009)])]))
            out.append(lef_pin("VDDV", "INOUT", "POWER", [("M1", top_rail)], "ABUTMENT"))
            out.append(lef_pin("VSS", "INOUT", "GROUND", [("M1", bot_rail)], "ABUTMENT"))
        out.append("END %s\n\n" % name)
    out.append("END LIBRARY\n")
    path = os.path.join(HERE, "asap7_lp_cells_1x.lef")
    with open(path, "w", newline="\n") as f:
        f.write("".join(out))
    return path


def main():
    paths = [write_lib(*c) for c in CORNERS]
    paths.append(write_lef())
    for p in paths:
        print("wrote", os.path.relpath(p))
    return 0


if __name__ == "__main__":
    sys.exit(main())
