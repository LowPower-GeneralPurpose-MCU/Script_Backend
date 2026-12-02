#!/usr/bin/env bash
# =============================================================================
# run_block_sim.sh - chay test chuc nang block-level bang Vivado XSim, tuy chon
# do code coverage (statement / branch / condition / toggle) theo instance.
#
#   ./run_block_sim.sh <block>          chay mot block (tests/blocks/<block>.f)
#   ./run_block_sim.sh all              moi block co manifest
#   ./run_block_sim.sh list             liet ke block
#   COV=1 ./run_block_sim.sh <block|all>   them coverage -> sim_work/blocks/<block>/cov_report
#   ./run_block_sim.sh summary          bang PASS/FAIL + coverage moi block da chay
#
# Moi block = 3 file, KHONG sua file chung nao (nhieu phien lam song song duoc):
#   tests/blocks/<block>.f     manifest: dong "# top: <module tb>", roi danh sach
#                              file (tuong doi so voi rtl/), tb o cuoi.  Dong
#                              "# define: X" -> -d X.  Dong trong / "#..." bo qua.
#   tests/tb_<block>.sv        testbench tu kiem tra, in "PASS COUNT = a  FAIL COUNT = b"
#                              va "RESULT: PASS|FAIL"
#   tests/vplan/<block>.csv    vplan (cot nhu vplanfinal.xlsx + Test + Coverage)
#
# Bien moi truong: XSIM_BIN (mac dinh /e/Xillinx/2025.1/Vivado/bin), OUT_DIR.
# =============================================================================
set -uo pipefail

if command -v cygpath >/dev/null 2>&1; then
    winpath() { cygpath -m "$1"; }
else
    winpath() { printf '%s' "$1"; }
fi

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RTL="$(winpath "$(cd "$HERE/.." && pwd)")"
XSIM_BIN="${XSIM_BIN:-/e/Xillinx/2025.1/Vivado/bin}"
OUT_DIR="${OUT_DIR:-$HERE/sim_work/blocks}"
COV="${COV:-0}"
export PATH="$XSIM_BIN:$PATH"
command -v xvlog.bat >/dev/null 2>&1 || { echo "khong tim thay xvlog trong $XSIM_BIN (dat XSIM_BIN)"; exit 2; }

blocks() { ls "$HERE"/blocks/*.f 2>/dev/null | xargs -n1 basename 2>/dev/null | sed 's/\.f$//'; }

run_one() {
    local b="$1" man="$HERE/blocks/$1.f"
    [ -f "$man" ] || { echo "khong co manifest $man"; return 2; }
    local top files=() defs=() line
    top="$(sed -n 's/^#[[:space:]]*top:[[:space:]]*//p' "$man" | head -1 | tr -d '\r ')"
    [ -n "$top" ] || { echo "$man: thieu dong '# top: <module>'"; return 2; }
    while IFS= read -r line || [ -n "$line" ]; do
        line="${line%$'\r'}"
        case "$line" in
            "# define:"*) defs+=(-d "$(echo "${line#*:}" | tr -d ' ')") ;;
            "#"*|"") ;;
            *) files+=("$RTL/$line") ;;
        esac
    done < "$man"

    local w="$OUT_DIR/$b"
    rm -rf "$w" 2>/dev/null; mkdir -p "$w"
    pushd "$w" >/dev/null || return 2
    local cov=()
    [ "$COV" = "1" ] && cov=(--cc_type sbct --cc_libs --cov_db_dir cov --cov_db_name "$b")

    echo "=== $b (top $top, ${#files[@]} file$([ "$COV" = 1 ] && echo ', COV')) ==="
    local res=FAIL
    if ! xvlog.bat -sv -work blk -i "$RTL" "${defs[@]}" "${files[@]}" > xvlog.log 2>&1; then
        grep -E "ERROR" xvlog.log | head -5; echo "RESULT: FAIL (xvlog)"
    elif ! xelab.bat -relax -s sim -timescale 1ns/1ps "${cov[@]}" "blk.$top" -L blk > xelab.log 2>&1; then
        grep -E "ERROR" xelab.log | head -5; echo "RESULT: FAIL (xelab)"
    else
        printf 'run all\nquit\n' > run.tcl
        xsim.bat sim -tclbatch run.tcl > xsim.log 2>&1
        grep -E '^\[TB\]\[FAIL\]' xsim.log | head -20
        grep -E 'PASS COUNT|RESULT' xsim.log | tail -2
        grep -q 'RESULT: PASS' xsim.log && ! grep -q 'RESULT: FAIL' xsim.log && res=PASS
        if [ "$COV" = "1" ]; then
            # Vivado 2025.1: chi bo co -cc_dir/-cc_db/-cc_report sinh duoc report
            xcrg.bat -cc_dir cov/xsim.codeCov -cc_db "$b" -cc_report cov_report -nolog > xcrg.log 2>&1
            if [ -f cov_report/codeCoverageReport/modules.html ]; then
                python "$HERE/cov_instances.py" cov_report "$RTL" "$man" | tee cov.txt
            else
                echo "xcrg khong sinh report - xem $w/xcrg.log"
            fi
        fi
    fi
    echo "$res" > result.txt
    popd >/dev/null
    [ "$res" = PASS ]
}

summary() {
    printf '%-22s %-6s %s\n' block ket_qua "coverage file DUT (stmt branch cond toggle)"
    local b
    for b in $(blocks); do
        local w="$OUT_DIR/$b" r="-" c=""
        [ -f "$w/result.txt" ] && r="$(cat "$w/result.txt")"
        [ -f "$w/cov.txt" ] && c="$(grep -E '^TONG' "$w/cov.txt" | sed 's/^TONG *//')"
        printf '%-22s %-6s %s\n' "$b" "$r" "$c"
    done
}

case "${1:-}" in
    ""|-h|--help) sed -n '2,23p' "$0" ;;
    list)    blocks ;;
    summary) summary ;;
    all)
        rc=0
        for b in $(blocks); do run_one "$b" || rc=1; done
        echo; summary; exit $rc ;;
    *) run_one "$1" ;;
esac
