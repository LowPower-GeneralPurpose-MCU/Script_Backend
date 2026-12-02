# soc_probe_m5.tcl - tim xem day M5 lech track (Calibre M5.AUX.2, run m4_m5
# 2026-12-01) la hinh gi trong Innovus.
#
# Cach chay (session Innovus MOI, trong thu muc innovus/):
#   innovus -stylus 0
#   restoreDesign ./saved/top_soc_final.enc.dat top_soc
#   source ./tcl/manual/soc_probe_m5.tcl
# Ket qua in ra console VA ghi vao reports/probe_m5.rpt -> push file do ve git.
#
# Moi vung bao quanh mot day M5 rong 24 nm lay tu
# calibre/reports/top_soc.m4_m5.drc.db (toa do um, x = tam day).

set soc_probe_rpt ./reports/probe_m5.rpt
file mkdir [file dirname $soc_probe_rpt]
set soc_probe_fh [open $soc_probe_rpt w]

proc soc_probe_out {msg} {
    puts $msg
    puts $::soc_probe_fh $msg
}

# x = tam day, y0..y1 = doan bi bat; vung = x +- 0.015 um
proc soc_probe {x y0 y1 {layer M5}} {
    set box [list [expr {$x - 0.015}] $y0 [expr {$x + 0.015}] $y1]
    soc_probe_out "=== x $x  y $y0..$y1  (layer $layer)"
    set n 0
    if {[catch {
        foreach s [dbQuery -area $box -objType sWire] {
            if {[dbGet $s.layer.name] ne $layer} continue
            soc_probe_out "SWIRE net=[dbGet $s.net.name] shape=[dbGet $s.shape]\
 status=[dbGet $s.status] width=[dbGet $s.width] box=[dbGet $s.box]"
            incr n
        }
        foreach w [dbQuery -area $box -objType wire] {
            if {[dbGet $w.layer.name] ne $layer} continue
            soc_probe_out "WIRE  net=[dbGet $w.net.name] status=[dbGet $w.status]\
 width=[dbGet $w.width] box=[dbGet $w.box]"
            incr n
        }
        foreach i [dbQuery -area $box -objType inst] {
            soc_probe_out "INST  [dbGet $i.name] cell=[dbGet $i.cell.name]\
 box=[dbGet $i.box]"
            incr n
        }
    } err]} {
        soc_probe_out "LOI dbQuery: $err  -> xem bang GUI (Attribute Editor)"
        return
    }
    if {$n == 0} {
        soc_probe_out "(khong co wire/sWire $layer hay inst nao trong vung)"
    }
}

soc_probe_out "probe M5.AUX.2 - [clock format [clock seconds] -format {%Y-%m-%d %H:%M}]"
soc_probe_out "design: [dbGet top.name]"
# 8 day that tu DB Calibre, o cac dai y khac nhau (dai lap moi 44.28 um)
foreach {x y0 y1} {
    545.400 330.815 333.055
    548.154 330.493 333.055
    545.400 286.535 288.775
    483.084 240.736 244.995
    545.400 197.975 200.215
    545.832 153.396 155.935
    447.984 108.285 111.655
     16.416  20.855  23.095
} {
    soc_probe $x $y0 $y1
}

close $soc_probe_fh
puts "Da ghi $soc_probe_rpt"
