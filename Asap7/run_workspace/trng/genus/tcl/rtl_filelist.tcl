############################################################
## RTL cua khoi TRNG (ban goc: D:/GITHUB_PROJECT/TRNG/rtl)
## Chi trng_128b.v: khong APB, khong PUF (ro_puf.v / apb_trng_puf.v van nam
## trong genus/rtl nhung KHONG tong hop).
############################################################
set RTL_INCLUDE_DIRS [list $RTL_ROOT]
set RTL_FILES [list \
    [file join $RTL_ROOT trng_128b.v]]
