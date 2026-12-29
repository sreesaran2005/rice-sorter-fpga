`timescale 1ns / 1ps

module tb_sync_controller;
    reg clk = 0;
    reg rst_n = 0;
    always #12.5 clk = ~clk;

    reg  master_run_en = 0;
    reg  break_sync = 0;

    wire m_tx_out, m_tx_de;
    wire m_running, m_start_p, m_end_p;
    wire [7:0] m_lid;

    wire s_running, s_start_p, s_end_p, s_lost_err;
    wire [7:0] s_lid;
    wire wire_sync = break_sync ? 1'b1 : (m_tx_de ? m_tx_out : 1'b0);

    // Use full 2240 clks (56 us)
    sync_controller #(.IS_MASTER(1), .LINE_PERIOD_CLKS(2240)) u_master (
        .clk              (clk),
        .rst_n            (rst_n),
        .master_run_en    (master_run_en),
        .sync_tx_out      (m_tx_out),
        .sync_tx_de       (m_tx_de),
        .sync_rx_in       (1'b0),
        .sync_rx_re_n     (),
        .sync_running     (m_running),
        .line_start_pulse (m_start_p),
        .line_end_pulse   (m_end_p),
        .line_clk_cnt     (),
        .line_id          (m_lid),
        .sync_lost_err    ()
    );

    sync_controller #(.IS_MASTER(0), .LINE_PERIOD_CLKS(2240)) u_slave (
        .clk              (clk),
        .rst_n            (rst_n),
        .master_run_en    (1'b0),
        .sync_tx_out      (),
        .sync_tx_de       (),
        .sync_rx_in       (wire_sync),
        .sync_rx_re_n     (),
        .sync_running     (s_running),
        .line_start_pulse (s_start_p),
        .line_end_pulse   (s_end_p),
        .line_clk_cnt     (),
        .line_id          (s_lid),
        .sync_lost_err    (s_lost_err)
    );

    integer err_cnt = 0;
    integer s_pulse_cnt = 0;
    always @(posedge clk) begin
        if (s_start_p) s_pulse_cnt = s_pulse_cnt + 1;
    end

    initial begin
        rst_n = 0;
        #100;
        rst_n = 1;
        #500;
        if (m_running || s_running) begin
            $display("FAIL: Should be stopped after reset");
            err_cnt = err_cnt + 1;
        end

        // Start system and run 3 full 56 us lines
        master_run_en = 1;
        #180000; // 180 us > 3 lines
        if (!s_running || s_pulse_cnt < 3 || s_lid !== m_lid) begin
            $display("FAIL Run: s_run=%b pulses=%0d m_lid=%0d s_lid=%0d",
                     s_running, s_pulse_cnt, m_lid, s_lid);
            err_cnt = err_cnt + 1;
        end else begin
            $display("PASS Run: 56us sync active, pulses=%0d, m_lid=%0d, s_lid=%0d",
                     s_pulse_cnt, m_lid, s_lid);
        end

        // Clean STOP
        master_run_en = 0;
        #65000;
        if (m_running || s_running) begin
            $display("FAIL Stop: m_run=%b s_run=%b", m_running, s_running);
            err_cnt = err_cnt + 1;
        end else begin
            $display("PASS Clean STOP synchronized on Master and Slave");
        end

        // Re-start then inject cable break -> Slave watchdog must trip
        master_run_en = 1;
        #70000;
        break_sync = 1;
        #75000; // > 64 us watchdog
        if (!s_lost_err || s_running) begin
            $display("FAIL Watchdog: s_lost_err=%b s_running=%b", s_lost_err, s_running);
            err_cnt = err_cnt + 1;
        end else begin
            $display("PASS Watchdog tripped on 64us missing sync pulse");
        end

        if (err_cnt == 0) $display("TB_SYNC_CONTROLLER: ALL TESTS PASSED");
        else $fatal(1, "TB_SYNC_CONTROLLER FAILED with %0d errors", err_cnt);
        $finish;
    end
endmodule
