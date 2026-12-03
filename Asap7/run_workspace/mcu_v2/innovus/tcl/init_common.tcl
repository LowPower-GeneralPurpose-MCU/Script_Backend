############################################################
## Phan init dung chung cho moi session Innovus cua MCU
##   - tcl/innovus.tcl         (floorplan tu dong)
##   - tcl/manual/*.tcl        (floorplan bang tay theo slide)
## Goi tu thu muc mcu/innovus, sau khi da cd vao do.
############################################################

foreach dir {outputs reports verify_rpt saved logs} {
    file mkdir $dir
}

source ./preflight.tcl
source ./tcl/innovus.globals

set init_design_uniquify 1
# DA THU VA DA GO 2026-09-21: 'setGenerateViaMode -auto true' (script mau
# src/pnr/pnr/tcl/innovus.tcl dat o day).  Run 09-21 02:21 sau khi bat no +
# routeDesign -trackOpt: drc_postRoute tu 0 -> 3 vi pham (1 EndOfLine tren
# u_axi_interconnect/FE_PHN26686_..., 2 OFFGRID tren u_itcm/u_mem), KHOI 14 va
# KHOI 15 deu tat o cong DRC nen metal fill khong chay.  Ban mau chay FreePDK45
# (khong co SADP/LEF58); ASAP7 co RIGHTWAYONGRIDONLY + WIDTHTABLE nen via tu
# sinh khong an toan nhu vay.  Muon thu lai thi bat MOT MINH no, khong bat cung
# -trackOpt, de biet cai nao gay loi.

# ------------------------------------------------------------------------
# CHAN NAP DE LEN THIET KE DANG CO TRONG RAM          (them 2026-09-21)
# ------------------------------------------------------------------------
# Hai run 2026-09-21 03:42 va 06:27 mat 7 tieng vi dung mot loi nay: KHOI 0
# duoc paste lai vao DUNG session Innovus cu (innovus.log chi co MOT banner
# cho ca ba run).  init_design in ra
#     **ERROR: (IMPSYT-7329): Cannot load design with init_design, after
#     design is already in memory.  This command is skipped.
# nhung do la message cua Innovus, KHONG phai loi Tcl, nen 'source' chay tiep
# binh thuong va ca flow do len thiet ke da route xong cua run truoc:
#   - soc_std_area_by_top_inst dem ca buffer CTS + filler cua run truoc:
#       300143.6 -> 1325493.2 -> 3675242.4 um^2  (logs/soc_flow.log)
#     -> loi cao 1412.64 -> 2459.16 -> 6162.48 um (<CMD> floorPlan trong log).
#   - floorPlan -s ve lai row/track duoi day da route -> hang chuc nghin dong
#     "Flip instance ... to match row orient", day cu thanh lech track:
#     75839 OFFGRID.
#   - SRAM duoc dat lai toa do moi trong khi day cu van nam do: 133135 SHORT,
#     ke ca "Regular Wire ... & Blockage of Cell .../u_sram".
#   - addStripe chong len luoi nguon cu: 78719 Cut Short, 13531 loi VDD/VSS
#     (connectivity_powerplan.rpt day chan VDD cua CTS_ccl_*).
#   Tong: drc_powerplan 0 -> 357126 -> 500000 (cham tran -limit),
#         drc_final     0 -> 407181.
# Innovus khong co lenh nao go thiet ke khoi RAM; cach duy nhat la thoat han
# roi mo lai, hoac restoreDesign dung checkpoint muon chay tiep.
set soc_design_in_mem ""
catch {set soc_design_in_mem [dbGet -e top.name]}
if {$soc_design_in_mem eq "0x0" || $soc_design_in_mem eq "0"} {
    set soc_design_in_mem ""
}
if {$soc_design_in_mem ne ""} {
    error "Da co thiet ke '$soc_design_in_mem' trong RAM.
  init_design se bi BO QUA (IMPSYT-7329) va ca flow se chay de len thiet ke cu
  - dung la cach hai run 2026-09-21 ra 407181 va 500000 vi pham DRC.
  Chay lai tu dau      : thoat Innovus (exit), mo lai, roi paste KHOI 0.
  Chay tiep giua chung : restoreDesign ./saved/<checkpoint>.enc.dat top_soc
                         source ./tcl/manual/soc_fp_config.tcl
                         source ./tcl/manual/soc_fp_procs.tcl
                         roi paste dung KHOI can chay (KHONG paste KHOI 0/1)."
}

init_design

# init_design co the bi bo qua ma khong nem loi Tcl (xem tren) -> kiem lai
# bang vet ma chi P&R moi de lai: netlist vua nap thi moi cell deu unplaced,
# khong co cell CTS_/FILLER/WELLTAP nao va khong co luoi nguon nao.
set soc_stale {}
foreach {soc_label soc_query} [list \
        "cell CTS"     {-p top.insts.name CTS_*} \
        "filler"       {-p top.insts.name FILLER*} \
        "tap cell"     {-p top.insts.name WELLTAP*} \
        "stripe nguon" {top.nets.sWires.shape stripe} \
        "rail M1"      {top.nets.sWires.shape followpin} \
        "cell da dat"  {-p top.insts.pStatus placed}] {
    set soc_hit ""
    catch {set soc_hit [eval [linsert $soc_query 0 dbGet -e]]}
    if {$soc_hit ne "" && $soc_hit ne "0x0" && $soc_hit ne "0"} {
        lappend soc_stale "[llength $soc_hit] $soc_label"
    }
}
if {[llength $soc_stale] > 0} {
    error "init_design da chay xong nhung trong RAM van con [join $soc_stale {, }].
  Tuc la netlist KHONG duoc nap lai - dung chay tiep.  Thoat Innovus roi mo lai."
}

setDesignMode -process 7
setDesignMode -bottomRoutingLayer 2 -topRoutingLayer 7

# ------------------------------------------------------------------------
# CHE DO PHAN TICH - dat NGAY O DAY, khong doi den KHOI 13
# ------------------------------------------------------------------------
# Truoc 2026-09-20 dong nay nam trong KHOI 13 (routeDesign).  Doc innovus.log
# cua run 2026-09-20: moi header timing truoc dong '<CMD> setAnalysisMode'
# (line 97801) deu ghi "Analysis Mode: MMMC Non-OCV", tuc la
# place_opt_design, clock_opt_design VA optDesign -postCTS -setup -hold deu
# chay khong OCV, khong CPPR.  Hai hau qua:
#   - hold-fix sau CTS khong duoc tru phan clock dung chung (CPPR).  Duong
#     hold xau nhat cua run nay co CPPR Adjustment 0.400 ns o postRoute; o
#     postCTS khoan do bi tinh thanh thieu -> optDesign chen buffer thua.
#   - con so postCTS va postRoute khac he quy chieu nen khong so sanh duoc.
# Dat truoc placement thi ca flow dung mot che do.
setAnalysisMode -analysisType onChipVariation -cppr both

# Glitch: run 2026-09-20 bao IMPOPT-7320 "Glitch fixing has been disabled since
# glitch reporting is disabled".  Bat bao cao thi optDesign moi duoc phep sua,
# va co so lieu de doc.
if {[catch {setSIMode -enable_glitch_report true} si_err]} {
    puts "WARNING: setSIMode -enable_glitch_report: $si_err"
}

# License hien tai cho toi da 8 CPU (log Risc_V).
set MCU_CPUS 1
if {![catch {open "/proc/cpuinfo" r} cpu_fp]} {
    set MCU_CPUS [regexp -all -line {^processor\s*:} [read $cpu_fp]]
    close $cpu_fp
}
if {[info exists ::env(INNOVUS_CPUS)] && $::env(INNOVUS_CPUS) ne ""} {
    set MCU_CPUS $::env(INNOVUS_CPUS)
}
if {![string is integer -strict $MCU_CPUS] || $MCU_CPUS < 1} {
    set MCU_CPUS 1
}
if {$MCU_CPUS > 8} {
    set MCU_CPUS 8
}
setMultiCpuUsage -acquireLicense $MCU_CPUS -localCpu $MCU_CPUS
setDistributeHost -local

globalNetConnect VDD -type pgpin -pin VDD -inst * -verbose
globalNetConnect VSS -type pgpin -pin VSS -inst * -verbose
# mcu_v2: macro OpenFinRAM co chan nguon ten chu thuong vdd/vss.
globalNetConnect VDD -type pgpin -pin vdd -inst * -verbose
globalNetConnect VSS -type pgpin -pin vss -inst * -verbose
globalNetConnect VDD -type tiehi -inst * -verbose
globalNetConnect VSS -type tielo -inst * -verbose

# ------------------------------------------------------------------------
# POWER INTENT - mien tat duoc PD_ACC (MCU_POWER_INTENT, them 2026-12-03)
# ------------------------------------------------------------------------
# Innovus UG "Low Power Support for IEEE 1801": init_design -> read_power_intent
# -1801 -> commit_power_intent.  commit tao power domain (group), dung lai row
# theo mien (mac dinh, khong -keepRows - KHOI 1 floorPlan cung ve lai row) va
# sinh luat noi PG theo mien.  Doc file UPF GOC (upf/top_soc.upf): Genus giu
# ten u_pd_acc / acc_pwr_en / acc_pwr_ack / acc_iso_en nen file goc khop
# netlist; genus/outputs/top_soc_syn*.upf la ban de so sanh.
# Phan vat ly (fence, switch, stripe VDD/VDD_ACC) o KHOI 8B / KHOI 10.
if {$MCU_POWER_INTENT} {
    if {![file isfile $MCU_UPF_FILE]} {
        error "MCU_POWER_INTENT=1 nhung khong co $MCU_UPF_FILE"
    }
    # Netlist phai la ban Genus chay VOI power intent: co 71 isolation va BUFx2
    # giu cho ack.  Netlist cu (khong UPF) van nap duoc nhung KHOI 8B se hong.
    set lp_iso 0
    foreach lp_cell $LP_ISO_CELLS {
        incr lp_iso [llength [dbGet -e top.insts.cell.name $lp_cell]]
    }
    if {$lp_iso != $LP_ISO_EXPECTED ||
        [llength [dbGet -e top.insts.name $LP_ACK_HOLDER]] != 1} {
        error "Netlist $SYN_NETLIST khong phai ban tong hop voi power intent:\
 $lp_iso cell isolation (doi $LP_ISO_EXPECTED), $LP_ACK_HOLDER\
 [expr {[llength [dbGet -e top.insts.name $LP_ACK_HOLDER]] ? "co" : "KHONG co"}].
  Chay lai Genus (MCU_POWER_INTENT=1), hoac export MCU_POWER_INTENT=0 roi mo lai Innovus."
    }
    read_power_intent -1801 $MCU_UPF_FILE
    commit_power_intent

    # Bind thu vien cho TUNG mien o moi delay corner (UG: bat buoc khi co power
    # domain).  Mot dien ap -> ca hai mien dung chung library_set cua goc.
    set lp_corners {}
    catch {set lp_corners [all_delay_corners]}
    if {[llength $lp_corners] == 0} {
        set lp_corners {dc_tt dc_ss dc_ff}
    }
    foreach lp_dc {dc_tt dc_ss dc_ff} lp_ls {libset_tt libset_ss libset_ff} {
        if {[lsearch -exact $lp_corners $lp_dc] < 0} {
            continue
        }
        foreach lp_pd [list $LP_PD_TOP $LP_PD_ACC] {
            update_delay_corner -name $lp_dc -power_domain $lp_pd -library_set $lp_ls
        }
    }

    # Cell trong PD_ACC: chan VDD -> VDD_ACC (luat -inst * o tren da dat VDD).
    # Lap lai trong soc_global_pg_connect (soc_fp_procs.tcl) sau moi lan chen cell.
    globalNetConnect $LP_VDD_ACC -type pgpin -pin VDD -powerDomain $LP_PD_ACC -override -verbose
    globalNetConnect $LP_VDD_ACC -type tiehi -powerDomain $LP_PD_ACC -override -verbose
    applyGlobalNets

    catch {reportPowerDomain -file ./reports/power_domain_init.rpt}
    puts "Power intent: [file tail $MCU_UPF_FILE] (PD_TOP + PD_ACC), $lp_iso cell isolation,\
 bind thu vien o: $lp_corners"
} else {
    puts "Power intent: TAT (MCU_POWER_INTENT=0) - mot mien VDD"
}

# ------------------------------------------------------------------------
# DERATE CHO MACRO SRAM - phai khop khoi 9c cua Genus
# ------------------------------------------------------------------------
# Ca ba library_set tro toi cung hai file .lib SRAM (xem project_config.tcl),
# nen 84 macro co dung mot bo so tre o ca ba goc.  O SS setup lac quan, o FF
# hold lac quan.  Genus da derate luc tong hop; neu Innovus khong lam lai thi
# tu sau init_design moi phan tich deu quay ve lac quan - va hold sau CTS la
# cho dieu do nguy hiem nhat.
#
# SRAM_DERATE_SS / SRAM_DERATE_FF den tu genus/rtl/flow/project_config.tcl,
# cung mot nguon voi Genus, de hai ben khong troi ra khac nhau.

set SRAM_DERATE_INSTS [get_cells -hierarchical -filter \
    "ref_name =~ ${SRAM_MASTER}* || ref_name =~ ${SRAM_TAG_MASTER}*"]
set sram_derate_count    [sizeof_collection $SRAM_DERATE_INSTS]
set sram_derate_expected [expr {$SRAM_EXPECTED_COUNT + $SRAM_TAG_EXPECTED_COUNT}]

if {$sram_derate_count != $sram_derate_expected} {
    error "Derate SRAM: tim thay $sram_derate_count macro, doi $sram_derate_expected"
}

if {[lsearch -exact $MCU_SETUP_VIEWS view_ss] >= 0} {
    set_timing_derate -delay_corner dc_ss -late -cell_delay -cell_check \
        $SRAM_DERATE_SS $SRAM_DERATE_INSTS
    puts "Derate SRAM: $sram_derate_count macro, dc_ss late x$SRAM_DERATE_SS"
} else {
    puts "WARNING: khong co view_ss - bo derate setup cho macro SRAM"
}

if {[lsearch -exact $MCU_HOLD_VIEWS view_ff] >= 0} {
    set_timing_derate -delay_corner dc_ff -early -cell_delay -cell_check \
        $SRAM_DERATE_FF $SRAM_DERATE_INSTS
    puts "Derate SRAM: $sram_derate_count macro, dc_ff early x$SRAM_DERATE_FF"
} else {
    puts "WARNING: ===================================================="
    puts "WARNING: khong co view_ff - hold se chay voi min delay cua goc"
    puts "WARNING: danh dinh cho ca 84 macro SRAM.  Khong dung de sign-off."
    puts "WARNING: ===================================================="
}

# ------------------------------------------------------------------------
# DERATE CHUNG (OCV) CHO STD CELL - MAC DINH TAT
# ------------------------------------------------------------------------
# Doc reports/sram_derate.rpt cua run 2026-09-20: file chi co muc "Cell (leaf)"
# cua 84 macro SRAM, KHONG co dong derate mac dinh nao.  Tuc la
# setAnalysisMode -analysisType onChipVariation dang bat nhung bien thien
# tren chip cua std cell bang 0: OCV o day chi con nghia la "duoc tru CPPR",
# va CPPR tru di mot khoan bi quan CHUA TUNG duoc cong vao.
# Duong hold xau nhat cua run 2026-09-20 duoc tru CPPR 0.400 ns va con lai
# +0.021 ns - tuc gan het margin den tu chinh khoan tru do.
#
# Vi sao mac dinh de 1.0 (tat): bat len la moi con so timing doi, va hold chi
# con 21 ps nen gan nhu chac chan se am tro lai -> phai chay lai ca luot
# optDesign.  Do la viec phai lam CO CHU DICH, khong phai thu lang le doi.
#
# Khi nao bat: truoc khi goi ket qua nay la "signoff".  So thuong dung cho 7nm
# khong co bang AOCV la +/-5%:
#     export MCU_OCV_DERATE_LATE=1.05  MCU_OCV_DERATE_EARLY=0.95
# Va khi bat thi phai them DUNG bo so do vao genus/tcl/genus.tcl - Genus hien
# cung khong co derate chung (grep 'set_timing_derate' chi ra 2 dong SRAM).
set MCU_OCV_DERATE_LATE  1.0
set MCU_OCV_DERATE_EARLY 1.0
foreach {ocv_var ocv_name} {MCU_OCV_DERATE_LATE late MCU_OCV_DERATE_EARLY early} {
    if {[info exists ::env($ocv_var)] && $::env($ocv_var) ne ""} {
        if {![string is double -strict $::env($ocv_var)] || $::env($ocv_var) <= 0} {
            error "$ocv_var phai la so duong, dang la '$::env($ocv_var)'"
        }
        set $ocv_var [expr {double($::env($ocv_var))}]
    }
}
if {$MCU_OCV_DERATE_LATE != 1.0 || $MCU_OCV_DERATE_EARLY != 1.0} {
    set_timing_derate -late  -cell_delay -net_delay -cell_check $MCU_OCV_DERATE_LATE
    set_timing_derate -early -cell_delay -net_delay -cell_check $MCU_OCV_DERATE_EARLY
    puts "Derate OCV chung: late x$MCU_OCV_DERATE_LATE / early x$MCU_OCV_DERATE_EARLY"
    puts "  -> nho dat CUNG bo so nay ben Genus truoc khi so sanh hai ben."
} else {
    puts "WARNING: ===================================================="
    puts "WARNING: KHONG co derate OCV chung cho std cell (dang de 1.0)."
    puts "WARNING: setAnalysisMode dang o che do onChipVariation nhung bien"
    puts "WARNING: thien tren chip bang 0, trong khi CPPR VAN duoc tru."
    puts "WARNING: Ket qua timing la LAC QUAN - khong dung de sign-off."
    puts "WARNING: Bat: export MCU_OCV_DERATE_LATE=1.05 MCU_OCV_DERATE_EARLY=0.95"
    puts "WARNING: ===================================================="
}

# ------------------------------------------------------------------------
# DERATE CHO LIB FF DIEN AP THAP (SIMPLE_RVT_FF 0.7 V giua cac lib FF 0.77 V)
# ------------------------------------------------------------------------
# Con so, ly do va proc nam trong genus/rtl/flow/project_config.tcl
# (STD_FF_LOWV_DERATE), dung chung voi Tempus va mcu/eco.  Dat SAU derate OCV
# chung: derate theo doi tuong thay the derate chung, nen he so OCV early duoc
# dua vao de nhan.
if {[lsearch -exact $MCU_HOLD_VIEWS view_ff] >= 0} {
    set ff_lowv_note [mcu_apply_ff_lowv_derate $MCU_OCV_DERATE_EARLY]
    if {$ff_lowv_note ne ""} {
        puts "Derate lib FF dien ap thap: $ff_lowv_note"
    }
}

if {[catch {report_timing_derate > ./reports/sram_derate.rpt} derate_err]} {
    puts "WARNING: report_timing_derate that bai: $derate_err"
}
# Innovus 23.14 chi in dc_ss khi khong chi goc (run ECO 2026-10-12: file chi co
# 84 macro cua dc_ss du derate dc_ff co hieu luc) -> xin them phan dc_ff.
catch {report_timing_derate -delay_corner dc_ff >> ./reports/sram_derate.rpt}
if {[info exists ff_lowv_note] && $ff_lowv_note ne ""} {
    set ff_lowv_seen [mcu_ff_lowv_derate_reported ./reports/sram_derate.rpt $MCU_OCV_DERATE_EARLY]
    if {$ff_lowv_seen == 0} {
        puts "WARNING: ===================================================="
        puts "WARNING: derate lib FF dien ap thap KHONG thay trong phan dc_ff"
        puts "WARNING: cua reports/sram_derate.rpt - set_timing_derate co the da"
        puts "WARNING: bi tu choi ma khong nem loi Tcl.  Hold view_ff van lac quan."
        puts "WARNING: ===================================================="
    } elseif {$ff_lowv_seen < 0} {
        puts "Derate lib FF dien ap thap: reports/sram_derate.rpt khong co phan dc_ff -\
 khong kiem duoc bang bao cao (kiem bang delay cell _R o view_ff)"
    }
}

set_interactive_constraint_modes [all_constraint_modes]
# Slide 36: output SRAM chi keo 1 tai, de buffer nam sat macro.
set_max_fanout 1 [get_pins -of_objects $SRAM_DERATE_INSTS -filter "direction == out"]

# genus.tcl EXPECTED_CLOCKS = 15 tu 2026-09-11 (CLK_SYS, CLK_TCK,
# CLK_SDRAM_OUT + 12 gated).  Nguong cu 18 thuoc netlist nhieu clock truoc do.
if {[sizeof_collection [all_clocks]] < 15} {
    error "Incomplete multi-clock SDC handoff; fewer than 15 clocks are active"
}
set_interactive_constraint_modes {}

# ------------------------------------------------------------------------
# TRNG ring oscillator: 6 INVx1 + 1 NAND2x1 la vong to hop co chu y.
# Genus da preserve; Innovus can dont_touch rieng, neu khong optDesign co the
# resize/buffer vong va doi tan so (hoac pha vong).
# ------------------------------------------------------------------------
# 2026-12-01: TRNG moi = 1 NAND2x1 + 10 INVx1 (11 cell), va ASCON nay nam
# trong mien PD_ACC (u_pd_acc) nen ten co them tien to - dung `*` dau.
set MCU_RO_PTRS [dbGet -p top.insts.name *u_apb_ascon_u_trng_ro/*]
if {$MCU_RO_PTRS eq "0x0"} {
    set MCU_RO_PTRS {}
}
if {[llength $MCU_RO_PTRS] != 11} {
    error "TRNG ring oscillator: tim thay [llength $MCU_RO_PTRS] cell, doi 11"
}
# RO-PUF (ro_puf.v): 256 RO x (1 NAND2x1 + 6 INVx1) = 1792 cell.
# Loc theo loai cell VA theo ten instance RO (u_ro_a / u_ro_b): chi loc theo
# loai cell duoi *u_puf* thi dem ca INVx1/NAND2x1 cua FSM va cua bo dem ripple
# (q <= ~q, them 2026-12-02) -> tong > 1792 va KHOI 0 dung oan. Ten generate
# co the la "g_pair[3].u_ro_a" hoac "g_pair_3__u_ro_a" tuy Genus; ca hai deu
# chua "u_ro_a"/"u_ro_b" nen so bang regexp, khong dung mau dbGet (dau []).
set MCU_PUF_RO_PTRS {}
set puf_ptrs [dbGet -p top.insts.name *u_puf*]
if {$puf_ptrs ne "0x0"} {
    foreach p $puf_ptrs {
        if {[dbGet $p.cell.name] in {INVx1_ASAP7_75t_R NAND2x1_ASAP7_75t_R} &&
            [regexp {u_ro_[ab]} [dbGet $p.name]]} {
            lappend MCU_PUF_RO_PTRS $p
        }
    }
}
if {[llength $MCU_PUF_RO_PTRS] != 1792} {
    error "PUF ring oscillator: tim thay [llength $MCU_PUF_RO_PTRS] cell (INVx1/NAND2x1 duoi u_ro_a/u_ro_b), doi 1792"
}
# Dat dont_touch qua con tro: get_cells theo ten hong voi ten co dau [] cua RO PUF.
foreach ro_ptr [concat $MCU_RO_PTRS $MCU_PUF_RO_PTRS] {
    if {[catch {dbSet $ro_ptr.dontTouch true}]} {
        set_dont_touch [get_cells [dbGet $ro_ptr.name]] true
    }
}
puts "TRNG RO: dont_touch tren [llength $MCU_RO_PTRS] cell, PUF RO: [llength $MCU_PUF_RO_PTRS] cell"
