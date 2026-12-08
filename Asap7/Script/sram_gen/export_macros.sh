#!/bin/bash
# Chep macro OpenFinRAM moi nhat vao run_workspace/mcu_v2/macros/ cho flow MCU:
#   sram_x256x32x1  (--num-wls 128 --num-data-bits 32) = 1024 x 32, thay srambank_256x4x32
#   sram_x128x20x1  (--num-wls 64  --num-data-bits 20) =  512 x 20, thay srambank_128x4x20
#
# Usage:  bash export_macros.sh              # chep + git commit/push LEF/LIB/report
#         PUSH_GDS=1 bash export_macros.sh   # push ca GDS (~1.5 MB / macro)
#         NO_PUSH=1 bash export_macros.sh    # chi chep, khong git
#         OFR_DIR=/path/to/OpenFinRAM bash export_macros.sh
#
# Moi macro:
#   macros/<m>.raw.lef  LEF goc OpenFinRAM (1x)
#   macros/<m>.lef      LEF da snap luoi 0.001 + SYMMETRY (prep_ofr_lef.py)
#   macros/<m>.4x.lef   ban x4 (chi dung khi MCU_SCALE=4)
#   macros/<m>.lib      Liberty TT: OpenFinRAM uoc luong + so do Spectre (spice/annotate_lib.py)
#   macros/<m>.lib.est  Liberty goc OpenFinRAM (uoc luong, --skip-characterization)
#   macros/<m>.gds      layout that (bitcell array + ctrl_decode)
#   macros/<m>.report.txt  bao cao LEF (chan/layer, x-range M5, OBS) + GDS cell list

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../../.." && pwd)"                 # Script_Backend
OFR_DIR=${OFR_DIR:-$HOME/Desktop/OpenFinRAM}
RES="$OFR_DIR/build/results"
DEST="$REPO/Asap7/run_workspace/mcu_v2/macros"
PREP="$REPO/Asap7/run_workspace/mcu_v2/innovus/scripts/prep_ofr_lef.py"
MASTERS=${MASTERS:-"sram_x256x32x1 sram_x128x20x1"}
mkdir -p "$DEST"

missing=""
for m in $MASTERS; do
  d=$(ls -dt "$RES"/${m}_* 2>/dev/null | head -1)
  if [ -z "$d" ] || [ ! -f "$d/$m.lef" ] || [ ! -f "$d/$m.gds" ]; then
    echo "THIEU $m trong $RES (chay run_openfinram.sh truoc)"; missing="$missing $m"; continue
  fi
  echo "== $m <- $d"
  cp "$d/$m.lef" "$DEST/$m.raw.lef"
  cp "$d/$m.lib" "$DEST/$m.lib"
  # .lib OpenFinRAM moi -> bo .est cu, ghi so do Spectre (run TT PASS moi nhat
  # trong spice_runs/) vao leakage / internal_power / clk->Q
  rm -f "$DEST/$m.lib.est"
  python3 "$HERE/spice/annotate_lib.py" "$DEST/$m.lib" \
    || echo "CANH BAO: $m.lib van la uoc luong (chua co run Spectre PASS: bash spice/run_spice.sh $m)"
  cp "$d/$m.gds" "$DEST/$m.gds"
  # Chap chan trong GDS macro (vd vdd/vss/D[i] chung net 2026-12-07) lan ra ca
  # chip qua LVS BOX -> chan ngay o day.  Can: pip install --user klayout
  python3 "$HERE/check_macro_short.py" "$DEST/$m.gds" --low
  case $? in
    0) ;;
    1) echo "LOI: $m.gds co chan bi chap - KHONG dung macro nay cho mcu_v2"; missing="$missing $m(chap)" ;;
    *) echo "CANH BAO: khong kiem tra duoc chap cho $m.gds (thieu klayout?)" ;;
  esac
  {
    echo "source: $d"; ls -la "$d"
    python3 "$PREP" "$DEST/$m.raw.lef" "$DEST/$m.lef" --grid 0.001
    python3 "$PREP" "$DEST/$m.raw.lef" "$DEST/$m.4x.lef" --grid 0.004 --scale 4 | head -3
    # Abstract chi tiet tu GDS (mcu_v2 doc <m>.abs.lef truoc): can python gdstk
    python3 "$(dirname "$PREP")/ofr_lef_abstract.py" "$DEST/$m.raw.lef" "$DEST/$m.gds" "$DEST/$m.abs.lef"       || echo "KHONG sinh duoc $m.abs.lef (pip install --user gdstk)"
    echo "== GDS"
    python3 - "$DEST/$m.gds" <<'PY'
import sys
try:
    import gdstk
except ImportError:
    print("(khong co module gdstk - bo qua liet ke cell)"); sys.exit(0)
lib = gdstk.read_gds(sys.argv[1])
print("unit %g m, precision %g m" % (lib.unit, lib.precision))
tops = lib.top_level()
print("top cell:", [c.name for c in tops])
names = sorted(c.name for c in lib.cells)
print("so cell:", len(names))
for key in ("sram_cell_6t_122", "ctrl_decode", "ctrl_decode_with_filler", "stacked_colgrp"):
    hit = [n for n in names if n.startswith(key)]
    print("  %-24s %s" % (key, hit[:6] if hit else "KHONG CO"))
for t in tops:
    bb = t.bounding_box()
    print("bbox %s:" % t.name, bb)
    memo = {}
    def count(c, name):
        if c.name == name:
            return 1
        if c.name not in memo:
            n = 0
            for r in c.references:
                k = r.repetition.size if r.repetition is not None and r.repetition.size else 1
                if not isinstance(r.cell, str):
                    n += k * count(r.cell, name)
            memo[c.name] = n
        return memo[c.name]
    print("so bitcell sram_cell_6t_122 trong %s: %d" % (t.name, count(t, "sram_cell_6t_122")))
PY
  } > "$DEST/$m.report.txt" 2>&1
  sed -n '1,40p' "$DEST/$m.report.txt" | grep -E "MACRO|RECT da snap|chan tren|OBS|x-range M5|top cell|ctrl_decode|bitcell|KHONG" 
done

[ -n "$NO_PUSH" ] && exit 0
cd "$REPO" || exit 1
git add -f Asap7/run_workspace/mcu_v2/macros/*.lef Asap7/run_workspace/mcu_v2/macros/*.lib \
          Asap7/run_workspace/mcu_v2/macros/*.lib.est Asap7/run_workspace/mcu_v2/macros/*.report.txt 2>/dev/null
[ -n "$PUSH_GDS" ] && git add -f Asap7/run_workspace/mcu_v2/macros/*.gds
git commit -q -m "mcu_v2: OpenFinRAM macros ($MASTERS)" && git pull --rebase -q && git push -q \
  && echo "Da push macros" || echo "Commit/push loi (hoac khong co gi moi), kiem tra git status"
[ -n "$missing" ] && echo "CHUA CO:$missing" && exit 1
exit 0
