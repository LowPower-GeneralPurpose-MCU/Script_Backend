#!/bin/bash
# Chay lai LVS macro OpenFinRAM voi LVS ISOLATE SHORTS de Calibre chi ra
# duong noi gay chap (vd vdd/vss) theo tung lop.
#
#   bash lvs_isolate.sh 20261208_125651            # ts cua tmp/lvs_<ts>
#
# Ket qua: debug/<ts>/lvs_iso/ (bao cao + .rul) -> git add -f roi push.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
OFR_DIR="${OFR_DIR:-$HOME/Desktop/OpenFinRAM}"
TS="${1:?can ts, vd 20261208_125651}"
SRC="$OFR_DIR/build/tmp/lvs_$TS"
[ -f "$SRC/_run_control.svrf" ] || { echo "LOI: khong co $SRC/_run_control.svrf"; exit 1; }

RUN="$OFR_DIR/build/tmp/lvs_iso_$TS"
rm -rf "$RUN"; mkdir -p "$RUN"; cd "$RUN" || exit 1

# giu nguyen deck goc, chi them isolate shorts (theo lop, chi o cell top)
cp "$SRC/_run_control.svrf" _run_iso.svrf
cat >> _run_iso.svrf <<'EOF'

LVS ISOLATE SHORTS YES CELL PRIMARY BY LAYER
EOF

TOP=$(sed -n 's/^LAYOUT PRIMARY "\(.*\)"/\1/p' _run_iso.svrf)
echo "== calibre -lvs -hier ($TOP) trong $RUN"
calibre -lvs -hier -spice "$TOP.layout.sp" _run_iso.svrf > log_iso.txt 2>&1
echo "calibre exit=$?"

OUT="$HERE/debug/$TS/lvs_iso"
mkdir -p "$OUT"
cp -f _run_iso.svrf log_iso.txt "$OUT/" 2>/dev/null
# bao cao chinh qua lon (100+ MB) -> chi lay 3 MB dau
for f in *.lvs.report *.lvs.report.ext *short* svdb/*short* ; do
  [ -f "$f" ] || continue
  if [ "$(stat -c %s "$f")" -gt 5000000 ]; then
    head -c 3000000 "$f" > "$OUT/$(basename "$f").head"
  else
    cp -f "$f" "$OUT/"
  fi
done
grep -n -i -B2 -A40 "short" log_iso.txt | head -600 > "$OUT/shorts_from_log.txt"
# file rule LVS (de doc CONNECT / well / substrate)
RUL=$(sed -n 's/^INCLUDE *//p' _run_iso.svrf | head -1)
[ -f "$RUL" ] && cp -f "$RUL" "$OUT/"
ls -la "$OUT"
echo "Xong. Day len: git add -f $OUT && git commit -m 'lvs iso $TS' && git push"
