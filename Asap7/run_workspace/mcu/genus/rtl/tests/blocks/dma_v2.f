# top: tb_dma_v2
# DMA v2: dma_align + dma_iopmp + dma_channel (ban v2, KHONG dung dma_core.v)
# dma_defines.vh dat dau de macro co san cho moi file (include guard).
# utils/fifo_sync.v (sync_ff) la phu thuoc bien dich; cov_instances.py coi no
# la DUT nen xuat hien trong TONG - khong phai file cua block nay.
interrupt/dma/dma_defines.vh
utils/fifo_sync.v
interrupt/dma/dma_align.v
interrupt/dma/dma_iopmp.v
interrupt/dma/dma_channel.v
tests/tb_dma_v2.sv
