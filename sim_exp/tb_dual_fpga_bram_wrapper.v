//------------------------------------------------------------------------------
// Testbench   : tb_dual_fpga_bram_wrapper
// Description : Phase 3.10 full dual-FPGA integration testbench pairing
//               front_board_wrapper_v2 and rear_board_wrapper_bram_v2 over
//               10 Mbps Manchester RS-485 (+80 ppm clock mismatch), verifying:
//                 - 2 MHz SPI back-to-back config & telemetry read
//                 - 2-line BRAM flight delay for Ch0 (Front) & Ch62 (Rear)
//                 - CRC error injection (rx_err=1)
//                 - Sync link break (sync_lost_err=1, hw_drv_en=0) & recovery
//                 - Hardware E-stop & STOP-drain
//------------------------------------------------------------------------------
`timescale 1ns / 1ps

module tb_dual_fpga_bram_wrapper;

    reg clk_f = 1'b0;
    reg clk_r = 1'b0;
    always #12.5   clk_f = ~clk_f;
    always #12.499 clk_r = ~clk_r;

    reg         rst_n;
    reg         run_en, ack_en, test_m;
    reg         f_pix_val, r_pix_val;
    reg  [31:0] f_pix_dat, r_pix_dat;
    wire        f_trig, r_trig;
    wire        sync_txd;
    wire        f_txd, f_dir, f_rxd;
    wire        r_txd, r_dir, r_rxd;
    wire        f_sync_run, f_link_ok, f_link_flt;
    reg         force_off;
    wire        hw_drv_en;
    wire [62:0] ejector_out;
    wire        r_sync_run, r_sync_lost, r_comm_ok;

    reg         f_cs_n, f_sck, f_mosi;
    wire        f_miso;
    reg         r_cs_n, r_sck, r_mosi;
    wire        r_miso;

    reg inj_corrupt_en = 1'b0;
    reg inj_break_sync = 1'b0;

    integer tx_clks = 0;
    always @(posedge clk_f) begin
        if (!f_dir) tx_clks <= 0;
        else        tx_clks <= tx_clks + 1;
    end
    wire inj_corrupt = inj_corrupt_en && (tx_clks >= 140 && tx_clks <= 147);

    wire sync_bus = inj_break_sync ? 1'b1 : sync_txd;
    wire data_bus = (f_dir && !r_dir) ? (f_txd ^ inj_corrupt) :
                    (r_dir && !f_dir) ? r_txd : 1'b1;
    assign f_rxd = (!f_dir) ? data_bus : 1'b1;
    assign r_rxd = (!r_dir) ? data_bus : 1'b1;

    front_board_wrapper_v2 #(
        .LINE_PERIOD_CLKS (2240),
        .HALF_BIT_CLKS    (2),
        .USE_PIXEL_BINNER (1),
        .SW_DEB_CLKS      (4)
    ) dut_front (
        .clk_40m        (clk_f),
        .rst_n          (rst_n),
        .run_enable_pin (run_en),
        .ack_enable_pin (ack_en),
        .test_mode_pin  (test_m),
        .pix_valid      (f_pix_val),
        .pix_data_4tap  (f_pix_dat),
        .cam_line_trig  (f_trig),
        .sync_rs485_txd (sync_txd),
        .data_rs485_txd (f_txd),
        .data_rs485_dir (f_dir),
        .data_rs485_rxd (f_rxd),
        .sync_running   (f_sync_run),
        .link_ok        (f_link_ok),
        .link_fault     (f_link_flt),
        .spi_cs_n       (f_cs_n),
        .spi_sck        (f_sck),
        .spi_mosi       (f_mosi),
        .spi_miso       (f_miso)
    );

    rear_board_wrapper_bram_v2 #(
        .LINE_PERIOD_CLKS (2240),
        .HALF_BIT_CLKS    (2),
        .USE_PIXEL_BINNER (1),
        .DEF_ON_LINES     (5),
        .DEF_OFF_LINES    (3),
        .SW_DEB_CLKS      (4)
    ) dut_rear (
        .clk_40m           (clk_r),
        .rst_n             (rst_n),
        .force_ejector_off (force_off),
        .hw_drv_en         (hw_drv_en),
        .pix_valid         (r_pix_val),
        .pix_data_4tap     (r_pix_dat),
        .cam_line_trig     (r_trig),
        .sync_rs485_rxd    (sync_bus),
        .data_rs485_txd    (r_txd),
        .data_rs485_dir    (r_dir),
        .data_rs485_rxd    (r_rxd),
        .ejector_out       (ejector_out),
        .sync_running      (r_sync_run),
        .sync_lost_err     (r_sync_lost),
        .comm_ok           (r_comm_ok),
        .spi_cs_n          (r_cs_n),
        .spi_sck           (r_sck),
        .spi_mosi          (r_mosi),
        .spi_miso          (r_miso)
    );

    task spi_wr_rear(input [5:0] addr, input [15:0] wdata);
        integer b;
        reg [23:0] frame;
        begin
            frame = {1'b1, 1'b0, addr, wdata};
            r_cs_n = 1'b0; #15;
            for (b = 23; b >= 0; b = b - 1) begin
                r_mosi = frame[b];
                #250; r_sck = 1'b1;
                if (b == 0) begin #10; r_cs_n = 1'b1; #240; r_sck = 1'b0; end
                else        begin #250; r_sck = 1'b0; end
            end
            #250;
        end
    endtask

    task spi_rd_rear(input [5:0] addr, output [15:0] rdata);
        integer b;
        reg [23:0] frame;
        begin
            frame = {1'b0, 1'b0, addr, 16'd0};
            rdata = 16'd0;
            r_cs_n = 1'b0; #15;
            for (b = 23; b >= 0; b = b - 1) begin
                r_mosi = frame[b];
                #250; r_sck = 1'b1;
                if (b <= 15) rdata[b] = r_miso;
                if (b == 0) begin #10; r_cs_n = 1'b1; #240; r_sck = 1'b0; end
                else        begin #250; r_sck = 1'b0; end
            end
            #250;
        end
    endtask

    integer line_cnt_f = 0;
    always @(posedge clk_f) begin
        if (!rst_n) begin
            f_pix_val <= 1'b0; f_pix_dat <= 32'hFFFF_FFFF; line_cnt_f <= 0;
        end else if (f_trig) begin : fb
            integer k;
            f_pix_val <= 1'b1;
            for (k = 0; k < 1024; k = k + 1) begin
                if (line_cnt_f == 0 && k == 0) f_pix_dat <= 32'hFF_FF_FF_10; // Ch0 Front
                else                           f_pix_dat <= 32'hFF_FF_FF_FF;
                @(posedge clk_f);
            end
            f_pix_val  <= 1'b0;
            line_cnt_f <= line_cnt_f + 1;
        end
    end

    integer line_cnt_r = 0;
    always @(posedge clk_r) begin
        if (!rst_n) begin
            r_pix_val <= 1'b0; r_pix_dat <= 32'hFFFF_FFFF; line_cnt_r <= 0;
        end else if (r_trig) begin : rb
            integer k;
            r_pix_val <= 1'b1;
            for (k = 0; k < 1024; k = k + 1) begin
                if (line_cnt_r == 0 && k == 1023) r_pix_dat <= 32'h10_FF_FF_FF; // Ch62 Rear
                else                              r_pix_dat <= 32'hFF_FF_FF_FF;
                @(posedge clk_r);
            end
            r_pix_val  <= 1'b0;
            line_cnt_r <= line_cnt_r + 1;
        end
    end

    reg [15:0] rd_ok, rd_err;
    integer fails = 0;

    initial begin
        rst_n = 1'b0; run_en = 1'b0; ack_en = 1'b1; test_m = 1'b0; force_off = 1'b0;
        f_cs_n = 1'b1; f_sck = 1'b0; f_mosi = 1'b0;
        r_cs_n = 1'b1; r_sck = 1'b0; r_mosi = 1'b0;
        f_pix_val = 1'b0; f_pix_dat = 32'hFFFF_FFFF;
        r_pix_val = 1'b0; r_pix_dat = 32'hFFFF_FFFF;

        #200;
        rst_n = 1'b1;
        #300; // release debounce

        spi_wr_rear(6'h02, 16'd2); // 2-line BRAM delay
        run_en = 1'b1;

        #(56000); #(56000);
        if (ejector_out[0] !== 1'b0 || ejector_out[62] !== 1'b0) fails = fails + 1;

        #(56000); #(56000);
        if (ejector_out[0] !== 1'b1 || ejector_out[62] !== 1'b1 || hw_drv_en !== 1'b1) begin
            $display("FAIL: Delayed Ch0+Ch62 did not fire together! ej=%h hw_drv=%b", ejector_out, hw_drv_en);
            fails = fails + 1;
        end

        // CRC error injection
        inj_corrupt_en = 1'b1; #(56000);
        inj_corrupt_en = 1'b0; #(56000);
        spi_rd_rear(6'h09, rd_ok);
        spi_rd_rear(6'h0A, rd_err);
        $display("INFO: Phase 3.10 Dual-FPGA BRAM rx_ok=%0d rx_err=%0d", rd_ok, rd_err);
        if (rd_ok == 16'd0 || rd_err == 16'd0) fails = fails + 1;

        // Sync-loss injection (> 64 us watchdog) -> must clear sync_lost_err=1 & hw_drv_en=0
        inj_break_sync = 1'b1;
        #(80000);
        if (r_sync_lost !== 1'b1 || hw_drv_en !== 1'b0 || ejector_out !== 63'd0) begin
            $display("FAIL: Sync-loss watchdog did not trip hw_drv_en=0! lost=%b drv=%b", r_sync_lost, hw_drv_en);
            fails = fails + 1;
        end
        // Recover cleanly: stop & restart master so sync_controller re-locks via ARM pulse
        run_en = 1'b0; inj_break_sync = 1'b0;
        #(10000);
        run_en = 1'b1;
        #(70000);
        if (r_sync_run !== 1'b1 || r_sync_lost !== 1'b0 || hw_drv_en !== 1'b1) begin
            $display("FAIL: Sync recovery failed! sync_run=%b sync_lost=%b hw_drv=%b", r_sync_run, r_sync_lost, hw_drv_en);
            fails = fails + 1;
        end

        // Hardware E-stop check
        force_off = 1'b1; #120;
        if (hw_drv_en !== 1'b0 || ejector_out !== 63'd0) fails = fails + 1;

        if (fails == 0) begin
            $display("PASS: tb_dual_fpga_bram_wrapper PHASE 3.10 ALL INTEGRATION TESTS PASSED.");
        end else begin
            $fatal(1, "tb_dual_fpga_bram_wrapper failed with %0d errors", fails);
        end
        $finish;
    end

endmodule
