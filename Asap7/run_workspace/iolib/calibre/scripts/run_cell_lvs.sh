#!/bin/bash
# LVS mot cell thu vien IO.  Khung run_lvs.sh cua mcu_v2 (header run.lvs.cal +
# INCLUDE deck), nhung source = CDL do Asap7/Script/iolib sinh ($IOLIB_CDL).
# Chay trong run_lvs_cell/ (Makefile: make lvs_cell CELL=...).
source ../scripts/sourceme

if [ ! -s "$IOLIB_CDL" ]; then
    echo "ERROR: thieu CDL $IOLIB_CDL - chay python -I Asap7/Script/iolib/gen_esd_test.py / gen_iolib.py"
    exit 1
fi
cp "$IOLIB_CDL" "$DESIGN.source.net"

# hcell = moi cell co transistor ma top goi toi (ca std cell PDK); extern =
# master khong co .SUBCKT trong CDL iolib (std cell cua IO_IN/OUT/BIDIR).
tclsh ../scripts/cell_hcells.tcl "$DESIGN.source.net" "$DESIGN" hcell.list extern.list || exit 1
if [ -s extern.list ]; then
    if [ ! -s "$IOLIB_STD_CDL" ]; then
        echo "ERROR: $DESIGN goi std cell ($(tr '\n' ' ' < extern.list)) nhung thieu CDL PDK $IOLIB_STD_CDL"
        exit 1
    fi
    while read -r m; do
        if ! grep -qE "^\.SUBCKT[[:space:]]+$m[[:space:]]" "$IOLIB_STD_CDL"; then
            echo "ERROR: master $m khong co trong $IOLIB_CDL lan $IOLIB_STD_CDL"
            exit 1
        fi
    done < extern.list
    echo ".INCLUDE \"$IOLIB_STD_CDL\"" >> "$DESIGN.source.net"
fi
echo "INFO: hcell: $(wc -l < hcell.list), std cell ngoai: $(wc -l < extern.list)"

# Deck ASAP7 tu khai LVS REPORT / POWER NAME / GROUND NAME / RECOGNIZE GATES:
# comment 4 lenh do roi khai lai o header (giong mcu_v2/calibre/scripts/run_lvs.sh).
deck=asap7_lvs.rul
tag='// [run_cell_lvs.sh]'
sed -E "s#^[[:space:]]*(LVS[[:space:]]+REPORT[[:space:]]+[^[:space:]]+[[:space:]]*\$|LVS[[:space:]]+(POWER|GROUND)[[:space:]]+NAME[[:space:]]|LVS[[:space:]]+RECOGNIZE[[:space:]]+GATES[[:space:]])#$tag &#" \
    "$LVS_DECK" > $deck
n=$(grep -cF "$tag" $deck)
if [ "$n" != 4 ]; then
    echo "ERROR: comment duoc $n/4 lenh trong $LVS_DECK - deck da doi, sua run_cell_lvs.sh"
    exit 1
fi

extra_pwr=""
for p in $LVS_EXTRA_POWER; do extra_pwr="$extra_pwr \"$p\""; done

cal=run.lvs.cal
echo "LAYOUT PRIMARY \"$DESIGN\""                       > $cal
echo "LAYOUT PATH \"$GDS_FILE\""                       >> $cal
echo "LAYOUT SYSTEM GDSII"                             >> $cal
echo "LAYOUT PRECISION $GDS_PRECISION"                 >> $cal
echo "LAYOUT MAGNIFY AUTO"                             >> $cal
echo "SOURCE PRIMARY \"$DESIGN\""                      >> $cal
echo "SOURCE PATH \"$PWD/$DESIGN.source.net\""         >> $cal
echo "SOURCE SYSTEM SPICE"                             >> $cal
echo "LVS REPORT \"$DESIGN.lvs.report\""               >> $cal
echo "ERC RESULTS DATABASE \"$DESIGN.erc.db\" ASCII"   >> $cal
echo "ERC SUMMARY REPORT \"$DESIGN.lvs.summary\" REPLACE HIER" >> $cal
echo "MASK SVDB DIRECTORY \"svdb\" QUERY"               >> $cal
echo "LVS POWER NAME \"VDD\" \"vdd!\" \"VDD!\"$extra_pwr" >> $cal
echo "LVS GROUND NAME \"VSS\" \"VSS!\" \"vss!\""       >> $cal
echo "LVS RECOGNIZE GATES ALL"                         >> $cal
echo "INCLUDE \"$PWD/$deck\""                          >> $cal

$CALIBRE -64 -lvs -hier -spice $DESIGN.extracted.net -turbo $CORES $HYPER \
    -hcell hcell.list $cal 2>&1 | tee calibre_lvs.out

# Khong lay duoc license thi report rong: bao dung loi, khong bao INCORRECT gia.
if grep -q 'could not be licensed' calibre_lvs.out; then
    echo "LVS_CELL $DESIGN: LICENSE FAIL - Calibre chua chay LVS (xem 'could not be licensed' trong log)"
    echo "  kiem tra tien trinh calibre cu con giu license: ps -eo pid,stat,etime,cmd | grep -i calibre"
    exit 2
# Report co banner OVERALL truoc, sau do banner tung cell (cell con CORRECT
# khong co nghia top CORRECT): chi doc banner dau tien.
elif grep -m1 -E "#     (IN)?CORRECT     #" "$DESIGN.lvs.report" | grep -q "#     CORRECT     #"; then
    echo "LVS_CELL $DESIGN: CORRECT"
else
    echo "LVS_CELL $DESIGN: INCORRECT - doc run_lvs_cell/$DESIGN.lvs.report"
fi
