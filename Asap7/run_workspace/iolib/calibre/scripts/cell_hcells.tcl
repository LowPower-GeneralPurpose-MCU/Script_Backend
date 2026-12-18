#!/usr/bin/env tclsh
## Doc CDL source cua mot cell thu vien IO, tu cell top:
##   argv: <source.net> <top> <hcell.list ra> <extern.list ra>
##   hcell.list  : moi .SUBCKT dinh nghia trong file, top goi toi (truc tiep hay
##                 gian tiep), co transistor o chinh no hay o con; cong them moi
##                 master ngoai (std cell PDK) ma cay do goi.  Khong co top.
##   extern.list : master duoc goi (dong X) ma file khong dinh nghia: std cell
##                 PDK, run_cell_lvs.sh .INCLUDE CDL PDK cho chung.
## Dong tiep (+) cua SPICE duoc noi lai truoc khi doc.
if {$argc != 4} {
    puts stderr "dung: tclsh cell_hcells.tcl <source.net> <top> <hcell.list> <extern.list>"
    exit 1
}
lassign $argv src top hout eout

set f [open $src r]
set lines {}
foreach l [split [read $f] "\n"] {
    if {[string match "+*" $l] && [llength $lines]} {
        lset lines end "[lindex $lines end] [string range $l 1 end]"
    } else {
        lappend lines $l
    }
}
close $f

array set kids {}
array set dev {}
set cur ""
foreach l $lines {
    set w [regexp -all -inline {\S+} $l]
    if {![llength $w]} continue
    set k [string toupper [lindex $w 0]]
    if {$k eq ".SUBCKT"} {
        set cur [lindex $w 1]
        set kids($cur) {}
        set dev($cur) 0
    } elseif {$k eq ".ENDS"} {
        set cur ""
    } elseif {$cur ne "" && [string match "X*" $k]} {
        # master = tu cuoi cung khong phai tham so name=value
        set m ""
        foreach t [lreverse [lrange $w 1 end]] {
            if {![string match "*=*" $t]} { set m $t; break }
        }
        if {$m ne ""} { lappend kids($cur) $m }
    } elseif {$cur ne "" && [string match "M*" $k]} {
        set dev($cur) 1
    }
}
if {![info exists kids($top)]} {
    puts stderr "ERROR: khong co .SUBCKT $top trong $src"
    exit 1
}

array set seen {}
set order {}
proc visit {n} {
    global seen order kids
    if {[info exists seen($n)]} return
    set seen($n) 1
    if {[info exists kids($n)]} {
        foreach c $kids($n) { visit $c }
    }
    lappend order $n
}
visit $top

proc has_dev {n} {
    global kids dev
    if {![info exists kids($n)]} { return 1 }   ;# std cell ngoai: co transistor
    if {$dev($n)} { return 1 }
    foreach c $kids($n) { if {[has_dev $c]} { return 1 } }
    return 0
}

set hc [open $hout w]
set ex [open $eout w]
foreach n $order {
    if {![info exists kids($n)]} { puts $ex $n }
    if {$n ne $top && [has_dev $n]} { puts $hc "$n $n" }
}
close $hc
close $ex
