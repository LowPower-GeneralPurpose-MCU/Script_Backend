# MCU: chạy testbench SoC trên Cadence Xcelium + coverage

Đây là bản Xcelium của `tests/run_soc_sim.sh` (XSim). Nó dùng đúng 14 testbench sẵn có, không viết lại testbench nào. Quy trình làm theo mẫu timer_advanced: mỗi test một coverage database, merge bằng IMC, xuất report text, rồi đối chiếu với vplan.

## Chạy ở đâu
Trên máy Linux có `xrun`, `imc` và `python3` trong PATH. Clone **cả repo** `MCU_LowPower_GeneralPurpose`, vì script đọc `Test_bench/SoC_testbench.sv`, `Driver/tb_top_soc.v` và `Driver/my_soc_firmware_word.mem` qua đường dẫn tương đối từ repo. Sau đó:

```sh
cd MCU_LowPower_GeneralPurpose/Script_Backend/Asap7/run_workspace/mcu/genus/rtl/tests/xcelium
chmod +x run_xcelium.sh
./run_xcelium.sh full          # 14 mode + merge + report
```

Hoặc chạy từng bước:
```sh
./run_xcelium.sh per           # 1 mode
./run_xcelium.sh apb pg dma    # vài mode
./run_xcelium.sh all           # cả 14 mode, in bảng PASS/FAIL
./run_xcelium.sh merge         # imc: merge -> out/cov_work/mcu/all + report text
./run_xcelium.sh report        # out/reports/mcu_vplan_coverage_report.md
```

Các mode: `apb fw mem ascon core sys irq per pmp amo fpu fpuv dma pg`, ý nghĩa giống `run_soc_sim.sh`.

## Kết quả (trong `out/`)
| File | Nội dung |
|---|---|
| `logs/<mode>.log`, `logs/<mode>.result` | log xrun; PASS / FAIL / ERROR / NO_RESULT |
| `logs/regress_summary.txt` | bảng PASS/FAIL |
| `logs/imc.log` | log IMC (`IMC_WARN` là một biến thể lệnh report bị lỗi, script tự thử biến thể kế tiếp) |
| `reports/summary.txt`, `summary_by_module.txt` | coverage block/expression/FSM/toggle/assertion |
| `reports/code_holes.txt` | các mục code chưa phủ |
| `reports/mcu_vplan_coverage_report.md` | **bảng đối chiếu**: vplan → mode → PASS/FAIL → % coverage module → goal |

Code coverage chỉ tính RTL (`select_coverage -betf -instance <top>...`); module testbench và model SRAM bị loại ra. Tiêu chí PASS/FAIL lấy từ các dòng `RESULT:`, `FAIL COUNT`, `[TB][PASS]/[TB][FAIL]` mà testbench in ra (giống `run_soc_sim.sh`). Riêng mode `pg`, có dòng `[SVA]` nào là tính FAIL.

## Vplan nháp
`vplan_mcu.csv` là **vplan nháp** mình suy ra từ chú thích trong các testbench và từ RTL: mỗi feature ứng với một mode và các module RTL liên quan, goal code coverage tạm đặt 90–95%. Bạn duyệt lại cột `modules` và `goal`. Module chưa testbench nào chạm tới (ví dụ `axi_sdram_controller`, `axi_spi_flash`, `trng_128b`/`ro_puf`, `plic`, `clint`, `rv_jtag_dtm`, `ROB`, `cdc_bridge`) sẽ hiện thành hole trong `summary_by_module.txt`.

## Chưa kiểm
Script viết theo đúng các lệnh XSim đang chạy được, nhưng **chưa chạy thử trên Xcelium** (máy Windows không có Xcelium). Những điểm có thể vướng:
- XSim có `-relax`, còn Xcelium không có. Nếu RTL có cú pháp mà XSim cho qua nhưng Xcelium báo `*E`, thêm option qua `XRUN_EXTRA="..."` hoặc gửi log để sửa.
- Tên option report của IMC khác nhau tùy phiên bản; script đã thử nhiều biến thể.

Chạy xong, commit và push `out/logs/` cùng `out/reports/` (đừng push `out/xcelium_*.d` hay `out/cov_work`, vì chúng nặng).
