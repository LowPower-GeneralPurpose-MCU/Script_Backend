# Conformal LEC cho top_soc: netlist Genus (golden) vs netlist Innovus (revised).
# Chay sau KHOI 16 cua innovus/tcl/innovus.tcl:
#     cd Asap7/run_workspace/mcu_v2/conformal && make all
#
# Bien doi duoc tu dong lenh:
#     make all LEC=lec_64            ten lenh Conformal tren may
#     make all LEC_MODE=flat         so phang thay cho so phan cap
#     make all LEC_THREADS=4         so thread (mac dinh 1: nhieu thread lam
#                                    lec treo tren may nay, xem conformal.tcl)
#
# RTL -> netlist Genus (thay cho mcu/lec_rtl/ chay tay): dofile Genus tu sinh
# (genus/outputs/genus_mapping_hints.do = write_do_lec, so rtl -> fv_map ->
# netlist, SRAM da la notranslate).  Chay trong run_rtl/, fv -> ../../genus/fv:
#     make rtl                       -> reports/lec_rtl_verdict.txt (PASS/FAIL)

LEC     ?= lec
GOLDEN  ?= ../genus/outputs/top_soc_syn.v
REVISED ?= ../innovus/outputs/top_soc_pnr.v
VERDICT := reports/lec_verdict.txt
RTL_DOFILE  ?= ../genus/outputs/genus_mapping_hints.do
RTL_VERDICT := reports/lec_rtl_verdict.txt
# De trong = xoa set_parallel_option/set_compare_options (khong remote agent).
RTL_THREADS ?=
# 1 = bo analyze_datapath (no tach lec -rmt_agent, agent treo tren may nay)
LEC_RTL_NODP ?= 1
comma := ,

export LEC_GOLDEN  := $(abspath $(GOLDEN))
export LEC_REVISED := $(abspath $(REVISED))
export LEC_MODE
export LEC_THREADS

.PHONY: all rtl clean

# Ma thoat cua lec khong dung lam ket luan (bo qua bang dau '-'); ket luan la
# dong dau cua $(VERDICT) do conformal.tcl ghi.  Thieu file = lec chet giua chung.
all: $(GOLDEN) $(REVISED)
	mkdir -p logs reports
	rm -f $(VERDICT)
	-$(LEC) -xl -LOGfile logs/conformal.log -NOGui -Dofile conformal.tcl -TclMode
	@test -f $(VERDICT) || { echo "LEC khong ghi $(VERDICT) - doc logs/conformal.log"; exit 1; }
	@head -n 1 $(VERDICT) | grep -qx PASS || { echo "LEC KHONG DAT - xem $(VERDICT) va reports/"; exit 1; }

# Ket luan: moi lan compare cua dofile ghi "Compare Results: PASS" va dofile
# khong in dong "ERROR: ..." nao (Different / Abort / Unknown / No compare).
rtl: $(RTL_DOFILE)
	mkdir -p logs reports run_rtl/logs
	rm -f $(RTL_VERDICT) run_rtl/fv logs/lec_rtl.log logs/lec_rtl_genus.log
	@test -d ../genus/fv || { echo "thieu ../genus/fv - Genus chua chay toi syn_map"; exit 1; }
	ln -s ../../genus/fv run_rtl/fv
	@# check_verification_information (chi la buoc chan doan) de treo: run 2026-12-07
	@# dung 62 phut o "Checking Synthesis equation...", CPU 1 %, tien trinh con
	@# lec <defunct>.  Bo no; LEC_RTL_CVI=1 giu lai.
	@# set_parallel_option / set_compare_options -threads cua dofile Genus: compare
	@# tach 4 tien trinh con, ca 4 chet ngay (<defunct>), cha cho mai (run 2026-12-07,
	@# CPU dung o 290 s trong 27 phut).  Xoa hai lenh (ban truoc) chua du: run
	@# 2026-12-07 21:02 van tach con o analyze_datapath (riscv_pipeline, 8 datapath
	@# module), con chet sau 13 s, cha cho > 1 gio.  Ep "-threads 1" con te hon:
	@# run 2026-12-07 22:57 set_parallel_option -threads 1 van bat che do remote
	@# agent (lec -rmt_agent user1-EliteMini:50102), cha + agent cung ngu (Sl) ngay
	@# o compare dau tien (fv_map -> netlist), CPU dung o 290 s.  Vi vay mac dinh
	@# XOA hai lenh (khong agent nao); RTL_THREADS=N chi de thu lai ep N thread.
	sed -E -e '$(if $(LEC_RTL_CVI),s/^$$//,s/^([[:space:]]*)check_verification_information[[:space:]]*$$/\1puts "make rtl: bo check_verification_information"/)' \
	    -e '$(if $(RTL_THREADS),/^[[:space:]]*(set_parallel_option|set_compare_options)([[:space:]]|$$)/{/-threads/!s/$$/ -threads $(RTL_THREADS)/;s/-threads[[:space:]]+[0-9$(comma)]+/-threads $(RTL_THREADS)/g;},s/^([[:space:]]*)(set_parallel_option|set_compare_options)([[:space:]].*)?$$/\1puts "make rtl: bo \2"/)' \
	    $(RTL_DOFILE) > run_rtl/lec_rtl.do
	@# analyze_datapath (trong -prepend_string cua write_hier_compare_dofile) tach
	@# lec -rmt_agent; tren may nay agent ngu mai (run 2026-12-07 23:17, riscv_pipeline).
	@# Mac dinh (LEC_RTL_NODP=1) bo no: compare chay mot tien trinh, module co
	@# MULT/DIV co the Abort -> verdict FAIL nhung co ket qua thay vi treo.  May
	@# cua thay, khong sua duoc /etc/hosts.  LEC_RTL_NODP=0 giu analyze_datapath.
	$(if $(filter-out 0,$(LEC_RTL_NODP)),sed -E -i '/prepend_string|^[[:space:]]*(eval[[:space:]]+)?analyze_datapath/s/(eval[[:space:]]+)?analyze_datapath[^;"]*;?[[:space:]]*//g' run_rtl/lec_rtl.do,@true)
	@echo "make rtl: dong parallel/compare_options trong run_rtl/lec_rtl.do:"; grep -nE 'set_parallel_option|set_compare_options|make rtl: bo' run_rtl/lec_rtl.do || true
	-cd run_rtl && $(LEC) -xl -NOGui -LOGfile ../logs/lec_rtl.log -Dofile lec_rtl.do
	-cp run_rtl/logs/lec_genus.log logs/lec_rtl_genus.log
	@# dofile Genus doi log sang ./logs/lec_genus.log (set_log_file) ngay dau
	@L=logs/lec_rtl_genus.log; [ -s $$L ] || L=logs/lec_rtl.log; \
	 n_res=$$(grep -c "Compare Results:" $$L); \
	 n_pass=$$(grep -c "Compare Results: *PASS" $$L); \
	 n_err=$$(grep -cE "^ERROR: (Different|Abort|Unknown|No compare)" $$L); \
	 n_need=$$(grep -cE "^[[:space:]]*(compare|run_hier_compare)([[:space:]]|$$)" run_rtl/lec_rtl.do); \
	 if [ "$$n_res" -ge "$$n_need" ] && [ "$$n_res" -ge 1 ] && [ "$$n_pass" = "$$n_res" ] && [ "$$n_err" = 0 ]; then v=PASS; else v=FAIL; fi; \
	 { echo $$v; echo "LEC RTL -> netlist Genus: $$n_pass/$$n_res compare PASS (dofile co $$n_need lan compare), $$n_err dong ERROR"; \
	   echo "log: $$L"; \
	   grep -hE "Compare Results:|^ERROR|LMC-|Equivalent|Non-equivalent|Abort|Unknown" logs/lec_rtl.log $$L | tail -40; } > $(RTL_VERDICT); \
	 head -n 2 $(RTL_VERDICT); [ $$v = PASS ]

# LEC.tmp.<pid> la thu muc tam cua lec; chi xoa khi tien trinh do da thoat.
clean:
	rm -rf logs reports hier.do run_rtl LEC.tmp.* *~
