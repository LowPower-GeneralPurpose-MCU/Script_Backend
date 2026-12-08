#!/bin/bash
# Generate ASAP7 SRAM macros with OpenFinRAM (illustration only), using
# Cadence Genus in place of Synopsys dc_shell via ./dc_shell (shim).
#
# Usage (source Cadence + Calibre env first, like the Innovus flow):
#   bash run_openfinram.sh                 # default configs 128x32 and 64x20
#   bash run_openfinram.sh 128 32          # one config: <num-wls> <num-data-bits>
#   OFR_DIR=/path/to/OpenFinRAM bash run_openfinram.sh
#
# --num-wls N gives 2N wordlines (top cell sram_x<2N>x<bits>x1).
# OpenFinRAM exits 0 even if Genus/Innovus fail (decoder becomes a stub):
# always check the summary at the end.

SHIM_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OFR_DIR=${OFR_DIR:-$HOME/Desktop/OpenFinRAM}

chmod +x "$SHIM_DIR/dc_shell" "$SHIM_DIR/v2lvs"
sed -i 's/\r$//' "$SHIM_DIR/dc_shell" "$SHIM_DIR/v2lvs"

echo "== Kiem tra tool"
MISSING=""
for t in tcsh genus innovus v2lvs git cmake make g++; do
  if command -v "$t" >/dev/null 2>&1; then echo "  OK    $t"; else echo "  THIEU $t"; MISSING=1; fi
done
[ -z "$MISSING" ] || { echo "Thieu tool: source moi truong Cadence/Calibre (hoac cai tcsh) roi chay lai."; exit 1; }

if [ ! -d "$OFR_DIR" ]; then
  git clone --recursive https://github.com/shao-chien-lu/OpenFinRAM.git "$OFR_DIR" || exit 1
fi
cd "$OFR_DIR" || exit 1
git submodule update --init --recursive

# OpenFinRAM @751afff goi run_v2lvs() KHONG truyen file CDL nen dung mac dinh
# hard-code /home/s1111534/asap7/.../asap7sc7p5t_28_R.cdl (may tac gia) ->
# "v2lvs failed" -> khong co SPICE controller -> buoc LVS macro bi bo.  Tro mac
# dinh ve CDL ship trong repo (tech/cdl) roi build lai.
CDL_ABS="$OFR_DIR/build/tech/cdl/asap7sc7p5t_28_R.cdl"
if grep -q "/home/s1111534/asap7/asap7sc7p5t_28/CDL/LVS/asap7sc7p5t_28_R.cdl" include/innovus_tcl_generator.hpp; then
  sed -i "s#/home/s1111534/asap7/asap7sc7p5t_28/CDL/LVS/asap7sc7p5t_28_R.cdl#$CDL_ABS#g" include/innovus_tcl_generator.hpp
  rm -f build/OpenFinRAM
  echo "== Da sua duong dan CDL mac dinh -> $CDL_ABS (build lai)"
fi
# Ban va generator trong patches/ (xem dau moi file).  ofr_no_ctrl_dummy_rows:
# 2 hang dummy_vertical_6t122 quanh ctrl_decode lam chap vdd/vss/D[i] va sinh
# gate la (BAD DEVICE) -> LVS macro va LVS chip mcu_v2 INCORRECT (2026-12-07).
for p in "$SHIM_DIR"/patches/*.patch; do
  [ -f "$p" ] || continue
  if sed 's/\r$//' "$p" | git apply --reverse --check - 2>/dev/null; then
    echo "== Ban va da co: $(basename "$p")"
  elif sed 's/\r$//' "$p" | git apply - ; then
    rm -f build/OpenFinRAM
    echo "== Da ap ban va: $(basename "$p") (build lai)"
  else
    echo "LOI: khong ap duoc $(basename "$p") vao $OFR_DIR (src da bi sua tay?)"; exit 1
  fi
done
mkdir -p build && cd build || exit 1
[ -d tech ] || cp -r ../tech .
if [ ! -x ./OpenFinRAM ]; then
  cmake .. -DBUILD_TESTING=OFF || exit 1
  make -j"$(nproc)" || exit 1
fi

export PATH="$SHIM_DIR:$PATH"
echo "== dc_shell dang dung: $(command -v dc_shell)"

run_cfg() {
  echo "== Sinh macro --num-wls $1 --num-data-bits $2"
  ./OpenFinRAM --num-wls "$1" --num-data-bits "$2" --num-banks 1 --single-port \
               --skip-characterization 2>&1 | tee "run_$1x$2.log"
}

if [ $# -ge 2 ]; then
  run_cfg "$1" "$2"
else
  run_cfg 128 32   # ~ 256 wordline x 32 bit (srambank_256x4x32)
  run_cfg 64  20   # ~ 128 wordline x 20 bit (srambank_128x4x20)
fi

echo; echo "== Tong hop (can: netlist.v timing.sdc qor_report.txt)"
for d in tmp/syn_*;     do [ -d "$d" ] && echo "  $d: $(ls "$d" | tr '\n' ' ')"; done
echo "== Innovus (can: ctrl_decode.gds)"
for d in tmp/innovus_*; do [ -d "$d" ] && echo "  $d: $(ls "$d" | grep -E '\.gds|\.log' | tr '\n' ' ')"; done
echo "== GDS/LEF macro"
find results \( -name '*.gds' -o -name '*.lef' \) 2>/dev/null
echo "== Thu muc lam viec: $PWD"

# Gom log/tcl/netlist vao Script_Backend va push (NO_PUSH=1 de bo qua push)
OFR_DIR="$OFR_DIR" bash "$SHIM_DIR/collect_debug.sh"
