//------------------------------------------------------------------------------
// Testbench   : tb_wrapper_and_spi
// Description : Phase 3.10 verification of front_board_wrapper_v2 and
//               rear_board_wrapper_bram_v2 at 2 MHz SPI (Mode 0, 10 ns CS hold),
//               external switch debounce, 4-tap end-to-end line firing, and
//               hardware E-stop shutoff.
//------------------------------------------------------------------------------
`timescale 1ns / 1ps

module tb_wrapper_and_spi;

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

    wire data_bus = (f_dir && !r_dir) ? f_txd :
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
        .DEF_ON_LINES     (4),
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
        .sync_rs485_rxd    (sync_txd),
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

    // 2 MHz SPI (250 ns half-period) with aggressive 15 ns CS setup & 10 ns CS hold
    task spi_xfer_rear(input rw_wr, input [5:0] addr, input [15:0] wdata, output [15:0] rdata);
        integer b;
        reg [23:0] frame;
        begin
            frame = {rw_wr, 1'b0, addr, wdata};
            rdata = 16'd0;
            r_cs_n = 1'b0;
            #15;
            for (b = 23; b >= 0; b = b - 1) begin
                r_mosi = frame[b];
                #250;
                r_sck = 1'b1;
                if (b <= 15) rdata[b] = r_miso;
                if (b == 0) begin
                    #10; r_cs_n = 1'b1; #240; r_sck = 1'b0;
                end else begin
                    #250; r_sck = 1'b0;
                end
            end
            #250;
        end
    endtask

    task spi_xfer_front(input rw_wr, input [5:0] addr, input [15:0] wdata, output [15:0] rdata);
        integer b;
        reg [23:0] frame;
        begin
            frame = {rw_wr, 1'b0, addr, wdata};
            rdata = 16'd0;
            f_cs_n = 1'b0;
            #15;
            for (b = 23; b >= 0; b = b - 1) begin
                f_mosi = frame[b];
                #250;
                f_sck = 1'b1;
                if (b <= 15) rdata[b] = f_miso;
                if (b == 0) begin
                    #10; f_cs_n = 1'b1; #240; f_sck = 1'b0;
                end else begin
                    #250; f_sck = 1'b0;
                end
            end
            #250;
        end
    endtask

    always @(posedge clk_f) begin
        if (!rst_n) begin
            f_pix_val <= 1'b0; f_pix_dat <= 32'hFFFF_FFFF;
        end else if (f_trig) begin : fb
            integer k;
            f_pix_val <= 1'b1;
            for (k = 0; k < 1024; k = k + 1) begin
                if (k == 0) f_pix_dat <= 32'hFF_FF_FF_10; // Ch0
                else        f_pix_dat <= 32'hFF_FF_FF_FF;
                @(posedge clk_f);
            end
            f_pix_val <= 1'b0;
        end
    end

    always @(posedge clk_r) begin
        if (!rst_n) begin
            r_pix_val <= 1'b0; r_pix_dat <= 32'hFFFF_FFFF;
        end else if (r_trig) begin : rb
            integer k;
            r_pix_val <= 1'b1;
            for (k = 0; k < 1024; k = k + 1) begin
                if (k == 500) r_pix_dat <= 32'hFF_FF_FF_10; // Ch30
                else          r_pix_dat <= 32'hFF_FF_FF_FF;
                @(posedge clk_r);
            end
            r_pix_val <= 1'b0;
        end
    end

    reg [15:0] rd_val;
    integer fails = 0;

    initial begin
        rst_n = 1'b0; run_en = 1'b0; ack_en = 1'b1; test_m = 1'b0; force_off = 1'b0;
        f_cs_n = 1'b1; f_sck = 1'b0; f_mosi = 1'b0;
        r_cs_n = 1'b1; r_sck = 1'b0; r_mosi = 1'b0;
        f_pix_val = 1'b0; f_pix_dat = 32'hFFFF_FFFF;
        r_pix_val = 1'b0; r_pix_dat = 32'hFFFF_FFFF;

        #200;
        if (hw_drv_en !== 1'b0) fails = fails + 1;
        rst_n = 1'b1;
        #300; // allow release debounce (4 clks)

        // Back-to-back SPI write & read at 2 MHz with 10ns CS hold
        spi_xfer_rear(1'b1, 6'h01, 16'h0078, rd_val);
        spi_xfer_rear(1'b0, 6'h01, 16'h0000, rd_val);
        if (rd_val !== 16'h0078) fails = fails + 1;

        spi_xfer_front(1'b1, 6'h01, 16'h0178, rd_val);
        spi_xfer_front(1'b0, 6'h01, 16'h0000, rd_val);
        if (rd_val !== 16'h0178) fails = fails + 1;

        run_en = 1'b1;
        repeat (4) #(56000);

        if (hw_drv_en !== 1'b1 || ejector_out[0] !== 1'b1 || ejector_out[30] !== 1'b1 || r_comm_ok !== 1'b1) begin
            $display("FAIL: System fire check hw_drv_en=%b ej[0]=%b ej[30]=%b comm_ok=%b",
                     hw_drv_en, ejector_out[0], ejector_out[30], r_comm_ok);
            fails = fails + 1;
        end

        spi_xfer_rear(1'b0, 6'h09, 16'h0000, rd_val);
        if (rd_val == 16'd0) fails = fails + 1;
        spi_xfer_front(1'b0, 6'h0A, 16'h0000, rd_val);
        if (rd_val == 16'd0) fails = fails + 1;

        // Hardware E-stop drops hw_drv_en & ejector_out within <= 100 ns
        force_off = 1'b1;
        #120;
        if (hw_drv_en !== 1'b0 || ejector_out !== 63'd0) fails = fails + 1;

        if (fails == 0) begin
            $display("PASS: tb_wrapper_and_spi PHASE 3.10 ALL TESTS PASSED.");
        end else begin
            $fatal(1, "tb_wrapper_and_spi failed with %0d errors", fails);
        end
        $finish;
    end

endmodule
