`timescale 1ns / 1ps

module tb_ejector_control;
    reg         clk = 0;
    reg         rst_n = 0;
    always #12.5 clk = ~clk;

    reg         eject_enable = 1;
    reg         force_all_off = 0;
    reg [8:0]   flight_delay_lines = 9'd4;
    reg [9:0]   pulse_on_lines     = 10'd108; // ~6.05 ms (>= 6 ms valve open)
    reg [9:0]   close_guard_lines  = 10'd90;  // ~5.04 ms (>= 5 ms valve close)
    reg         decision_valid = 0;
    reg [62:0]  decision_63b = 0;

    wire [62:0] ejector_out;
    wire        ejector_update_pulse;
    wire [15:0] total_fire_count;

    ejector_control #(
        .NUM_EJECTORS     (63),
        .LINE_PERIOD_CLKS (40),   // Scaled line-tick for fast STOP-drain verification
        .DELAY_DEPTH      (512),
        .DELAY_ADDR_W     (9)
    ) dut (
        .clk                  (clk),
        .rst_n                (rst_n),
        .eject_enable         (eject_enable),
        .force_all_off        (force_all_off),
        .flight_delay_lines   (flight_delay_lines),
        .pulse_on_lines       (pulse_on_lines),
        .close_guard_lines    (close_guard_lines),
        .decision_valid       (decision_valid),
        .decision_63b         (decision_63b),
        .ejector_out          (ejector_out),
        .ejector_update_pulse (ejector_update_pulse),
        .total_fire_count     (total_fire_count)
    );

    integer err_cnt = 0;
    integer line_idx;
    integer ch0_on_ticks = 0;

    task step_line;
        input [62:0] vec;
        begin
            @(negedge clk);
            decision_63b   = vec;
            decision_valid = 1'b1;
            @(posedge clk);
            @(negedge clk);
            decision_valid = 1'b0;
            #25;
        end
    endtask

    initial begin
        rst_n = 0; #50; rst_n = 1; #50;

        // Inject simultaneous multi-channel defect across 10 consecutive lines
        // (simulating a single falling grain spanning ~10 scan lines on ch 0, 31, 62)
        for (line_idx = 0; line_idx < 4; line_idx = line_idx + 1) begin
            step_line(63'h4000_0000_8000_0001);
            if (ejector_out !== 63'd0) begin
                $display("FAIL: Fired before flight delay elapsed at line %0d", line_idx);
                err_cnt = err_cnt + 1;
            end
        end

        // Line 4: delayed defect emerges -> channels 0, 31, 62 MUST fire on exact same tick!
        step_line(63'h4000_0000_8000_0001);
        if (ejector_out !== 63'h4000_0000_8000_0001) begin
            $display("FAIL: Simultaneous fire mismatch: got 0x%016h", ejector_out);
            err_cnt = err_cnt + 1;
        end else begin
            $display("PASS: Channels 0, 31, 62 fired simultaneously after 4-line flight delay");
        end
        ch0_on_ticks = 1;

        // Keep feeding defects continuously for 205 more lines:
        // Valve must stay ON for exactly 108 lines (6.05 ms), then stay OFF for
        // 90 lines (5.04 ms close guard) before allowing a second trigger!
        for (line_idx = 1; line_idx <= 198; line_idx = line_idx + 1) begin
            step_line(63'h0000_0000_0000_0001);
            if (ejector_out[0]) ch0_on_ticks = ch0_on_ticks + 1;
            if (line_idx == 107 && !ejector_out[0]) begin
                $display("FAIL: Valve turned off early at line %0d", line_idx);
                err_cnt = err_cnt + 1;
            end
            if (line_idx == 108 && ejector_out[0]) begin
                $display("FAIL: Valve stayed ON past 108 lines at line %0d", line_idx);
                err_cnt = err_cnt + 1;
            end
            if (line_idx == 150 && ejector_out[0]) begin
                $display("FAIL: Valve re-triggered during 90-line close guard!");
                err_cnt = err_cnt + 1;
            end
        end

        if (ch0_on_ticks !== 108) begin
            $display("FAIL: Expected 108 ON lines (6.05ms), observed %0d", ch0_on_ticks);
            err_cnt = err_cnt + 1;
        end else begin
            $display("PASS: Coalesced 108-line (~6.05ms) valve ON + 90-line (~5.04ms) close guard verified");
        end

        // Emergency force_all_off check
        step_line(63'h0000_0000_0000_0002); // fire ch 1
        step_line(63'd0); step_line(63'd0); step_line(63'd0); step_line(63'd0);
        if (!ejector_out[1]) begin
            $display("FAIL: Ch1 did not fire after delay");
            err_cnt = err_cnt + 1;
        end
        @(negedge clk); force_all_off = 1;
        @(posedge clk); #1;
        if (ejector_out !== 63'd0) begin
            $display("FAIL: force_all_off did not clear all outputs");
            err_cnt = err_cnt + 1;
        end else begin
            $display("PASS: force_all_off cleared all 63 channels immediately");
        end

        // Autonomous STOP-drain safety check: fire Ch 2, then stop decision_valid completely
        @(negedge clk); force_all_off = 0;
        step_line(63'h0000_0000_0000_0004); // Ch 2 enters delay
        step_line(63'd0); step_line(63'd0); step_line(63'd0); step_line(63'd0);
        if (!ejector_out[2]) begin
            $display("FAIL: Ch2 did not fire before STOP");
            err_cnt = err_cnt + 1;
        end
        eject_enable = 1'b0; // Operator STOP (no more decision_valid pulses!)
        #150000; // > 108 * 40 * 25ns = 108 us autonomous drain
        if (ejector_out !== 63'd0) begin
            $display("FAIL: Valve remained stuck HIGH after STOP! out=%016h", ejector_out);
            err_cnt = err_cnt + 1;
        end else begin
            $display("PASS: Autonomous STOP-drain safely closed Ch2 without decision_valid");
        end

        if (err_cnt == 0) $display("TB_EJECTOR_CONTROL: ALL TESTS PASSED");
        else $fatal(1, "TB_EJECTOR_CONTROL FAILED with %0d errors", err_cnt);
        $finish;
    end
endmodule
