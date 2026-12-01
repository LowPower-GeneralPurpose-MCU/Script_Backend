# MCU - vplan vs. testbench vs. coverage (Xcelium)

Database merge: `out/cov_work/mcu/all`. Goal theo cot goal cua vplan_mcu.csv (code coverage, %).

| ID | Feature | Mode | Result | Code coverage module (merged) | Goal | Dat |
|---|---|---|---|---|---|---|
| 1 | Ban do thanh ghi APB cac ngoai vi (reset, R/W, reserved) | apb | ERROR | apb_gpio=n/a<br>apb_uart=n/a<br>apb_timer=n/a<br>apb_pwm=n/a<br>apb_spi=n/a<br>apb_i2c=n/a<br>apb_watchdog=n/a<br>apb_syscon=n/a<br>apb_interconnect=n/a | 90% | NO |
| 2 | Firmware that chay tren CPU, in UART | fw | PASS | riscv_pipeline=n/a<br>control_unit=n/a<br>axi_rom=n/a<br>axi_ram=n/a<br>axi_interconnect=n/a<br>axi_to_apb_bridge=n/a<br>apb_uart=n/a | 90% | NO |
| 3 | Duong bo nho: RAM, TCM, DMA, store MMIO | mem | PASS | tcm=n/a<br>axi_ram=n/a<br>dma_core=n/a<br>dcache=n/a<br>icache=n/a | 90% | NO |
| 4 | ASCON-128 / ASCON-Hash KAT qua APB | ascon | PASS | apb_ascon=n/a<br>ascon_core=n/a | 90% | NO |
| 5 | Hazard JALR / flush (R13, R14) | core | PASS | riscv_pipeline=n/a<br>pipeline_control_unit=n/a<br>forwarding_unit=n/a<br>branch_prediction_unit=n/a | 90% | NO |
| 6 | SYSCON, Debug Module, WFI, reset cause | sys | PASS | apb_syscon=n/a<br>rv_debug_module_sba=n/a<br>dtm_axi_master=n/a | 90% | NO |
| 7 | PMP + CLIC qua CPU that | irq | PASS | pmp_unit=n/a<br>clic=n/a | 90% | NO |
| 8 | Pinmux, UART1, TIM0/TIM1, ID CLIC, DMA ID | per | PASS | apb_pinmux=n/a<br>apb_uart=n/a<br>apb_timer=n/a<br>clic=n/a | 90% | NO |
| 9 | pmp_unit so voi mo hinh dac ta | pmp | PASS | pmp_unit=n/a | 95% | NO |
| 10 | Lenh AMO (RV32A) qua CPU | amo | PASS | riscv_pipeline=n/a<br>axi_ram=n/a | 90% | NO |
| 11 | RV32F qua CPU | fpu | PASS | floating_point_unit=n/a<br>riscv_pipeline=n/a | 90% | NO |
| 12 | floating_point_unit so voi mo hinh tham chieu | fpuv | PASS | floating_point_unit=n/a | 95% | NO |
| 13 | DMA v2: align / iopmp / channel | dma | PASS | dma_align=n/a<br>dma_iopmp=n/a<br>dma_channel=n/a<br>fifo_sync=n/a | 95% | NO |
| 14 | Power gating mien PD_ACC (PMU, isolation, SVA thu tu) | pg | PASS | pmu_pd_ctrl=n/a<br>pd_iso_cell=n/a<br>pd_power_switch=n/a<br>pd_acc=n/a<br>apb_cordic=n/a | 95% | NO |

## Module duoi goal

- khong co (hoac chua parse duoc)

## Tom tat IMC (reports/summary.txt)

```
(thieu)
```

## Hole code (reports/code_holes.txt, 150 dong dau)

```
(thieu)
```
