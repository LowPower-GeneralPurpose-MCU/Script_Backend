# top: tb_apb_path
# Duong AXI -> APB cua SoC: axi_to_apb_bridge + apb_interconnect (tham so nhu top_soc)
# fifo_sync la phu thuoc, da do o block fifo_cdc (tests/../ de khong tinh vao DUT)
bus/axi_to_apb_bridge.v
bus/apb_interconnect/apb_interconnect.v
tests/../utils/fifo_sync.v
tests/tb_apb_path.sv
