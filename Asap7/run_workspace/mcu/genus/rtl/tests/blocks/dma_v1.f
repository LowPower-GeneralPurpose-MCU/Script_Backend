# top: tb_dma_v1
# DMA v1 (DMA GOC SoC dang dung): axi_apb_dma -> dma_engine -> 4 x dma_channel (CU, trong dma_core.v)
# + axi4_master_rd/wr + primitive utils_dma.v.  KHONG dua interrupt/dma/dma_channel.v (v2, trung ten).
# dma_defines.vh: xvlog tu tim trong thu muc cua file include (interrupt/dma).
#
# Phu thuoc (block khac so huu, chi de bien dich) - viet qua "tests/../" de
# cov_instances.py KHONG tinh vao coverage DUT (giong tests/models/ cua asap7_sram_1rw):
tests/../utils/fifo_sync.v
tests/../bus/axi_interconnect/axi_slave_arbitration.v
# DUT
utils/utils_dma.v
interrupt/dma/dma_axi_master.v
interrupt/dma/dma_core.v
interrupt/dma/dma.v
tests/tb_dma_v1.sv
