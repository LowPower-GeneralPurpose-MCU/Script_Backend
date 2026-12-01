#!/usr/bin/env bash
# Chay hai testbench muc SoC bang Vivado XSim.
#
#   ./run_soc_sim.sh apb    - SoC_testbench.sv : quet thanh ghi APB cua ngoai vi
#   ./run_soc_sim.sh fw     - tb_top_soc.v     : chay firmware that qua CPU
#   ./run_soc_sim.sh mem    - tb_mem_paths.sv  : RAM hi / TCM / DMA / store MMIO
#   ./run_soc_sim.sh ascon  - tb_ascon_apb.sv  : KAT ASCON-128 / ASCON-Hash qua APB
#   ./run_soc_sim.sh core   - tb_core_jalr.sv  : R13/R14 bang CPU that (anh ROM
#                             tests/core_jalr.mem, viet tay)
#   ./run_soc_sim.sh sys    - tb_sys_ctrl.sv   : WFI + haltreq, RST_CAUSE,
#                             SW_RESET, RESET_VECTOR giu lai, khoa debug (anh ROM
#                             tests/sys_ctrl.mem, sinh boi gen_sys_ctrl_mem.py)
#   ./run_soc_sim.sh irq    - tb_irq_pmp.sv    : PMP + CLIC bang CPU that (anh ROM
#                             tests/irq_pmp.mem, sinh boi gen_irq_pmp_mem.py)
#   ./run_soc_sim.sh per    - tb_periph.sv     : pinmux, UART1, TIM0/TIM1, ID CLIC
#   ./run_soc_sim.sh dma    - tb_dma.sv        : dma_align / dma_iopmp /
#                             dma_channel (DMA v2), co mo hinh slave rieng
#   ./run_soc_sim.sh pg     - tb_pg.sv         : power gating mien PD_ACC
#                             (PMU, isolation, mat nguon -> X, SVA thu tu)
#   ./run_soc_sim.sh all    - tat ca (mac dinh)
#
# Bien moi truong ghi de duoc:
#   XSIM_BIN   thu muc bin cua Vivado  (mac dinh: /d/Xilinx/Vivado/2024.1/bin)
#   FW_MEM     anh firmware cho che do fw
#   OUT_DIR    thu muc lam viec        (mac dinh: ./sim_work)
#   SAIF=1     che do fw ghi them sim_work/fw.saif de Genus annotate power
#              (chay Genus voi MCU_SAIF=<duong dan toi file do>).  Mac dinh tat
#              vi no lam cham lan chay dang ke.
#   COV=1      do code coverage (statement/branch/condition/toggle) moi mode vao
#              sim_work/cov/xsim.codeCov/<mode>.  Sau do:
#                  ./run_soc_sim.sh cov   - gop moi mode -> sim_work/cov_report/
#              (html + text) va in bang % theo module RTL (tb/model bi loc bo).
#              Vi du ca bo: COV=1 ./run_soc_sim.sh all && ./run_soc_sim.sh cov
set -euo pipefail

# Cac binary cua Vivado la chuong trinh Windows: chung khong hieu duong dan kieu
# MSYS (/d/...).  `winpath` doi sang dang o dia khi dang chay duoi Git Bash, va
# la ham dong nhat o moi noi khac.
if command -v cygpath >/dev/null 2>&1; then
    winpath() { cygpath -m "$1"; }
else
    winpath() { printf '%s' "$1"; }
fi

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RTL="$(winpath "$(cd "$HERE/.." && pwd)")"
REPO="$(winpath "$(cd "$HERE/../../../../../../.." && pwd)")"   # .../MCU_LowPower_GeneralPurpose
HERE="$(winpath "$HERE")"

XSIM_BIN="${XSIM_BIN:-/d/Xilinx/Vivado/2024.1/bin}"
OUT_DIR="$(winpath "${OUT_DIR:-$HERE/sim_work}")"
FW_MEM="$(winpath "${FW_MEM:-$REPO/Driver/my_soc_firmware_word.mem}")"
APB_TB="$REPO/Test_bench/SoC_testbench.sv"
MEM_TB="$HERE/tb_mem_paths.sv"
ASCON_TB="$HERE/tb_ascon_apb.sv"
FW_TB="$REPO/Driver/tb_top_soc.v"
MODE="${1:-all}"
SAIF="${SAIF:-0}"
COV="${COV:-0}"

# Them vao moi lenh xelab: COV=1 -> database code coverage rieng cho tung mode
# (cung thu muc cov/ de `cov` gop).  Rong khi COV=0 nen lan chay thuong y nguyen.
cov_opts() {
    if [ "$COV" = "1" ]; then
        # --cc_libs: moi mode bien dich vao thu vien rieng (-work <mode>), mac dinh
        # XSim chi do thu vien work -> database rong.
        printf -- '--cc_type sbct --cc_libs --cov_db_dir cov --cov_db_name %s' "$1"
    fi
}

export PATH="$XSIM_BIN:$PATH"
command -v xvlog.bat >/dev/null 2>&1 || { echo "khong tim thay xvlog trong $XSIM_BIN"; exit 1; }

mkdir -p "$OUT_DIR"
cd "$OUT_DIR"

# Danh sach RTL: moi .v duoi rtl/ TRU cac ban sao luu, cong them mo hinh hanh vi
# cua macro SRAM (trong luong that no la hard macro doc tu .lib/.lef).
# Bo ba file DMA v2 (dma_channel.v, dma_align.v, dma_iopmp.v): v2 de danh tai su
# dung, SoC dung DMA GOC trong dma_core.v.  dma_channel.v trung ten module voi
# ban goc, truoc day chi "dung" nho thu tu sort (VRFC 10-3609).  Che do `dma`
# van test v2 bang danh sach file rieng.
find "$RTL" -name '*.v' ! -path '*/core.bak*' ! -path '*/tests/*' \
    ! -path '*/interrupt/dma/dma_channel.v' ! -path '*/interrupt/dma/dma_align.v' \
    ! -path '*/interrupt/dma/dma_iopmp.v' | sort > rtl_files.f
echo "$RTL/tests/models/srambank_256x4x32_6t122.v" >> rtl_files.f
echo "$RTL/tests/models/srambank_128x4x20_6t122.v" >> rtl_files.f   # tag cache

INC=(-i "$RTL" -i "$RTL/interrupt/CLINT" -i "$RTL/interrupt/dma" -i "$RTL/interrupt/plic" -i "$RTL/memory")

run_apb() {
    echo "=== APB peripheral testbench ==="
    xvlog.bat -sv -work apb "${INC[@]}" -f rtl_files.f "$APB_TB" > xvlog_apb.log
    xelab.bat -relax -s apb_sim $(cov_opts apb) -timescale 1ns/1ps apb.SoC_testbench -L apb > xelab_apb.log
    printf 'run all\nquit\n' > run.tcl
    xsim.bat apb_sim -tclbatch run.tcl | tee xsim_apb.log
    grep -E 'PASS COUNT|FAIL COUNT|RESULT' xsim_apb.log || true
}

run_fw() {
    echo "=== firmware testbench (ROM = $FW_MEM) ==="
    # ROM la bang case tong hop duoc, khong nap duoc luc chay -> bake truoc va
    # cho thu muc nay len TRUOC rtl/ tren duong dan include.
    python "$HERE/gen_boot_rom.py" "$FW_MEM" "$OUT_DIR/fw_inc"
    xvlog.bat -sv -work fw -i "$OUT_DIR/fw_inc" "${INC[@]}" -f rtl_files.f "$FW_TB" > xvlog_fw.log
    # log_saif doi netlist co thong tin trace, nen SAIF=1 phai elaborate voi
    # -debug typical.  Chay cham hon nhieu - do la ly do no khong bat mac dinh.
    XELAB_DEBUG=""
    if [ "$SAIF" = "1" ]; then XELAB_DEBUG="-debug typical"; fi
    xelab.bat -relax $XELAB_DEBUG -s fw_sim $(cov_opts fw) -timescale 1ns/1ps fw.tb_top_soc -L fw > xelab_fw.log
    if [ "$SAIF" = "1" ]; then
        # Toggle count cho Genus: khong co no thi report_power ap toggle rate
        # mac dinh len ca 84 macro SRAM cung luc, ra con so cao gap hang chuc lan.
        printf 'open_saif "fw.saif"\nlog_saif [get_objects -r /tb_top_soc/*]\nrun all\nclose_saif\nquit\n' > run.tcl
    else
        printf 'run all\nquit\n' > run.tcl
    fi
    xsim.bat fw_sim -tclbatch run.tcl > xsim_fw.log
    if [ "$SAIF" = "1" ]; then
        if [ -s fw.saif ]; then
            echo "SAIF: $OUT_DIR/fw.saif ($(wc -c < fw.saif) byte) -> chay Genus voi MCU_SAIF tro toi file nay"
        else
            echo "SAIF: KHONG sinh duoc fw.saif, xem xsim_fw.log"
        fi
    fi
    grep -E '\[TB\]\[PASS\]|\[TB\]\[FAIL\]|SIMULATION' xsim_fw.log || true
    # R13 - monitor trong core/riscv_pipeline.v: moi lenh duong sai sau JALR ma
    # ban R2 cu da de chay. [R13][FAIL] nghia la flush_ex_mem lai thieu term.
    # Monitor in 32 lan dau roi chi in o #64, #128, ... nen dong cuoi mang so dem.
    { grep -E '^\[R13\]' xsim_fw.log || true; } | head -n 8
    printf 'R13 (dong cuoi): '; { grep -E '^\[R13\]' xsim_fw.log || echo 'khong co'; } | tail -n 1
    # `|| true` la BAT BUOC: voi set -euo pipefail, mot lan chay khong in duoc
    # ky tu UART nao lam grep tra 1 -> ca script THOAT, va run_mem khong bao gio
    # chay. Tuc la mot regression o fw se GIAU luon ket qua cua mem.
    printf 'UART: '; { grep -o 'char=.' xsim_fw.log || true; } | sed 's/char=//' | tr -d '\n'; echo
}

run_mem() {
    echo "=== memory-path testbench ==="
    xvlog.bat -sv -work mem "${INC[@]}" -f rtl_files.f "$MEM_TB" > xvlog_mem.log
    xelab.bat -relax -s mem_sim $(cov_opts mem) -timescale 1ns/1ps mem.tb_mem_paths -L mem > xelab_mem.log
    printf 'run all
quit
' > run.tcl
    xsim.bat mem_sim -tclbatch run.tcl > xsim_mem.log
    grep -E '^\[FAIL\]|^\[INFO\]|PASS COUNT|FAIL COUNT|TIMEOUTS|RESULT' xsim_mem.log || true
}

run_core() {
    echo "=== core testbench: R13 / R14 (ROM = tests/core_jalr.mem) ==="
    # Cung co che voi run_fw: anh ROM la bang case, bake truoc vao mot thu muc
    # include rieng dat TRUOC rtl/.
    python "$HERE/gen_boot_rom.py" "$HERE/core_jalr.mem" "$OUT_DIR/core_inc"
    xvlog.bat -sv -work core -i "$OUT_DIR/core_inc" "${INC[@]}" -f rtl_files.f "$HERE/tb_core_jalr.sv" > xvlog_core.log
    xelab.bat -relax -s core_sim $(cov_opts core) -timescale 1ns/1ps core.tb_core_jalr -L core > xelab_core.log
    printf 'run all\nquit\n' > run.tcl
    xsim.bat core_sim -tclbatch run.tcl > xsim_core.log
    grep -E '\[TB\]|^\[R13\]|PASS COUNT|RESULT' xsim_core.log || true
}

run_ascon() {
    echo "=== ASCON KAT testbench ==="
    xvlog.bat -sv -work asc "${INC[@]}" -f rtl_files.f "$ASCON_TB" > xvlog_ascon.log
    xelab.bat -relax -s ascon_sim $(cov_opts ascon) -timescale 1ns/1ps asc.tb_ascon_apb -L asc > xelab_ascon.log
    printf 'run all
quit
' > run.tcl
    xsim.bat ascon_sim -tclbatch run.tcl > xsim_ascon.log
    grep -E '^\[TB\]\[FAIL\]|PASS COUNT|FAIL COUNT|RESULT' xsim_ascon.log || true
}

run_sys() {
    echo "=== sys testbench: SYSCON / Debug Module / WFI (ROM = tests/sys_ctrl.mem) ==="
    python "$HERE/gen_sys_ctrl_mem.py" > /dev/null
    python "$HERE/gen_boot_rom.py" "$HERE/sys_ctrl.mem" "$OUT_DIR/sys_inc"
    xvlog.bat -sv -work sys -i "$OUT_DIR/sys_inc" "${INC[@]}" -f rtl_files.f "$HERE/tb_sys_ctrl.sv" > xvlog_sys.log
    xelab.bat -relax -s sys_sim $(cov_opts sys) -timescale 1ns/1ps sys.tb_sys_ctrl -L sys > xelab_sys.log
    printf 'run all
quit
' > run.tcl
    xsim.bat sys_sim -tclbatch run.tcl > xsim_sys.log
    grep -E '\[TB\]|PASS COUNT|RESULT' xsim_sys.log || true
}

run_irq() {
    echo "=== irq testbench: PMP + CLIC (ROM = tests/irq_pmp.mem) ==="
    python "$HERE/gen_irq_pmp_mem.py" > /dev/null
    python "$HERE/gen_boot_rom.py" "$HERE/irq_pmp.mem" "$OUT_DIR/irq_inc"
    xvlog.bat -sv -work irq -i "$OUT_DIR/irq_inc" "${INC[@]}" -f rtl_files.f "$HERE/tb_irq_pmp.sv" > xvlog_irq.log
    xelab.bat -relax -s irq_sim $(cov_opts irq) -timescale 1ns/1ps irq.tb_irq_pmp -L irq > xelab_irq.log
    printf 'run all\nquit\n' > run.tcl
    xsim.bat irq_sim -tclbatch run.tcl > xsim_irq.log
    grep -E '\[TB\]|PASS COUNT|RESULT' xsim_irq.log || true
}

run_per() {
    echo "=== peripheral testbench: pinmux / UART1 / TIM0-1 / CLIC ID ==="
    xvlog.bat -sv -work per "${INC[@]}" -f rtl_files.f "$HERE/tb_periph.sv" > xvlog_per.log
    xelab.bat -relax -s per_sim $(cov_opts per) -timescale 1ns/1ps per.tb_periph -L per > xelab_per.log
    printf 'run all\nquit\n' > run.tcl
    xsim.bat per_sim -tclbatch run.tcl > xsim_per.log
    grep -E '\[TB\]|PASS COUNT|RESULT' xsim_per.log || true
}

run_amo() {
    echo "=== amo testbench: AMO bang CPU that (ROM = tests/amo_core.mem) ==="
    python "$HERE/gen_amo_mem.py" > /dev/null
    python "$HERE/gen_boot_rom.py" "$HERE/amo_core.mem" "$OUT_DIR/amo_inc"
    xvlog.bat -sv -work amo -i "$OUT_DIR/amo_inc" "${INC[@]}" -f rtl_files.f "$HERE/tb_amo_core.sv" > xvlog_amo.log
    xelab.bat -relax -s amo_sim $(cov_opts amo) -timescale 1ns/1ps amo.tb_amo_core -L amo > xelab_amo.log
    printf 'run all
quit
' > run.tcl
    xsim.bat amo_sim -tclbatch run.tcl > xsim_amo.log
    grep -E '\[TB\]|PASS COUNT|RESULT' xsim_amo.log || true
}

run_fpuv() {
    echo "=== fpu_unit testbench: so voi mo hinh tham chieu chinh xac ==="
    # Chi can floating_point_unit.v - khong compile ca SoC (giong run_pmp).
    python "$HERE/gen_fpu_vectors.py" > /dev/null
    cp "$HERE/fpu_vectors.mem" "$OUT_DIR/fpu_vectors.mem"
    xvlog.bat -sv -work fpuv -i "$RTL" "$RTL/core/block_unit/floating_point_unit.v" "$HERE/tb_fpu_unit.sv" > xvlog_fpuv.log
    xelab.bat -relax -s fpuv_sim $(cov_opts fpuv) -timescale 1ns/1ps fpuv.tb_fpu_unit -L fpuv > xelab_fpuv.log
    printf 'run all
quit
' > run.tcl
    xsim.bat fpuv_sim -tclbatch run.tcl > xsim_fpuv.log
    grep -E '\[TB\]|PASS COUNT|RESULT' xsim_fpuv.log || true
}

run_fpu() {
    echo "=== fpu testbench: RV32F bang CPU that (ROM = tests/fpu_core.mem) ==="
    python "$HERE/gen_fpu_mem.py" > /dev/null
    python "$HERE/gen_boot_rom.py" "$HERE/fpu_core.mem" "$OUT_DIR/fpu_inc"
    xvlog.bat -sv -work fpu -i "$OUT_DIR/fpu_inc" "${INC[@]}" -f rtl_files.f "$HERE/tb_fpu_core.sv" > xvlog_fpu.log
    xelab.bat -relax -s fpu_sim $(cov_opts fpu) -timescale 1ns/1ps fpu.tb_fpu_core -L fpu > xelab_fpu.log
    printf 'run all
quit
' > run.tcl
    xsim.bat fpu_sim -tclbatch run.tcl > xsim_fpu.log
    grep -E '\[TB\]|PASS COUNT|RESULT' xsim_fpu.log || true
}

run_pg() {
    echo "=== pg testbench: power gating mien PD_ACC (CORDIC + ASCON) ==="
    xvlog.bat -sv -work pg "${INC[@]}" -f rtl_files.f "$HERE/tb_pg.sv" > xvlog_pg.log
    xelab.bat -relax -s pg_sim $(cov_opts pg) -timescale 1ns/1ps pg.tb_pg -L pg > xelab_pg.log
    printf 'run all\nquit\n' > run.tcl
    xsim.bat pg_sim -tclbatch run.tcl > xsim_pg.log
    grep -E '\[TB\]|PASS COUNT|RESULT' xsim_pg.log || true
    # Moi vi pham thu tu bat/tat hay ro X qua isolation la mot dong [SVA]
    # (pmu_pd_ctrl.v, top_soc.v). Testbench khong dem duoc chung, nen dem o day.
    local sva
    sva=$(grep -c '\[SVA\]' xsim_pg.log || true)
    echo "SVA vi pham: $sva"
    if [ "$sva" != "0" ]; then
        grep '\[SVA\]' xsim_pg.log | head -n 10
        echo "RESULT: FAIL (SVA)"
    fi
}

run_pmp() {
    echo "=== pmp_unit testbench: ge32 + dc_q so voi mo hinh dac ta ==="
    # Chi can pmp_unit.v - khong compile ca SoC.
    xvlog.bat -sv -work pmp "$RTL/core/block_unit/pmp_unit.v" "$HERE/tb_pmp_unit.sv" > xvlog_pmp.log
    xelab.bat -relax -s pmp_sim $(cov_opts pmp) -timescale 1ns/1ps pmp.tb_pmp_unit -L pmp > xelab_pmp.log
    printf 'run all
quit
' > run.tcl
    xsim.bat pmp_sim -tclbatch run.tcl > xsim_pmp.log
    grep -E '\[TB\]|PASS COUNT|RESULT' xsim_pmp.log || true
}

run_dma() {
    echo "=== dma testbench: dma_align / dma_iopmp / dma_channel (DMA v2) ==="
    # Chi bien dich dung cac file can thiet, KHONG dung rtl_files.f: dma_core.v
    # van giu ban `dma_channel` CU nen se de len ban moi (VRFC 10-3609).
    xvlog.bat -sv -work dma -i "$RTL/interrupt/dma"         "$RTL/utils/fifo_sync.v"         "$RTL/utils/utils_dma.v"         "$RTL/interrupt/dma/dma_align.v"         "$RTL/interrupt/dma/dma_iopmp.v"         "$RTL/interrupt/dma/dma_channel.v"         "$HERE/tb_dma.sv" > xvlog_dma.log
    xelab.bat -relax -s dma_sim $(cov_opts dma) -timescale 1ns/1ps dma.tb_dma -L dma > xelab_dma.log
    printf 'run all
quit
' > run.tcl
    xsim.bat dma_sim -tclbatch run.tcl > xsim_dma.log
    grep -E '^\[FAIL\]|^=== |PASS COUNT|FAIL COUNT|RESULT' xsim_dma.log || true
}

run_cov() {
    echo "=== coverage: gop moi database trong $OUT_DIR/cov ==="
    [ -d cov/xsim.codeCov ] || { echo "chua co database - chay COV=1 ./run_soc_sim.sh <mode|all> truoc"; exit 1; }
    # Vivado 2025.1: code coverage chi doc duoc bang co -cc_dir/-cc_db/-cc_report
    # (-cov_db_dir/-cov_db_name trong -help thoat im lang, khong sinh report).
    # Gop 14 database trong MOT lan xcrg bi segfault (2025.1): moi mode mot report
    # rieng cov_report/<mode>/, cov_summary.py lay diem CAO NHAT moi file qua cac mode
    # (chan duoi cua coverage hop that).
    # Windows khoa thu muc khi report cu dang mo (trinh duyet/Explorer): ghi sang ten moi.
    local rep=cov_report d m
    rm -rf "$rep" 2>/dev/null || { rep="cov_report_$(date +%H%M%S)"; echo "cov_report dang bi khoa -> $rep"; }
    mkdir -p "$rep"
    for d in cov/xsim.codeCov/*/; do
        m="$(basename "$d")"
        if xcrg.bat -cc_dir cov/xsim.codeCov -cc_db "$m" -cc_report "$rep/$m" -nolog > "$rep/$m.console.log" 2>&1 \
           && [ -f "$rep/$m/codeCoverageReport/modules.html" ]; then
            printf '  %-6s %s\n' "$m" "$(grep -E 'Line Coverage Score' "$rep/$m.console.log" | tr -s ' ')"
        else
            echo "  $m: xcrg loi - xem $rep/$m.console.log"
        fi
    done
    echo "HTML tung mode: $OUT_DIR/$rep/<mode>/codeCoverageReport/dashboard.html"
    python "$HERE/cov_summary.py" "$rep" "$RTL" | tee cov_summary.txt
}

case "$MODE" in
    cov)   run_cov ;;
    apb)   run_apb ;;
    fw)    run_fw ;;
    mem)   run_mem ;;
    ascon) run_ascon ;;
    core)  run_core ;;
    sys)   run_sys ;;
    irq)   run_irq ;;
    per)   run_per ;;
    pmp)   run_pmp ;;
    amo)   run_amo ;;
    fpu)   run_fpu ;;
    fpuv)  run_fpuv ;;
    dma)   run_dma ;;
    pg)    run_pg ;;
    all)   run_apb; run_fw; run_mem; run_ascon; run_core; run_sys; run_irq; run_per; run_pmp; run_amo; run_fpu; run_fpuv; run_dma; run_pg ;;
    *)     echo "cach dung: [COV=1] $0 [apb|fw|mem|ascon|core|sys|irq|per|pmp|amo|fpu|fpuv|dma|pg|all|cov]"; exit 1 ;;
esac
