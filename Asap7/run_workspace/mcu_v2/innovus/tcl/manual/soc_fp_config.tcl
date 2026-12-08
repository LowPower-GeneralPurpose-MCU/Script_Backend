############################################################
## Thong so floorplan bang tay cho top_soc (ASAP7)
## Day la file ban sua.  Cac script 01/02/03 chi doc tu day.
##
## MOI DO DAI GHI THEO MICRON 1x (kich thuoc 7 nm that) va di qua soc_len,
## tuc nhan MCU_SCALE (project_config.tcl, mac dinh 1).  MCU_SCALE=4 cho lai
## dung tung so cua cac run 4x 2026-09-17..22.  Tech/cell/SRAM LEF 1x deu
## dung bang ban 4x chia 4 (kiem 2026-09-25), nen chia 4 moi so o day giu
## nguyen hinh hoc da route sach - khong co so nao duoc "chon lai", TRU luoi
## nguon: ring loi, luoi M8/M9 va cap M5 tren than SRAM duoc thiet ke lai
## 2026-10-13 theo ket qua Voltus (muc Power ben duoi).
## Khong nhan: phan tram mat do, so row, so cell, don vi GDS.
##
## Doi chieu slide thay (ROHM 180 nm) -> ASAP7 (so 1x):
##   gap giua SRAM 20.16 um = 4 row ROHM  -> 4 row ASAP7 = 1.08 um
##   ring SRAM M5/M4 rong 1.92            -> M4 (ngang) / M5 (doc) rong 0.024
##   stripe M4/M5 rong 1.92               -> luoi M6 (ngang) / M7 (doc) 0.16
##   ring loi                              -> M8 (ngang) / M9 (doc) 0.48
##   (slide khong co)                      -> luoi M8/M9 0.48 buoc 2.16 phu die,
##                                            cap M5 tren than moi SRAM
## Cac so ASAP7 lay tu flow Risc_V va sram_axi da route sach (ban 4x, chia 4),
## tru luoi nguon noi tren.
############################################################

# Do dai 1x -> don vi cua database hien tai.  format %.4f: 4 chu so thap phan
# du cho luoi 0.001 (1x) lan 0.004 (4x), va cat nhieu so thuc
# (0.054 * 4 = 0.21600000000000003).
proc soc_len {um_1x} {
    return [expr {double([format %.4f [expr {$um_1x * $::MCU_SCALE}]])}]
}
# Dung sai so sanh toa do (thay 1e-3 cu, = 1/4 luoi 0.004 cua LEF 4x): luon
# 1/4 manufacturing grid, nho hon moi khoang cach hop le.
set SOC_EPS [expr {0.00025 * $MCU_SCALE}]

# ---- Luoi ASAP7 -----------------------------------------------------------
set SOC_SITE_W   [soc_len 0.054]
set SOC_ROW_H    [soc_len 0.270]

# ---- Kich thuoc loi --------------------------------------------------------
# Mac dinh tu tinh tu nhom SRAM + dien tich std cell.  Dat
# MCU_CORE_WIDTH_UM / MCU_CORE_HEIGHT_UM (xem project_config.tcl) de ep kich
# thuoc - hai bien nay la micron CUA DATABASE, khong qua soc_len.
set SOC_CORE_MARGIN [soc_len 2.5] ;# loi -> die, du cho ring M8/M9
set SOC_EDGE_GAP    0.0           ;# macro -> mep loi (10_Macro Priority 3: sat bien block;
                                  ;#  cap VSS/VDD mep cum nam trong le loi->die)
set SOC_GROUP_GAP   [soc_len 5.0] ;# giua hai nhom macro / nhom macro va logic

# ---- SRAM (10_Macro trang 11-14, Hierarchy trang 34-35) -------------------
set SOC_MACRO_GAP_ROWS 4          ;# khe giua hai SRAM, du 1 cap VDD/VSS
set SOC_HALO_ROWS      2          ;# halo quanh moi SRAM
set SOC_MACRO_GAP  [expr {$SOC_MACRO_GAP_ROWS * $SOC_ROW_H}]
set SOC_MACRO_HALO [expr {$SOC_HALO_ROWS * $SOC_ROW_H}]

# Kenh dat buffer trong tuong SRAM RAM_LO/RAM_HI (4 cot, cao het loi), o khe
# cot 0|1 va cot 2|3.  Run 2026-09-17 (4x) khe nao cung 4 row (row bi cat) ->
# CTS khong dat duoc buffer trong tuong, chan clk SRAM cach mep tuong 190-440 um
# (4x): 45 chan clk slew 57-172 ps > 46 ps (Liberty).  Cot sat mep tuong OK.
# Kenh = 4 row cap VSS/VDD cum trai + 8 row + 4 row cap VSS/VDD cum phai
# (1x: 1.08 + 2.16 + 1.08); phai >= 2 khe de soc_sram_islands tach cum, boi so site.
set SOC_WALL_CHANNEL        [soc_len 4.32]
set SOC_WALL_CHANNEL_GROUPS {RAM_LO RAM_HI}
# Notch (10_Macro Priority 7): vung con row kep giua hai cum SRAM (hoac cum va
# mep loi), hep hon nguong nay -> KHOI 9 dat placement blockage MEM (soft):
# placer khong dat logic vao, CTS/optDesign van dat buffer/inverter.  Khong dung
# blockage cung: run 2026-09-17 CTS dat buffer clk SRAM trong hoc tren TAG
# (837,260) (916,260) (947,264) va khe RAM_LO|dcache (545,97).
# Vi tri run 4x: hoc tren TAG 145.37, khe RAM_LO|dcache 11.45, dtcm|icache
# 5.83, itcm|RAM_HI 3.67, 4 kenh buffer trong tuong RAM 8.64 (um 4x; 1x chia 4).
set SOC_NOTCH_MAX_W [soc_len 40.0]
# floorPlan lam tron be rong loi (4x: 2190.888 -> 2190.816): KHOI 3 nap file vi
# tri SRAM van chap nhan loi lech toi nay o mep phai, dich cum sat mep phai theo.
set SOC_CORE_SNAP_TOL [soc_len 0.108]

# Nhom SRAM = cac macro cung module, dat thanh mot cum va co luoi nguon
# M4/M5 rieng (soc_island_pg).
#   ten    master(big|tag)  cot  hang  tien to instance
# big = SRAM_MASTER (256x4x32), tag = SRAM_TAG_MASTER (128x4x20).
set SOC_SRAM_GROUPS {
    RAM_LO  big 4 8 {u_axi_ram_lo/}
    RAM_HI  big 4 8 {u_axi_ram_hi/}
    CACHE   big 8 2 {u_icache/ u_dcache/ u_itcm/ u_dtcm/}
    TAG     tag 2 2 {u_icache/ u_dcache/}
}
# Vi tri SRAM da xep tay (soc_save_sram_place ghi, KHOI 3 nap neu file ton tai).
# mcu_v2: CHUA co file nay (macro OpenFinRAM cao hon srambank: 50.3 vs 43.2 um)
# -> KHOI 3 tu xep vi tri mam.  Xep tay xong thi soc_save_sram_place ghi lai.
set SOC_SRAM_PLACE_FILE ./tcl/manual/soc_sram_place.tcl
# Vi tri mam do KHOI 3 cua tcl/innovus.tcl dat (sau do ban keo lai trong GUI):
#   RAM_LO sat mep trai, RAM_HI sat mep phai, CACHE giua sat mep duoi,
#   TAG ben phai CACHE.  Muon doi thi sua proc soc_layout (soc_fp_procs.tcl).

# ---- Power (Hierarchy trang 37-41) ----------------------------------------
# LUOI NGUON THIET KE LAI 2026-10-13.  So cu (ring 0.136, luoi M6/M7 0.16 buoc
# 8.64 khong di len SRAM, M8/M9 chi co ring, moi SRAM mot tap M5 sau 2.16 um)
# la so cua slide ROHM chia theo ti le.  Voltus 2026-10-13 15:49, 127 mA:
# VDD thap nhat -6.35 V, 97 % nut duoi 0.65 V.  Ba cho hong, do tu LEF va
# voltus/work/*.sum (khong phai doan):
#   1. Moi SRAM co 32 rail VDD + 35 rail VSS tren M4 (rong 0.048, dai het
#      than), nhung tap M5 chi sau 2.16 um nen chi cham 1-2 rail = 1-2 via V4
#      (10 ohm / via) cho 1.4 mA.
#   2. Luoi M6/M7 dung o mep cum SRAM: 45 mA cua mot tuong RAM di vao qua day
#      M4/M5 rong 0.024 (19 ohm/um) dai hon 100 um.
#   3. M8/M9 chi co ring 0.136 (1.7 ohm/um), chan PG chi o canh tren.
# Thiet ke moi, tu tren xuong:
#   ring M8/M9 0.48           chan PG tren ca 4 canh (soc_add_pg_pins)
#   luoi M8 ngang / M9 doc    0.48, buoc 4.32, phu ca die (SOC_TOP_MESH_*)
#   luoi M7 doc / M6 ngang    0.16, buoc 8.64, nay phu ca than SRAM
#   M5 doc tren than SRAM     0.024, 7 cap / SRAM lon, cao het than: via V4
#                             xuong MOI rail M4 (SOC_BODY_TAP_X)
#   stripe M5 std cell        khong doi (KHOI 10): logic chi ~8 mA
# Uoc luong (dien tro tam M8/M9 0.232 ohm/o do tu ring cu, via 10 ohm/cut;
# 127 mA = mo hinh .lib SRAM hien tai, can tren): luoi M8/M9 sut ~6 mV khi
# nguon cap tu 4 canh, 12 mV neu chi canh tren + duoi, 50 mV neu chi canh
# tren; cac lop duoi M8 them ~2 mV.  Nguong Voltus: 50 mV moi net.
# CHUA chay tren Innovus / Voltus: so tren la mo hinh, khong phai ket qua do.
#
# Ring loi 2 vong trong le loi->die (tu ngoai vao):
#   mep die | trong EDGE | VSS rong W | trong S | VDD rong W | trong | mep loi
# Le loi->die la 2.484 um va KHONG doi (doi le la doi loi: file vi tri SRAM
# xep tay het dung).  0.2 + 0.48 + 0.16 + 0.48 = 1.32, con 1.164.
# Khoang trong trong cung (con lai) phai >= SOC_MACRO_GAP de chua cap M4/M5 mep cum SRAM.
# W = 0.48 chu khong phai 0.5: bang SPACINGTABLE cua M8/M9, day rong tu 0.49975
# chay song song qua 1.8 um phai cach nhau 0.5; duoi nguong do chi can 0.04.
# W + S = 0.64 = 8 track M8/M9 (pitch 0.08): addRing snap TAM tung vong len
# track, lech nhau khong tron track thi khoang cach bi doi (run cu: S 0.136
# thanh 0.104).  EDGE 0.2: vong VSS bi snap ra ngoai toi 0.08 van trong die.
# W/S phai la boi CHAN cua manufacturing grid (tam day nam tren grid): run 4x
# 0.54 = 135*0.004 le -> Innovus tu nang len 0.544 (IMPPP-152), vong VSS sat
# mep die lo ra ngoai 4 nm va bi bo (IMPPP-220).
# Luoi 1x la 0.001 = 0.004/4, nen boi chan o 4x van la boi chan o 1x.
set SOC_MFG_GRID       [soc_len 0.001]
set SOC_CORE_RING_W    [soc_len 0.480]
set SOC_CORE_RING_S    [soc_len 0.160] ;# giua hai vong
set SOC_CORE_RING_EDGE [soc_len 0.200] ;# vong VSS - mep die
# Luoi M7 doc / M6 ngang: so cua Risc_V, khong doi (da route sach).
set SOC_MESH_W      [soc_len 0.160]
set SOC_MESH_S      [soc_len 0.072]
set SOC_MESH_PITCH  [soc_len 8.640]
set SOC_MESH_OFFSET [soc_len 4.320]
# Luoi tren cung M8 ngang / M9 doc.  Tin hieu chi route toi M7 (KHOI 13:
# -topRoutingLayer 7) nen hai lop nay chi de cap nguon.  Trong mot cap VDD cach
# VSS S: W + S = 2.16 = 27 track; buoc 4.32 = 54 track (chia het buoc M7 8.64).
# Mat do kim loai 2 x 0.48 / 4.32 = 22 % moi lop.
# 2026-12-03: nhe tu buoc 2.16 / S 0.56 (44 %, ca die thanh mang dac tren GUI).
# Sut ap M8/M9 uoc ~12 mV (gap doi ~6 mV cu) voi 127 mA can tren cua .lib
# SRAM, van xa nguong Voltus 50 mV.  Can Voltus xac nhan lai.
set SOC_TOP_MESH_W      [soc_len 0.480]
set SOC_TOP_MESH_S      [soc_len 1.680]
set SOC_TOP_MESH_PITCH  [soc_len 4.320]
set SOC_TOP_MESH_OFFSET [soc_len 1.080]
# Luoi M6..M9 tren than SRAM.  0 = kieu 10_Macro tr.11/15 (luoi chi phu vung
# logic, dung o mep cum; cum SRAM an dong qua island M4/M5 cua KHOI 5).
# 1 = kieu 2026-10-13 (M6..M9 phu ca die, ke ca than SRAM - IR drop thap hon).
# 2 = lai (2026-12-03): M6/M7 nhu 0 (chi vung logic, dung o mep cum), M8/M9
#     global phu ca die; tren cum SRAM M8 ha chong via V7+V6+V5 (dem M7/M6 tu
#     sinh, LEF SRAM chi OBS toi M5) xuong cap M5 cua island (mep cum + tap
#     tren than).  CHUA chay: chong via tu dong tung hong 0/124 cho VDD
#     (M7->M4, 2026-10-13) - xem dong "chong via M8->M5" cua KHOI 6.
#     Mac dinh 1: che do 2 phu thuoc chuoi chong via 3 lop, CHUA kiem chung.
# 2026-12-08: doi sang 0 theo yeu cau (dung kieu slide PowerPlanning: luoi rieng
# tung cum SRAM, stripe loi M6..M9 dung o mep cum, khong de len than SRAM; che
# do 2 van de M8/M9 len SRAM).  Rui ro: dong ca cum di qua cap M4/M5 0.024 o
# mep cum (ly do Voltus 2026-10-13 hong) -> PHAI chay Voltus sau run nay.
set SOC_MESH_OVER_SRAM 0

# Luoi nguon rieng cho tung cum SRAM (thay addRing -around shared_cluster, xem
# soc_island_pg): 1 cap VSS/VDD o moi mep cum va moi khe 4 row giua SRAM.
#   M4 ngang: mep duoi, mep tren, moi khe giua hai hang
#   M5 doc  : mep trai, mep phai, moi khe giua hai cot
#   M5 than : moi SRAM nhieu cap chay doc tren than, tu khe ben duoi len sat
#             mep tren, via V4 xuong moi rail M4 cua SRAM
# So lay tu sram_axi/innovus/tcl/sram_island_power.tcl (da route sach, 4x).
set SOC_ISLAND_PG_W [soc_len 0.024]
set SOC_ISLAND_PG_S [soc_len 0.072]
set SOC_PG_EPS [soc_len 0.048]
# Pitch/offset track M4/M5 cua tech LEF (1x: PITCH 0.048, M4 OFFSET 0.003).
array set SOC_PG_PITCH  [list M4 [soc_len 0.048] M5 [soc_len 0.048]]
array set SOC_PG_OFFSET [list M4 [soc_len 0.003] M5 0.0]

# Cap M5 tren than SRAM.  Moi so la tam mot kenh rong 2 x SOC_BODY_TAP_HALF,
# tinh tu mep TRAI hop SRAM (so am = tu mep PHAI), micron 1x; cap VSS/VDD rong
# 0.12 duoc dat giua kenh, tam day tren track M5.  Danh sach doi xung
# trai/phai nen R0 va MY nhu nhau.  -0.294 la kenh cua tap cu (2 row sat mep
# phai).
# Kenh phai tranh cot giua SRAM: LEF co OBS M5 va 14-18 chan tin hieu M5 o x
# 13.812..17.940 (256x4x32) / 5.928..11.028 (128x4x20).  soc_body_tap_layout
# doc lai LEF va chan khi kenh nao cach cot do duoi SOC_BODY_TAP_GUARD (tinh
# ca ban lat MY) - doi master SRAM la biet ngay.  Cac kenh o day cung nam
# ngoai chan PG M4 rong 0.216 giua than (x 10.476..19.872 / 3.564..12.960).
# Vi sao 7 cap: M5 0.024 la 19 ohm/um, luoi M6 cat no moi 8.64 um; 1.4 mA chia
# 7 cap thi sut tren M5 + V5 + V4 ~1.3 mV, 1 cap la ~9 mV.
# 2026-12-08: TAT cap M5 tren than SRAM theo yeu cau (kieu slide: khong kim
# loai PG nao tren than macro).  Chan PG cua OpenFinRAM (.abs.lef) la 32 rail M4
# chay het be ngang than + 1 doan M3 o mep trai; KHOI 5 noi cac rail M4 do ra
# cap M5 mep cum bang 'sroute -connect blockPin' (soc_sram_pg_blockpin).
# 1 = kieu cu (7 cap M5 tren than, via V4 xuong moi rail).
set SOC_BODY_TAPS 0
# 2026-12-08: KHOI 13 chan M3 tren than SRAM, chi chua cot chan D/Q (chan chi-M3
# cua OpenFinRAM) rong them gia tri nay moi ben (um, 1x).  0.144 = 1 pitch M3.
# Run 22:14 day M3 luon qua than SRAM cach cot chan 0.32 um -> 3 EndOfLine.
set SOC_SRAM_M3_PIN_PAD 0.144
set SOC_BODY_TAP_HALF  [soc_len 0.246]
set SOC_BODY_TAP_TOP   [soc_len 0.108]   ;# dau tren cach mep tren SRAM
set SOC_BODY_TAP_GUARD [soc_len 0.500]   ;# cach cot giua (OBS/chan M5) toi thieu
# mcu_v2: so duoi day con la so cua srambank.  soc_body_tap_layout doc x-range
# M5 tu macros/<m>.lef that (OpenFinRAM: chan ctrl_decode tren M5 o giua than)
# va DUNG KHOI 5 neu kenh nao cham - khi do sua theo "x-range M5" trong
# macros/<m>.report.txt (export_macros.sh in ra).
array set SOC_BODY_TAP_X {
    big auto
    tag auto
}
# mcu_v2 "auto": tam kenh cach nhau >= 3 um, toi da 7 kenh / macro (nhu srambank).
set SOC_BODY_TAP_AUTO_PITCH 3.0
set SOC_BODY_TAP_AUTO_MAX   7

# Chan PG VDD/VSS cua top (09_PnR tr.21 createPGPin): MOI doan ring loi tren
# cac lop nay la mot hinh cua chan (M8 = canh tren + duoi, M9 = trai + phai) -
# DEF/GDS/LEF abstract co chan nguon cho LVS, va Voltus (VOLTUS_PADS=pin) rai
# nguon ap doc ca 4 canh.  Truoc 2026-10-13 chi co doan M8 tren cung.
# Tao o KHOI 16 (sau moi editTrim): tao som o KHOI 2 thi mat doan ring M8.
set SOC_PG_PIN_LAYERS {M8 M9}

# ---- Tap cell (10_Macro tr.21 latch-up) -----------------------------------
# Deck calibreDRC.rul ACTIVE.LUP.1: PMOS cach tap N-well <= 30 um (1x; = 120 um
# tren LEF 4x).  Cell va khoang cach theo techlef_misc/example_innovus.tcl cua
# asap7sc7p5t_28 (-cellInterval 50 o 4x = 12.5 1x).  Offset 1 row thay 10.564
# (4x) cua vi du: row sau cutRow co doan hep 3.67-8.64 um (4x; kenh buffer,
# khe notch) van phai co tap.
set SOC_TAP_CELL     TAPCELL_ASAP7_75t_R
set SOC_TAP_INTERVAL [soc_len 12.5]
set SOC_TAP_OFFSET   [soc_len 0.27]
set SOC_TAP_RULE     [soc_len 30.0]

# ---- Filler cell ----------------------------------------------------------
# Run 2026-09-18 liet ke ca 4 cell (R truoc, L sau) va Innovus dat 100% ban _L:
# 2044453 FILLER_ASAP7_75t_L + 76331 FILLERxp5_ASAP7_75t_L, 0 cell _R.  Hai ban
# rong bang nhau nen addFiller pha the theo thu tu nap LEF (LEF _L nap sau).
# Logic that lai ~126 k cell RVT / ~23 k LVT, nen filler nen la _R cho khop lop
# implant LVT o bien cell.  Deck calibreDRC.rul cua ASAP7 khong kiem implant nen
# day khong phai loi DRC - doi de dung ban dai dien hon.
# Neu addFiller bao khong dat duoc cell nao (kiem trong log: "Added 0 filler
# inst" cho CA hai cell) thi tra lai danh sach 4 cell o dong duoi.
set SOC_FILLER_CELLS {FILLER_ASAP7_75t_R FILLERxp5_ASAP7_75t_R}
#   ca hai Vt: {FILLER_ASAP7_75t_R FILLERxp5_ASAP7_75t_R FILLER_ASAP7_75t_L FILLERxp5_ASAP7_75t_L}

# ---- Metal fill (09_PnR tr.26) --------------------------------------------
# Tech LEF asap7_tech_4x_201209.lef chi co luat mat do o M5 (MINIMUMDENSITY 15,
# MAXIMUMDENSITY 90, DENSITYCHECKWINDOW 80 80, STEP 40) va Pad (khong dung);
# deck calibreDRC.rul khong co luat mat do.  -> mac dinh chi fill M5.  M2-M7 co
# RIGHTWAYONGRIDONLY + RECTONLY + WIDTHTABLE (SADP): fill them layer la them rui
# ro DRC ma khong co luat nao doi.
#
# LUAT ON-TRACK - LY THUYET CU DA BI BAC BO 2026-09-20.
#
# calibreDRC.rul co luat that cho M5 (nen cau "off-track khong phai luat foundry
# nao" o phan waiver cu la SAI):
#   M5.AUX.1  "M5 vertical edges must be at a grid of 24 nm"
#             VAR_M5_1X_DBU 240 = 0.024 o 1x = 0.096 o LEF 4x
#   M5.AUX.2  "Minimum width M5 tracks must lie along the vertical routing
#             tracks"
# Diem mau chot: M5.AUX.2 chi ap cho M5 DUNG MIN WIDTH.
#
# So cu ep -minWidth = -maxWidth = 0.096 nen MOI mieng fill deu la min width,
# tuc moi mieng deu buoc phai nam tren track -> run 2026-09-19 23:40 ra 279674
# OFFGRID M5 tren _FILLS_RESERVED.  Do lai CA 38 MB drc_fill.rpt (khong phai
# lay mau): tam cac mieng trai ra 8+ bucket mod 0.192 - 0.096 (45.4%), 0+0.192
# (11.9%), 0.048 (9.8%), 0.144 (9.0%), 0.168 (7.4%), 0.120 (5.8%), 0.024
# (5.1%), 0.072 (4.6%), con 1.1% lech ca luoi 0.024.  Tuc la KHONG phai lech
# hang so, khong co phep dich nao sua duoc.
#
# Bo so duoi day COPY tu run_workspace/sram_axi/innovus/tcl/add_fill_and_verify
# .tcl - cung ASAP7, cung Innovus 23.14-s088_1, cung duong legacy in-design ->
# verify_rpt/drc_after_fill.rpt = "No DRC violations were found", va fill co
# chay that (axi_ram.metalfill.rpt: M5 285 window, keo 285 -> 201 window duoi
# min).  Cho width chay 0.096 -> 1.248 voi decrement 0.384 (Innovus thu 1.248,
# 0.864, 0.480 roi moi toi 0.096), nen da so mieng RONG HON min width va khong
# dinh M5.AUX.2.
#
# Bo so nay CO CHU Y pham dieu kien cu "gap + width chia het pitch"
# (0.192 + 0.096 = 0.288 = 1.5 pitch).  Chinh sram_axi bac bo dieu kien do bang
# thuc nghiem, nen soc_fill_check_track khong con bao error nua - xem ghi chu o
# do.
# DANH SACH LAYER - SUA 2026-09-20 (truoc do CHI co M5).
#
# So sanh so lieu hai project, cung PDK / cung Innovus 23.14-s088_1:
#   sram_axi/innovus/axi_ram.metalfill.rpt : M1 M2 M3 M4 M5 M6 M7 M8 M9 Pad
#   mcu/innovus/top_soc.metalfill.rpt      : CHI M5
# Nen anh chup sau metal fill cua sram_axi phu kin ca die, con MCU nhin khong
# khac gi vua addFiller xong.  Khoi ghi chu o tren tung viet "bo so COPY tu
# sram_axi" - thuc te chi copy THAM SO cua dong M5, khong copy danh sach layer.
#
# Ly le cu ("tech LEF chi khai MINIMUMDENSITY o M5 nen fill them layer la them
# rui ro DRC ma khong luat nao doi") KHONG dung tren thuc nghiem: chinh sram_axi
# fill du 10 layer va verify_rpt/drc_after_fill.rpt van "No DRC violations were
# found".  Va mat do CMP la luat cua wafer, ap cho MOI lop kim loai - tech LEF
# giao duc cua ASAP7 khong mo hinh hoa chung, khong co nghia la chung khong ton
# tai.  sram_axi sau fill: M1/M2/M3/M6/M7/M8/M9 ve 0 window duoi nguong, M4 con
# 4 - tuc fill o nhung lop nay CO tac dung that.
#
# Bo so duoi day lay nguyen van tu
# run_workspace/sram_axi/innovus/tcl/add_fill_and_verify.tcl (dong 74-140).
#
# PAD - SUA 2026-09-20 (truoc do bi bo voi ly do "MCU khong co vanh pad").
# Ly do do KHONG dung: Pad la layer THU HAI va cuoi cung co MINIMUMDENSITY that
# trong asap7_tech_4x_201209.lef (dong 667: MINIMUMDENSITY 20, MAXIMUMDENSITY
# 80, DENSITYCHECKWINDOW 400 400, DENSITYCHECKSTEP 200).  Mat do CMP la luat cua
# WAFER: no doi 20% kim loai o moi cua so 400x400, bat ke thiet ke co vanh pad
# hay khong.  Khong co vanh pad chi co nghia la layer do TRONG RONG -> MOI
# window doc ra 0% -> hong 100%, chu khong phai duoc mien.  Chinh khoi ghi chu o
# tren da viet "mat do CMP ap cho MOI lop kim loai"; bo Pad la tu mau thuan.
# sram_axi CO fill Pad (bao cao goi no la M10) va drc_after_fill.rpt van sach.
# Mat do hinh hoc dat duoc: 8.0 / (8.0 + 8.16) = 49.5% mot chieu, voi
# -squareShape la ~24.5% dien tich > nguong 20% -> window giua die dat duoc;
# window o mep die van thap vi phan ngoai die tinh la 0 (sram_axi con 7/9).
# Vi vay Pad KHONG nam trong SOC_DENSITY_LAYERS (cong chan) o duoi, chi nam
# trong SOC_DENSITY_REPORT_LAYERS (do va bao cao).
#
# LUU Y khi chay lai:
#   - Fill nhieu lop lam tang dien dung ghep -> timing sau fill se doi.  KHOI 15
#     da timeDesign SAU fill nen so cuoi la so that, nhung hold dang chi +11 ps.
#   - KHONG lam giam 1120 window M5 duoi nguong: ca 1120 deu de len macro SRAM,
#     noi addMetalFill khong dat duoc mieng nao.  sram_axi cung vay (M5 con
#     201/285).  Do la PENDING_MERGED_GDS_SIGNOFF, khong phai loi cua fill.
#   - Muon quay lai chi-M5: xoa cac dong khac roi restore
#     saved/top_soc_prefill.enc.dat, khong phai chay lai ca run.
#   SO 1x = so 4x cua sram_axi chia 4 (ghi chu tren noi so 4x, vd 0.096 ->
#   1.248 decr 0.384 o 4x = 0.024 -> 0.312 decr 0.096 o day).  Cot wmin..active
#   la do dai (qua soc_len o duoi), minD/maxD/prefD la phan tram (khong nhan).
#   layer wmin  wmax  decr  lmin  lmax gap   active minD maxD prefD
set SOC_FILL_LAYERS_1X {
    M1    0.018 0.234 0.072 0.037 1.25 0.036 0.036  25   60   40
    M2    0.018 0.234 0.072 0.037 1.25 0.036 0.036  25   60   40
    M3    0.018 0.234 0.072 0.037 1.25 0.036 0.036  25   60   40
    M4    0.024 0.312 0.096 0.096 1.25 0.048 0.048  10   35   25
    M5    0.024 0.312 0.096 0.096 1.25 0.048 0.048  15   90   25
    M6    0.032 0.416 0.128 0.128 1.25 0.075 0.075  25   55   40
    M7    0.032 0.416 0.128 0.128 1.25 0.075 0.075  25   55   40
    M8    0.040 0.625 0.040 0.240 1.25 0.160 0.160  25   55   40
    M9    0.040 0.625 0.040 0.240 1.25 0.160 0.160  25   55   40
    Pad   0.200 2.000 0.040 2.240 2.24 2.040 2.040  20   80   25
}
set SOC_FILL_LAYERS {}
foreach {layer wmin wmax decr lmin lmax gap active minD maxD prefD} $SOC_FILL_LAYERS_1X {
    lappend SOC_FILL_LAYERS $layer
    foreach v [list $wmin $wmax $decr $lmin $lmax $gap $active] {
        lappend SOC_FILL_LAYERS [soc_len $v]
    }
    lappend SOC_FILL_LAYERS $minD $maxD $prefD
}
unset layer wmin wmax decr lmin lmax gap active minD maxD prefD v
# Layer co MINIMUMDENSITY that trong tech LEF -> CHAN flow o do.
# Cac layer khac Innovus ap mac dinh 20%: run 2026-09-18 co 8863 vi pham mat do,
# 7719 trong so do la cua luat KHONG ton tai trong PDK nay (M1-M4, M6-M9).
#
# Pad co luat that nhung KHONG chan: xem ghi chu PAD o tren - window mep die
# luon duoi nguong vi phan ngoai die tinh la 0%, do khong phai loi cua fill.
# No nam trong SOC_DENSITY_REPORT_LAYERS de van co so doc.
set SOC_DENSITY_LAYERS {M5}

# Layer duoc DO mat do roi tach macro/logic de bao cao (KHONG chan flow).
# Vi sao phai co danh sach nay: run 2026-09-20 16:41 fill du M1-M9, flow in
# "0 vi pham / PENDING" va nhin nhu sach, trong khi top_soc.metalfill.rpt -
# file DUY NHAT co so lieu cua M1-M4/M6-M9 - ghi M2 con 118 window duoi nguong,
# M4 38, M6 8, va M3 297 window VUOT tran (truoc fill 253).  Khong doan nao
# trong flow doc file do, nen nhung con so tren khong bao gio ra man hinh:
# bao cao noi sach ma anh chup layout thi khong.
# Tu day verifyMetalDensity chay tren ca danh sach nay vao
# verify_rpt/density_all.rpt, roi soc_density_report tach "tren macro SRAM" /
# "trong vung logic" cho TUNG layer - chi nhom sau moi la loi cua metal fill.
# Nguong cua layer ngoai M5/Pad la so TU DAT trong SOC_FILL_LAYERS, KHONG phai
# luat foundry -> chi doc tham khao, khong dem vao ket luan signoff.
set SOC_DENSITY_REPORT_LAYERS {M1 M2 M3 M4 M5 M6 M7 M8 M9 Pad}

# ---- Waive DRC (chi dung khi da chung minh khong phai luat foundry) --------
# Net trong danh sach nay van bi verify_drc bat va van hien trong bao cao, chi
# khong tinh vao so vi pham lam dung flow.  soc_verify_drc in ra so bo qua moi
# lan chay nen khong bao gio im lang.
#
# DANH SACH NAY DANG RONG - KHONG WAIVE NET NAO (2026-09-21).
#
# Ban truoc ghi {u_itcm/u_mem/FE_OFN19657_n_271}, mot OFFGRID M4 o chan SRAM
# cua run 2026-09-18.  Go di vi hai le:
#
#   1. KHONG CHE DUNG THU GI NUA.  Run 2026-09-21 co 4 OFFGRID M4
#      (verify_rpt/drc_route.rpt): FE_OFN19666_n_276, FE_OFN19664_n_275,
#      FE_OFN34100_n, FE_OFN32560_n - khong ten nao trung ten da waive.  Ghi
#      chu cu da luong truoc dieu nay ("ten net do Genus sinh: chay lai
#      synthesis thi ten doi") va coi do la fail-safe.  Dung mot nua: waiver
#      het khop thi khong im lang bo qua loi moi THAT, nhung no cung khong con
#      la tai lieu dung ve design, va neu Genus tinh co sinh lai dung ten cu
#      cho mot net khac thi no se nuot mot vi pham khong ai xet.  Waiver ghi
#      cung ten instance/net do cong cu sinh ra chi song duoc mot run.
#
#   2. KHONG CAN NUA.  4 OFFGRID tren chi xuat hien o drc_route.rpt (ngay sau
#      routeDesign, cong nay khong chan flow).  ecoRoute -fix_drc o KHOI 14 go
#      sach: drc_postRoute.rpt, drc_final.rpt va drc_fill.rpt cua run
#      2026-09-21 deu ghi "No DRC violations were found".  Ket luan cu
#      ("ecoRoute -fix_drc khong go duoc", run 2026-09-18 22:00) da bi run nay
#      bac bo - xem ghi chu chan M4 SRAM o KHOI 13 trong innovus.tcl.
#
# De rong thi MOI vi pham deu chan flow.  Do la mac dinh dung.  Muon waive lai
# thi doc ten net THAT tu verify_rpt/drc_*.rpt cua chinh run do va ghi kem ly
# do - dung chep lai ten cu o day.
set SOC_DRC_WAIVE_NETS {}

# Loai vi pham duoc waive.  Chi OFFGRID - ca hai ca duoi deu la "hinh nam dung
# tren MANUFACTURINGGRID 0.004 nhung khong roi track cua Innovus".  SHORT,
# SPACING, EndOfLine... van chan flow nhu cu, ke ca tren chinh nhung net nay.
# Bien nay chi THU HEP waiver chu khong tao ra waiver: SOC_DRC_WAIVE_NETS dang
# rong nen hien tai no khong co tac dung gi.  Giu lai de lan sau can waive thi
# co san co che.
set SOC_DRC_WAIVE_TYPES {OFFGRID}

# BO WAIVE CHO METAL FILL - 2026-09-20.
#
# Truoc day dong nay them {_FILLS_RESERVED} de nuot 279674 OFFGRID M5 cua fill.
# Ly do ghi kem ("fill la kim loai tro, off-track khong phai luat foundry nao")
# la SAI: calibreDRC.rul co M5.AUX.1 va M5.AUX.2, va M5.AUX.2 noi nguyen van
# "Minimum width M5 tracks must lie along the vertical routing tracks" - ap
# dung len tung mieng fill vi fill cu rong dung min width.
#
# Nguyen nhan that nam o tham so fill chu khong o cho verify_drc: xem khoi ghi
# chu SOC_FILL_LAYERS o tren.  Da doi sang bo so cua sram_axi (co maxWidth
# 1.248 + decrement 0.384) nen phan lon mieng fill rong hon min width va khong
# con dinh M5.AUX.2.  Neu van con OFFGRID tren _FILLS_RESERVED thi la fill VAN
# sai - phai dung flow lai chu khong waive.
#
# Ten bien giu nguyen de innovus.tcl khong phai sua.  Tu 2026-09-21
# SOC_DRC_WAIVE_NETS rong nen bien nay cung rong: khong waive gi ca o
# drc_fill.rpt lan drc_final.rpt.
set SOC_DRC_WAIVE_FILL_NETS $SOC_DRC_WAIVE_NETS

# ---- GDS (09_PnR tr.28) ---------------------------------------------------
# So layer lay tu calibreDRC.rul; text chan = datatype 251 (calibreLVS.rul
# LAYER MAP <n> TEXTTYPE == 251).
set SOC_GDS_LAYERS {
    M1 19 V1 21 M2 20 V2 25 M3 30 V3 35 M4 40 V4 45 M5 50
    V5 55 M6 60 V6 65 M7 70 V7 75 M8 80 V8 85 M9 90 V9 95 Pad 96
}
set SOC_GDS_PIN_TEXT 251
# DON VI GDS - SUA 2026-09-25.
#
# Ly le cu ("ghi 1000 dbu/um thi so dbu cua cell va cua layout khop nhau") la
# SAI: streamOut -merge DOI don vi file merge, khong chep nguyen so nguyen.
# innovus.log run 4x: "IMPOGDS-215 Merge file ...R_220121a.gds has larger units
# than output file units" va "IMPOGDS-280 Maximum units in merge file is 4000.
# Use -units 20000".  Nghia la GDS std cell (1x, 4000 dbu/um) duoc doi sang um
# roi ghi lai - cell giu kich thuoc 1x trong khi layout 4x: GDS cua cac run 4x
# co std cell NHO 4 LAN so voi cho dat.  O 1x hai ben cung ti le nen het loi.
#
# 1x: phai >= 2000.  GDS std cell asap7sc7p5t_28 @f970bd3 co 7117 toa do (R)
# o NUA nm (layer 7 GATE 6544, 19 M1 412, 16 161) - 1000 dbu/um lam tron hong
# gate/M1.  2000 bieu dien dung moi toa do (4000 = 2 x 2000) va moi hinh cua
# Innovus (luoi 0.001).  Innovus chi nhan 100/200/1000/2000/10000/20000 - khong
# co 4000 cua deck Calibre (LAYOUT PRECISION 4000); 10000 / 2000 = 5 nguyen.
# 4x: giu 1000 nhu cac run cu de so sanh (xem canh bao tren).
# mcu_v2: GDS macro OpenFinRAM la 4000 dbu/um (toa do toi 0.25 nm) -> 20000
# (= 5 x 4000) giu dung moi toa do cua ca std cell lan SRAM.
set SOC_GDS_UNITS [expr {$MCU_SCALE == 1 ? 20000 : 1000}]

# Stripe M5 doc de noi rail M1 cua std cell (Risc_V 4x: pitch 25.92).
# Tam VDD va VSS dat tren boi 0.144 (SOC_M5_CGRID = track M3 0.036 VA track
# M5 0.048), W + S = 0.144.  Doi tu S 0.072 ngay 2026-09-30 vi tuong 37
# EndOfLine M3 o KHOI 14 do stripe lech track M3 - SAI: snap track M5 von da
# dat VDD o 206.640 (dung track M3), loi van nguyen cot sau khi doi.  Nguyen
# nhan that la via widePWR (xem soc_stdcell_rails / SOC_STRIPE_VIAPREF).  Giu
# lai vi vo hai (KHOI 10 sach) va giu ca VSS tren track M3.
set SOC_M5_W      [soc_len 0.024]
set SOC_M5_S      [soc_len 0.120]
set SOC_M5_PITCH  [soc_len 6.480]
set SOC_M5_OFFSET [soc_len 3.240]
set SOC_M5_CGRID  [soc_len 0.144]
# Via ep cho chong via cua addStripe trong soc_mesh_layer; {} = de viaGen tu
# chon.  Chi soc_stdcell_rails (KHOI 10) dat tam thoi thanh SOC_PG_STACK_VIAS.
set SOC_STRIPE_VIAPREF {}
# Chong via M1->M6 duoi stripe M5 std cell.  VIA12..VIA45 mac dinh KHONG dung
# duoc: mieng M2/M3/M4 nho hon AREA cua lop -> viaGen bo het (IMPPP-4405 o moi
# vi tri, run 1x 2026-10-01) va quay ve widePWR.  Ban *_PG (tech LEF 1x, sinh
# boi make_1x_lef.py) co mieng vua du AREA.  4x: LEF repo khong co *_PG ->
# {} = de viaGen tu chon nhu cac run 4x cu.
set SOC_PG_STACK_VIAS [expr {$MCU_SCALE == 1 ?
    {VIA12_PG VIA23_PG VIA34_PG VIA45_PG VIA56} : {}}]

# ---- Mien nguon PD_ACC (giai doan 2, upf/top_soc.upf) ---------------------
# Chi dung khi MCU_POWER_INTENT = 1 (genus/rtl/flow/project_config.tcl).
#
# Fence: hinh vuong, dien tich = dien tich std cell cua u_pd_acc (doc tu
# netlist) / SOC_PD_ACC_UTIL, dat o goc TREN-PHAI vung logic (xa cum SRAM,
# gan APB), cach mep vung logic SOC_PD_ACC_INSET.  Muon dat tay: dat
# SOC_PD_ACC_BOX {x0 y0 x1 y1} (toa do tuyet doi, um) truoc KHOI 8B.
set SOC_PD_ACC_UTIL   0.50
set SOC_PD_ACC_INSET  [soc_len 4.32]
set SOC_PD_ACC_BOX    {}
# Khe giu cho quanh fence (modifyPowerDomainAttr -minGaps): cell mien khac
# khong vao; rail VDD/VDD_ACC hai ben khong cham nhau.  2 row.
set SOC_PD_ACC_MINGAP [soc_len 0.54]
#
# Chuoi header switch (HDRSWx1_ASAP7_75t_R, cot doc trong fence).
#   pitch cot = 2 x pitch stripe M5 std cell: stripe M5 VDD_ACC/VSS cua mien
#   nam giua hai cot, stripe M3 VDD cua cot khong chong len chung.
#   So switch toi da: chuoi ack la duong dong bo acc_pwr_en (flop PMU) ->
#   N cell -> acc_pwr_ack (flop PMU), PHAI lot trong 1 chu ky 4 ns o SS
#   (~25 ps/cell o TT, x1.4 o SS + day) - pmu_pd_ctrl khong co bo dong bo
#   cho ack.  48 cell ~ 1.7 ns SS; KHOI 8B chan neu vuot SOC_PD_ACC_SW_MAX.
set SOC_PD_ACC_SW_PITCH  [expr {2.0 * $SOC_M5_PITCH}]
set SOC_PD_ACC_SW_TARGET 48
set SOC_PD_ACC_SW_MAX    96
set SOC_PD_ACC_SW_PREFIX acc_psw_
# Stripe M3 VDD (luon song) doc theo moi cot switch: via M2 xuong thanh VDD
# cua switch, chong via len luoi VDD M6.  Cach stripe M5 cua mien >= khe nay.
set SOC_PD_ACC_M3_W      [soc_len 0.072]
set SOC_PD_ACC_M5_CLEAR  [soc_len 1.0]
