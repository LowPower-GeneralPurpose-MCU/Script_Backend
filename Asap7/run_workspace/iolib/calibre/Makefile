# Calibre DRC / LVS cho cell thu vien IO tu tao (Asap7/Script/iolib).
# DRC dung chung Makefile + scripts cua mcu_v2/calibre (nhu Risc_V); LVS doc
# thang CDL do generator sinh, khong qua v2lvs.
#     cd Asap7/run_workspace/iolib/calibre && make drc CELL=ESD_N_TEST
#     cd Asap7/run_workspace/iolib/calibre && make lvs_cell CELL=ESD_N_TEST
#     make drc CELL=IO_BIDIR ; make lvs_cell CELL=IO_BIDIR   (cell thu vien)
# Offset luat track M4-M7 = 0: cell dat goc (0,0), khong co DEF.

CELL ?= ESD_N_TEST
export IOLIB_CELL := $(CELL)
# Cell thu (ESD_*_TEST, iolib_ring_test) nam trong iolib/test/<cell>.gds/.cdl;
# cell thu vien (IO_IN ... IO_FILL4) nam chung asap7_iolib.gds/.cdl (nhieu top,
# LAYOUT/SOURCE PRIMARY chon cell).  project_setup.tcl chon GDS cung quy tac.
IOLIB_DIR := $(abspath ../../../asap7/iolib)
export IOLIB_CDL  := $(firstword $(wildcard $(IOLIB_DIR)/test/$(CELL).cdl) $(IOLIB_DIR)/asap7_iolib.cdl)
# CDL std cell PDK: IO_IN/OUT/BIDIR (va ring test) goi BUFx4, INVx1, ...
# Thu lan luot nhu mcu_v2 (genus/rtl/flow/project_config.tcl): ASAP7_STDCELL_ROOT,
# $ASAP7_ROOT|$ASAP7_HOME/asap7sc7p5t_28, submodule trong repo, roi
# /home/user1/Desktop/asap7 (noi mcu_v2 LVS doc CDL tren may Linux; submodule
# trong repo chi co rul/).  Lay file dau tien ton tai.
STD_CDL_NAME := CDL/LVS/asap7sc7p5t_28_R.cdl
STD_CDL_CANDIDATES := $(if $(ASAP7_STDCELL_ROOT),$(ASAP7_STDCELL_ROOT)/$(STD_CDL_NAME)) \
    $(if $(ASAP7_ROOT),$(ASAP7_ROOT)/asap7sc7p5t_28/$(STD_CDL_NAME)) \
    $(if $(ASAP7_HOME),$(ASAP7_HOME)/asap7sc7p5t_28/$(STD_CDL_NAME)) \
    $(abspath ../../../asap7/asap7sc7p5t_28)/$(STD_CDL_NAME) \
    /home/user1/Desktop/asap7/asap7sc7p5t_28/$(STD_CDL_NAME)
export IOLIB_STD_CDL ?= $(firstword $(wildcard $(STD_CDL_CANDIDATES)) $(STD_CDL_CANDIDATES))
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
