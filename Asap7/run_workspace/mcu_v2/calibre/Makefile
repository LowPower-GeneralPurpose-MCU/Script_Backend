# Calibre DRC / LVS cho top_soc tren GDS cuoi, chay sau KHOI 16
# (hoac KHOI 16 cua innovus/tcl/innovus.tcl).  Khung theo pv/ cua thay:
# setup sinh scripts/sourceme tu project_setup.tcl, moi buoc chay trong
# run_<buoc>/ voi header run.<buoc>.cal + INCLUDE deck.
#     cd Asap7/run_workspace/mcu_v2/calibre && make drc
#     cd Asap7/run_workspace/mcu_v2/calibre && make lvs
#     cd Asap7/run_workspace/mcu_v2/calibre && make drc_lic   (thu license, vai phut)
#
# Bien doi duoc tu dong lenh:
#     make drc CAL_CORES=8          so CPU cho -turbo (mac dinh 4)
#     make drc CAL_HYPER=0          bo -hyper (mac dinh bat: -turbo 4 -hyper la lenh
#                                   duy nhat da lay duoc license, xem project_setup.tcl)
#     make drc DRC_GROUPS="m6_m7"   chi chay cac nhom rule nay, giu ket qua nhom khac
#                                   trong run_drc/ (nhom: feol m1_m3 m4_m5 m6_m7 m8_m9 aux4,
#                                   mac dinh 5 nhom dau lan luot; aux4 = M4-M7.AUX.4
#                                   an > 70 GB RAM, chi chay khi goi ten, xem run_drc.sh)
#     make drc DRC_MAX_RESULTS=ALL  so ket qua toi da / rule trong DB (mac dinh 1000)
#     make drc DRC_EXCLUDE_CELLS=NONE  kiem ca hop den SRAM (mac dinh EXCLUDE CELL
#                                   2 master SRAM, xem project_setup.tcl)
#     make drc VAR_M4_YOFFSET=-90   ghi de offset luat track (0.1 nm); mac dinh
#                                   tinh tu TRACKS cua innovus/outputs/top_soc_pnr.def
#                                   (cung VAR_M5_XOFFSET, VAR_M6_YOFFSET, VAR_M7_XOFFSET)
#     make lvs LVS_RECOGNIZE_GATES=NONE  nhu deck goc (mac dinh ALL, xem run_lvs.sh)
#     make lvs LVS_BOX_PHYS=1       box ca filler/tap nhu thay (mac dinh chi box SRAM,
#                                   xem project_setup.tcl)
#     make lvs V2LVS_OPTS="-64 -sn" option v2lvs (mac dinh nhu thay)
#     make drc CAL_GDS=... CAL_DEF=...  /  make lvs CAL_NETLIST=...
#     make drc CALIBRE=/duong/dan/calibre   /   make lvs V2LVS=/duong/dan/v2lvs
#
# Antenna (target ant cua thay): deck ASAP7 khong co luat antenna nen bo.

SUMMARY_DRC := reports/drc_summary.rpt
SUMMARY_LVS := reports/lvs_summary.rpt

# Bo script dung chung.  Risc_V/calibre/Makefile dat CAL_SCRIPTS (tro ve day)
# roi include file nay; CAL_ROOT = thu muc goi make (project_setup.tcl,
# scripts/sourceme, reports/, logs/, run_*/ cua thiet ke do).
CAL_SCRIPTS ?= $(CURDIR)/scripts
export CAL_ROOT := $(CURDIR)

export CAL_CORES CAL_HYPER CALIBRE V2LVS V2LVS_OPTS DRC_MAX_RESULTS DRC_GROUPS DRC_DEFAULT_GROUPS LVS_BOX_PHYS LVS_RECOGNIZE_GATES LVS_EXTRA_POWER DRC_EXCLUDE_CELLS
export CAL_GDS CAL_NETLIST CAL_DEF CAL_DRC_DECK CAL_LVS_DECK CAL_CDL_DIR
export VAR_M4_YOFFSET VAR_M5_XOFFSET VAR_M6_YOFFSET VAR_M7_XOFFSET

# clean_drc / clean_lvs KHONG khai .PHONY: make bo qua pattern rule clean_%
# cho target .PHONY.
.PHONY: setup drc drc_lic lvs all clean gdscheck view

# Mo GDS trong Calibre DESIGNrev (Verification > Start RVE > LVS > run_lvs/svdb).
# calibredrv la script bash nhung /bin/sh la dash -> goi qua bash.  calibrewb
# can libtiff.so.5, Ubuntu chi co .so.6 -> symlink trong ~/calibre_libs (khong
# can sudo, chi anh huong tien trinh nay).
CALIBREDRV ?= $(shell command -v calibredrv 2>/dev/null)
view:
	@test -n "$(CALIBREDRV)" || { echo "khong thay calibredrv trong PATH - dat CALIBREDRV=..."; exit 1; }
	@mkdir -p $(HOME)/calibre_libs
	@if ! ldconfig -p | grep -q 'libtiff.so.5 '; then \
	    t=$$(ls /usr/lib/x86_64-linux-gnu/libtiff.so.6* 2>/dev/null | head -1); \
	    if [ -n "$$t" ]; then ln -sf $$t $(HOME)/calibre_libs/libtiff.so.5; echo "libtiff.so.5 -> $$t"; \
	    else echo "khong thay libtiff.so.6 - DESIGNrev co the khong mo duoc"; fi; fi
	cd $(if $(wildcard run_lvs),run_lvs,.) && \
	LD_LIBRARY_PATH=$(HOME)/calibre_libs:$$LD_LIBRARY_PATH bash $(CALIBREDRV) $(abspath $(GDS_TOP)) &

# Trung ten std cell giua GDS macro OpenFinRAM va GDS thu vien (LVS 2026-12-07:
# 86 std cell INCORRECT, VSS nhap VDD).  Chi doc file, vai phut voi top 680 MB.
#     make gdscheck  -> reports/gds_dup_check.rpt
GDS_TOP ?= $(if $(CAL_GDS),$(CAL_GDS),../innovus/outputs/top_soc.gds)
gdscheck:
	@/bin/mkdir -p reports
	echo 'source ../innovus/tcl/project_config.tcl; puts "@@LIB $$STD_GDS_FILES"; puts "@@MAC $$SRAM_BB_GDS_FILES"' \
	    | tclsh | sed -n 's/^@@//p' > reports/.gds_paths
	@cat reports/.gds_paths
	python3 -I $(CAL_SCRIPTS)/gds_dup_check.py --top $(GDS_TOP) \
	    --lib $$(sed -n 's/^LIB //p' reports/.gds_paths) \
	    --macro $$(sed -n 's/^MAC //p' reports/.gds_paths) \
	    --lvs-summary $(SUMMARY_LVS) --out reports/gds_dup_check.rpt

setup:
	@tclsh $(CAL_SCRIPTS)/gen_env.tcl

# Ma thoat cua calibre khong dung lam ket luan (bo qua bang dau '-'); ket luan
# la dong dau cua file tom tat do summarize.tcl ghi tu bao cao Calibre.
# gen_env.tcl hong (thieu dau vao) thi tu ghi FAIL vao file tom tat.
# DRC_GROUPS dat thi giu run_drc/ (ket qua cac nhom khac); run_drc.sh tu xoa
# ket qua cu cua nhom no chay lai.
drc:
	@/bin/echo "INFO: Running Calibre DRC"
	@/bin/mkdir -p logs reports
	/bin/rm -rf $(if $(DRC_GROUPS),,run_$@) $(SUMMARY_DRC)
	tclsh $(CAL_SCRIPTS)/gen_env.tcl $@
	/bin/mkdir -p run_$@
	-cd run_$@ && /bin/bash $(CAL_SCRIPTS)/run_drc.sh 2>&1 | tee calibre_$@.log
	tclsh $(CAL_SCRIPTS)/summarize.tcl $@
	@head -n 1 $(SUMMARY_DRC) | grep -qx PASS || { echo "DRC KHONG DAT - xem $(SUMMARY_DRC)"; exit 1; }

# Thu license (vai phut, khong chay rule nao, khong dung run_drc/ va reports/):
# file cal cua make drc co / khong DRC SELECT CHECK, xem scripts/lic_probe.sh.
# Can run_drc/ cua mot lan make drc truoc (dung o license cung duoc).
drc_lic:
	@/bin/mkdir -p logs
	tclsh $(CAL_SCRIPTS)/gen_env.tcl
	/bin/rm -rf run_lic
	/bin/mkdir -p run_lic
	-cd run_lic && /bin/bash $(CAL_SCRIPTS)/lic_probe.sh 2>&1 | tee ../logs/lic_probe.log

lvs:
	@/bin/echo "INFO: Running Calibre V2LVS + LVS"
	@/bin/mkdir -p logs reports
	/bin/rm -rf run_$@ $(SUMMARY_LVS)
	tclsh $(CAL_SCRIPTS)/gen_env.tcl $@
	/bin/mkdir -p run_$@
	-cd run_$@ && tclsh $(CAL_SCRIPTS)/v2lvs.tcl 2>&1 | tee calibre_v2lvs.log
	-cd run_$@ && /bin/bash $(CAL_SCRIPTS)/run_lvs.sh 2>&1 | tee calibre_$@.log
	tclsh $(CAL_SCRIPTS)/summarize.tcl $@
	@head -n 1 $(SUMMARY_LVS) | grep -qx PASS || { echo "LVS KHONG DAT - xem $(SUMMARY_LVS)"; exit 1; }

# make -k all: chay LVS ca khi DRC khong dat.
all: drc lvs

clean_%:
	/bin/rm -rf run_$*

clean: clean_drc clean_lvs
	/bin/rm -rf logs reports scripts/sourceme
