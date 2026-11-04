# Calibre DRC / LVS cho riscv_pipeline (Risc_V, khong SRAM) tren GDS cua
# innovus/tcl/steps/08_export.tcl.  Dung chung Makefile + scripts cua
# mcu/calibre; chi project_setup.tcl la rieng.  reports/, logs/, run_*/ nam o
# day nen khong de len ket qua top_soc.
#     cd Asap7/run_workspace/Risc_V/calibre && make drc
#     cd Asap7/run_workspace/Risc_V/calibre && make lvs
# Moi bien dong lenh cua mcu/calibre/Makefile dung duoc o day (CAL_CORES,
# DRC_GROUPS, DRC_MAX_RESULTS, CAL_GDS ...).
#
# Khac mcu: mac dinh chay CA 6 nhom, ke ca aux4 (M4-M7.AUX.4).  Tren top_soc
# aux4 an > 70 GB RAM vi lop M*_1X_EXGAP (< 1000 um) phu ca die; die riscv
# ~92 um nen khong co van de do.

CAL_SCRIPTS := $(abspath ../../mcu/calibre/scripts)
DRC_DEFAULT_GROUPS ?= feol m1_m3 m4_m5 m6_m7 m8_m9 aux4

include ../../mcu/calibre/Makefile
