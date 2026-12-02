# top: tb_async_bridge
# Cau CDC APB va AXI (khong instance trong SoC; wrapper FIFO mo hinh nam trong tb).
# fifo_async / bin_gray la phu thuoc, da do coverage o block fifo_cdc: ghi duoi
# dang tests/../ de cov_instances.py khong tinh lai vao DUT cua block nay.
bus/apb_interconnect/apb_async_bridge.v
bus/axi_interconnect/axi_async_bridge.v
tests/../utils/fifo_async.v
tests/../utils/bin_gray_convert.v
tests/tb_async_bridge.sv
