#!/bin/bash
# strmin_chip_top.sh - nap GDS full chip chip_top (chip_v2/innovus/outputs/chip_top.gds)
# vao Virtuoso de XEM (chua kiem dung sai).
#
# Chay tren may Linux, trong thu muc ban mo Virtuoso (co cds.lib dinh nghia
# asap7_TechLib, tuc da source setup cua asap7_pdk_r1p7):
#     cd <thu muc virtuoso>
#     bash <repo>/Asap7/run_workspace/chip_v2/virtuoso/strmin_chip_top.sh
# Bien tuy chon:
#     CHIP_LIB=CHIP_V2           ten library Virtuoso se tao (mac dinh CHIP_V2)
#     CHIP_GDS=<file>            GDS (mac dinh chip_v2/innovus/outputs/chip_top.gds)
#     CHIP_LAYERMAP=<file>       layermap strmin (mac dinh: PDK, roi ban du phong repo)
#
# Sau do mo Virtuoso (`virtuoso &`) roi trong CIW:
#     geOpen(?lib "CHIP_V2" ?cell "chip_top" ?view "layout" ?mode "r")
# (Shift+F de hien het cac tang cell con.)
#
# GDS chip_top ghi 20000 dbu/um (streamOut -units 20000, nhu top_soc); strmin
# doi ve don vi cua asap7_TechLib.  GDS da merge du std cell, SRAM, top_soc va
# asap7_iolib nen library tu du.  Lop Pad (96/0) khong co trong asap7_TechLib
# nen strmin bo qua.
set -u

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHIP_DIR="$(cd "$HERE/.." && pwd)"
ASAP7="$(cd "$CHIP_DIR/../.." && pwd)"                 # <repo>/Asap7
LIB="${CHIP_LIB:-CHIP_V2}"
GDS="${CHIP_GDS:-$CHIP_DIR/innovus/outputs/chip_top.gds}"
LOG_DIR="$PWD/strmin_chip_top_logs"

if [ ! -f cds.lib ]; then
    echo "LOI: khong co cds.lib trong $PWD - cd vao thu muc ban mo Virtuoso." >&2
    exit 1
fi
command -v strmin >/dev/null || { echo "LOI: khong co strmin trong PATH (Virtuoso/IC chua setup)" >&2; exit 1; }
if [ ! -f "$GDS" ]; then
    echo "LOI: khong co $GDS - chay chip_v2/innovus truoc:" >&2
    echo "    cd $CHIP_DIR/innovus && innovus -no_gui -files tcl/chip_top.tcl -log logs/chip_top.log" >&2
    exit 1
fi

MAP="${CHIP_LAYERMAP:-}"
if [ -z "$MAP" ]; then
    for c in "${PDK_DIR:-/nonexistent}/cdslib/asap7_TechLib_10/asap7_TechLib.layermap" \
             "${PDK_DIR:-/nonexistent}/asap7_TechLib_10/asap7_TechLib.layermap" \
             "$ASAP7/Script/virtuoso/asap7.layermap"; do
        if [ -f "$c" ]; then MAP="$c"; break; fi
    done
fi
echo "layermap : $MAP"
echo "library  : $LIB (attach asap7_TechLib)"
echo "strmin   : $GDS"
mkdir -p "$LOG_DIR"
strmin -library "$LIB" \
       -strmFile "$GDS" \
       -topCell chip_top \
       -attachTechFileOfLib asap7_TechLib \
       -layerMap "$MAP" \
       -case preserve \
       -logFile "$LOG_DIR/chip_top.log" \
       -summaryFile "$LOG_DIR/chip_top.sum"
rc=$?
echo "         -> exit $rc, log $LOG_DIR/chip_top.log"
grep -iE "error" "$LOG_DIR/chip_top.log" | head -5

if grep -q "DEFINE *$LIB " cds.lib; then
    echo "OK: $LIB da co trong cds.lib."
else
    echo "CANH BAO: $LIB chua vao cds.lib - them tay dong sau roi mo lai Virtuoso:"
    echo "    DEFINE $LIB $PWD/$LIB"
fi
echo
echo "Mo Virtuoso roi trong CIW:"
echo "    geOpen(?lib \"$LIB\" ?cell \"chip_top\" ?view \"layout\" ?mode \"r\")"
exit $rc
