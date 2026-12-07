############################################################
## Sinh scripts/sourceme tu project_setup.tcl (nhu pv/scripts/gen_env.tcl cua
## thay) va kiem dau vao truoc khi goi Calibre.
##     tclsh scripts/gen_env.tcl [drc|lvs]
## Co ten buoc thi loi dau vao duoc ghi luon vao reports/<buoc>_summary.rpt
## (dong dau FAIL): file tom tat khong bao gio con ket qua cua lan chay truoc.
############################################################

set SCRIPT_DIR [file dirname [file normalize [info script]]]
# CAL_ROOT = thu muc chay: project_setup.tcl, scripts/sourceme, reports/, logs/,
# run_*/.  Mac dinh la cha cua scripts/ (mcu/calibre).  Risc_V/calibre/Makefile
# dat CAL_ROOT (qua Makefile nay) de dung chung bo script ma khong de len
# reports/ cua top_soc.
if {[info exists ::env(CAL_ROOT)] && $::env(CAL_ROOT) ne ""} {
    set CAL_ROOT [file normalize $::env(CAL_ROOT)]
} else {
    set CAL_ROOT [file dirname $SCRIPT_DIR]
}
set STEP       [lindex $argv 0]

proc gen_fail {msg} {
    global STEP CAL_ROOT
    puts "ERROR: $msg"
    if {$STEP ne ""} {
        file mkdir [file join $CAL_ROOT reports]
        set f [open [file join $CAL_ROOT reports ${STEP}_summary.rpt] w]
        puts $f FAIL
        set design [expr {[info exists ::HGVAR_DESIGN] ? $::HGVAR_DESIGN : [file tail [file dirname $CAL_ROOT]]}]
        puts $f "Calibre [string toupper $STEP] $design: dung o buoc chuan bi (scripts/gen_env.tcl),\
 Calibre chua chay."
        puts $f "  $msg"
        close $f
    }
    exit 1
}

proc need_file {path what} {
    if {![file isfile $path] || [file size $path] == 0} {
        gen_fail "khong co $what: $path"
    }
}

proc bash_quote {s} {
    return "'[string map {' '\"'\"'} $s]'"
}

if {[catch {source [file join $CAL_ROOT project_setup.tcl]} err]} {
    gen_fail "project_setup.tcl: $err"
}

foreach tool [list $HGVAR_CALIBRE {*}[expr {$STEP eq "lvs" ? [list $HGVAR_V2LVS] : {}}]] {
    if {[auto_execok $tool] eq ""} {
        gen_fail "khong thay lenh '$tool' trong PATH - nap moi truong Mentor Calibre truoc"
    }
}

need_file $HGVAR_SIGNOFF_GDS "GDS (eco/make finish hoac KHOI 16)"

# ---- Precision cua GDS ------------------------------------------------------
# Lan chay 2026-10-21 15:58 dung ngay khi doc GDS: "LAYOUT [PATH] precision 4000
# is not consistent with database precision 2000".  Deck DRC khai LAYOUT
# PRECISION 4000 (dong 37), deck LVS khong khai nen lay bang precision 4000 cua
# no; GDS cua KHOI 16 ghi SOC_GDS_UNITS = 2000 dbu/um.  2000 khong lam tron toa
# do nao (moi toa do GDS std cell la boi cua 2 dbu@4000), nen giu GDS, doc
# precision that tu ban ghi UNITS va de run_*.sh khai LAYOUT PRECISION theo no.
# LAYOUT PRECISION chi la don vi; phong toa do len luoi PRECISION cua deck la
# viec cua LAYOUT MAGNIFY AUTO (deck DRC co san, log in "MAGNIFICATION: 5" =
# 10000 / 2000; deck LVS khong co, run_lvs.sh them - thieu no LVS 19:22 doc moi
# hinh o 1/2 kich thuoc).
proc gds_real8 {bytes} {
    # so thuc 8 byte cua GDS: bit dau, mu co so 16 lech 64, mantissa 56 bit
    binary scan $bytes cu8 b
    set m 0
    foreach x [lrange $b 1 7] {
        set m [expr {$m * 256 + $x}]
    }
    set v [expr {$m / 2.0 ** 56 * 16.0 ** (([lindex $b 0] & 0x7f) - 64)}]
    return [expr {[lindex $b 0] & 0x80 ? -$v : $v}]
}

proc gds_dbu_per_um {gds} {
    set f [open $gds r]
    fconfigure $f -translation binary
    set dbu ""
    # UNITS (kieu 0x03, du lieu 0x05) nam ngay sau HEADER / BGNLIB / LIBNAME
    for {set i 0} {$i < 16} {incr i} {
        set hdr [read $f 4]
        if {[string length $hdr] < 4} {
            break
        }
        binary scan $hdr Sucucu len rtype dtype
        if {$len < 4} {
            break
        }
        set data [read $f [expr {$len - 4}]]
        if {$rtype == 3 && $dtype == 5 && [string length $data] == 16} {
            # gia tri thu hai: met / dbu
            set m_per_dbu [gds_real8 [string range $data 8 15]]
            if {$m_per_dbu > 0} {
                set dbu [expr {round(1e-6 / $m_per_dbu)}]
            }
            break
        }
    }
    close $f
    return $dbu
}

proc deck_precision {deck} {
    set f [open $deck r]
    set value ""
    while {[gets $f line] >= 0} {
        if {[regexp -nocase {^\s*PRECISION\s+(\d+)} $line -> value]} {
            break
        }
    }
    close $f
    return $value
}

set GDS_PRECISION [gds_dbu_per_um $HGVAR_SIGNOFF_GDS]
if {![string is integer -strict $GDS_PRECISION] || $GDS_PRECISION <= 0} {
    gen_fail "khong doc duoc ban ghi UNITS cua GDS: $HGVAR_SIGNOFF_GDS"
}

# ---- Offset luat track M4-M7 cua deck DRC --------------------------------
# calibreDRC.rul dong 841/896/951/1006: VARIABLE VAR_M4_YOFFSET ENVIRONMENT ...
# M4.AUX.1: canh M4 nam tren luoi VAR_M4_1X_DBU (= do rong 24 nm) lech VAR;
# M4.AUX.2: tam day rong toi thieu nam tren luoi 2*DBU (pitch 48 nm) lech
# -(DBU/2 + VAR).  Don vi la PRECISION 10000 cua deck (0.1 nm).  Ban Mul32 cu
# dat 0 het - sai neu track khong bat dau o 0.  Lay track that t trong DEF,
# W = DBU.  Dau cua OFFSET trong OFFGRID do tu DB that (run 2026-12-01,
# reports/top_soc.m4_m5.drc.db, dau HINT chi diem luoi dung): diem x nam tren
# luoi khi (x + o) chia het cho grid, tuc luoi o -o + k*grid:
#   M5.AUX.2 OFFSET -120 -> HINT chi 12 mod 48 nm (1000/1000 ket qua)
#   M4.AUX.1 OFFSET  270 -> HINT chi 21 mod 24 nm (= -27)
# Suy ra:
#   AUX.2 qua  <=>  t == W/2 + VAR   (mod 2W)  <=>  VAR == t - W/2 (mod 2W)
#   AUX.1 qua  <=>  t - W/2 == -VAR  (mod W)
# Ca hai cung qua <=> 2t == 0 (mod W).  Luon lay VAR = (t mod 2W) - W/2: dung
# cho AUX.2 (va to mau GA/GB); khi 2t == 0 (mod W) AUX.1 cung qua.
# Ban 2026-11-30 gia dinh luoi o +o va dat M5 = 0: run 2026-12-01 bat 948/1000
# tam day M5 nam dung track 36 nm (M5.AUX.2 38282 truoc tran) - da bo.
# Khi 2t != 0 (mod W) (M4 track 39 nm do OFFSET 0.003 cua tech LEF, M6/M7
# track 36 nm voi W 32 nm) khong gia tri nao qua ca hai: VAR uu tien AUX.2,
# AUX.1 se bat moi canh day tren track - phai sua track trong Innovus.
# t = track dau, w = do rong day (cung don vi 0.1 nm).
proc track_offset_var {t w} {
    return [expr {($t % (2 * $w)) - $w / 2}]
}

proc deck_variable {deck name} {
    set f [open $deck r]
    set value ""
    while {[gets $f line] >= 0} {
        if {[regexp "^\\s*VARIABLE\\s+$name\\s+(\\S+)" $line -> value]} {
            break
        }
    }
    close $f
    return $value
}

proc def_tracks {def} {
    set units ""
    set tracks {}
    set f [open $def r]
    while {[gets $f line] >= 0} {
        if {[regexp {^\s*UNITS\s+DISTANCE\s+MICRONS\s+(\d+)} $line -> units]} {
            continue
        }
        if {[regexp {^\s*TRACKS\s+([XY])\s+(-?\d+)\s+DO\s+(\d+)\s+STEP\s+(\d+).*\sLAYER\s+([^;]+);} \
                $line -> dir start n step layers]} {
            foreach layer $layers {
                lappend tracks [list $layer $dir $start $step]
            }
            continue
        }
        if {[regexp {^\s*(COMPONENTS|PINS|NETS|SPECIALNETS)\s} $line]} {
            break
        }
    }
    close $f
    return [list $units $tracks]
}

set OFFSET_VARS {
    M4 Y VAR_M4_YOFFSET VAR_M4_1X_DBU
    M5 X VAR_M5_XOFFSET VAR_M5_1X_DBU
    M6 Y VAR_M6_YOFFSET VAR_M6_1X_DBU
    M7 X VAR_M7_XOFFSET VAR_M7_1X_DBU
}
set offset_lines {}
set offset_notes {}
set need_def 0
if {$STEP eq "lvs"} {
    # deck LVS khong co luat track
    set OFFSET_VARS {}
}
foreach {layer dir var dbu_var} $OFFSET_VARS {
    if {![info exists ::env($var)] || $::env($var) eq ""} {
        set need_def 1
    }
}
if {$need_def} {
    need_file $HGVAR_SIGNOFF_DEF "DEF (lay TRACKS cho offset luat track; hoac dat VAR_M4_YOFFSET... tu dong lenh)"
    need_file $HGVAR_DRC_RULE_FILE "deck DRC"
    lassign [def_tracks $HGVAR_SIGNOFF_DEF] def_units def_track_list
    if {$def_units eq ""} {
        gen_fail "khong doc duoc UNITS DISTANCE MICRONS trong $HGVAR_SIGNOFF_DEF"
    }
}
foreach {layer dir var dbu_var} $OFFSET_VARS {
    if {[info exists ::env($var)] && $::env($var) ne ""} {
        lappend offset_lines "export $var=[bash_quote $::env($var)]"
        lappend offset_notes "# $var=$::env($var): dat tu dong lenh"
        continue
    }
    set w [deck_variable $HGVAR_DRC_RULE_FILE $dbu_var]
    if {![string is integer -strict $w] || $w <= 0} {
        gen_fail "khong doc duoc VARIABLE $dbu_var trong $HGVAR_DRC_RULE_FILE"
    }
    set first ""
    foreach t $def_track_list {
        lassign $t t_layer t_dir t_start t_step
        if {$t_layer eq $layer && $t_dir eq $dir &&
            ($first eq "" || $t_start < [lindex $first 0])} {
            set first [list $t_start $t_step]
        }
    }
    if {$first eq ""} {
        gen_fail "DEF khong co TRACKS $dir cho $layer: $HGVAR_SIGNOFF_DEF"
    }
    lassign $first start step
    # dbu DEF -> 0.1 nm: start * 10000 / units phai nguyen
    set num [expr {$start * 10000}]
    if {$num % $def_units != 0} {
        gen_fail "TRACKS $dir $start cua $layer khong doi duoc sang 0.1 nm (UNITS $def_units)"
    }
    set t [expr {$num / $def_units}]
    set value [track_offset_var $t $w]
    lappend offset_lines "export $var=[bash_quote $value]"
    set note "# $var=$value: DEF TRACKS $dir $start STEP $step LAYER $layer\
 (UNITS $def_units) = track dau [format %.4f [expr {$t / 10000.0}]] um, rong day $w x 0.1 nm"
    if {(2 * $t) % $w != 0} {
        append note " - canh day khong nam tren luoi [format %g [expr {$w / 10.0}]] nm:\
 $layer.AUX.1 va $layer.AUX.2 khong the cung qua (VAR uu tien AUX.2)"
    }
    lappend offset_notes $note
}

# ---- LVS: netlist co nguon phai cung lan KHOI 16 voi GDS --------------------
# KHOI 16 ghi _pnr_pg.v truoc soc_add_pg_pins / defOut / streamOut, nen GDS moi
# hon netlist vai phut.  Netlist moi hon GDS = streamOut chua chay lai; cach
# nhau hon 4 gio = hai file tu hai lan chay khac nhau.
if {$STEP eq "lvs"} {
    need_file $HGVAR_SIGNOFF_NETLIST_PWR "netlist co VDD/VSS (KHOI 16: ${TOP}_pnr_pg.v)"
    need_file $HGVAR_LVS_RULE_FILE "deck LVS"
    foreach cdl [concat $HGVAR_STDCELL_CDL $HGVAR_SRAM_CDL $HGVAR_FLASH_CDL] {
        need_file $cdl "CDL"
    }
    foreach lef $HGVAR_STUB_LEFS {
        need_file $lef "LEF (sinh .SUBCKT rong cho cell khong co CDL)"
    }
    set dt [expr {[file mtime $HGVAR_SIGNOFF_GDS] - [file mtime $HGVAR_SIGNOFF_NETLIST_PWR]}]
    if {$dt < -60 || $dt > 4 * 3600} {
        gen_fail "GDS va netlist khong cung mot lan KHOI 16: GDS\
 [clock format [file mtime $HGVAR_SIGNOFF_GDS] -format {%Y-%m-%d %H:%M}], netlist\
 [clock format [file mtime $HGVAR_SIGNOFF_NETLIST_PWR] -format {%Y-%m-%d %H:%M}]\
 (dat CAL_NETLIST / CAL_GDS neu co chu y)"
    }
}
if {$STEP eq "drc"} {
    need_file $HGVAR_DRC_RULE_FILE "deck DRC"
}

set precision_note "# GDS_PRECISION=$GDS_PRECISION dbu/um (ban ghi UNITS cua GDS) = LAYOUT PRECISION"
if {$STEP in {drc lvs}} {
    set deck [expr {$STEP eq "drc" ? $HGVAR_DRC_RULE_FILE : $HGVAR_LVS_RULE_FILE}]
    set p [deck_precision $deck]
    if {![string is integer -strict $p] || $p <= 0} {
        gen_fail "khong doc duoc PRECISION trong $deck"
    }
    # Khong doi ti le nguyen: deck goc tu dat 10000 / 4000 = x2.5.
    append precision_note ", PRECISION deck $p (x[format %g [expr {double($p) / $GDS_PRECISION}]])"
}

# ---- Ghi sourceme -------------------------------------------------------------
# run_drc.sh / run_lvs.sh doc ../scripts/sourceme tu run_<buoc>/ cua CAL_ROOT.
file mkdir [file join $CAL_ROOT scripts]
set out [file join $CAL_ROOT scripts sourceme]
set f [open $out w]
puts $f "# Sinh boi scripts/gen_env.tcl tu project_setup.tcl - dung sua tay."
foreach {name value} [list \
        DESIGN          $HGVAR_DESIGN \
        CORES           $HGVAR_CORES \
        HYPER           $HGVAR_HYPER \
        CALIBRE         $HGVAR_CALIBRE \
        GDS_FILE        $HGVAR_SIGNOFF_GDS \
        GDS_PRECISION   $GDS_PRECISION \
        NETLIST_PWR     $HGVAR_SIGNOFF_NETLIST_PWR \
        DRC_DECK        $HGVAR_DRC_RULE_FILE \
        LVS_DECK        $HGVAR_LVS_RULE_FILE \
        DRC_MAX_RESULTS $HGVAR_DRC_MAX_RESULTS \
        DRC_EXCLUDE_CELLS [expr {[info exists HGVAR_DRC_EXCLUDE_CELLS] ? $HGVAR_DRC_EXCLUDE_CELLS : {}}]         LVS_EXTRA_POWER [expr {[info exists HGVAR_LVS_EXTRA_POWER] ? $HGVAR_LVS_EXTRA_POWER : {}}]] {
    puts $f "export $name=[bash_quote $value]"
}
puts $f $precision_note
foreach line $offset_notes {
    puts $f $line
}
foreach line $offset_lines {
    puts $f $line
}
close $f

puts "INFO: ghi $out"
puts "INFO: [string range $precision_note 2 end]"
foreach line $offset_notes {
    puts "INFO: [string range $line 2 end]"
}
exit 0
