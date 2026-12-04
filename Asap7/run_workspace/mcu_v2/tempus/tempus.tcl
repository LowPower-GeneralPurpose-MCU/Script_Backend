############################################################
## Tempus: STA signoff cho top_soc - buoc tiep theo sau mcu_v2/quantus
##
## Chay tu thu muc mcu_v2/tempus:   make all
##
##   vao : ../innovus/outputs/top_soc_pnr.v      saveNetlist o KHOI 16
##         ../innovus/outputs/top_soc_pnr.sdc    writeTimingCon o KHOI 16
##         ../quantus/outputs/top_soc_quantus_{rc_ss,rc_typ,rc_ff}.spef
##   ra  : reports/tempus_summary.rpt   dong dau PASS / FAIL
##         reports/setup_view_*.rpt, hold_view_*.rpt, all_violators.rpt, ...
##
## Vi sao can buoc nay: moi con so timing cua Innovus (KHOI 13-16) tinh tren RC
## tQuantus trich khi lop LEF/QRC con ghep lech mot bac.  SPEF cua mcu_v2/quantus
## (run 2026-10-11 12:03, lop ghep dung ten) co C x1.084 va R x0.957 so voi RC
## do, trong khi hold cuoi cua Innovus chi du +16 ps.
##
## Viet theo mau Asap7/Script/tempus/run_tempus.tcl (Mul32): read_lib,
## read_verilog, set_top_module, read_sdc, read_spef, update_timing,
## report_timing.  Phan them cho MCU - deu la guong cua flow Innovus:
##   - 3 view nhu innovus/tcl/viewDefinition.tcl: setup = view_ss + view_tt,
##     hold = view_ff + view_tt, moi goc RC mot SPEF rieng
##   - don vi 1ns / 1pf (xem tempus_views.tcl ben duoi)
##   - OCV + CPPR, SI, derate SRAM 1.30 / 0.75, derate lib FF dien ap thap
##     (STD_FF_LOWV_DERATE), process 7 nhu innovus/tcl/init_common.tcl
##   - SDC doc qua ban va logs/top_soc_pnr.tempus.sdc (xem tempus_patch_sdc)
##   - cong "SPEF khop netlist" (them 2026-10-13, xem tempus_spef_stale): PASS
##     chi co nghia khi dong 'ky sinh' cua file tom tat ghi 0 chua gan / 0 broken
## Lenh nao Tempus khong nhan thi ly do nam trong reports/tempus_summary.rpt.
############################################################

proc tempus_env {name default_value} {
    if {[info exists ::env($name)] && $::env($name) ne ""} {
        return $::env($name)
    }
    return $default_value
}

set TEMPUS_WARNINGS {}
proc tempus_warn {msg} {
    lappend ::TEMPUS_WARNINGS $msg
    puts "WARNING: $msg"
}

# 'puts' khong vao file log cua tool (da gap o mcu_v2/quantus), nen ket luan va
# ly do loi deu ghi ra file tom tat.
proc tempus_write_summary {path verdict lines} {
    set fp [open $path w]
    puts $fp $verdict
    foreach line $lines {
        puts $fp $line
    }
    foreach msg $::TEMPUS_WARNINGS {
        puts $fp "  WARNING: $msg"
    }
    close $fp
}

# 84 macro SRAM.  Innovus loc bang ref_name (init_common.tcl); ref_lib_cell_name
# la ten thuoc tinh trong tai lieu Tempus - thu ca hai.
proc tempus_sram_cells {} {
    foreach prop {ref_name ref_lib_cell_name} {
        set filter "$prop =~ ${::SRAM_MASTER}* || $prop =~ ${::SRAM_TAG_MASTER}*"
        if {![catch {get_cells -hierarchical -filter $filter} cells] &&
            [sizeof_collection $cells] > 0} {
            return $cells
        }
    }
    error "Khong loc duoc macro SRAM bang ref_name / ref_lib_cell_name"
}

# {wns tns so_endpoint_vi_pham} cua mot view.  kind = late (setup) | early (hold).
proc tempus_slack_stats {kind view} {
    set worst [report_timing -$kind -view $view -max_paths 1 -collection]
    set wns ""
    foreach_in_collection path $worst {
        set wns [get_property $path slack]
    }
    if {![string is double -strict $wns]} {
        error "view $view ($kind): khong lay duoc slack (duoc '$wns')"
    }
    set tns 0.0
    set nvp 0
    # 'slack' cua path da lam tron 3 so le: duong vi pham duoi 0.5 ps doc ra
    # "-0.000", ma -0.0 < 0 la sai.  Run OCV 2026-10-21 15:04 vi the ghi 9
    # endpoint trong khi Tempus bao 14 VIOLATED.  Nen dem moi duong cua tap
    # -max_slack 0 co slack <= 0, va hoi tap do ca khi WNS doc ra la 0.
    if {$wns <= 0} {
        # -nworst 1: moi endpoint mot duong, nen so duong = so endpoint vi pham.
        set viol [report_timing -$kind -view $view -max_slack 0 -nworst 1 \
            -max_paths $::TEMPUS_MAX_VIOL -collection]
        foreach_in_collection path $viol {
            set slack [get_property $path slack]
            if {[string is double -strict $slack] && $slack <= 0} {
                set tns [expr {$tns + $slack}]
                incr nvp
            }
        }
    }
    return [list $wns $tns $nvp]
}

# Du phong khi 'report_timing -collection' khong dung duoc: doc chinh file
# report_timing da ghi.  Tra ve {wns so_duong_VIOLATED so_duong}; rong neu
# file khong co dong 'Slack Time' (Tempus 23.15 in "  Slack Time   0.007",
# khong co dau '=' o dau dong).
proc tempus_slack_from_report {rpt} {
    if {![file isfile $rpt]} {
        return {}
    }
    set wns ""
    set violated 0
    set paths 0
    set fp [open $rpt r]
    while {[gets $fp line] >= 0} {
        if {[regexp {^Path \d+: (\S+)} $line -> status]} {
            incr paths
            if {$status eq "VIOLATED"} {
                incr violated
            }
        } elseif {[regexp {^[=\s]*Slack Time\s+(-?[0-9.]+)} $line -> slack]} {
            if {$wns eq "" || $slack < $wns} {
                set wns $slack
            }
        }
    }
    close $fp
    if {$wns eq ""} {
        return {}
    }
    return [list $wns $violated $paths]
}

# Chu ky clock la 4 ns va 100 ns, nen set_max_delay / set_min_delay tu 1000 ns
# tro len chi co the la so ps chua doi don vi.
set TEMPUS_DELAY_UNIT_BUG_NS 1000.0

# Ghi ban va cua SDC writeTimingCon ra $dst, khong dung vao file goc.  Tra ve
# {so_dong_latency_da_bo  ten_generated_clock_bi_bo  so_delay_da_doi}.
#   1. set_clock_latency -source tren generated clock GHI DE viec lan truyen
#      tu master: run 2026-10-11 12:35 capture tai sdram_clk la 2.000 + 0.100
#      co dinh, khong qua cay clock, trong khi launch di qua cay that.
#   2. innovus/tcl/prepare_innovus_sdc.tcl (truoc 2026-10-11) khong doi don vi
#      cho set_max_delay / set_min_delay: rang buoc CDC JTAG <-> SYS con 4000,
#      doc theo ns.  Het tac dung khi Innovus chay lai voi SDC da doi dung.
proc tempus_patch_sdc {src dst} {
    set fp [open $src r]
    set lines [split [read -nonewline $fp] "\n"]
    close $fp

    set generated {}
    foreach line $lines {
        if {[regexp {^\s*create_generated_clock\s.*-name\s+\{?([^\s\}]+)} $line -> name]} {
            lappend generated $name
        }
    }

    set dropped 0
    set dropped_clocks {}
    set scaled 0
    set out {}
    foreach line $lines {
        if {[regexp {^\s*set_clock_latency\s.*-source\s.*\[get_clocks\s+\{?([^\}\]]+)\}?\s*\]} $line -> names]} {
            set all_generated 1
            foreach name $names {
                if {[lsearch -exact $generated $name] < 0} {
                    set all_generated 0
                }
            }
            if {$all_generated} {
                incr dropped
                foreach name $names {
                    if {[lsearch -exact $dropped_clocks $name] < 0} {
                        lappend dropped_clocks $name
                    }
                }
                continue
            }
        } elseif {[regexp {^(\s*set_(?:max|min)_delay\s+)(\S+)(\s.*)$} $line -> head value tail] &&
                  [string is double -strict $value] &&
                  abs($value) >= $::TEMPUS_DELAY_UNIT_BUG_NS} {
            set line "$head[format %g [expr {$value * 0.001}]]$tail"
            incr scaled
        }
        lappend out $line
    }

    set fp [open $dst w]
    puts $fp "# Sinh boi tempus.tcl tu $src - khong sua tay."
    puts $fp [join $out "\n"]
    close $fp
    return [list $dropped $dropped_clocks $scaled]
}

# Dien ap mot .lib khai bao (nom_voltage / operating_conditions / voltage_map
# cua VDD), doc tu dau file toi cell dau tien.
proc tempus_lib_voltage {lib} {
    set found {}
    set fp [open $lib r]
    set count 0
    while {[gets $fp line] >= 0 && [incr count] <= 20000} {
        if {[regexp {^\s*cell\s*\(} $line]} {
            break
        }
        if {[regexp {^\s*(?:nom_)?voltage\s*:\s*([0-9.]+)} $line -> volt] ||
            [regexp {voltage_map\s*\(\s*"?VDD"?\s*,\s*([0-9.]+)} $line -> volt]} {
            if {[string is double -strict $volt]} {
                lappend found [format %g $volt]
            }
        }
    }
    close $fp
    if {[llength $found] == 0} {
        return "khong doc duoc"
    }
    return "[join [lsort -unique $found] /] V"
}

# Canh bao khi cac .lib std cell cua cung mot goc khai bao dien ap khac nhau.
# Run 2026-10-11 12:35: SIMPLE_RVT_FF duoc tinh o 0.7 V giua cac lib FF 0.77 V
# (33865 instance, 23.9 % thiet ke, sai dien ap o goc hold).  $skip = .lib SRAM,
# von chi co goc TT va da duoc bu bang derate.
proc tempus_check_lib_voltages {tag libs skip} {
    foreach lib $libs {
        if {[lsearch -exact $skip $lib] < 0} {
            lappend group([tempus_lib_voltage $lib]) [file tail $lib]
        }
    }
    set major ""
    foreach volt [array names group] {
        if {$major eq "" || [llength $group($volt)] > [llength $group($major)]} {
            set major $volt
        }
    }
    # Lib FF dien ap thap da biet (STD_FF_LOWV_LIB trong project_config.tcl)
    # duoc bu bang derate: van canh bao, nhung noi ro la da bu va bang gi.
    set lowv_seen 0
    foreach volt [lsort [array names group]] {
        if {$volt eq $major} {
            continue
        }
        set plain {}
        foreach name $group($volt) {
            if {$tag eq "ff" && [file rootname $name] eq $::STD_FF_LOWV_LIB &&
                [mcu_ff_lowv_derate_on] &&
                [scan $volt %f volt_num] == 1 && [scan $major %f major_num] == 1 &&
                $volt_num < $major_num} {
                set lowv_seen 1
                tempus_warn "libset_ff: $name khai bao $volt, cac lib con lai $major - bu TAM\
 bang derate dc_ff early cell_delay x$::STD_FF_LOWV_DERATE (STD_FF_LOWV_DERATE trong\
 project_config.tcl; he so do bang innovus/scripts/fix_ff_lib.py --derate)"
            } else {
                lappend plain $name
            }
        }
        if {[llength $plain] > 0} {
            tempus_warn "libset_$tag: [join $plain {, }] khai bao $volt, cac lib con\
 lai $major - cell cua lib nay bi tinh sai dien ap o view_$tag"
        }
    }
    if {$tag eq "ff" && [mcu_ff_lowv_derate_on] && !$lowv_seen} {
        tempus_warn "STD_FF_LOWV_DERATE x$::STD_FF_LOWV_DERATE dang bat nhung\
 $::STD_FF_LOWV_LIB.lib khong con khai bao dien ap thap hon cac lib FF khac - cell cua\
 no bi phat hai lan o hold; dat STD_FF_LOWV_DERATE 1.0 trong project_config.tcl"
    }
}

# ==========================================================================
# CONG "SPEF KHOP NETLIST"                              (them 2026-10-13)
# ==========================================================================
# Run 2026-10-13 00:51 ghi PASS (setup +154 ps, hold +9 ps) tren mot SPEF trich
# tu netlist TRUOC ECO: Quantus chay 2026-10-11, ECO them 7036 cell sau do.
# 7036 net that khong co RC nao, 7015 net "broken" duoc Tempus va bang R gia;
# duong WNS setup va chan max_transition xau nhat deu nam tren nhung net do.
# Script luc ay chi kiem quantus_summary.rpt ghi DONE.  Hai cong:
#   - truoc khi doc thiet ke: SPEF phai moi hon netlist (tempus_spef_stale)
#   - sau update_timing: bang cua report_annotated_parasitics khong duoc co net
#     that chua gan RC hay net broken (tempus_annotation_stats)
# TEMPUS_SPEF_GATE=0 ha ca hai xuong WARNING (vi du KHOI 16 vua xuat lai netlist
# y nguyen sau khi Quantus da chay).

# Thoi diem (giay) -> "thang-ngay gio:phut".  'clock format' can goi msgcat cua
# Tcl; ban Tcl cua tool thieu goi do thi tra so giay, khong lam hong ca run.
proc tempus_time {seconds} {
    if {[catch {clock format $seconds -format {%m-%d %H:%M}} text]} {
        return "${seconds}s"
    }
    return $text
}

# SPEF nao cu hon netlist qua <slack_s> giay: danh sach thong bao, rong = on.
# slack_s: SPEF cua mcu_v2/quantus luon duoc ghi SAU netlist (0); SPEF tQuantus
# cua KHOI 16 duoc ghi vai phut TRUOC netlist trong cung khoi do (3600).
proc tempus_spef_stale {netlist spefs slack_s} {
    set t_net [file mtime $netlist]
    set stale {}
    foreach spef $spefs {
        set age [expr {$t_net - [file mtime $spef]}]
        if {$age > $slack_s} {
            lappend stale [format "%s cu hon %s %.1f gio (SPEF %s, netlist %s)" \
                [file tail $spef] [file tail $netlist] [expr {$age / 3600.0}] \
                [tempus_time [file mtime $spef]] [tempus_time $t_net]]
        }
    }
    return $stale
}

# Bang "Summary of Annotated Parasitics" cua report_annotated_parasitics
# (Tempus 23.15):
#   | real net (complete) |     151656 |     151656 100.00%   |          0  0.00%   |
#   | real net (broken)   |          0 |          0  0.00%   |          0  0.00%   |
# -> dict {total annotated missing broken}; {} khi khong tim thay ca hai dong.
proc tempus_annotation_stats {rpt} {
    if {![file isfile $rpt]} {
        return {}
    }
    set out [dict create]
    set fp [open $rpt r]
    while {[gets $fp line] >= 0} {
        if {[regexp {^\|\s*real net \(complete\)\s*\|\s*(\d+)\s*\|\s*(\d+)\s+[\d.]+%\s*\|\s*(\d+)\s+[\d.]+%} \
                $line -> total annotated missing]} {
            dict set out total $total
            dict set out annotated $annotated
            dict set out missing $missing
        } elseif {[regexp {^\|\s*real net \(broken\)\s*\|\s*(\d+)\s*\|} $line -> broken]} {
            dict set out broken $broken
        }
    }
    close $fp
    if {![dict exists $out total] || ![dict exists $out broken]} {
        return {}
    }
    return $out
}

set TEMPUS_DIR [file normalize [pwd]]
set TEMPUS_SUMMARY [file join $TEMPUS_DIR reports tempus_summary.rpt]

# Tempus chay -nowin: loi Tcl giua chung se dung o dau nhac va treo make.
# Boc ca flow trong catch de luon thoat voi ket luan ro rang.
if {[catch {
    foreach dir {logs reports} {
        file mkdir [file join $TEMPUS_DIR $dir]
    }
    # Ket luan cua lan chay truoc khong duoc song sot qua mot lan chay hong.
    file delete -force $TEMPUS_SUMMARY

    # --------------------------------------------------------------------
    # 0. CAU HINH - dung chung project_config.tcl voi Genus va Innovus
    # --------------------------------------------------------------------
    set FLOW_ROOT [file dirname $TEMPUS_DIR]
    set mcu_config [file join $FLOW_ROOT genus rtl flow project_config.tcl]
    if {![file isfile $mcu_config]} {
        error "Khong thay $mcu_config - phai chay tu thu muc mcu_v2/tempus (make all)"
    }
    source $mcu_config

    set TEMPUS_NETLIST [file join $FLOW_ROOT innovus outputs "${TOP}_pnr.v"]
    set TEMPUS_SDC     [file join $FLOW_ROOT innovus outputs "${TOP}_pnr.sdc"]

    # quantus = SPEF cua mcu_v2/quantus (mac dinh).  pnr = SPEF tQuantus cua KHOI
    # 16, chi de doi chieu: no duoc trich khi lop con ghep lech bac.
    set TEMPUS_SPEF [tempus_env TEMPUS_SPEF quantus]
    switch -- $TEMPUS_SPEF {
        quantus {
            set spef_fmt [file join $FLOW_ROOT quantus outputs "${TOP}_quantus_%s.spef"]
            # SPEF cu cua mot lan Quantus FAIL van nam do neu ai do xoa tay
            # file tom tat; chi tin SPEF khi lan chay Quantus gan nhat DONE.
            set quantus_rpt [file join $FLOW_ROOT quantus reports quantus_summary.rpt]
            if {![file isfile $quantus_rpt]} {
                error "Khong co $quantus_rpt - chay mcu_v2/quantus truoc (make all)"
            }
            set fp [open $quantus_rpt r]
            gets $fp quantus_verdict
            close $fp
            if {[string trim $quantus_verdict] ne "DONE"} {
                error "$quantus_rpt bao '$quantus_verdict' - SPEF Quantus khong dung duoc"
            }
        }
        pnr {
            set spef_fmt [file join $FLOW_ROOT innovus outputs "${TOP}_pnr_%s.spef"]
            tempus_warn "TEMPUS_SPEF=pnr: SPEF tQuantus cua KHOI 16 duoc trich khi lop\
 LEF/QRC con ghep lech bac - chi de doi chieu, khong phai signoff"
        }
        default {
            error "TEMPUS_SPEF phai la quantus hoac pnr, dang la '$TEMPUS_SPEF'"
        }
    }

    # Ten goc / view GIONG HET innovus/tcl/viewDefinition.tcl.
    #         duoi  goc RC  nhiet do  thu vien
    set corners [list \
        [list ss rc_ss  100 $ALL_TIMING_LIBS_SS] \
        [list tt rc_typ 25  $ALL_TIMING_LIBS] \
        [list ff rc_ff  0   $ALL_TIMING_LIBS_FF]]
    set TEMPUS_SETUP_VIEWS {view_ss view_tt}
    set TEMPUS_HOLD_VIEWS  {view_ff view_tt}

    set required [list $TEMPUS_NETLIST $TEMPUS_SDC]
    foreach corner $corners {
        foreach {tag rc temp libs} $corner break
        lappend required [format $spef_fmt $rc]
        foreach lib $libs {
            lappend required $lib
        }
    }
    foreach path $required {
        if {![file isfile $path]} {
            error "Thieu file dau vao: $path"
        }
    }

    # CONG SPEF (1/2): SPEF phai duoc trich sau khi netlist nay duoc ghi.  Chan
    # TRUOC khi doc thiet ke: STA tren SPEF cu mat 4 phut va cho mot PASS gia.
    set TEMPUS_SPEF_GATE [tempus_env TEMPUS_SPEF_GATE 1]
    if {$TEMPUS_SPEF_GATE ne "0" && $TEMPUS_SPEF_GATE ne "1"} {
        error "TEMPUS_SPEF_GATE phai la 0 hoac 1, dang la '$TEMPUS_SPEF_GATE'"
    }
    set spef_files {}
    set spef_oldest ""
    foreach corner $corners {
        foreach {tag rc temp libs} $corner break
        set spef [format $spef_fmt $rc]
        lappend spef_files $spef
        if {$spef_oldest eq "" || [file mtime $spef] < $spef_oldest} {
            set spef_oldest [file mtime $spef]
        }
    }
    set spef_stale [tempus_spef_stale $TEMPUS_NETLIST $spef_files \
        [expr {$TEMPUS_SPEF eq "quantus" ? 0 : 3600}]]
    set spef_age_note [format "SPEF cu nhat ghi luc %s, netlist %s" \
        [tempus_time $spef_oldest] [tempus_time [file mtime $TEMPUS_NETLIST]]]
    if {[llength $spef_stale] > 0} {
        set stale_msg "SPEF cu hon netlist - khong cung mot thiet ke: [join $spef_stale {; }]"
        if {$TEMPUS_SPEF_GATE} {
            error "$stale_msg.
  Netlist da doi (KHOI 16 cua mcu_v2/innovus) sau lan trich RC gan nhat.
  Chay lai theo thu tu: mcu_v2/quantus -> mcu_v2/tempus.
  Bo qua co chu dich (netlist chi duoc xuat lai, khong doi): make all TEMPUS_SPEF_GATE=0"
        }
        tempus_warn "TEMPUS_SPEF_GATE=0: $stale_msg"
    }

    foreach corner $corners {
        foreach {tag rc temp libs} $corner break
        tempus_check_lib_voltages $tag $libs [list $SRAM_LIB $SRAM_TAG_LIB]
    }

    # SDC dua vao tool: ban va trong logs/ (mac dinh) hoac file goc de doi
    # chieu (TEMPUS_SDC_PATCH=0).
    set TEMPUS_SDC_PATCH [tempus_env TEMPUS_SDC_PATCH 1]
    if {$TEMPUS_SDC_PATCH ne "0" && $TEMPUS_SDC_PATCH ne "1"} {
        error "TEMPUS_SDC_PATCH phai la 0 hoac 1, dang la '$TEMPUS_SDC_PATCH'"
    }
    set TEMPUS_SDC_USED $TEMPUS_SDC
    set sdc_note "SDC goc cua writeTimingCon, khong va"
    if {$TEMPUS_SDC_PATCH} {
        set TEMPUS_SDC_USED [file join $TEMPUS_DIR logs "${TOP}_pnr.tempus.sdc"]
        foreach {lat_dropped lat_clocks delay_scaled} \
            [tempus_patch_sdc $TEMPUS_SDC $TEMPUS_SDC_USED] break
        set sdc_note "logs/[file tail $TEMPUS_SDC_USED]: bo $lat_dropped dong source latency tren\
 generated clock ([join $lat_clocks {, }]), doi $delay_scaled set_max/min_delay ps -> ns"
        if {$delay_scaled > 0} {
            tempus_warn "SDC PnR con $delay_scaled set_max/min_delay chua doi don vi: Innovus da\
 toi uu CDC JTAG <-> SYS voi 4000 ns - chay lai preflight + Innovus (prepare_innovus_sdc.tcl da sua)"
        }
    } else {
        tempus_warn "TEMPUS_SDC_PATCH=0: SDC goc - CLK_SDRAM_OUT khong lan truyen qua cay\
 clock va set_max_delay CDC co the con sai don vi"
    }

    # MAC DINH 1 CPU.  Tren may nay Genus (super-thread), Conformal (thread) va
    # IQuantus (8 tien trinh) deu treo khi chay song song; Tempus chua thu.
    set tempus_cpus [tempus_env TEMPUS_CPUS 1]
    if {![string is integer -strict $tempus_cpus] || $tempus_cpus < 1} {
        error "TEMPUS_CPUS phai la so nguyen >= 1, dang la '$tempus_cpus'"
    }
    set_multi_cpu_usage -localCpu $tempus_cpus

    # --------------------------------------------------------------------
    # 1. MMMC - ghi ra file roi read_view_definition, de con mo ra doc duoc
    # --------------------------------------------------------------------
    # DON VI: .lib ASAP7 la 1ps / 1fF con SDC cua writeTimingCon khong co
    # set_units va viet theo 1ns / 1pf (create_clock -period 4.000000) - do la
    # don vi Innovus dat bang 'setLibraryUnit -time 1ns -cap 1pf' trong
    # viewDefinition.tcl.  Thieu dong nay thi chu ky 4 ns bi doc thanh 4 ps.
    set TEMPUS_VIEW_FILE [file join $TEMPUS_DIR logs tempus_views.tcl]
    set fp [open $TEMPUS_VIEW_FILE w]
    puts $fp "# Sinh boi tempus.tcl - khong sua tay."
    puts $fp "if {\[catch {set_library_unit -time 1ns -cap 1pf}\]} {"
    puts $fp "    setLibraryUnit -time 1ns -cap 1pf"
    puts $fp "}"
    puts $fp "create_constraint_mode -name mode_func -sdc_files [list [list $TEMPUS_SDC_USED]]"
    foreach corner $corners {
        foreach {tag rc temp libs} $corner break
        puts $fp "create_library_set -name libset_$tag -timing [list $libs]"
        puts $fp "create_rc_corner -name $rc -T $temp"
        puts $fp "create_delay_corner -name dc_$tag -library_set libset_$tag -rc_corner $rc"
        puts $fp "create_analysis_view -name view_$tag -constraint_mode mode_func -delay_corner dc_$tag"
    }
    puts $fp "set_analysis_view -setup [list $TEMPUS_SETUP_VIEWS] -hold [list $TEMPUS_HOLD_VIEWS]"
    close $fp

    # --------------------------------------------------------------------
    # 2. DOC THIET KE + KY SINH
    # --------------------------------------------------------------------
    read_view_definition $TEMPUS_VIEW_FILE
    read_verilog $TEMPUS_NETLIST
    # KHONG dung -ignore_undefined_cell cua mau Mul32: netlist _pnr.v khong co
    # cell vat ly, cell nao thieu .lib la loi that.
    set_top_module $TOP
    # Innovus chay 'setDesignMode -process 7' (init_common.tcl).  Thieu dong nay
    # Tempus tinh delay / SI voi mac dinh 65nm (run 2026-10-11 12:35).  Dat
    # truoc cac lenh set_*_mode ben duoi de chung khong bi mac dinh cua node de.
    if {[catch {set_design_mode -process 7} mode_err]} {
        tempus_warn "set_design_mode -process 7: $mode_err - van tinh o mac dinh 65nm"
    }
    foreach corner $corners {
        foreach {tag rc temp libs} $corner break
        read_spef -rc_corner $rc [format $spef_fmt $rc]
    }

    # --------------------------------------------------------------------
    # 3. CHE DO PHAN TICH - guong cua innovus/tcl/init_common.tcl
    # --------------------------------------------------------------------
    set_analysis_mode -analysisType onChipVariation -cppr both

    set TEMPUS_SI [tempus_env TEMPUS_SI 1]
    if {$TEMPUS_SI ne "0" && $TEMPUS_SI ne "1"} {
        error "TEMPUS_SI phai la 0 hoac 1, dang la '$TEMPUS_SI'"
    }
    if {$TEMPUS_SI} {
        # Innovus postRoute: setDelayCalMode -SIAware true + glitch report.
        set_delay_cal_mode -siAware true
        if {[catch {set_si_mode -enable_glitch_report true} si_err]} {
            tempus_warn "set_si_mode -enable_glitch_report: $si_err"
        }
    } else {
        set_delay_cal_mode -siAware false
        tempus_warn "TEMPUS_SI=0: khong tinh delta delay / glitch do tu ghep"
    }

    # Derate cho 84 macro SRAM (mot .lib cho ca 3 goc) - cung hai con so voi
    # Genus va Innovus, lay tu project_config.tcl.
    set sram_cells [tempus_sram_cells]
    set sram_count [sizeof_collection $sram_cells]
    set sram_expected [expr {$SRAM_EXPECTED_COUNT + $SRAM_TAG_EXPECTED_COUNT}]
    if {$sram_count != $sram_expected} {
        error "Derate SRAM: tim thay $sram_count macro, doi $sram_expected"
    }
    set_timing_derate -delay_corner dc_ss -late  -cell_delay -cell_check \
        $SRAM_DERATE_SS $sram_cells
    set_timing_derate -delay_corner dc_ff -early -cell_delay -cell_check \
        $SRAM_DERATE_FF $sram_cells

    # Derate OCV chung cho std cell: cung ten bien va mac dinh (tat) voi
    # Innovus, de hai ben khong troi ra khac nhau.
    set ocv_late  [tempus_env MCU_OCV_DERATE_LATE  1.0]
    set ocv_early [tempus_env MCU_OCV_DERATE_EARLY 1.0]
    foreach {ocv_name ocv_value} [list MCU_OCV_DERATE_LATE $ocv_late MCU_OCV_DERATE_EARLY $ocv_early] {
        if {![string is double -strict $ocv_value] || $ocv_value <= 0} {
            error "$ocv_name phai la so duong, dang la '$ocv_value'"
        }
    }
    if {$ocv_late != 1.0 || $ocv_early != 1.0} {
        set_timing_derate -late  -cell_delay -net_delay -cell_check $ocv_late
        set_timing_derate -early -cell_delay -net_delay -cell_check $ocv_early
    } else {
        tempus_warn "khong co derate OCV chung cho std cell (1.0) trong khi CPPR van\
 duoc tru - giong Innovus; bat: MCU_OCV_DERATE_LATE=1.05 MCU_OCV_DERATE_EARLY=0.95"
    }
    # Lib FF dien ap thap (SIMPLE_RVT_FF 0.7 V): cung proc voi Innovus va ECO.
    set ff_lowv_note [mcu_apply_ff_lowv_derate $ocv_early]
    # mcu_v2: .lib OpenFinRAM.  sram_gen/spice/annotate_lib.py ghi clk->Q do bang
    # Spectre (TT, truoc layout) vao .lib (chuoi SPECTRE-ANNOTATED); setup/hold va
    # slew van la uoc luong.  Lib chua annotate: clk->Q 0.218 ns hang so.
    set sram_spc {}; set sram_est {}
    foreach {m l} [list $SRAM_MASTER $SRAM_LIB $SRAM_TAG_MASTER $SRAM_TAG_LIB] {
        set t ""
        catch {set fp [open $l r]; set t [read $fp]; close $fp}
        if {[string match "*SPECTRE-ANNOTATED*" $t]} { lappend sram_spc $m } else { lappend sram_est $m }
    }
    if {[llength $sram_spc]} {
        tempus_warn "mcu_v2: .lib [join $sram_spc { / }]: clk->Q do bang Spectre (TT 0.7 V 25C,\
 truoc layout, Cload 2 fF, khong phu thuoc tai / slew); setup/hold, slew va goc SS/FF van uoc\
 luong - timing qua macro SRAM chua phai signoff"
    }
    if {[llength $sram_est]} {
        tempus_warn "mcu_v2: .lib [join $sram_est { / }] la uoc luong OpenFinRAM\
 (--skip-characterization, clk->Q 0.218 ns) - chay sram_gen/spice/run_spice.sh de ghi so Spectre"
    }
    # MCU_POWER_INTENT=1: STA khong doc UPF.  VDD_ACC = VDD qua header switch
    # (cung 0.7 V danh dinh) nen delay khong doi; cell isolation / switch duoc
    # tinh nhu cell thuong theo .lib viet tay trong upf/cells.
    if {[info exists MCU_POWER_INTENT] && $MCU_POWER_INTENT} {
        tempus_warn "MCU_POWER_INTENT=1: Tempus khong doc UPF - mien $LP_PD_ACC ($LP_VDD_ACC)\
 tinh cung dien ap VDD; .lib isolation / header switch la mo hinh viet tay (upf/cells)"
    }
    tempus_warn "ba goc RC dung chung mot qrcTechFile typical (chi khac nhiet do) va\
 .lib SRAM chi co goc TT (bu bang derate x$SRAM_DERATE_SS / x$SRAM_DERATE_FF)"

    # --------------------------------------------------------------------
    # 4. TINH TIMING + BAO CAO
    # --------------------------------------------------------------------
    set tempus_t0 [clock seconds]
    update_timing -full

    # Bao cao phu: hong mot cai khong duoc lam mat ket luan.
    foreach {rpt_name rpt_cmd} {
        check_timing.rpt          {check_timing -verbose}
        annotated_parasitics.rpt  {report_annotated_parasitics}
        analysis_coverage.rpt     {report_analysis_coverage}
        all_violators.rpt         {report_constraint -all_violators}
        timing_derate.rpt         {report_timing_derate}
    } {
        set rpt [file join $TEMPUS_DIR reports $rpt_name]
        if {[catch {eval $rpt_cmd > $rpt} rpt_err]} {
            tempus_warn "$rpt_cmd hong: $rpt_err"
        }
    }
    if {$ff_lowv_note ne "" && [mcu_ff_lowv_derate_reported \
            [file join $TEMPUS_DIR reports timing_derate.rpt] $ocv_early] <= 0} {
        tempus_warn "derate lib FF dien ap thap KHONG thay trong reports/timing_derate.rpt\
 (phan dc_ff khong co dong Cell_delay nao mang he so do, hoac khong co phan dc_ff) -\
 set_timing_derate co the da bi tu choi ma khong nem loi Tcl; hold view_ff van lac quan"
    }
    if {$TEMPUS_SI} {
        set rpt [file join $TEMPUS_DIR reports glitch.rpt]
        if {[catch {report_noise -txtfile $rpt} rpt_err]} {
            tempus_warn "report_noise hong: $rpt_err"
        }
    }

    # Con so ket luan: WNS / TNS / so endpoint vi pham cua tung view.
    set TEMPUS_MAX_VIOL 100000
    set summary {}
    set failed {}

    # CONG SPEF (2/2): moi net that phai co RC cua chinh no.  Bao cao chi in
    # mot view (view_ss); ba SPEF cung mot lan chay Quantus nen phu net nhu
    # nhau, va cong (1/2) da kiem tuoi ca ba file.
    set annot [tempus_annotation_stats [file join $TEMPUS_DIR reports annotated_parasitics.rpt]]
    if {[llength $annot] == 0} {
        set annot_note "KHONG doc duoc bang 'real net' trong reports/annotated_parasitics.rpt"
        set annot_bad "khong kiem duoc SPEF co phu het net that hay khong"
    } else {
        set annot_note [format "%d / %d net that da gan RC, %d chua gan, %d net broken" \
            [dict get $annot annotated] [dict get $annot total] \
            [dict get $annot missing] [dict get $annot broken]]
        set annot_bad ""
        if {[dict get $annot missing] > 0 || [dict get $annot broken] > 0} {
            set annot_bad [format "SPEF khong khop netlist: %d net that chua gan RC, %d net broken" \
                [dict get $annot missing] [dict get $annot broken]]
        }
    }
    if {$annot_bad ne ""} {
        if {$TEMPUS_SPEF_GATE} {
            lappend failed "$annot_bad (chay lai mcu_v2/quantus tren dung thiet ke nay)"
        } else {
            tempus_warn "TEMPUS_SPEF_GATE=0: $annot_bad - moi con so slack ben duoi khong dang tin"
        }
    }

    # Nguong "sat mep": slack duong nhung nho hon so nay thi ghi WARNING de
    # theo doi (hold view_ff con +3 ps o run 2026-10-13 12:44).  Khong lam FAIL.
    set TEMPUS_SLACK_WATCH [tempus_env TEMPUS_SLACK_WATCH 0.010]
    if {![string is double -strict $TEMPUS_SLACK_WATCH] || $TEMPUS_SLACK_WATCH < 0} {
        error "TEMPUS_SLACK_WATCH phai la so >= 0 (ns), dang la '$TEMPUS_SLACK_WATCH'"
    }
    foreach {kind label views} [list \
            late  setup $TEMPUS_SETUP_VIEWS \
            early hold  $TEMPUS_HOLD_VIEWS] {
        foreach view $views {
            set rpt [file join $TEMPUS_DIR reports "${label}_${view}.rpt"]
            report_timing -$kind -view $view -max_paths 100 -nworst 1 \
                -path_type full_clock > $rpt
            if {![catch {tempus_slack_stats $kind $view} stats]} {
                foreach {wns tns nvp} $stats break
                lappend summary [format "%-5s %-8s WNS %9.4f ns   TNS %12.4f ns   %6d endpoint vi pham   %s" \
                    $label $view $wns $tns $nvp [file tail $rpt]]
            } else {
                tempus_warn "$label $view: $stats - doc so tu [file tail $rpt]"
                set parsed [tempus_slack_from_report $rpt]
                if {[llength $parsed] == 0} {
                    lappend summary [format "%-5s %-8s KHONG DOC DUOC slack   %s" \
                        $label $view [file tail $rpt]]
                    lappend failed "$label/$view: khong doc duoc slack"
                    continue
                }
                foreach {wns nvp paths} $parsed break
                lappend summary [format "%-5s %-8s WNS %9.4f ns   %d/%d duong da in VIOLATED (khong co TNS)   %s" \
                    $label $view $wns $nvp $paths [file tail $rpt]]
            }
            # nvp > 0 voi WNS "-0.000": moi vi pham deu duoi 0.5 ps, van la vi pham.
            if {$wns < 0 || $nvp > 0} {
                lappend failed [format "%s/%s WNS %.4f ns, %d endpoint" $label $view $wns $nvp]
            } elseif {$wns < $TEMPUS_SLACK_WATCH} {
                tempus_warn [format "%s %s chi con du %.0f ps (WNS %.4f ns, nguong theo doi %.0f ps -\
 TEMPUS_SLACK_WATCH): duong xau nhat o dau reports/%s; mot lan trich RC / ECO nua co the lam no am" \
                    $label $view [expr {$wns * 1000.0}] $wns [expr {$TEMPUS_SLACK_WATCH * 1000.0}] \
                    [file tail $rpt]]
            }
        }
    }

    set lines {}
    lappend lines "Tempus $TOP: SPEF $TEMPUS_SPEF ([file tail [format $spef_fmt rc_*]]), OCV + CPPR,\
 SI [expr {$TEMPUS_SI ? "bat" : "tat"}], $tempus_cpus CPU"
    lappend lines "  update_timing + bao cao [expr {[clock seconds] - $tempus_t0}] s; don vi 1ns / 1pf"
    lappend lines "  $sdc_note"
    lappend lines "  derate SRAM: $sram_count macro, dc_ss late x$SRAM_DERATE_SS, dc_ff early x$SRAM_DERATE_FF;\
 OCV chung late x$ocv_late / early x$ocv_early"
    if {$ff_lowv_note ne ""} {
        lappend lines "  derate lib FF dien ap thap: $ff_lowv_note"
    }
    foreach line $summary {
        lappend lines "  $line"
    }
    lappend lines "  ky sinh (cong SPEF khop netlist)  : $annot_note; $spef_age_note"
    lappend lines "  max_transition / max_capacitance : reports/all_violators.rpt"
    lappend lines "  net chua gan ky sinh             : reports/annotated_parasitics.rpt"
    lappend lines "  duong khong rang buoc            : reports/check_timing.rpt, analysis_coverage.rpt"
    if {$TEMPUS_SI} {
        lappend lines "  glitch                           : reports/glitch.rpt"
    }
    if {[llength $failed] > 0} {
        lappend lines "  VI PHAM: [join $failed {; }]"
        tempus_write_summary $TEMPUS_SUMMARY FAIL $lines
    } else {
        tempus_write_summary $TEMPUS_SUMMARY PASS $lines
    }

    set fp [open $TEMPUS_SUMMARY r]
    puts "============================================================"
    puts -nonewline [read $fp]
    puts "============================================================"
    close $fp
} tempus_err]} {
    set tempus_trace $::errorInfo
    puts "ERROR: tempus.tcl: $tempus_err"
    puts $tempus_trace
    catch {
        file mkdir [file dirname $TEMPUS_SUMMARY]
        tempus_write_summary $TEMPUS_SUMMARY FAIL [list "tempus.tcl: $tempus_err"]
    }
    exit 1
}
exit 0
