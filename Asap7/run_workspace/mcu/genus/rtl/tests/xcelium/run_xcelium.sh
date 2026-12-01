#!/usr/bin/env bash
# =============================================================================
# run_xcelium.sh : chay cac testbench SoC cua MCU tren Cadence Xcelium + coverage
#   Ban Xcelium cua tests/run_soc_sim.sh (XSim). Cung 14 mode, cung testbench.
#
#   ./run_xcelium.sh <mode...>   mode: apb fw mem ascon core sys irq per pmp amo
#                                      fpu fpuv dma pg   (hoac: all)
#   ./run_xcelium.sh merge       imc: merge moi database -> cov_work/mcu/all + report text
#   ./run_xcelium.sh report      bang vplan -> test -> PASS/FAIL -> coverage
#   ./run_xcelium.sh full        = all + merge + report
#
# Moi mode: xrun -coverage all -covtest <mode> -covoverwrite -> 1 database rieng
#           out/cov_work/mcu/<mode>. Code coverage chi tinh RTL (tb + model SRAM bo ra).
# Bien moi truong: OUT_DIR (mac dinh ./out), FW_MEM, PYTHON (mac dinh python3),
#                  XRUN_EXTRA (them option cho xrun, vd "-define FOO").
# =============================================================================
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"      # tests/xcelium
T="$(cd "$HERE/.." && pwd)"                               # tests
RTL="$(cd "$T/.." && pwd)"                                # rtl
# thu muc chua Test_bench/ va Driver/ (goc repo). Ghi de: REPO=/duong/dan ./run_xcelium.sh
# Mac dinh: ban sao trong tests/xcelium/ext/ (may Linux chi co Script_Backend).
# Cap nhat ban sao: chep lai Test_bench/SoC_testbench.sv, Driver/tb_top_soc.v,
# Driver/my_soc_firmware_word.mem tu repo MCU vao ext/.
if [ -z "${REPO:-}" ]; then
    if [ -d "$HERE/ext" ]; then REPO="$HERE/ext"
    else REPO="$(cd "$RTL/../../../../../.." && pwd)"; fi   # MCU_LowPower_GeneralPurpose
fi
OUT="${OUT_DIR:-$HERE/out}"
PY="${PYTHON:-python3}"
FW_MEM="${FW_MEM:-$REPO/Driver/my_soc_firmware_word.mem}"
APB_TB="$REPO/Test_bench/SoC_testbench.sv"
FW_TB="$REPO/Driver/tb_top_soc.v"
XRUN_EXTRA="${XRUN_EXTRA:-}"
ALL_MODES="apb fw mem ascon core sys irq per pmp amo fpu fpuv dma pg"

command -v xrun >/dev/null 2>&1 || { echo "khong tim thay xrun trong PATH"; exit 1; }
mkdir -p "$OUT/logs" "$OUT/ccf"
cd "$OUT"

# ---- danh sach RTL (giong run_soc_sim.sh) ----
find "$RTL" -name '*.v' ! -path '*/core.bak*' ! -path '*/tests/*' \
    ! -path '*/interrupt/dma/dma_channel.v' ! -path '*/interrupt/dma/dma_align.v' \
    ! -path '*/interrupt/dma/dma_iopmp.v' | sort > rtl_files.f
echo "$T/models/srambank_256x4x32_6t122.v" >> rtl_files.f
echo "$T/models/srambank_128x4x20_6t122.v" >> rtl_files.f

INC=(-incdir "$RTL" -incdir "$RTL/interrupt/CLINT" -incdir "$RTL/interrupt/dma"
     -incdir "$RTL/interrupt/plic" -incdir "$RTL/memory")

# ccf rieng moi mode: code coverage toan bo cay duoi top, tru module tb va model SRAM
make_ccf() {   # $1 mode  $2 top
    cat > "ccf/$1.ccf" <<EOF
select_coverage -betf -instance $2...
deselect_coverage -betf -module $2
deselect_coverage -betf -module srambank_256x4x32_6t122
deselect_coverage -betf -module srambank_128x4x20_6t122
select_functional
EOF
}

# $1 mode  $2 top  $3.. nguon + option rieng
xrun_mode() {
    local mode="$1" top="$2"; shift 2
    make_ccf "$mode" "$top"
    echo "=== [$mode] top=$top ==="
    xrun -64bit -sv -timescale 1ns/1ps -access +r \
         -xmlibdirname "$OUT/xcelium_$mode.d" \
         -coverage all -covfile "ccf/$mode.ccf" \
         -covworkdir "$OUT/cov_work" -covscope mcu -covtest "$mode" -covoverwrite \
         -top "$top" -l "logs/$mode.log" $XRUN_EXTRA "$@" > /dev/null 2>&1
    judge "$mode"
}

# PASS/FAIL theo dong ket qua testbench in ra (giong grep cua run_soc_sim.sh)
judge() {
    local m="$1" log="logs/$1.log" r="NO_RESULT"
    if [ ! -s "$log" ]; then r="ERROR"
    elif grep -qE '\*(E|F),' "$log"; then r="ERROR"
    elif [ "$m" = fw ]; then
        if grep -q '\[TB\]\[FAIL\]' "$log"; then r="FAIL"
        elif grep -q '\[TB\]\[PASS\]' "$log"; then r="PASS"; fi
    else
        if grep -qE 'RESULT: *FAIL|FAIL COUNT = *[1-9]' "$log"; then r="FAIL"
        elif grep -qE 'RESULT: *PASS|FAIL COUNT = *0\b' "$log"; then r="PASS"; fi
    fi
    if [ "$m" = pg ] && [ "$r" = PASS ] && grep -q '\[SVA\]' "$log"; then r="FAIL"; fi
    echo "$r" > "logs/$m.result"
    echo "    -> $r   (log: $OUT/logs/$m.log)"
}

rom() {   # $1 mem  $2 thu muc include
    "$PY" "$T/gen_boot_rom.py" "$1" "$OUT/$2" > /dev/null || echo "gen_boot_rom loi: $1"
}

# thieu file nguon -> danh dau SKIP thay vi chay xrun vo ich
need() {   # $1 mode  $2.. file can co
    local m="$1" f; shift
    for f in "$@"; do
        if [ ! -f "$f" ]; then
            echo "=== [$m] SKIP: thieu $f  (dat REPO=<thu muc chua Test_bench/ va Driver/>)"
            echo "SKIP" > "logs/$m.result"
            return 1
        fi
    done
}

run_apb()   { need apb "$APB_TB" || return 0
              xrun_mode apb SoC_testbench "${INC[@]}" -f rtl_files.f "$APB_TB"; }
run_fw()    { need fw "$FW_TB" "$FW_MEM" || return 0
              rom "$FW_MEM" fw_inc; cp "$FW_MEM" "$OUT/"
              xrun_mode fw tb_top_soc -incdir "$OUT/fw_inc" "${INC[@]}" -f rtl_files.f "$FW_TB"; }
run_mem()   { xrun_mode mem tb_mem_paths "${INC[@]}" -f rtl_files.f "$T/tb_mem_paths.sv"; }
run_ascon() { xrun_mode ascon tb_ascon_apb "${INC[@]}" -f rtl_files.f "$T/tb_ascon_apb.sv"; }
run_core()  { rom "$T/core_jalr.mem" core_inc
              xrun_mode core tb_core_jalr -incdir "$OUT/core_inc" "${INC[@]}" -f rtl_files.f "$T/tb_core_jalr.sv"; }
run_sys()   { (cd "$T" && "$PY" gen_sys_ctrl_mem.py > /dev/null); rom "$T/sys_ctrl.mem" sys_inc
              xrun_mode sys tb_sys_ctrl -incdir "$OUT/sys_inc" "${INC[@]}" -f rtl_files.f "$T/tb_sys_ctrl.sv"; }
run_irq()   { (cd "$T" && "$PY" gen_irq_pmp_mem.py > /dev/null); rom "$T/irq_pmp.mem" irq_inc
              xrun_mode irq tb_irq_pmp -incdir "$OUT/irq_inc" "${INC[@]}" -f rtl_files.f "$T/tb_irq_pmp.sv"; }
run_per()   { xrun_mode per tb_periph "${INC[@]}" -f rtl_files.f "$T/tb_periph.sv"; }
run_pmp()   { xrun_mode pmp tb_pmp_unit "$RTL/core/block_unit/pmp_unit.v" "$T/tb_pmp_unit.sv"; }
run_amo()   { (cd "$T" && "$PY" gen_amo_mem.py > /dev/null); rom "$T/amo_core.mem" amo_inc
              xrun_mode amo tb_amo_core -incdir "$OUT/amo_inc" "${INC[@]}" -f rtl_files.f "$T/tb_amo_core.sv"; }
run_fpu()   { (cd "$T" && "$PY" gen_fpu_mem.py > /dev/null); rom "$T/fpu_core.mem" fpu_inc
              xrun_mode fpu tb_fpu_core -incdir "$OUT/fpu_inc" "${INC[@]}" -f rtl_files.f "$T/tb_fpu_core.sv"; }
run_fpuv()  { (cd "$T" && "$PY" gen_fpu_vectors.py > /dev/null); cp "$T/fpu_vectors.mem" "$OUT/"
              xrun_mode fpuv tb_fpu_unit -incdir "$RTL" "$RTL/core/block_unit/floating_point_unit.v" "$T/tb_fpu_unit.sv"; }
run_dma()   { xrun_mode dma tb_dma -incdir "$RTL/interrupt/dma" "$RTL/utils/fifo_sync.v" "$RTL/utils/utils_dma.v" \
                "$RTL/interrupt/dma/dma_align.v" "$RTL/interrupt/dma/dma_iopmp.v" \
                "$RTL/interrupt/dma/dma_channel.v" "$T/tb_dma.sv"; }
run_pg()    { xrun_mode pg tb_pg "${INC[@]}" -f rtl_files.f "$T/tb_pg.sv"; }

# Tim imc: bien IMC=..., PATH, roi cac thu muc canh xrun trong ban cai Xcelium
find_imc() {
    if [ -n "${IMC:-}" ] && [ -x "$IMC" ]; then echo "$IMC"; return; fi
    command -v imc 2>/dev/null && return
    local xb root c
    xb="$(dirname "$(readlink -f "$(command -v xrun)")")"
    root="$(cd "$xb/../.." 2>/dev/null && pwd)"
    for c in "$xb/imc" "$root/tools/bin/imc" "$root/tools.lnx86/bin/imc" \
             "$root/bin/imc" "$(dirname "$root")/tools/bin/imc"; do
        [ -x "$c" ] && { echo "$c"; return; }
    done
}

run_merge() {
    mkdir -p reports
    local imc_bin
    imc_bin="$(find_imc)"
    if [ -z "$imc_bin" ]; then
        echo "KHONG tim thay imc. Tim bang: find / -name imc -type f 2>/dev/null | head"
        echo "roi chay: IMC=/duong/dan/imc ./run_xcelium.sh merge report"
        return 1
    fi
    echo "imc: $imc_bin"
    "$imc_bin" -exec "$HERE/mcu_merge_report.tcl" -logfile logs/imc.log
}

run_report() {
    "$PY" "$HERE/gen_mcu_report.py" --map "$HERE/vplan_mcu.csv" --logs logs --rpt reports \
          --out reports/mcu_vplan_coverage_report.md
}

summary() {
    echo "==================== KET QUA ===================="
    for m in $ALL_MODES; do
        [ -f "logs/$m.result" ] && printf '%-6s %s\n' "$m" "$(cat logs/$m.result)"
    done | tee logs/regress_summary.txt
}

[ $# -eq 0 ] && set -- all
for arg in "$@"; do
    case "$arg" in
        all)    for m in $ALL_MODES; do "run_$m"; done; summary ;;
        full)   for m in $ALL_MODES; do "run_$m"; done; summary; run_merge; run_report ;;
        merge)  run_merge ;;
        report) run_report ;;
        apb|fw|mem|ascon|core|sys|irq|per|pmp|amo|fpu|fpuv|dma|pg) "run_$arg"; summary ;;
        *) echo "cach dung: $0 [${ALL_MODES// /|}|all|merge|report|full]"; exit 1 ;;
    esac
done
