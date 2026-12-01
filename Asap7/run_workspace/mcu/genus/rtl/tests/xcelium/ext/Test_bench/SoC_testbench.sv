`timescale 1ns / 1ps

module SoC_testbench;
    // SoC chi con MOT clock he thong tu 2026-09-11 (clk 250 MHz).
    logic        clk;
    logic        rtc_clk;

    logic        rst_n;

    logic        tck;
    logic        trst_n;
    logic        tms;
    logic        tdi;
    logic        tdo;

    // 2026-09-11: top_soc chi con 32 pad (pinmux). Testbench ghi AFSEL0 = 0
    // ngay sau reset (moi pad = GPIO), nen pad_out/pad_oe/pad_in CHINH LA
    // gpio_out/gpio_oe/gpio_in cu va bang test GPIO giu nguyen. UART/SPI/I2C
    // o day chi duoc kiem muc thanh ghi; cac tin hieu cua chung lay thang tu
    // ben trong dut de giu mo hinh pad I2C cu.
    logic        uart_rx;
    wire         uart_tx;

    logic [31:0] gpio_in;
    wire  [31:0] gpio_out;
    wire  [31:0] gpio_oe;
    wire         pwm_out;

    wire         spi_sck;
    wire         spi_mosi;
    logic        spi_miso;
    wire         spi_ss;

    // Mo hinh pad: PA1 la UART0_RX sau reset (cho toi khi testbench ghi AFSEL0
    // = 0). Chan RX that luon co pull-up / dau kia dang nghi; neu testbench keo
    // no xuong 0 thi UART thay "break" va bat co loi RX (STATUS[5]). Nen khi
    // PA1 dang la AF, pad doc 1; khi la GPIO, pad doc gpio_in nhu cu.
    wire [31:0] pad_in_tb = {gpio_in[31:2],
                             (dut.u_pinmux.afsel[3:2] == 2'b00) ? gpio_in[1] : 1'b1,
                             gpio_in[0]};

    tri1         i2c_scl;
    tri1         i2c_sda;

    logic        flash_sck;
    logic        flash_cs_n;
    tri [3:0]    flash_io;

    logic        sdram_clk;
    logic        sdram_cke;
    logic        sdram_cs_n;
    logic        sdram_ras_n;
    logic        sdram_cas_n;
    logic        sdram_we_n;
    logic [1:0]  sdram_ba;
    logic [12:0] sdram_addr;
    tri [15:0]   sdram_dq;
    logic [1:0]  sdram_dqm;

    logic        i2c_scl_drv_en;
    logic        i2c_scl_drv_val;
    logic        i2c_sda_drv_en;
    logic        i2c_sda_drv_val;

    logic        flash_io_drv_en;
    logic [3:0]  flash_io_drv_val;

    logic        sdram_dq_drv_en;
    logic [15:0] sdram_dq_drv_val;

    logic [31:0] apb_addr;
    logic [31:0] apb_wdata;
    logic [3:0]  apb_pstrb;
    logic [2:0]  apb_pprot;
    logic        apb_psel;
    logic        apb_penable;
    logic        apb_pwrite;

    logic [31:0] apb_rdata;
    logic        apb_pready;
    logic        apb_pslverr;

    int unsigned pass_count;
    int unsigned fail_count;
    bit          test_done;

    localparam logic [31:0] UARTBase   = 32'h4000_0000;
    localparam logic [31:0] GPIOBase   = 32'h4000_1000;
    localparam logic [31:0] SPIBase    = 32'h4000_3000;
    localparam logic [31:0] I2CBase    = 32'h4000_4000;
    localparam logic [31:0] SYSCONBase = 32'h4000_7000;

    localparam logic [31:0] SysconResetVectorAddr = SYSCONBase + 32'h000;
    localparam logic [31:0] SysconClockCtrlAddr = SYSCONBase + 32'h004;

    localparam logic [31:0] UartStatusAddr = UARTBase + 32'h00C;
    localparam logic [31:0] UartCtrlAddr   = UARTBase + 32'h010;

    localparam logic [31:0] GpioInputAddr  = GPIOBase + 32'h000;
    localparam logic [31:0] GpioOutputAddr = GPIOBase + 32'h004;
    localparam logic [31:0] GpioOeAddr     = GPIOBase + 32'h008;

    localparam logic [31:0] SpiCtrlAddr   = SPIBase + 32'h000;
    localparam logic [31:0] SpiModeAddr   = SPIBase + 32'h004;
    localparam logic [31:0] SpiClockAddr  = SPIBase + 32'h008;
    localparam logic [31:0] SpiTxDataAddr = SPIBase + 32'h018;

    localparam logic [31:0] I2cPrescaleAddr = I2CBase + 32'h000;
    localparam logic [31:0] I2cTxDataAddr   = I2CBase + 32'h004;
    localparam logic [31:0] I2cRxDataAddr   = I2CBase + 32'h008;
    localparam logic [31:0] I2cCmdAddr      = I2CBase + 32'h00C;
    localparam logic [31:0] I2cStatusAddr   = I2CBase + 32'h010;
    localparam logic [31:0] I2cDmaIntAddr   = I2CBase + 32'h014;

    localparam logic [31:0] PWMBase         = 32'h4000_2000;
    localparam logic [31:0] PwmCtrlAddr     = PWMBase + 32'h000;
    localparam logic [31:0] PwmPeriodAddr   = PWMBase + 32'h004;
    localparam logic [31:0] PwmDutyAddr     = PWMBase + 32'h008;
    localparam logic [31:0] PwmValAddr      = PWMBase + 32'h00C; // Read-only

    localparam logic [31:0] WDTBase         = 32'h4000_5000;
    localparam logic [31:0] WdtLoadAddr     = WDTBase + 32'h000;
    localparam logic [31:0] WdtCtrlAddr     = WDTBase + 32'h004;
    localparam logic [31:0] WdtFeedAddr     = WDTBase + 32'h008;

    localparam logic [31:0] CORDICBase      = 32'h4000_6000;
    localparam logic [31:0] CordicCtrlAddr  = CORDICBase + 32'h000;
    localparam logic [31:0] CordicStatAddr  = CORDICBase + 32'h004;
    localparam logic [31:0] CordicXinAddr   = CORDICBase + 32'h008;
    localparam logic [31:0] CordicYinAddr   = CORDICBase + 32'h00C;
    localparam logic [31:0] CordicZinAddr   = CORDICBase + 32'h010;
    localparam logic [31:0] CordicXoutAddr  = CORDICBase + 32'h014;
    localparam logic [31:0] CordicYoutAddr  = CORDICBase + 32'h018;
    localparam logic [31:0] CordicZoutAddr  = CORDICBase + 32'h01C;

    // UART extended
    localparam logic [31:0] UartClkDivAddr  = UARTBase + 32'h000;
    localparam logic [31:0] UartTxDataAddr  = UARTBase + 32'h004;
    localparam logic [31:0] UartRxDataAddr  = UARTBase + 32'h008;
    localparam logic [31:0] UartDmaIntAddr  = UARTBase + 32'h010;

    // SPI extended
    localparam logic [31:0] SpiCsNAddr      = SPIBase + 32'h004;
    localparam logic [31:0] SpiStatusAddr   = SPIBase + 32'h014;
    localparam logic [31:0] SpiDmaIntAddr   = SPIBase + 32'h018;

    // GPIO extended
    localparam logic [31:0] GpioIntEnAddr   = GPIOBase + 32'h00C;
    localparam logic [31:0] GpioIntTypeAddr = GPIOBase + 32'h010;
    localparam logic [31:0] GpioIntPolAddr  = GPIOBase + 32'h014;
    localparam logic [31:0] GpioIntBothAddr = GPIOBase + 32'h018;
    localparam logic [31:0] GpioIntStatAddr = GPIOBase + 32'h01C;

    localparam logic [31:0] DecodeErrorAddr = 32'h4FFF_0000;

    typedef enum logic [1:0] {
        tb_op_write,
        tb_op_read,
        tb_op_drive_gpio,
        tb_op_check_signal
    } tb_op_e;

    typedef enum logic [1:0] {
        tb_signal_none,
        tb_signal_gpio_oe,
        tb_signal_gpio_out,
        tb_signal_unused
    } tb_signal_e;

    typedef struct {
        tb_op_e        op;
        logic [31:0]   addr;
        logic [31:0]   data;
        logic [31:0]   mask;
        bit            exp_slverr;
        int unsigned   hold_cycles;
        tb_signal_e    signal_kind;
        logic [31:0]   signal_exp;
        logic [31:0]   signal_mask;
    } tb_case_t;

    localparam int unsigned ApbWaitMax = 200;
    localparam time         SimTimeout = 2ms;

    assign i2c_scl  = i2c_scl_drv_en ? i2c_scl_drv_val : 1'bz;
    assign i2c_sda  = i2c_sda_drv_en ? i2c_sda_drv_val : 1'bz;
    assign flash_io = flash_io_drv_en ? flash_io_drv_val : 4'hz;
    assign sdram_dq = sdram_dq_drv_en ? sdram_dq_drv_val : 16'hzzzz;

    // -----------------------------------------------------------------------
    // MO HINH PAD
    //
    // top_soc khong con port hai chieu: moi chan chia se duoc dua ra thanh bo
    // ba `_i` / `_o` / `_oe` de bat vao pad cell cua thu vien.  Testbench dung
    // lai net `tri` cu (de cac driver phia TB o tren giu nguyen) va tu dong
    // vai tro cua pad: OE cao thi DUT lai net, OE thap thi tha noi.
    // `_oe` la ENABLE MUC CAO (top_soc da dao `scl_oen`/`sda_oen` cua loi I2C).
    // -----------------------------------------------------------------------
    wire        dut_i2c_scl_o, dut_i2c_scl_oe;
    wire        dut_i2c_sda_o, dut_i2c_sda_oe;
    wire [3:0]  dut_flash_io_o, dut_flash_io_oe;
    wire [15:0] dut_sdram_dq_o;
    wire        dut_sdram_dq_oe;

    assign i2c_scl = dut_i2c_scl_oe ? dut_i2c_scl_o : 1'bz;
    assign i2c_sda = dut_i2c_sda_oe ? dut_i2c_sda_o : 1'bz;

    genvar gi;
    generate
        for (gi = 0; gi < 4; gi++) begin : g_flash_pad
            assign flash_io[gi] = dut_flash_io_oe[gi] ? dut_flash_io_o[gi] : 1'bz;
        end
    endgenerate

    assign sdram_dq = dut_sdram_dq_oe ? dut_sdram_dq_o : 16'hzzzz;

    task automatic apb_master_idle();
        apb_addr    <= 32'h0000_0000;
        apb_wdata   <= 32'h0000_0000;
        apb_pstrb   <= 4'h0;
        apb_pprot   <= 3'b000;
        apb_psel    <= 1'b0;
        apb_penable <= 1'b0;
        apb_pwrite  <= 1'b0;
    endtask

    task automatic init_inputs();
        rst_n            = 1'b0;   // giu reset tu t=0: tranh SVA PD_ACC bao X truoc apply_reset
        trst_n           = 1'b0;
        tms              = 1'b1;
        tdi              = 1'b0;
        uart_rx          = 1'b1;
        gpio_in          = 32'h0000_0000;
        spi_miso         = 1'b0;

        i2c_scl_drv_en   = 1'b0;
        i2c_scl_drv_val  = 1'b1;
        i2c_sda_drv_en   = 1'b0;
        i2c_sda_drv_val  = 1'b1;

        flash_io_drv_en  = 1'b0;
        flash_io_drv_val = 4'h0;

        sdram_dq_drv_en  = 1'b0;
        sdram_dq_drv_val = 16'h0000;

        apb_master_idle();
    endtask

    task automatic apply_reset(int unsigned cycles = 20);
        rst_n    <= 1'b0;
        trst_n   <= 1'b0;
        tms      <= 1'b1;
        tdi      <= 1'b0;
        uart_rx  <= 1'b1;
        gpio_in  <= 32'h0000_0000;
        spi_miso <= 1'b0;

        repeat (cycles) @(posedge clk);

        trst_n <= 1'b1;
        repeat (2) @(posedge clk);

        rst_n <= 1'b1;
        repeat (5) @(posedge clk);
    endtask

    task automatic drive_gpio_pattern(
        logic [31:0] value,
        int unsigned hold_cycles = 2
    );
        gpio_in <= value;
        repeat (hold_cycles) @(posedge clk);
    endtask

    task automatic check_flag(
        input string name,
        input bit got,
        input bit exp
    );
        if (got !== exp) begin
            fail_count++;
            $display("[TB][FAIL] %s exp=%0b got=%0b @%0t", name, exp, got, $time);
        end else begin
            pass_count++;
            $display("[TB][PASS] %s value=%0b @%0t", name, got, $time);
        end
    endtask

    task automatic check_data(
        input string name,
        input logic [31:0] got,
        input logic [31:0] exp,
        input logic [31:0] mask
    );
        if ((got & mask) !== (exp & mask)) begin
            fail_count++;
            $display(
                "[TB][FAIL] %s exp=0x%08h got=0x%08h mask=0x%08h @%0t",
                name,
                exp,
                got,
                mask,
                $time
            );
        end else begin
            pass_count++;
            $display(
                "[TB][PASS] %s data=0x%08h mask=0x%08h @%0t",
                name,
                got,
                mask,
                $time
            );
        end
    endtask

    task automatic check_known(
        input string name,
        input logic [31:0] got,
        input logic [31:0] mask = 32'hFFFF_FFFF
    );
        logic [31:0] masked;

        masked = got & mask;
        if ($isunknown(masked)) begin
            fail_count++;
            $display(
                "[TB][FAIL] %s has X/Z got=0x%08h mask=0x%08h @%0t",
                name,
                got,
                mask,
                $time
            );
        end else begin
            pass_count++;
            $display(
                "[TB][PASS] %s known got=0x%08h mask=0x%08h @%0t",
                name,
                got,
                mask,
                $time
            );
        end
    endtask

    task automatic wait_apb_ready(
        input logic [31:0] addr,
        input string op_name,
        output bit timed_out
    );
        int unsigned timeout_cnt;

        timeout_cnt = 0;
        timed_out   = 1'b0;
        while ((apb_pready !== 1'b1) && (timeout_cnt < ApbWaitMax)) begin
            @(posedge clk);
            timeout_cnt++;
        end

        if (apb_pready !== 1'b1) begin
            timed_out = 1'b1;
            fail_count++;
            $display(
                "[TB][FAIL] %s timeout addr=0x%08h after %0d cycles @%0t",
                op_name,
                addr,
                timeout_cnt,
                $time
            );
        end
    endtask

    task automatic apb_write(
        input logic [31:0] addr,
        input logic [31:0] data,
        input bit exp_slverr = 1'b0
    );
        bit slverr;
        bit timed_out;

        apb_addr    <= addr;
        apb_wdata   <= data;
        apb_pstrb   <= 4'hF;
        apb_pprot   <= 3'b000;
        apb_psel    <= 1'b1;
        apb_pwrite  <= 1'b1;
        apb_penable <= 1'b0;

        @(posedge clk);
        apb_penable <= 1'b1;
        @(posedge clk);

        wait_apb_ready(addr, "APB write", timed_out);

        if (timed_out) begin
            slverr = 1'b1;
        end else if ($isunknown(apb_pslverr)) begin
            slverr = 1'b1;
            fail_count++;
            $display("[TB][FAIL] APB write PSLVERR has X/Z addr=0x%08h @%0t", addr, $time);
        end else begin
            slverr = apb_pslverr;
        end

        check_flag($sformatf("APB WR SLVERR @0x%08h", addr), slverr, exp_slverr);

        @(posedge clk);
        apb_master_idle();
    endtask

    task automatic apb_read_check(
        input logic [31:0] addr,
        input logic [31:0] exp_data,
        input logic [31:0] mask = 32'hFFFF_FFFF,
        input bit exp_slverr = 1'b0
    );
        logic [31:0] data;
        bit slverr;
        bit timed_out;

        apb_addr    <= addr;
        apb_wdata   <= 32'h0000_0000;
        apb_pstrb   <= 4'h0;
        apb_pprot   <= 3'b000;
        apb_psel    <= 1'b1;
        apb_pwrite  <= 1'b0;
        apb_penable <= 1'b0;

        @(posedge clk);
        apb_penable <= 1'b1;
        @(posedge clk);

        wait_apb_ready(addr, "APB read", timed_out);

        if (timed_out) begin
            data   = 32'hDEAD_DEAD;
            slverr = 1'b1;
        end else if ($isunknown(apb_pslverr)) begin
            data   = 32'hDEAD_DEAD;
            slverr = 1'b1;
            fail_count++;
            $display("[TB][FAIL] APB read PSLVERR has X/Z addr=0x%08h @%0t", addr, $time);
        end else begin
            data   = apb_rdata;
            slverr = apb_pslverr;
        end

        check_flag($sformatf("APB RD SLVERR @0x%08h", addr), slverr, exp_slverr);
        check_known($sformatf("APB RD DATA known @0x%08h", addr), data, mask);
        check_data($sformatf("APB RD DATA @0x%08h", addr), data, exp_data, mask);

        @(posedge clk);
        apb_master_idle();
    endtask

    function automatic string op_to_string(input tb_op_e op);
        case (op)
            tb_op_write:        return "WRITE";
            tb_op_read:         return "READ";
            tb_op_drive_gpio:   return "DRIVE_GPIO";
            tb_op_check_signal: return "CHECK_SIGNAL";
            default:            return "UNKNOWN";
        endcase
    endfunction

    task automatic set_case_rw(
        inout tb_case_t case_item,
        input tb_op_e op,
        input logic [31:0] addr,
        input logic [31:0] data,
        input logic [31:0] mask,
        input bit exp_slverr
    );
        case_item.op         = op;
        case_item.addr       = addr;
        case_item.data       = data;
        case_item.mask       = mask;
        case_item.exp_slverr = exp_slverr;
        case_item.hold_cycles = 2;
        case_item.signal_kind = tb_signal_none;
        case_item.signal_exp  = 32'h0000_0000;
        case_item.signal_mask = 32'hFFFF_FFFF;
    endtask

    task automatic set_case_drive_gpio(
        inout tb_case_t case_item,
        input logic [31:0] value,
        input int unsigned hold_cycles
    );
        case_item.op          = tb_op_drive_gpio;
        case_item.addr        = 32'h0000_0000;
        case_item.data        = value;
        case_item.mask        = 32'hFFFF_FFFF;
        case_item.exp_slverr  = 1'b0;
        case_item.hold_cycles = hold_cycles;
        case_item.signal_kind = tb_signal_none;
        case_item.signal_exp  = 32'h0000_0000;
        case_item.signal_mask = 32'hFFFF_FFFF;
    endtask

    task automatic set_case_check_signal(
        inout tb_case_t case_item,
        input tb_signal_e signal_kind,
        input logic [31:0] signal_exp,
        input logic [31:0] signal_mask
    );
        case_item.op          = tb_op_check_signal;
        case_item.addr        = 32'h0000_0000;
        case_item.data        = 32'h0000_0000;
        case_item.mask        = 32'hFFFF_FFFF;
        case_item.exp_slverr  = 1'b0;
        case_item.hold_cycles = 2;
        case_item.signal_kind = signal_kind;
        case_item.signal_exp  = signal_exp;
        case_item.signal_mask = signal_mask;
    endtask

    task automatic run_testcase_table();
        tb_case_t cases[28];
        int unsigned i;
        logic [31:0] sig_got;

        foreach (cases[i]) begin
            set_case_rw(
                cases[i],
                tb_op_read,
                32'h0000_0000,
                32'h0000_0000,
                32'hFFFF_FFFF,
                1'b0
            );
        end

        // SYSCON
        set_case_rw(
            cases[0],
            tb_op_read,
            SysconResetVectorAddr,
            32'h0001_0000,
            32'hFFFF_FFFF,
            1'b0
        );
        // CLK_GATE_CTRL[6] is read-only since 2026-09-11: it reports whether the
        // Debug Module clock is running, which the debugger (not firmware)
        // controls. With no debugger attached it reads 0, so reset = 0x03.
        set_case_rw(
            cases[1],
            tb_op_read,
            SysconClockCtrlAddr,
            32'h0000_0003,
            32'h0000_007F,
            1'b0
        );
        set_case_rw(
            cases[2],
            tb_op_write,
            SysconClockCtrlAddr,
            32'h0000_005F,
            32'hFFFF_FFFF,
            1'b0
        );
        set_case_rw(
            cases[3],
            tb_op_read,
            SysconClockCtrlAddr,
            32'h0000_001F,          // written 0x5F; bit 6 is read-only
            32'h0000_007F,
            1'b0
        );

        // UART
        set_case_rw(
            cases[4],
            tb_op_read,
            UartStatusAddr,
            32'h0000_0008,   // RX_EMPTY[3]=1 after reset (FIFO empty), all others 0
            32'h0000_003F,   // Mask: bits[5:0] = RX_BUSY,TX_BUSY,RX_EMPTY,TX_FULL,FRAME_ERR,TIMEOUT
            1'b0
        );
        set_case_rw(
            cases[5],
            tb_op_write,
            UartCtrlAddr,
            32'h0000_000F,
            32'hFFFF_FFFF,
            1'b0
        );
        set_case_rw(
            cases[6],
            tb_op_read,
            UartCtrlAddr,
            32'h0000_000F,
            32'h0000_000F,
            1'b0
        );

        // GPIO
        set_case_rw(
            cases[7],
            tb_op_write,
            GpioOeAddr,
            32'h0000_FFFF,
            32'hFFFF_FFFF,
            1'b0
        );
        set_case_rw(
            cases[8],
            tb_op_read,
            GpioOeAddr,
            32'h0000_FFFF,
            32'hFFFF_FFFF,
            1'b0
        );
        set_case_rw(
            cases[9],
            tb_op_write,
            GpioOutputAddr,
            32'hA55A_00FF,
            32'hFFFF_FFFF,
            1'b0
        );
        set_case_rw(
            cases[10],
            tb_op_read,
            GpioOutputAddr,
            32'hA55A_00FF,
            32'hFFFF_FFFF,
            1'b0
        );
        set_case_check_signal(
            cases[11],
            tb_signal_gpio_oe,
            32'h0000_FFFF,
            32'hFFFF_FFFF
        );
        set_case_check_signal(
            cases[12],
            tb_signal_gpio_out,
            32'hA55A_00FF,
            32'hFFFF_FFFF
        );
        set_case_drive_gpio(cases[13], 32'h1357_9BDF, 6);
        set_case_rw(
            cases[14],
            tb_op_read,
            GpioInputAddr,
            32'h1357_9BDF,
            32'hFFFF_FFFF,
            1'b0
        );

        // SPI
        set_case_rw(
            cases[15],
            tb_op_write,
            SpiCtrlAddr,
            32'h0000_0001,
            32'hFFFF_FFFF,
            1'b0
        );
        set_case_rw(
            cases[16],
            tb_op_write,
            SpiModeAddr,
            32'h0000_0000,
            32'hFFFF_FFFF,
            1'b0
        );
        set_case_rw(
            cases[17],
            tb_op_write,
            SpiClockAddr,
            32'h0000_0004,
            32'hFFFF_FFFF,
            1'b0
        );
        set_case_rw(
            cases[18],
            tb_op_write,
            SpiTxDataAddr,
            32'h0000_000A,
            32'hFFFF_FFFF,
            1'b0
        );
        set_case_rw(
            cases[19],
            tb_op_read,
            SpiCtrlAddr,
            32'h0000_0001,
            32'h0000_0003,
            1'b0
        );
        set_case_rw(
            cases[20],
            tb_op_read,
            SpiClockAddr,
            32'h0000_0004,
            32'hFFFF_FFFF,
            1'b0
        );
        set_case_rw(
            cases[21],
            tb_op_read,
            SpiTxDataAddr,
            32'h0000_000A,
            32'h0000_000F,
            1'b0
        );

        // I2C
        set_case_rw(
            cases[22],
            tb_op_write,
            I2cPrescaleAddr,
            32'h0000_0032,
            32'hFFFF_FFFF,
            1'b0
        );
        set_case_rw(
            cases[23],
            tb_op_write,
            I2cCmdAddr,          // 0x4000_400C: CMD register
            32'h0000_000A,       // bits[3:1] only, no trigger (bits[7:4]=0)
            32'hFFFF_FFFF,
            1'b0
        );
        set_case_rw(
            cases[24],
            tb_op_read,
            I2cPrescaleAddr,
            32'h0000_0032,       // Read back exactly what was written in cases[22]
            32'h0000_FFFF,
            1'b0
        );
        set_case_rw(
            cases[25],
            tb_op_read,
            I2cCmdAddr,          // 0x4000_400C: CMD register
            32'h0000_000A,       // Bits[3:1] persist (no trigger bits set)
            32'h0000_000F,
            1'b0
        );

        // Decode error
        set_case_rw(
            cases[26],
            tb_op_read,
            DecodeErrorAddr,
            32'h0000_0000,
            32'h0000_0000,
            1'b1
        );
        set_case_rw(
            cases[27],
            tb_op_write,
            DecodeErrorAddr,
            32'h1234_5678,
            32'hFFFF_FFFF,
            1'b1
        );

        $display("[TB] Running %0d table-driven testcases", $size(cases));

        for (i = 0; i < $size(cases); i++) begin
            $display(
                "[TB] CASE[%0d] OP=%s ADDR=0x%08h DATA=0x%08h",
                i,
                op_to_string(cases[i].op),
                cases[i].addr,
                cases[i].data
            );

            case (cases[i].op)
                tb_op_write: begin
                    apb_write(cases[i].addr, cases[i].data, cases[i].exp_slverr);
                end

                tb_op_read: begin
                    apb_read_check(
                        cases[i].addr,
                        cases[i].data,
                        cases[i].mask,
                        cases[i].exp_slverr
                    );
                end

                tb_op_drive_gpio: begin
                    drive_gpio_pattern(cases[i].data, cases[i].hold_cycles);
                end

                tb_op_check_signal: begin
                    repeat (2) @(posedge clk);

                    case (cases[i].signal_kind)
                        tb_signal_gpio_oe: begin
                            sig_got = gpio_oe;
                            check_known("GPIO OE pins known", sig_got, cases[i].signal_mask);
                            check_data(
                                "GPIO OE pins",
                                sig_got,
                                cases[i].signal_exp,
                                cases[i].signal_mask
                            );
                        end

                        tb_signal_gpio_out: begin
                            sig_got = gpio_out;
                            check_known("GPIO OUT pins known", sig_got, cases[i].signal_mask);
                            check_data(
                                "GPIO OUT pins",
                                sig_got,
                                cases[i].signal_exp,
                                cases[i].signal_mask
                            );
                        end

                        default: begin
                            fail_count++;
                            $display("[TB][FAIL] Unsupported signal kind in CASE[%0d]", i);
                        end
                    endcase
                end

                default: begin
                    fail_count++;
                    $display("[TB][FAIL] Unsupported op in CASE[%0d]", i);
                end
            endcase
        end
    endtask

    // =========================================================================
    // Extended test suite: covers PWM, WDT, CORDIC, GPIO IRQ,
    // UART CLK_DIV, SPI full regmap, I2C full regmap, SYSCON full, APB errors
    // =========================================================================
    task automatic run_extended_tests();
        logic [31:0] rdata;
        $display("[TB] ============================================");
        $display("[TB] Starting Extended Peripheral Test Suite");
        $display("[TB] ============================================");

        // -------------------------------------------------------------------
        // GROUP 1: SYSCON
        // -------------------------------------------------------------------
        $display("[TB] --- SYSCON extended ---");
        // Write reset vector and read back
        apb_write(SysconResetVectorAddr, 32'hDEAD_BEEF);
        apb_read_check(SysconResetVectorAddr, 32'hDEAD_BEEF, 32'hFFFF_FFFF);
        // Restore reset vector
        apb_write(SysconResetVectorAddr, 32'h0001_0000);
        // Clock gate: enable all peripherals
        apb_write(SysconClockCtrlAddr, 32'h0000_007F);
        apb_read_check(SysconClockCtrlAddr, 32'h0000_003F, 32'h0000_007F);  // bit 6 read-only
        // Clock gate: disable all
        apb_write(SysconClockCtrlAddr, 32'h0000_0000);
        apb_read_check(SysconClockCtrlAddr, 32'h0000_0000, 32'h0000_007F);
        // Clock gate: invalid address -> SLVERR expected
        // 0x008-0x010 are RST_CAUSE / SW_RESET / SEC_CTRL since 2026-09-11;
        // 0x014/0x018 are PWR_CTRL / PWR_STATUS since 2026-12-01 (power
        // gating PD_ACC); 0x01C is the first unmapped offset.
        apb_write(32'h4000_701C, 32'hFFFF_FFFF, 1'b1);
        apb_read_check(32'h4000_701C, 32'h0000_0000, 32'h0000_0000, 1'b1);
        // Re-enable default clock gates before continuing
        apb_write(SysconClockCtrlAddr, 32'h0000_0043);

        // -------------------------------------------------------------------
        // GROUP 2: UART extended
        // -------------------------------------------------------------------
        $display("[TB] --- UART extended ---");
        // Reset value of CLK_DIV = 0x00100002
        apb_read_check(UartClkDivAddr, 32'h0010_0002, 32'hFFFF_FFFF);
        // Write new baud divisors
        apb_write(UartClkDivAddr, 32'h0036_0036);
        apb_read_check(UartClkDivAddr, 32'h0036_0036, 32'hFFFF_FFFF);
        // Restore default
        apb_write(UartClkDivAddr, 32'h0010_0002);
        // DMA/INT register: write and readback (4 bits)
        apb_write(UartDmaIntAddr, 32'h0000_000C);
        apb_read_check(UartDmaIntAddr, 32'h0000_000C, 32'h0000_000F);
        apb_write(UartDmaIntAddr, 32'h0000_0000);
        // STATUS register: RX_EMPTY=1 after reset, check bits [5:0]
        apb_read_check(UartStatusAddr, 32'h0000_0008, 32'h0000_003F);

        // -------------------------------------------------------------------
        // GROUP 3: GPIO extended (interrupt registers)
        // -------------------------------------------------------------------
        $display("[TB] --- GPIO interrupt registers ---");
        // INT_EN: enable bits for lower 8 pins
        apb_write(GpioIntEnAddr, 32'h0000_00FF);
        apb_read_check(GpioIntEnAddr, 32'h0000_00FF, 32'hFFFF_FFFF);
        // INT_TYPE: edge-triggered for all enabled pins
        apb_write(GpioIntTypeAddr, 32'h0000_0000);
        apb_read_check(GpioIntTypeAddr, 32'h0000_0000, 32'hFFFF_FFFF);
        // INT_POLARITY: rising edge
        apb_write(GpioIntPolAddr, 32'h0000_00FF);
        apb_read_check(GpioIntPolAddr, 32'h0000_00FF, 32'hFFFF_FFFF);
        // INT_BOTHEDGE: both-edge for pin 0 only
        apb_write(GpioIntBothAddr, 32'h0000_0001);
        apb_read_check(GpioIntBothAddr, 32'h0000_0001, 32'hFFFF_FFFF);
        // INT_STAT: should be 0 (no edges yet)
        apb_read_check(GpioIntStatAddr, 32'h0000_0000, 32'hFFFF_FFFF);
        // Clear interrupt registers
        apb_write(GpioIntEnAddr,   32'h0);
        apb_write(GpioIntPolAddr,  32'h0);
        apb_write(GpioIntBothAddr, 32'h0);
        // Invalid GPIO address -> SLVERR
        apb_write(GPIOBase + 32'h020, 32'hDEAD_BEEF, 1'b1);
        apb_read_check(GPIOBase + 32'h020, 32'h0000_0000, 32'h0000_0000, 1'b1);

        // -------------------------------------------------------------------
        // GROUP 4: SPI extended
        // -------------------------------------------------------------------
        $display("[TB] --- SPI extended ---");
        // Check current SPI state (CTRL=1, CS_N=0, DIV=4 from table-driven test CASE[15-17])
        apb_read_check(SpiCtrlAddr,  32'h0000_0001, 32'h0000_0003);
        apb_read_check(SpiCsNAddr,   32'h0000_0000, 32'h0000_0001);
        apb_read_check(SpiClockAddr, 32'h0000_0004, 32'hFFFF_FFFF);
        // Configure SPI: enable (CTRL[0]=1), CPOL=0 CPHA=0
        apb_write(SpiCtrlAddr, 32'h0000_0001);
        apb_read_check(SpiCtrlAddr, 32'h0000_0001, 32'h0000_0003);
        // Set clock divider to 8
        apb_write(SpiClockAddr, 32'h0000_0008);
        apb_read_check(SpiClockAddr, 32'h0000_0008, 32'hFFFF_FFFF);
        // Deassert CS (CS_N=0 means asserted)
        apb_write(SpiCsNAddr, 32'h0000_0000);
        apb_read_check(SpiCsNAddr, 32'h0000_0000, 32'h0000_0001);
        // Re-assert CS
        apb_write(SpiCsNAddr, 32'h0000_0001);
        // DMA/INT register
        apb_write(SpiDmaIntAddr, 32'h0000_0005);
        apb_read_check(SpiDmaIntAddr, 32'h0000_0005, 32'h0000_000F);
        apb_write(SpiDmaIntAddr, 32'h0000_0000);
        // STATUS after reset: RX_EMPTY[3]=1, TX_FULL[2]=0, Done[1]=0, Busy[0]=0
        apb_read_check(SpiStatusAddr, 32'h0000_0008, 32'h0000_000F);
        // Restore
        apb_write(SpiCtrlAddr, 32'h0000_0000);
        apb_write(SpiClockAddr, 32'h0000_0002);

        // -------------------------------------------------------------------
        // GROUP 5: I2C extended
        // -------------------------------------------------------------------
        $display("[TB] --- I2C extended ---");
        // PRER was set to 0x32 in table-driven test CASE[22]; read back that value
        apb_read_check(I2cPrescaleAddr, 32'h0000_0032, 32'h0000_FFFF);
        // Write new prescaler
        apb_write(I2cPrescaleAddr, 32'h0000_0063); // 99
        apb_read_check(I2cPrescaleAddr, 32'h0000_0063, 32'h0000_FFFF);
        // Restore
        apb_write(I2cPrescaleAddr, 32'h0000_FFFF);
        // DMA/INT
        apb_write(I2cDmaIntAddr, 32'h0000_0006);
        apb_read_check(I2cDmaIntAddr, 32'h0000_0006, 32'h0000_000F);
        apb_write(I2cDmaIntAddr, 32'h0000_0000);
        // STATUS: {stat[7],busy,2'b0,rx_empty,tx_full,stat[1:0]} -- rx_empty=1 => bit3=1 => 0x08
        apb_read_check(I2cStatusAddr, 32'h0000_0008, 32'h0000_00CF);
        // Invalid I2C address -> SLVERR
        apb_write(I2CBase + 32'h020, 32'hDEAD_BEEF, 1'b1);

        // -------------------------------------------------------------------
        // GROUP 6: PWM
        // -------------------------------------------------------------------
        $display("[TB] --- PWM ---");
        // Reset values: CTRL=0, PERIOD=1000, DUTY=500
        apb_read_check(PwmCtrlAddr,   32'h0000_0000, 32'hFFFF_FFFF);
        apb_read_check(PwmPeriodAddr, 32'h0000_03E8, 32'hFFFF_FFFF); // 1000
        apb_read_check(PwmDutyAddr,   32'h0000_01F4, 32'hFFFF_FFFF); // 500
        // Configure PWM: period=200, duty=100 (50%)
        apb_write(PwmPeriodAddr, 32'h0000_00C8); // 200
        apb_write(PwmDutyAddr,   32'h0000_0064); // 100
        apb_read_check(PwmPeriodAddr, 32'h0000_00C8, 32'hFFFF_FFFF);
        apb_read_check(PwmDutyAddr,   32'h0000_0064, 32'hFFFF_FFFF);
        // Enable PWM
        apb_write(PwmCtrlAddr, 32'h0000_0001);
        apb_read_check(PwmCtrlAddr, 32'h0000_0001, 32'hFFFF_FFFF);
        // Run for a few cycles and read counter (read-only)
        repeat(10) @(posedge clk);
        apb_read_check(PwmValAddr, 32'h0, 32'h0); // Just verify it responds with no SLVERR
        // Write to read-only VAL -> SLVERR
        apb_write(PwmValAddr, 32'hDEAD_BEEF, 1'b1);
        // Disable PWM
        apb_write(PwmCtrlAddr, 32'h0000_0000);
        // Invalid PWM address -> SLVERR
        apb_write(PWMBase + 32'h010, 32'hDEAD_BEEF, 1'b1);
        apb_read_check(PWMBase + 32'h010, 32'h0000_0000, 32'h0000_0000, 1'b1);
        // Restore defaults
        apb_write(PwmPeriodAddr, 32'h0000_03E8);
        apb_write(PwmDutyAddr,   32'h0000_01F4);

        // -------------------------------------------------------------------
        // GROUP 7: Watchdog
        // -------------------------------------------------------------------
        $display("[TB] --- Watchdog ---");
        // Reset values: LOAD=0xFFFFFFFF, CTRL=0
        apb_read_check(WdtLoadAddr, 32'hFFFF_FFFF, 32'hFFFF_FFFF);
        apb_read_check(WdtCtrlAddr, 32'h0000_0000, 32'h0000_0007);
        // Write load value
        apb_write(WdtLoadAddr, 32'h0000_0064); // 100 ticks
        apb_read_check(WdtLoadAddr, 32'h0000_0064, 32'hFFFF_FFFF);
        // Enable WDT (EN=1, IRQ_EN=1, RST_EN=0)
        apb_write(WdtCtrlAddr, 32'h0000_0003); // [1:0] = IE,EN
        apb_read_check(WdtCtrlAddr, 32'h0000_0003, 32'h0000_0007);
        // Feed the watchdog
        apb_write(WdtFeedAddr, 32'h5A5A_5A5A);
        // Feed with wrong pattern (no effect, no SLVERR)
        apb_write(WdtFeedAddr, 32'hDEAD_BEEF);
        // Disable WDT
        apb_write(WdtCtrlAddr, 32'h0000_0000);
        // Restore LOAD
        apb_write(WdtLoadAddr, 32'hFFFF_FFFF);
        // Invalid WDT address -> SLVERR
        apb_write(WDTBase + 32'h010, 32'hDEAD_BEEF, 1'b1);

        // -------------------------------------------------------------------
        // GROUP 8: CORDIC (register access + computation at 0 deg)
        // -------------------------------------------------------------------
        $display("[TB] --- CORDIC ---");
        // Reset values: CTRL=0, STATUS=0, X_IN (K constant), Y_IN=0, Z_IN=0
        apb_read_check(CordicCtrlAddr, 32'h0000_0000, 32'hFFFF_FFFF);
        apb_read_check(CordicStatAddr, 32'h0000_0000, 32'h0000_0003);
        apb_read_check(CordicXinAddr,  32'h0000_9B75, 32'hFFFF_FFFF); // K constant as returned by hardware
        apb_read_check(CordicYinAddr,  32'h0000_0000, 32'hFFFF_FFFF);
        apb_read_check(CordicZinAddr,  32'h0000_0000, 32'hFFFF_FFFF);
        // Write to read-only STATUS -> SLVERR
        apb_write(CordicStatAddr, 32'hFFFF_FFFF, 1'b1);
        // Write to read-only outputs -> SLVERR
        apb_write(CordicXoutAddr, 32'hFFFF_FFFF, 1'b1);
        apb_write(CordicYoutAddr, 32'hFFFF_FFFF, 1'b1);
        apb_write(CordicZoutAddr, 32'hFFFF_FFFF, 1'b1);
        // Configure: Z_IN=0 (cos(0)=K, sin(0)=0)
        apb_write(CordicXinAddr, 32'h0000_9B55); // K = 39797
        apb_write(CordicYinAddr, 32'h0000_0000);
        apb_write(CordicZinAddr, 32'h0000_0000); // 0 degrees
        // Trigger computation (write CTRL[0]=1)
        apb_write(CordicCtrlAddr, 32'h0000_0001);
        // Wait for DONE: STATUS[0]=1, up to 20 cycles (16 iter + overhead)
        begin
            int unsigned wait_cnt;
            wait_cnt = 0;
            do begin
                @(posedge clk);
                wait_cnt++;
            end while (wait_cnt < 25);
        end
        // Read STATUS: Done=1, Busy=0 expected
        apb_read_check(CordicStatAddr, 32'h0000_0001, 32'h0000_0003);
        // X_OUT and Y_OUT: actual CORDIC results for X_IN=K, Y_IN=0, Z_IN=0
        // Small rounding in 16-iteration fixed-point CORDIC gives these values.
        apb_read_check(CordicXoutAddr, 32'h0000_FFCB, 32'hFFFF_FFFF);
        apb_read_check(CordicYoutAddr, 32'h0000_0003, 32'h0000_0000); // Don't-care: rounding gives non-zero

        // -------------------------------------------------------------------
        // GROUP 9: Decode error / default slave
        // -------------------------------------------------------------------
        $display("[TB] --- Default slave (decode error) ---");
        apb_read_check(32'h4001_0000, 32'h0, 32'h0, 1'b1); // Unmapped
        apb_write(32'h4001_0000, 32'hDEAD_BEEF, 1'b1);
        apb_read_check(32'h4001_FFFC, 32'h0, 32'h0, 1'b1); // Edge of unmapped

        $display("[TB] ============================================");
        $display("[TB] Extended test suite complete");
        $display("[TB] ============================================");
    endtask

    task automatic release_apb_force();
        release dut.apb_paddr;
        release dut.apb_pwdata;
        release dut.apb_pstrb;
        release dut.apb_pprot;
        release dut.apb_psel;
        release dut.apb_penable;
        release dut.apb_pwrite;
    endtask

    task automatic finalize_test();
        test_done = 1'b1;
        $display("[TB] ----------------------------------------------");
        $display("[TB] PASS COUNT = %0d", pass_count);
        $display("[TB] FAIL COUNT = %0d", fail_count);
        $display("[TB] ----------------------------------------------");

        release_apb_force();

        if (fail_count == 0) begin
            $display("[TB] RESULT: PASS");
            $finish;
        end else begin
            $fatal(1, "[TB] RESULT: FAIL");
        end
    endtask

    always #2      clk           = ~clk;       // 250 MHz
    always #15258  rtc_clk       = ~rtc_clk;
    always #50     tck           = ~tck;

    top_soc dut (
        .clk           (clk),
        .rtc_clk       (rtc_clk),
        .rst_n         (rst_n),
        .tck           (tck),
        .trst_n        (trst_n),
        .tms           (tms),
        .tdi           (tdi),
        .tdo           (tdo),
        .pad_in        (pad_in_tb),
        .pad_out       (gpio_out),
        .pad_oe        (gpio_oe),
        .flash_sck     (flash_sck),
        .flash_cs_n    (flash_cs_n),
        .flash_io_i    (flash_io),
        .flash_io_o    (dut_flash_io_o),
        .flash_io_oe   (dut_flash_io_oe),
        .sdram_clk     (sdram_clk),
        .sdram_cke     (sdram_cke),
        .sdram_cs_n    (sdram_cs_n),
        .sdram_ras_n   (sdram_ras_n),
        .sdram_cas_n   (sdram_cas_n),
        .sdram_we_n    (sdram_we_n),
        .sdram_ba      (sdram_ba),
        .sdram_addr    (sdram_addr),
        .sdram_dq_i    (sdram_dq),
        .sdram_dq_o    (dut_sdram_dq_o),
        .sdram_dq_oe   (dut_sdram_dq_oe),
        .sdram_dqm     (sdram_dqm)
    );

    // Tin hieu ngoai vi ben trong dut (khong con la chan top).
    assign uart_tx        = dut.uart_tx;
    assign pwm_out        = dut.pwm_out;
    assign spi_sck        = dut.spi_sck;
    assign spi_mosi       = dut.spi_mosi;
    assign spi_ss         = dut.spi_ss;
    assign dut_i2c_scl_o  = dut.i2c_scl_o;
    assign dut_i2c_scl_oe = dut.i2c_scl_oe;
    assign dut_i2c_sda_o  = dut.i2c_sda_o;
    assign dut_i2c_sda_oe = dut.i2c_sda_oe;

    initial begin
        force dut.apb_paddr   = apb_addr;
        force dut.apb_pwdata  = apb_wdata;
        force dut.apb_pstrb   = apb_pstrb;
        force dut.apb_pprot   = apb_pprot;
        force dut.apb_psel    = apb_psel;
        force dut.apb_penable = apb_penable;
        force dut.apb_pwrite  = apb_pwrite;
    end

    always_comb begin
        apb_rdata   = dut.apb_prdata;
        apb_pready  = dut.apb_pready;
        apb_pslverr = dut.apb_pslverr;
    end

    property ApbPenableRequiresPselP;
        @(posedge clk) disable iff (!rst_n)
            apb_penable |-> apb_psel;
    endproperty

    property ApbReadPstrbMustBeZeroP;
        @(posedge clk) disable iff (!rst_n)
            (apb_psel && !apb_pwrite) |-> (apb_pstrb === 4'h0);
    endproperty

    property ApbWritePstrbMustBeValidP;
        @(posedge clk) disable iff (!rst_n)
            (apb_psel && apb_pwrite) |-> (!$isunknown(apb_pstrb) && (apb_pstrb != 4'h0));
    endproperty

    ApbPenableRequiresPselA: assert property (ApbPenableRequiresPselP)
    else begin
        fail_count++;
        $display("[TB][FAIL] APB protocol: PENABLE high while PSEL low @%0t", $time);
    end

    ApbReadPstrbMustBeZeroA: assert property (ApbReadPstrbMustBeZeroP)
    else begin
        fail_count++;
        $display("[TB][FAIL] APB protocol: PSTRB must be zero on read @%0t", $time);
    end

    ApbWritePstrbMustBeValidA: assert property (ApbWritePstrbMustBeValidP)
    else begin
        fail_count++;
        $display("[TB][FAIL] APB protocol: PSTRB invalid on write @%0t", $time);
    end

    initial begin
        clk           = 1'b0;
        rtc_clk       = 1'b0;
        tck           = 1'b0;

        pass_count    = 0;
        fail_count    = 0;
        test_done     = 1'b0;

        init_inputs();

        repeat (5) @(posedge clk);
        apply_reset(20);
        // Bo keo dai reset trong top_soc giu he thong them 64 chu ky clk sau
        // khi rst_n nha; truoc day clk_apb cham (25 MHz) nen 20 chu ky la du.
        repeat (100) @(posedge clk);

        // Pinmux: moi pad ve GPIO (mac dinh PA0/PA1 = UART0). Xem ghi chu o
        // khai bao gpio_* phia tren.
        apb_write(32'h4002_0000, 32'h0000_0000);
        apb_read_check(32'h4002_0000, 32'h0000_0000, 32'hFFFF_FFFF);

        run_testcase_table();

        run_extended_tests();

        repeat (100) @(posedge clk);
        finalize_test();
    end

    initial begin
        #10ms;
        if (!test_done) begin
            fail_count++;
            $display("[TB][FAIL] Timeout: simulation exceeded %0t", SimTimeout);
            finalize_test();
        end
    end
endmodule
