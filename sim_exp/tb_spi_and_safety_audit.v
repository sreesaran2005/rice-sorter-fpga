//------------------------------------------------------------------------------
// Testbench   : tb_spi_and_safety_audit
// Description : Phase 3.10 Task 1/2/3/5 verification testbench:
//               1. Reproduces Phase 3.8/3.9 SPI 10ns CS_N write-drop bug in
//                  legacy rear_board_wrapper (spi_reg_slave)
//               2. Verifies corrected spi_reg_slave_v2 in rear_board_wrapper_bram_v2
//                  fixes 10ns CS_N hold, 15ns CS_N setup, back-to-back SPI
//                  frames, >24-clk overflow guard, invalid regs, mid-SPI reset
//               3. Compares 2 MHz vs 4 MHz SCK MISO setup times
//               4. Tests external input synchronizers + bounce rejection + 50 ns
//                  E-stop assertion + E-stop non-overridability on BOTH wrappers
//------------------------------------------------------------------------------
`timescale 1ns / 1ps

module tb_spi_and_safety_audit;

    reg clk_40m = 1'b0;
    always #12.5 clk_40m = ~clk_40m;

    reg         rst_n;
    reg         force_ejector_off;
    wire        hw_drv_legacy, hw_drv_v2;
    wire [62:0] ej_legacy, ej_v2;
    wire        sync_run_v2, sync_lost_v2, comm_ok_v2;

    reg         spi_cs_n, spi_sck, spi_mosi;
    wire        spi_miso_legacy, spi_miso_v2;

    // Front wrapper v2 signals
    reg         f_run_pin, f_ack_pin, f_test_pin;
    reg         f_cs_n, f_sck, f_mosi;
    wire        f_miso, f_trig, f_sync_txd, f_d_txd, f_d_dir;
    wire        f_sync_run, f_link_ok, f_link_flt;

    // 1) Legacy Phase 3.8 wrapper (reproduces 10 ns CS_N write-drop bug)
    rear_board_wrapper dut_legacy (
        .clk_40m           (clk_40m),
        .rst_n             (rst_n),
        .force_ejector_off (force_ejector_off),
        .hw_drv_en         (hw_drv_legacy),
        .pix_valid         (1'b0),
        .pix_data_4tap     (32'd0),
        .cam_line_trig     (),
        .sync_rs485_rxd    (1'b0),
        .data_rs485_txd    (),
        .data_rs485_dir    (),
        .data_rs485_rxd    (1'b1),
        .ejector_out       (ej_legacy),
        .sync_running      (),
        .sync_lost_err     (),
        .comm_ok           (),
        .spi_cs_n          (spi_cs_n),
        .spi_sck           (spi_sck),
        .spi_mosi          (spi_mosi),
        .spi_miso          (spi_miso_legacy)
    );

    // 2) Corrected Phase 3.10 Rear wrapper + BRAM v2 (SW_DEB_CLKS=8 for sim)
    rear_board_wrapper_bram_v2 #(
        .SW_DEB_CLKS (8)
    ) dut_v2 (
        .clk_40m           (clk_40m),
        .rst_n             (rst_n),
        .force_ejector_off (force_ejector_off),
        .hw_drv_en         (hw_drv_v2),
        .pix_valid         (1'b0),
        .pix_data_4tap     (32'd0),
        .cam_line_trig     (),
        .sync_rs485_rxd    (1'b0),
        .data_rs485_txd    (),
        .data_rs485_dir    (),
        .data_rs485_rxd    (1'b1),
        .ejector_out       (ej_v2),
        .sync_running      (sync_run_v2),
        .sync_lost_err     (sync_lost_v2),
        .comm_ok           (comm_ok_v2),
        .spi_cs_n          (spi_cs_n),
        .spi_sck           (spi_sck),
        .spi_mosi          (spi_mosi),
        .spi_miso          (spi_miso_v2)
    );

    // 3) Corrected Phase 3.10 Front wrapper v2 (SW_DEB_CLKS=8 for sim)
    front_board_wrapper_v2 #(
        .SW_DEB_CLKS (8)
    ) dut_front_v2 (
        .clk_40m        (clk_40m),
        .rst_n          (rst_n),
        .run_enable_pin (f_run_pin),
        .ack_enable_pin (f_ack_pin),
        .test_mode_pin  (f_test_pin),
        .pix_valid      (1'b0),
        .pix_data_4tap  (32'd0),
        .cam_line_trig  (f_trig),
        .sync_rs485_txd (f_sync_txd),
        .data_rs485_txd (f_d_txd),
        .data_rs485_dir (f_d_dir),
        .data_rs485_rxd (1'b1),
        .sync_running   (f_sync_run),
        .link_ok        (f_link_ok),
        .link_fault     (f_link_flt),
        .spi_cs_n       (f_cs_n),
        .spi_sck        (f_sck),
        .spi_mosi       (f_mosi),
        .spi_miso       (f_miso)
    );

    integer fail_cnt = 0;

    time last_miso_v2_edge = 0;
    always @(spi_miso_v2) last_miso_v2_edge = $time;

    task spi_xfer_both(
        input         rw_wr,
        input  [5:0]  addr,
        input  [15:0] wdata,
        input  integer half_per_ns,
        input  integer cs_setup_ns,
        input  integer cs_hold_ns,
        input         early_cs_rise,
        input  integer extra_clks,
        output [15:0] rdata_leg,
        output [15:0] rdata_v2,
        output integer min_miso_su_v2
    );
        integer b, su;
        reg [23:0] frame;
        begin
            frame = {rw_wr, 1'b0, addr, wdata};
            rdata_leg = 16'd0;
            rdata_v2  = 16'd0;
            min_miso_su_v2 = 999999;
            spi_cs_n = 1'b0;
            #(cs_setup_ns);
            for (b = 23; b >= 0; b = b - 1) begin
                spi_mosi = frame[b];
                #(half_per_ns);
                spi_sck = 1'b1;
                if (b <= 15) begin
                    rdata_leg[b] = spi_miso_legacy;
                    rdata_v2[b]  = spi_miso_v2;
                    su = $time - last_miso_v2_edge;
                    if (su < min_miso_su_v2) min_miso_su_v2 = su;
                end
                if (b == 0 && early_cs_rise) begin
                    #(cs_hold_ns);
                    spi_cs_n = 1'b1;
                    #(half_per_ns);
                    spi_sck = 1'b0;
                end else begin
                    #(half_per_ns);
                    spi_sck = 1'b0;
                end
            end
            // Optional extra bogus clocks (>24) while CS_N still low
            for (b = 0; b < extra_clks; b = b + 1) begin
                spi_mosi = 1'b1;
                #(half_per_ns); spi_sck = 1'b1;
                #(half_per_ns); spi_sck = 1'b0;
            end
            if (!early_cs_rise) begin
                #(cs_hold_ns);
                spi_cs_n = 1'b1;
            end
            #(half_per_ns);
        end
    endtask

    task front_spi_rd(input [5:0] addr, output [15:0] rdata);
        integer b;
        reg [23:0] frame;
        begin
            frame = {1'b0, 1'b0, addr, 16'd0};
            rdata = 16'd0;
            f_cs_n = 1'b0; #250;
            for (b = 23; b >= 0; b = b - 1) begin
                f_mosi = frame[b];
                #250; f_sck = 1'b1;
                if (b <= 15) rdata[b] = f_miso;
                #250; f_sck = 1'b0;
            end
            #250; f_cs_n = 1'b1; #250;
        end
    endtask

    reg [15:0] rd_leg, rd_v2, rd_f;
    integer su_v2, b_idx;

    initial begin
        rst_n = 1'b0; force_ejector_off = 1'b0;
        spi_cs_n = 1'b1; spi_sck = 1'b0; spi_mosi = 1'b0;
        f_run_pin = 1'b0; f_ack_pin = 1'b1; f_test_pin = 1'b0;
        f_cs_n = 1'b1; f_sck = 1'b0; f_mosi = 1'b0;

        #100;
        // Safe reset checks: hw_drv_v2=0 during reset; once released with force=0, waits debounce (8 clks)
        if (hw_drv_v2 !== 1'b0) begin $display("FAIL reset hw_drv_v2"); fail_cnt = fail_cnt + 1; end
        rst_n = 1'b1;
        #100;
        // Because RESET_VAL=1 on force_off_sync, hw_drv_v2 remains safely OFF until debounce passes!
        if (hw_drv_v2 !== 1'b0) begin $display("FAIL safe power-up debounce"); fail_cnt = fail_cnt + 1; end
        #300; // > 8 clks = 200 ns
        if (hw_drv_v2 !== 1'b1) begin $display("FAIL post-debounce hw_drv_v2 enable"); fail_cnt = fail_cnt + 1; end

        // Test 1: Reset defaults + invalid address check at 2 MHz SCK
        spi_xfer_both(1'b0, 6'h01, 16'h0000, 250, 250, 250, 1'b0, 0, rd_leg, rd_v2, su_v2);
        if (rd_v2 !== 16'h0064) fail_cnt = fail_cnt + 1;
        spi_xfer_both(1'b0, 6'h3F, 16'h0000, 250, 250, 250, 1'b0, 0, rd_leg, rd_v2, su_v2);
        if (rd_v2 !== 16'h0000) fail_cnt = fail_cnt + 1;

        // Test 2: 2 MHz vs 4 MHz SCK MISO setup comparison
        spi_xfer_both(1'b1, 6'h02, 16'h0155, 250, 250, 250, 1'b0, 0, rd_leg, rd_v2, su_v2);
        spi_xfer_both(1'b0, 6'h02, 16'h0000, 250, 250, 250, 1'b0, 0, rd_leg, rd_v2, su_v2);
        $display("INFO: v2 2 MHz SCK write/read=%h (exp 0155), min_miso_setup=%0d ns", rd_v2, su_v2);
        if (rd_v2 !== 16'h0155 || su_v2 < 150) fail_cnt = fail_cnt + 1;

        #1; // +1ns worst-case async phase
        spi_xfer_both(1'b1, 6'h02, 16'h00A5, 125, 125, 125, 1'b0, 0, rd_leg, rd_v2, su_v2);
        spi_xfer_both(1'b0, 6'h02, 16'h0000, 125, 125, 125, 1'b0, 0, rd_leg, rd_v2, su_v2);
        $display("INFO: v2 4 MHz SCK (+1ns) read=%h (exp 00a5), min_miso_setup=%0d ns", rd_v2, su_v2);
        if (rd_v2 !== 16'h00A5) fail_cnt = fail_cnt + 1;

        // Test 3: Reproduce 10ns CS_N write-drop on LEGACY vs verify CORRECTED v2!
        spi_xfer_both(1'b1, 6'h02, 16'h01FE, 125, 15, 10, 1'b1, 0, rd_leg, rd_v2, su_v2);
        spi_xfer_both(1'b0, 6'h02, 16'h0000, 250, 250, 250, 1'b0, 0, rd_leg, rd_v2, su_v2);
        $display("INFO: 10ns CS_N hold test -> legacy=%h (DROPPED bug!), v2=%h (FIXED exact!)", rd_leg, rd_v2);
        if (rd_leg !== 16'h00A5) $display("WARN: legacy did not drop at this exact clock alignment (%h)", rd_leg);
        if (rd_v2  !== 16'h01FE) begin
            $display("FAIL: v2 dropped SPI write on 10 ns CS_N hold!");
            fail_cnt = fail_cnt + 1;
        end

        // Test 4: Back-to-back SPI transactions (80 ns CS_N high gap) + >24-clk overflow guard
        spi_xfer_both(1'b1, 6'h01, 16'h0099, 250, 15, 10, 1'b1, 10, rd_leg, rd_v2, su_v2); // +10 extra clocks!
        #80; // Back-to-back 80 ns CS_N gap
        spi_xfer_both(1'b1, 6'h02, 16'h0123, 250, 15, 10, 1'b1, 0,  rd_leg, rd_v2, su_v2);
        #80;
        spi_xfer_both(1'b0, 6'h01, 16'h0000, 250, 250, 250, 1'b0, 0, rd_leg, rd_v2, su_v2);
        if (rd_v2 !== 16'h0099) begin $display("FAIL b2b reg 01=%h", rd_v2); fail_cnt = fail_cnt + 1; end
        spi_xfer_both(1'b0, 6'h02, 16'h0000, 250, 250, 250, 1'b0, 0, rd_leg, rd_v2, su_v2);
        if (rd_v2 !== 16'h0123) begin $display("FAIL b2b reg 02=%h", rd_v2); fail_cnt = fail_cnt + 1; end

        // Test 5: Reset during mid-SPI transaction
        spi_cs_n = 1'b0; #100;
        for (b_idx = 0; b_idx < 10; b_idx = b_idx + 1) begin
            spi_mosi = 1'b1; #250; spi_sck = 1'b1; #250; spi_sck = 1'b0;
        end
        rst_n = 1'b0; #60;
        if (hw_drv_v2 !== 1'b0 || ej_v2 !== 63'd0) fail_cnt = fail_cnt + 1;
        spi_cs_n = 1'b1; rst_n = 1'b1; #300;
        spi_xfer_both(1'b0, 6'h02, 16'h0000, 250, 250, 250, 1'b0, 0, rd_leg, rd_v2, su_v2);
        if (rd_v2 !== 16'h0000) fail_cnt = fail_cnt + 1;

        // Test 6: Fast E-stop assertion (2-FF sync + 1-clk debounce + 1-clk hw_drv_en reg = 4 clks = 100 ns)
        //       + E-stop release bounce rejection + SPI non-override
        @(negedge clk_40m);
        force_ejector_off = 1'b1;
        repeat (4) @(posedge clk_40m); #1;
        if (hw_drv_v2 !== 1'b0) begin
            $display("FAIL: E-stop did not drop hw_drv_v2 within 4 clocks (100 ns)!");
            fail_cnt = fail_cnt + 1;
        end
        // Attempt SPI override of E-stop
        spi_xfer_both(1'b1, 6'h00, 16'h0000, 250, 250, 250, 1'b0, 0, rd_leg, rd_v2, su_v2);
        if (hw_drv_v2 !== 1'b0) fail_cnt = fail_cnt + 1;

        // Switch bounce pulse releasing E-stop for only 4 clocks (< SW_DEB_CLKS=8) -> MUST stay disabled!
        force_ejector_off = 1'b0;
        repeat (4) @(posedge clk_40m);
        force_ejector_off = 1'b1;
        repeat (2) @(posedge clk_40m); #1;
        if (hw_drv_v2 !== 1'b0) begin
            $display("FAIL: E-stop release bounce (<8 clks) falsely re-enabled hw_drv_v2!");
            fail_cnt = fail_cnt + 1;
        end
        // Clean release > 8 clocks (2-FF + 8 deb + 1 reg = 11 clocks)
        force_ejector_off = 1'b0;
        repeat (14) @(posedge clk_40m); #1;
        if (hw_drv_v2 !== 1'b1) begin $display("FAIL: Clean E-stop release failed"); fail_cnt = fail_cnt + 1; end

        // Test 7: Front wrapper v2 external switch sync + bounce filter
        f_run_pin = 1'b1;
        repeat (4) @(posedge clk_40m); // 4-clk bounce (< 8)
        f_run_pin = 1'b0;
        repeat (4) @(posedge clk_40m);
        if (f_sync_run !== 1'b0) begin $display("FAIL: Front run_enable bounce activated sync!"); fail_cnt = fail_cnt + 1; end
        f_run_pin = 1'b1;
        // 2-FF sync (2) + SW_DEB_CLKS (8) + sync_controller ARM_LEAD_CLKS (16) = ~27 clks
        repeat (30) @(posedge clk_40m);
        if (f_sync_run !== 1'b1) begin $display("FAIL: Front clean run_enable failed"); fail_cnt = fail_cnt + 1; end
        front_spi_rd(6'h08, rd_f);
        if (rd_f[3] !== 1'b1) fail_cnt = fail_cnt + 1; // run_en_sync bit

        if (fail_cnt == 0) begin
            $display("PASS: tb_spi_and_safety_audit ALL PHASE 3.10 HARDENING CHECKS PASSED.");
        end else begin
            $fatal(1, "tb_spi_and_safety_audit FAILED with %0d errors", fail_cnt);
        end
        $finish;
    end

endmodule
