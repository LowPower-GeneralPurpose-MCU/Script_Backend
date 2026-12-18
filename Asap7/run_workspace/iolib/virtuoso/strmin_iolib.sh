#!/bin/bash
# strmin_iolib.sh - nap thu vien IO tu tao (asap7_iolib.gds) va vong thu
# iolib_ring_test.gds vao Virtuoso de XEM (chua kiem dung sai).
#
# Chay tren may Linux, trong thu muc ban van mo Virtuoso (co cds.lib dinh nghia
# asap7_TechLib, tuc da source setup cua asap7_pdk_r1p7):
#     cd <thu muc virtuoso>
#     bash <repo>/Asap7/run_workspace/iolib/virtuoso/strmin_iolib.sh
# Bien tuy chon:
#     IOLIB_LIB=IOLIB          ten library Virtuoso se tao (mac dinh IOLIB)
#     IOLIB_LAYERMAP=<file>    layermap strmin (mac dinh: PDK, roi ban du phong repo)
#
# Sau do mo Virtuoso (`virtuoso &`) roi trong CIW:
#     geOpen(?lib "IOLIB" ?cell "iolib_ring_test" ?view "layout" ?mode "r")
#     geOpen(?lib "IOLIB" ?cell "IO_BIDIR" ?view "layout" ?mode "r")
# (Shift+F de hien het cac tang cell con.)
#
# GDS iolib la 1x, 4000 dbu/um - khop asap7_TechLib (1x).  Std cell (BUFx4,
# TAPCELL...) da chep san trong GDS nen library tu du.  Lop Pad (96/0, mat bond
# pad) khong co trong asap7_TechLib nen strmin bo qua: bond pad van thay qua 17
# soc M9 ben duoi.
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ASAP7="$(cd "$HERE/../../.." && pwd)"                 # <repo>/Asap7
GDS_DIR="$ASAP7/asap7/iolib"
LIB="${IOLIB_LIB:-IOLIB}"
LOG_DIR="$PWD/strmin_iolib_logs"

if [ ! -f cds.lib ]; then
    echo "LOI: khong co cds.lib trong $PWD - cd vao thu muc ban mo Virtuoso." >&2
    exit 1
fi
command -v strmin >/dev/null || { echo "LOI: khong co strmin trong PATH (Virtuoso/IC chua setup)" >&2; exit 1; }

# layermap: PDK chinh thuc -> ban du phong trong repo
MAP="${IOLIB_LAYERMAP:-}"
if [ -z "$MAP" ]; then
    for c in "${PDK_DIR:-/nonexistent}/cdslib/asap7_TechLib_10/asap7_TechLib.layermap" \
             "${PDK_DIR:-/nonexistent}/asap7_TechLib_10/asap7_TechLib.layermap" \
             "$ASAP7/Script/virtuoso/asap7.layermap"; do
        if [ -f "$c" ]; then MAP="$c"; break; fi
    done
fi
echo "layermap : $MAP"
echo "library  : $LIB (attach asap7_TechLib)"
mkdir -p "$LOG_DIR"

run_strmin() {   # $1 = file GDS, $2 = ten log
    local gds="$1" tag="$2"
    if [ ! -f "$gds" ]; then echo "LOI: khong co $gds (git pull?)" >&2; return 1; fi
    echo "strmin   : $gds"
    strmin -library "$LIB" \
           -strmFile "$gds" \
           -attachTechFileOfLib asap7_TechLib \
           -layerMap "$MAP" \
           -case preserve \
           -logFile "$LOG_DIR/$tag.log" \
           -summaryFile "$LOG_DIR/$tag.sum"
    local rc=$?
    echo "         -> exit $rc, log $LOG_DIR/$tag.log"
    grep -iE "error" "$LOG_DIR/$tag.log" | head -5
    return $rc
}

run_strmin "$GDS_DIR/asap7_iolib.gds" asap7_iolib
run_strmin "$GDS_DIR/test/iolib_ring_test.gds" iolib_ring_test

if grep -q "DEFINE *$LIB " cds.lib; then
    echo "OK: $LIB da co trong cds.lib."
else
    echo "CANH BAO: $LIB chua vao cds.lib - them tay dong sau roi mo lai Virtuoso:"
    echo "    DEFINE $LIB $PWD/$LIB"
fi
echo
echo "Mo Virtuoso roi trong CIW:"
echo "    geOpen(?lib \"$LIB\" ?cell \"iolib_ring_test\" ?view \"layout\" ?mode \"r\")"
