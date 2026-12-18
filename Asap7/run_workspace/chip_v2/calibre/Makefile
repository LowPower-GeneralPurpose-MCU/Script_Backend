# Calibre DRC / LVS cho chip_top (chip_v2) tren GDS cua chip_v2/innovus
# (tcl/chip_top.tcl).  Dung chung Makefile + scripts cua mcu_v2/calibre (nhu
# Risc_V dung cua mcu); CAL_ROOT = thu muc nay nen reports/, logs/, run_*/
# khong de len ket qua top_soc.
#     cd Asap7/run_workspace/chip_v2/calibre && make drc
#     cd Asap7/run_workspace/chip_v2/calibre && make lvs
# Moi bien dong lenh cua mcu_v2/calibre/Makefile dung duoc o day (CAL_CORES,
# DRC_GROUPS, DRC_MAX_RESULTS, CAL_GDS, CAL_NETLIST, LVS_EXTRA_POWER ...).
# Die 1270 um: aux4 (M4-M7.AUX.4) khong chay mac dinh, nhu mcu_v2.

CAL_SCRIPTS := $(abspath ../../mcu_v2/calibre/scripts)
# `make view` mo GDS chip; `make gdscheck` cua mcu_v2 doc ../innovus/tcl/project_config.tcl
# (chi co o mcu_v2) nen KHONG dung duoc o day.
GDS_TOP ?= $(if $(CAL_GDS),$(CAL_GDS),../innovus/outputs/chip_top.gds)

include ../../mcu_v2/calibre/Makefile
