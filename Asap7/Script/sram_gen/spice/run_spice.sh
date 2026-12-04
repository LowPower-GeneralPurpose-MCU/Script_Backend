#!/bin/bash
# Pre-layout Spectre simulation of an OpenFinRAM SRAM macro: write then read
# back, PASS/FAIL on Q, clk->Q, energy per write/read/idle cycle, leakage.
# Results are copied to sram_gen/spice_runs/<cell>_<corner>_<ts>/ and pushed.
#
# Usage (source the Cadence env first so that `spectre` is on PATH):
#   bash run_spice.sh 2 4            # cell from <num-wls> <num-data-bits> -> sram_x4x4x1
#   bash run_spice.sh sram_x256x32x1 # or the cell name (latest results/<cell>_<ts>)
# Options (environment variables):
#   CORNER=TT|SS|FF  VDD=0.7  TEMP=25  PERIOD=4 (ns)  SDEL=1111  CLOAD=2 (fF)
#   SPECTRE_OPTS="+aps +mt=4"   ("" = plain Spectre, "++aps" = more accurate APS)
#   SWEEP=setup|hold  PINS=all|addr|data|ctrl  SWEEP_VALUES="200 100 50 0" (ps)
#   NO_PUSH=1   OFR_DIR=$HOME/Desktop/OpenFinRAM
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GEN="$(cd "$HERE/.." && pwd)"
OFR_DIR=${OFR_DIR:-$HOME/Desktop/OpenFinRAM}
BUILD="$OFR_DIR/build"
CORNER=${CORNER:-TT}; VDD=${VDD:-0.7}; TEMP=${TEMP:-25}; PERIOD=${PERIOD:-4}
SDEL=${SDEL:-1111}; CLOAD=${CLOAD:-2}; PINS=${PINS:-all}
SPECTRE_OPTS=${SPECTRE_OPTS-"+aps +mt=4"}
sed -i 's/\r$//' "$HERE"/*.py "$HERE"/*.scs 2>/dev/null

if [ $# -ge 2 ]; then CELL="sram_x$(( $1 * 2 ))x$2x1"; elif [ $# -eq 1 ]; then CELL="$1"
else echo "Usage: bash run_spice.sh <num-wls> <num-data-bits> | <cell>"; exit 1; fi

PY=$(command -v python3 || ls /usr/libexec/platform-python 2>/dev/null)
TS=$(date +%Y%m%d_%H%M%S)
TAG="${CELL}_${CORNER}${SWEEP:+_$SWEEP}_$TS"
RUN="$BUILD/spice/$TAG"           # full run (waveforms) stays on Linux
OUT="$GEN/spice_runs/$TAG"        # small subset goes to git
mkdir -p "$RUN" "$OUT"

# ---- 1. environment info (tools, models, netlists) ----
{
  echo "== date: $(date)  host: $(uname -srm)  cpus: $(nproc)"
  free -g 2>/dev/null | head -2
  echo "== spectre: $(command -v spectre)"; spectre -W 2>&1 | head -3
  echo "== python: $PY $($PY --version 2>&1)"
  echo "== ls /Cadence/LIBERATE/bin"; ls /Cadence/LIBERATE/bin 2>&1 | tr '\n' ' '; echo
  echo "== models"; ls -la "$BUILD/tech/models/hspice/" 2>&1
  echo "== netlists newer than CMakeCache.txt"
  (cd "$BUILD" && find . -maxdepth 4 \( -name '*.sp' -o -name '*.spi' -o -name '*.cdl' \) -newer CMakeCache.txt -exec ls -la {} \; 2>/dev/null | tail -60)
  echo "== results"; ls -dt "$BUILD"/results/* 2>/dev/null | head -20
} > "$OUT/env.txt" 2>&1
command -v spectre >/dev/null || { echo "Khong thay spectre: source moi truong Cadence roi chay lai"; exit 1; }
[ -n "$PY" ] || { echo "Khong thay python3"; exit 1; }

# ---- 2. netlist of the macro ----
RES=$(ls -dt "$BUILD"/results/${CELL}_* 2>/dev/null | head -1)
[ -n "$RES" ] || { echo "Khong co $BUILD/results/${CELL}_*: chay run_openfinram.sh truoc"; exit 1; }
RTS=$(basename "$RES" | sed -E "s/^${CELL}_//")
FLAT="$BUILD/tmp/sram_flat_$RTS.sp"
if [ ! -s "$FLAT" ]; then
  TOP="$RES/$CELL.sp"
  [ -s "$TOP" ] || { echo "Khong co $FLAT va $TOP (OpenFinRAM chua tich hop SPICE)"; exit 1; }
  FLAT="$RUN/flat_built.sp"
  { cat "$BUILD/tech/cdl/asap7sc7p5t_28_R.cdl"
    while IFS= read -r l; do
      if [[ "$l" =~ ^\.(INCLUDE|include|INC|inc)[[:space:]]+\"([^\"]+)\" ]]; then cat "${BASH_REMATCH[2]}"; else echo "$l"; fi
    done < "$TOP"; } > "$FLAT"
fi
MODELS="$BUILD/tech/models/hspice/7nm_${CORNER}.pm"
[ -s "$MODELS" ] || { echo "Khong co model $MODELS"; exit 1; }
echo "== $CELL  netlist: $FLAT  models: $MODELS"
{ echo "results dir: $RES"; echo "netlist: $FLAT"; ls -la "$FLAT" "$RES"; echo "models: $MODELS"; } > "$OUT/inputs.txt"

cd "$RUN" || exit 1
cp "$HERE/tb_sram.scs" .
"$PY" "$HERE/spice_tb.py" prep --netlist "$FLAT" --models "$MODELS" --out . || exit 1

# ---- 3. simulate ----
sim() {  # sim <name> [extra gen args...]  -> exit code of check (0 = PASS)
  local name=$1; shift
  "$PY" "$HERE/spice_tb.py" gen --netlist netlist.sp --cell "$CELL" --out . --period "$PERIOD" \
     --vdd "$VDD" --temp "$TEMP" --sdel "$SDEL" --cload "$CLOAD" --pins "$PINS" "$@" || return 3
  cp stim.scs "stim_$name.scs"; cp ops.json "ops_$name.json"
  local t0; t0=$(date +%s)
  echo "== spectre $SPECTRE_OPTS ($name), log: $RUN/spectre_$name.log"
  # shellcheck disable=SC2086
  spectre $SPECTRE_OPTS -format psfascii -raw "raw_$name" +log "spectre_$name.log" tb_sram.scs > /dev/null 2>&1
  echo "   spectre exit $? after $(( $(date +%s) - t0 )) s"
  "$PY" "$HERE/spice_tb.py" check --raw "raw_$name" --ops "ops_$name.json" \
     --summary "summary_$name.txt" --json "results_$name.json" ${CSV:+--csv "waves_$name.csv"}
}

if [ -z "$SWEEP" ]; then
  CSV=1 sim main
  RC=$?
else
  case "$SWEEP" in
    setup) VALS=${SWEEP_VALUES:-"300 150 80 40 20 0 -20 -50"}; ARG=--tsu ;;
    hold)  VALS=${SWEEP_VALUES:-"-20 0 20 50 100 200 400"};    ARG=--thd ;;
    *) echo "SWEEP=setup|hold"; exit 1 ;;
  esac
  RC=0
  echo "# SWEEP=$SWEEP PINS=$PINS PERIOD=${PERIOD}ns (ps) value result" > sweep.txt
  for v in $VALS; do
    sim "${SWEEP}_$v" $ARG "$v" > /dev/null
    if [ $? -eq 0 ]; then s=PASS; else s=FAIL; fi
    echo "$v $s" | tee -a sweep.txt
  done
fi

# ---- 4. collect + push ----
copy_cut() {
  if [ "$(wc -l < "$1")" -gt 2000 ]; then
    { head -400 "$1"; echo "... [cut $(wc -l < "$1") lines] ..."; tail -800 "$1"; } > "$2"
  else cp "$1" "$2"; fi
}
for f in tb_sram.scs prep_notes.txt subckts.txt sweep.txt stim_*.scs ops_*.json summary_*.txt results_*.json waves_*.csv; do
  [ -f "$f" ] && cp "$f" "$OUT/"
done
for f in spectre_*.log; do [ -f "$f" ] && copy_cut "$f" "$OUT/$f"; done
head -40 models.sp > "$OUT/models_head.sp"
echo; echo "== Ket qua: $OUT"
tail -40 "$OUT"/summary_main.txt 2>/dev/null
[ -f sweep.txt ] && cat sweep.txt

# ---- 5. annotate the macro .lib with this run (TT, no sweep, PASS only) ----
# macros/<cell>/<cell>.lib  <- leakage, internal_power (read/write/idle), clk->Q
# (original OpenFinRAM lib kept as <cell>.lib.est; see annotate_lib.py)
LIB="$GEN/macros/$CELL/$CELL.lib"
if [ "$CORNER" = TT ] && [ -z "$SWEEP" ] && [ -f "$LIB" ] \
   && grep -q '"result": "PASS"' "$OUT/results_main.json" 2>/dev/null; then
  "$PY" "$HERE/annotate_lib.py" "$LIB" --run "$OUT" || echo "annotate_lib.py loi - .lib chua doi"
fi

[ -n "$NO_PUSH" ] && exit $RC
cd "$GEN" || exit 1
git add -f "spice_runs/$TAG"
[ -f "macros/$CELL/$CELL.lib.est" ] && git add -f "macros/$CELL/$CELL.lib" "macros/$CELL/$CELL.lib.est"
git commit -q -m "sram_gen spice $TAG" && git pull --rebase -q && git push -q \
  && echo "Da push: spice_runs/$TAG" || echo "Commit/push loi, kiem tra git status"
exit $RC
