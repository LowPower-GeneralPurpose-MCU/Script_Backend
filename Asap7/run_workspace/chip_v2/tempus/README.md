# chip_v2 / tempus — KHUNG, chưa chạy

Dự kiến dùng lại `mcu_v2/tempus/tempus.tcl` (cùng Makefile kiểu biến môi trường), khác ở:

- Netlist `../innovus/outputs/chip_top_pnr.v`, top `chip_top`; đọc thêm netlist/SPEF của `top_soc`
  (đủ SPEF của cả `chip_top` lẫn `top_soc`, spec §6).
- `.lib` thêm `Asap7/asap7/iolib/asap7_iolib_{TT,SS,FF}.lib` — **ƯỚC LƯỢNG, chưa characterize**:
  kết quả qua pad chỉ để tham khảo, không dùng làm kết luận signoff.
- SDC ở chân PAD: clock `CLK` (250 MHz), `TCK`; `set_input_delay` / `set_output_delay` trên các port
  chip (`PA*`, `FLASH_*`, `TDO`, ...), tải ngoài `set_load` trên PAD (bảng `.lib` IO tới 20 pF).
- SDRAM không ra pad: các path `sdram_*` của core bị cắt (output để hở, `sdram_dq_i` = 0).
