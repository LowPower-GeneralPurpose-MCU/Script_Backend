# Calibre DRC / LVS cho cell thu vien IO tu tao (Asap7/Script/iolib).
# DRC dung chung Makefile + scripts cua mcu_v2/calibre (nhu Risc_V); LVS doc
# thang CDL do generator sinh, khong qua v2lvs.
#     cd Asap7/run_workspace/iolib/calibre && make drc CELL=ESD_N_TEST
#     cd Asap7/run_workspace/iolib/calibre && make lvs_cell CELL=ESD_N_TEST
# Offset luat track M4-M7 = 0: cell dat goc (0,0), khong co DEF.

CELL ?= ESD_N_TEST
export IOLIB_CELL := $(CELL)
export IOLIB_CDL  := $(abspath ../../../asap7/iolib/test/$(CELL).cdl)
export VAR_M4_YOFFSET ?= 0
export VAR_M5_XOFFSET ?= 0
export VAR_M6_YOFFSET ?= 0
export VAR_M7_XOFFSET ?= 0

CAL_SCRIPTS := $(abspath ../../mcu_v2/calibre/scripts)
DRC_DEFAULT_GROUPS ?= feol m1_m3 m4_m5 m6_m7 m8_m9

include ../../mcu_v2/calibre/Makefile

.PHONY: lvs_cell
lvs_cell:
	@/bin/mkdir -p logs reports
	tclsh $(CAL_SCRIPTS)/gen_env.tcl drc
	/bin/rm -rf run_lvs_cell && /bin/mkdir run_lvs_cell
	-cd run_lvs_cell && /bin/bash $(CURDIR)/scripts/run_cell_lvs.sh 2>&1 \
	    | tee ../logs/calibre_lvs_cell_$(CELL).log
