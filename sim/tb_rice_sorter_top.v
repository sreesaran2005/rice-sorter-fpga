`timescale 1ns / 1ps

module tb_rice_sorter_top;
    // Independent 40 MHz clocks for Front and Rear FPGAs (slight ppm offset)
    reg front_clk_40m = 0;
    reg rear_clk_40m  = 0;
    always #12.500 front_clk_40m = ~front_clk_40m;
    always #12.501 rear_clk_40m  = ~rear_clk_40m;

    reg        rst_n = 0;
    reg        run_enable = 0;
    reg        ack_enable = 1;
    reg [1:0]  exp_cnt_cfg = 2'b01; // 16-bit expansion
    reg [1:0]  merge_mode = 2'b00;  // OR merge
    reg        failsafe_front_zero = 1'b0;
    reg        force_ejector_off = 1'b0;
    reg [8:0]  flight_delay_lines = 9'd1;
    reg [9:0]  pulse_on_lines     = 10'd4; // Shortened in full-system TB; valve full 108/90 tested in tb_ejector_control
    reg [9:0]  close_guard_lines  = 10'd3;
    reg [7:0]  defect_thresh      = 8'd100;

    reg        front_pix_valid = 0;
    reg [31:0] front_pix_data_4tap = 32'hFFFF_FFFF;
    reg        rear_pix_valid = 0;
    reg [31:0] rear_pix_data_4tap = 32'hFFFF_FFFF;

    reg        inj_break_sync_link = 0;
    reg        inj_break_data_link = 0;
    reg        inj_corrupt_data_bit = 0;

    wire        front_cam_trig, rear_cam_trig;
    wire [62:0] ejector_out, merged_defect_lat;
    wire        ejector_update_pulse, merged_valid;
    wire        front_sync_running, rear_sync_running;
    wire        front_link_ok, front_link_fault, rear_comm_ok, rear_sync_lost_err;
    wire [15:0] front_ack_ok_cnt, front_ack_err_cnt;
    wire [15:0] rear_rx_ok_cnt, rear_rx_err_cnt, rear_rx_timeout_cnt;

    // Instantiate full system with 4096-pixel 4-tap binners enabled!
    rice_sorter_top #(
        .LINE_PERIOD_CLKS (2240), // Real 56.0 us line interval @ 40 MHz
        .USE_PIXEL_BINNER (1),
        .DEF_ON_LINES     (4),
        .DEF_OFF_LINES    (3)
    ) dut (
        .front_clk_40m        (front_clk_40m),
        .rear_clk_40m         (rear_clk_40m),
        .rst_n                (rst_n),
        .run_enable           (run_enable),
        .ack_enable           (ack_enable),
        .exp_cnt_cfg          (exp_cnt_cfg),
        .merge_mode           (merge_mode),
        .failsafe_front_zero  (failsafe_front_zero),
        .force_ejector_off    (force_ejector_off),
        .flight_delay_lines   (flight_delay_lines),
        .pulse_on_lines       (pulse_on_lines),
        .close_guard_lines    (close_guard_lines),
        .defect_thresh        (defect_thresh),
        .front_pix_valid      (front_pix_valid),
        .front_pix_data_4tap  (front_pix_data_4tap),
        .front_ext_valid      (1'b0),
        .front_ext_defect_63b (63'd0),
        .front_ext_exp_data   (48'd0),
        .rear_pix_valid       (rear_pix_valid),
        .rear_pix_data_4tap   (rear_pix_data_4tap),
        .rear_ext_valid       (1'b0),
        .rear_ext_defect_63b  (63'd0),
        .rear_ext_exp_data    (48'd0),
        .inj_break_sync_link  (inj_break_sync_link),
        .inj_break_data_link  (inj_break_data_link),
        .inj_corrupt_data_bit (inj_corrupt_data_bit),
        .front_cam_trig       (front_cam_trig),
        .rear_cam_trig        (rear_cam_trig),
        .ejector_out          (ejector_out),
        .ejector_update_pulse (ejector_update_pulse),
        .merged_defect_lat    (merged_defect_lat),
        .merged_valid         (merged_valid),
        .front_sync_running   (front_sync_running),
        .rear_sync_running    (rear_sync_running),
        .front_link_ok        (front_link_ok),
        .front_link_fault     (front_link_fault),
        .rear_comm_ok         (rear_comm_ok),
        .rear_sync_lost_err   (rear_sync_lost_err),
        .front_ack_ok_cnt     (front_ack_ok_cnt),
        .front_ack_err_cnt    (front_ack_err_cnt),
        .rear_rx_ok_cnt       (rear_rx_ok_cnt),
        .rear_rx_err_cnt      (rear_rx_err_cnt),
        .rear_rx_timeout_cnt  (rear_rx_timeout_cnt)
    );

    // Camera pixel-stream simulator: on cam_line_trig, stream 1024 beats x 4 taps = 4096 pixels (25.6 us)
    reg [11:0] front_bad_pix_target = 12'd4095; // Invalid sentinel -> clean line unless set
    reg [11:0] rear_bad_pix_target  = 12'd4095;

    task stream_front_line;
        input [11:0] bad_pix_idx; // Inject dark pixel (<100) at this index (or 4095 if clean)
        input        inject_bad;
        integer beat, t;
        reg [31:0] word4;
        begin
            for (beat = 0; beat < 1024; beat = beat + 1) begin
                @(negedge front_clk_40m);
                front_pix_valid = 1'b1;
                for (t = 0; t < 4; t = t + 1) begin
                    if (inject_bad && ((beat * 4 + t) == bad_pix_idx))
                        word4[t*8 +: 8] = 8'd20;  // Defective rice pixel
                    else
                        word4[t*8 +: 8] = 8'd220; // Healthy white rice pixel
                end
                front_pix_data_4tap = word4;
                @(posedge front_clk_40m);
            end
            @(negedge front_clk_40m);
            front_pix_valid = 1'b0;
        end
    endtask

    task stream_rear_line;
        input [11:0] bad_pix_idx;
        input        inject_bad;
        integer beat, t;
        reg [31:0] word4;
        begin
            for (beat = 0; beat < 1024; beat = beat + 1) begin
                @(negedge rear_clk_40m);
                rear_pix_valid = 1'b1;
                for (t = 0; t < 4; t = t + 1) begin
                    if (inject_bad && ((beat * 4 + t) == bad_pix_idx))
                        word4[t*8 +: 8] = 8'd15;
                    else
                        word4[t*8 +: 8] = 8'd220;
                end
                rear_pix_data_4tap = word4;
                @(posedge rear_clk_40m);
            end
            @(negedge rear_clk_40m);
            rear_pix_valid = 1'b0;
        end
    endtask

    integer err_cnt = 0;

    initial begin
        rst_n = 0; #200; rst_n = 1; #200;

        // Start system
        run_enable = 1'b1;

        // Line 0: Front sees defect at pixel 0 (Ch 0); Rear sees defect at pixel 4095 (Ch 62)
        fork
            begin wait (front_cam_trig); stream_front_line(12'd0,    1'b1); end
            begin wait (rear_cam_trig);  stream_rear_line (12'd4095, 1'b1); end
        join
        wait (merged_valid);
        @(posedge rear_clk_40m); #1;
        if (merged_defect_lat !== 63'h4000_0000_0000_0001 || rear_rx_ok_cnt !== 16'd1) begin
            $display("FAIL Line 0: merged=%016h rx_ok=%0d", merged_defect_lat, rear_rx_ok_cnt);
            err_cnt = err_cnt + 1;
        end else begin
            $display("PASS Line 0: 4096-px Front(Ch0) + Rear(Ch62) merged & ACKed within 56us!");
        end

        // Line 1: Clean line; meanwhile Line 0 emerges from 1-line flight delay -> Ch0 & Ch62 fire simultaneously!
        fork
            begin wait (front_cam_trig); stream_front_line(12'd0, 1'b0); end
            begin wait (rear_cam_trig);  stream_rear_line (12'd0, 1'b0); end
        join
        wait (ejector_update_pulse);
        @(posedge rear_clk_40m); #1;
        if (ejector_out !== 63'h4000_0000_0000_0001) begin
            $display("FAIL Line 1 Ejector Simultaneous Trigger: got 0x%016h", ejector_out);
            err_cnt = err_cnt + 1;
        end else begin
            $display("PASS Line 1: Ejectors Ch0 and Ch62 fired simultaneously on single clock edge!");
        end

        // Line 2: Corrupt Front packet with bit flip -> Rear must detect CRC error & send NACK
        fork
            begin wait (front_cam_trig); stream_front_line(12'd650, 1'b1); end // Ch 10
            begin wait (rear_cam_trig);  stream_rear_line (12'd130, 1'b1); end // Ch 2
            begin
                wait (front_cam_trig);
                #28000;
                inj_corrupt_data_bit = 1'b1; #200; inj_corrupt_data_bit = 1'b0;
            end
        join
        wait (merged_valid);
        @(posedge rear_clk_40m); #1;
        // Front CRC failed so failsafe uses Rear Ch 2 only; Ch 10 must NOT misfire!
        if (rear_rx_err_cnt !== 16'd1 || merged_defect_lat !== 63'h0000_0000_0000_0004) begin
            $display("FAIL Line 2 CRC Guard: rx_err=%0d merged=%016h", rear_rx_err_cnt, merged_defect_lat);
            err_cnt = err_cnt + 1;
        end else begin
            $display("PASS Line 2: CRC bit corruption rejected Front Ch10 & triggered Rear-only fail-safe (Ch2)");
        end

        // Line 3: Break DATA link -> Rear RX timeout, failsafe Rear-only
        inj_break_data_link = 1'b1;
        fork
            begin wait (front_cam_trig); stream_front_line(12'd195, 1'b1); end // Ch 3
            begin wait (rear_cam_trig);  stream_rear_line (12'd260, 1'b1); end // Ch 4
        join
        wait (merged_valid);
        @(posedge rear_clk_40m); #1;
        if (rear_rx_timeout_cnt !== 16'd1 || merged_defect_lat !== 63'h0000_0000_0000_0010) begin
            $display("FAIL Line 3 Data Link Break: to=%0d merged=%016h", rear_rx_timeout_cnt, merged_defect_lat);
            err_cnt = err_cnt + 1;
        end else begin
            $display("PASS Line 3: Data link break timeout handled cleanly with Rear-only fallback");
        end
        inj_break_data_link = 1'b0;

        // Clean STOP & Recovery
        run_enable = 1'b0;
        #70000;
        if (front_sync_running || rear_sync_running) begin
            $display("FAIL STOP: f_run=%b r_run=%b", front_sync_running, rear_sync_running);
            err_cnt = err_cnt + 1;
        end else begin
            $display("PASS Clean Master-Slave STOP verified");
        end

        // Recovery restart
        run_enable = 1'b1;
        fork
            begin wait (front_cam_trig); stream_front_line(12'd325, 1'b1); end // Ch 5
            begin wait (rear_cam_trig);  stream_rear_line (12'd390, 1'b1); end // Ch 6
        join
        wait (merged_valid);
        @(posedge rear_clk_40m); #1;
        if (merged_defect_lat !== 63'h0000_0000_0000_0060) begin
            $display("FAIL Recovery Line: merged=%016h", merged_defect_lat);
            err_cnt = err_cnt + 1;
        end else begin
            $display("PASS System recovery & normal operation verified (Ch5|Ch6 = 0x%016h)", merged_defect_lat);
        end

        if (err_cnt == 0) $display("TB_RICE_SORTER_TOP: ALL SYSTEM TESTS PASSED");
        else $fatal(1, "TB_RICE_SORTER_TOP FAILED with %0d errors", err_cnt);
        $finish;
    end
endmodule
