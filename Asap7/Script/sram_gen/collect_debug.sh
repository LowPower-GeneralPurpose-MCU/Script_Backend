#!/bin/bash
# Copy the debug files of the latest OpenFinRAM run into this repo
# (Asap7/Script/sram_gen/debug/<timestamp>/), then commit and push.
#
# Usage:  bash collect_debug.sh            # collect + git commit + push
#         NO_PUSH=1 bash collect_debug.sh  # collect only
#         OFR_DIR=/path/to/OpenFinRAM bash collect_debug.sh
#
# Large logs are cut to the first 300 + last 1500 lines. GDS is never copied.

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OFR_DIR=${OFR_DIR:-$HOME/Desktop/OpenFinRAM}
BUILD="$OFR_DIR/build"
[ -d "$BUILD/tmp" ] || { echo "Khong thay $BUILD/tmp"; exit 1; }

SYN=$(ls -dt "$BUILD"/tmp/syn_* 2>/dev/null | head -1)
INV=$(ls -dt "$BUILD"/tmp/innovus_* 2>/dev/null | head -1)
TS=$(basename "${SYN:-${INV:-run_$(date +%Y%m%d_%H%M%S)}}" | sed -E 's/^(syn|innovus)_//')
OUT="$HERE/debug/$TS"
mkdir -p "$OUT"

# copy_cut <src> <dst>: small files whole, big text files head+tail
copy_cut() {
  [ -f "$1" ] || return
  if [ "$(wc -l < "$1")" -gt 2000 ]; then
    { head -300 "$1"; echo; echo "... [cut $(wc -l < "$1") lines total] ..."; echo; tail -1500 "$1"; } > "$2"
  else
    cp "$1" "$2"
  fi
}

if [ -n "$SYN" ]; then
  mkdir -p "$OUT/syn"
  for f in syn_auto.tcl genus_shim.tcl syn_auto.log qor_report.txt genus_area.rpt timing.sdc netlist.v netlist.v.backup; do
    copy_cut "$SYN/$f" "$OUT/syn/$f"
  done
  for f in "$SYN"/genus_shim.log* "$SYN"/genus_shim.cmd*; do
    [ -f "$f" ] && copy_cut "$f" "$OUT/syn/$(basename "$f").txt"
  done
fi

if [ -n "$INV" ]; then
  mkdir -p "$OUT/innovus"
  for f in run.tcl Default.globals Default.view innovus.log v2lvs.log; do
    copy_cut "$INV/$f" "$OUT/innovus/$f"
  done
  ls -la "$INV" > "$OUT/innovus/ls.txt"
fi

# Moi dong ERROR cua log DAY DU (ban copy o tren bi cat giua) - run 19:15 bao
# "4 error(s)" nhung ban cat chi con 1 dong.
{
  for f in "$INV"/innovus.log* "$SYN"/*.log* "$BUILD"/run_*.log; do
    [ -f "$f" ] || continue
    echo "== $f"; grep -E '[*][*]ERROR|^Error|ERROR ' "$f" | sort | uniq -c | sort -rn | head -60
  done
} > "$OUT/errors.txt" 2>/dev/null
# LVS: moi lan ./OpenFinRAM tao 1 thu muc tmp/lvs_<ts> (moi cau hinh 1 cai) ->
# gom 4 thu muc moi nhat vao lvs/<ten>/.  Calibre ghi <cell>.lvs.report,
# <cell>.erc.summary, log_lvs.txt; _run_control.svrf cho biet SOURCE PATH
# (file SPICE co ton tai khong -> ghi vao source_check.txt).
for LVS in $(ls -dt "$BUILD"/tmp/lvs_* 2>/dev/null | head -4); do
  D="$OUT/lvs/$(basename "$LVS")"; mkdir -p "$D"
  for f in "$LVS"/log_lvs.txt "$LVS"/*.report "$LVS"/*.rep "$LVS"/*.summary "$LVS"/*.sum "$LVS"/_run_control.svrf; do
    [ -f "$f" ] && copy_cut "$f" "$D/$(basename "$f")"
  done
  ls -la "$LVS" > "$D/ls.txt"
  {
    for k in "LAYOUT PATH" "SOURCE PATH"; do
      p=$(grep -E "^$k" "$LVS/_run_control.svrf" 2>/dev/null | sed -E 's/^[A-Z ]+"([^"]*)".*/\1/')
      [ -z "$p" ] && continue
      case "$p" in /*) ap="$p" ;; *) ap="$LVS/$p" ;; esac
      if [ -f "$ap" ]; then echo "$k OK   $(ls -la "$ap")"; else echo "$k MISSING $p"; fi
    done
    grep -E '^INCLUDE' "$LVS/_run_control.svrf" 2>/dev/null | while read -r _ inc; do
      [ -f "$inc" ] && echo "INCLUDE OK   $inc" || echo "INCLUDE MISSING $inc"
    done
  } > "$D/source_check.txt"
done
for f in "$BUILD"/v2lvs.log "$INV"/v2lvs.log; do
  [ -f "$f" ] && copy_cut "$f" "$OUT/innovus/v2lvs.$(basename "$(dirname "$f")").log"
done

for f in "$BUILD"/run_*.log; do
  [ -f "$f" ] && copy_cut "$f" "$OUT/$(basename "$f")"
done
{
  echo "OFR_DIR=$OFR_DIR"; echo "SYN=$SYN"; echo "INV=$INV"
  echo "== results"; find "$BUILD/results" -maxdepth 3 \( -name '*.gds' -o -name '*.lef' -o -name '*.lib' \) -exec ls -la {} \; 2>/dev/null
  echo "== OpenFinRAM commit"; git -C "$OFR_DIR" log --oneline -1 2>/dev/null
  echo "== tools"; for t in genus innovus v2lvs tcsh; do echo "$t: $(command -v $t)"; done
} > "$OUT/summary.txt"

echo "Da gom debug vao: $OUT"
du -sh "$OUT"

[ -n "$NO_PUSH" ] && exit 0
cd "$HERE" || exit 1
git add -f "debug/$TS"
git commit -q -m "sram_gen debug $TS" && git pull --rebase -q && git push -q \
  && echo "Da push: debug/$TS" || echo "Commit/push loi, kiem tra git status"
