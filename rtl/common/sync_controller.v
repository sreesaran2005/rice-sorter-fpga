//------------------------------------------------------------------------------
// Module      : sync_controller
// Description : Dual-Mode Synchronization Controller for Pair 1 (SYNC_DIFF).
//               IS_MASTER = 1 (Front Camera):
//                 - Generates SYNC_DIFF wire signal from system run_enable:
//                   * STOP/IDLE : SYNC_DIFF = 0 continuously
//                   * RUN       : SYNC_DIFF = 1 idle, pulsed LOW for SYNC_PULSE_CLKS
//                                 (8 clks = 200 ns) every LINE_PERIOD_CLKS
//                                 (2240 clks = 56.0 us @ 40 MHz).
//                 - Outputs local line_tick_pulse, line_id[7:0], and running flag.
//               IS_MASTER = 0 (Rear Camera):
//                 - Synchronizes async sync_in_rx (2-FF + glitch filter).
//                 - Detects ARM/START (high >= 8 clks), LINE_SYNC pulse (low 4..16 clks),
//                   and STOP command (low >= 32 clks = 800 ns).
//                 - Includes Watchdog (missing LINE_SYNC > 64 us -> sync_lost_err).
//------------------------------------------------------------------------------
`timescale 1ns / 1ps

module sync_controller #(
    parameter integer IS_MASTER        = 1,
    parameter integer LINE_PERIOD_CLKS = 2240, // 56 us @ 40 MHz
    parameter integer SYNC_PULSE_CLKS  = 8,    // 200 ns LOW pulse
    parameter integer ARM_LEAD_CLKS    = 16,   // 400 ns HIGH before 1st line pulse
    parameter integer STOP_THRESH_CLKS = 32,   // >= 800 ns LOW = STOP
    parameter integer WATCHDOG_CLKS    = 2560  // 64 us missing sync timeout
) (
    input  wire       clk,
    input  wire       rst_n,

    // Master-side control (used when IS_MASTER=1)
    input  wire       master_run_en,

    // Physical SYNC RS-485 transceiver signals
    output reg        sync_tx_out,     // To SYNC RS-485 TX DI (Master drives)
    output wire       sync_tx_de,      // Master=1, Slave=0
    input  wire       sync_rx_in,      // From SYNC RS-485 RX RO (Slave reads)
    output wire       sync_rx_re_n,    // Master=1, Slave=0

    // Common synchronization outputs
    output reg        sync_running,    // High when system is actively running
    output reg        line_start_pulse,// 1-cycle pulse at start of every 56 us line
    output reg        line_end_pulse,  // 1-cycle pulse 1 clk before next line (latch point)
    output reg [11:0] line_clk_cnt,    // Current clock position within 56 us line (0..2239)
    output reg [7:0]  line_id,         // Rolling 8-bit line sequence counter
    output reg        sync_lost_err    // High if Slave loses sync pulses while running
);

    assign sync_tx_de   = (IS_MASTER != 0) ? 1'b1 : 1'b0;
    assign sync_rx_re_n = (IS_MASTER != 0) ? 1'b1 : 1'b0;

    generate
        if (IS_MASTER != 0) begin : gen_master
            localparam [1:0] M_STOP = 2'd0,
                             M_ARM  = 2'd1,
                             M_RUN  = 2'd2;

            reg [1:0] m_state;
            reg [5:0] arm_cnt;

            always @(posedge clk or negedge rst_n) begin
                if (!rst_n) begin
                    m_state          <= M_STOP;
                    arm_cnt          <= 6'd0;
                    sync_tx_out      <= 1'b0;
                    sync_running     <= 1'b0;
                    line_start_pulse <= 1'b0;
                    line_end_pulse   <= 1'b0;
                    line_clk_cnt     <= 12'd0;
                    line_id          <= 8'd0;
                    sync_lost_err    <= 1'b0;
                end else begin
                    line_start_pulse <= 1'b0;
                    line_end_pulse   <= 1'b0;
                    sync_lost_err    <= 1'b0;

                    case (m_state)
                        M_STOP: begin
                            sync_tx_out  <= 1'b0;
                            sync_running <= 1'b0;
                            line_clk_cnt <= 12'd0;
                            if (master_run_en) begin
                                // Drive HIGH to wake/arm Slave before first line pulse
                                sync_tx_out <= 1'b1;
                                arm_cnt     <= 6'd0;
                                line_id     <= 8'd0;
                                m_state     <= M_ARM;
                            end
                        end

                        M_ARM: begin
                            sync_tx_out <= 1'b1;
                            if (!master_run_en) begin
                                m_state <= M_STOP;
                            end else if (arm_cnt >= (ARM_LEAD_CLKS - 1)) begin
                                m_state          <= M_RUN;
                                sync_running     <= 1'b1;
                                line_clk_cnt     <= 12'd0;
                                line_start_pulse <= 1'b1;
                                sync_tx_out      <= 1'b0; // Begin first 200 ns LOW pulse
                            end else begin
                                arm_cnt <= arm_cnt + 6'd1;
                            end
                        end

                        M_RUN: begin
                            sync_running <= 1'b1;
                            // Drive LOW during first SYNC_PULSE_CLKS of each line
                            if (line_clk_cnt < (SYNC_PULSE_CLKS - 1)) begin
                                sync_tx_out <= 1'b0;
                            end else begin
                                sync_tx_out <= 1'b1;
                            end

                            if (line_clk_cnt == (LINE_PERIOD_CLKS - 16)) begin
                                line_end_pulse <= 1'b1;
                            end

                            if (line_clk_cnt == (LINE_PERIOD_CLKS - 1)) begin
                                if (!master_run_en) begin
                                    // Cleanly stop at exact line boundary
                                    m_state      <= M_STOP;
                                    sync_tx_out  <= 1'b0;
                                    sync_running <= 1'b0;
                                    line_clk_cnt <= 12'd0;
                                end else begin
                                    line_clk_cnt     <= 12'd0;
                                    line_id          <= line_id + 8'd1;
                                    line_start_pulse <= 1'b1;
                                    sync_tx_out      <= 1'b0; // Pulse LOW for next line
                                end
                            end else begin
                                line_clk_cnt <= line_clk_cnt + 12'd1;
                            end
                        end

                        default: m_state <= M_STOP;
                    endcase
                end
            end
        end else begin : gen_slave
            localparam [1:0] S_STOP  = 2'd0,
                             S_ARMED = 2'd1,
                             S_RUN   = 2'd2;

            reg [1:0]  s_state;
            (* ASYNC_REG = "TRUE" *) reg rx_s1, rx_s2;
    reg rx_prev;
            reg [5:0]  low_cnt;
            reg [5:0]  high_cnt;
            reg [11:0] wd_cnt;
            reg        pulse_armed;
            reg        seen_stop_low;

            always @(posedge clk or negedge rst_n) begin
                if (!rst_n) begin
                    s_state          <= S_STOP;
                    rx_s1            <= 1'b0;
                    rx_s2            <= 1'b0;
                    rx_prev          <= 1'b0;
                    low_cnt          <= 6'd0;
                    high_cnt         <= 6'd0;
                    wd_cnt           <= 12'd0;
                    pulse_armed      <= 1'b0;
                    seen_stop_low    <= 1'b0;
                    sync_tx_out      <= 1'b0;
                    sync_running     <= 1'b0;
                    line_start_pulse <= 1'b0;
                    line_end_pulse   <= 1'b0;
                    line_clk_cnt     <= 12'd0;
                    line_id          <= 8'd0;
                    sync_lost_err    <= 1'b0;
                end else begin
                    rx_s1            <= sync_rx_in;
                    rx_s2            <= rx_s1;
                    rx_prev          <= rx_s2;
                    sync_tx_out      <= 1'b0;
                    line_start_pulse <= 1'b0;
                    line_end_pulse   <= 1'b0;

                    // Track consecutive HIGH and LOW duration
                    if (rx_s2) begin
                        low_cnt  <= 6'd0;
                        if (high_cnt < 6'd63) high_cnt <= high_cnt + 6'd1;
                    end else begin
                        high_cnt <= 6'd0;
                        if (low_cnt < 6'd63) low_cnt <= low_cnt + 6'd1;
                    end

                    case (s_state)
                        S_STOP: begin
                            sync_running <= 1'b0;
                            line_clk_cnt <= 12'd0;
                            wd_cnt       <= 12'd0;
                            pulse_armed  <= 1'b0;
                            // Require SYNC to have been LOW before arming on HIGH
                            // so an open-circuit fail-safe HIGH does not auto-arm
                            if (!rx_s2 && (low_cnt >= 6'd4)) begin
                                seen_stop_low <= 1'b1;
                            end
                            if (seen_stop_low && (high_cnt >= 6'd8)) begin
                                s_state       <= S_ARMED;
                                seen_stop_low <= 1'b0;
                            end
                        end

                        S_ARMED: begin
                            sync_running <= 1'b0;
                            if (wd_cnt >= WATCHDOG_CLKS) begin
                                // Master stayed HIGH without issuing 1st line pulse
                                sync_lost_err <= 1'b1;
                                seen_stop_low <= 1'b0;
                                s_state       <= S_STOP;
                            end else begin
                                wd_cnt <= wd_cnt + 12'd1;
                            end

                            // Detect valid glitch-filtered falling line pulse (LOW >= 4 clks)
                            if (!rx_s2 && (low_cnt == 6'd3)) begin
                                s_state          <= S_RUN;
                                sync_running     <= 1'b1;
                                sync_lost_err    <= 1'b0;
                                line_clk_cnt     <= 12'd0;
                                line_id          <= 8'd0;
                                wd_cnt           <= 12'd0;
                                pulse_armed      <= 1'b0;
                                line_start_pulse <= 1'b1;
                            end
                        end

                        S_RUN: begin
                            sync_running <= 1'b1;

                            if (line_clk_cnt == (LINE_PERIOD_CLKS - 16)) begin
                                line_end_pulse <= 1'b1;
                            end
                            if (line_clk_cnt < (LINE_PERIOD_CLKS - 1)) begin
                                line_clk_cnt <= line_clk_cnt + 12'd1;
                            end

                            // Re-arm pulse detector once line has returned HIGH
                            if (rx_s2 && (high_cnt >= 6'd4)) begin
                                pulse_armed <= 1'b1;
                            end

                            // STOP detection: SYNC held LOW >= STOP_THRESH_CLKS (800 ns)
                            if (!rx_s2 && (low_cnt >= (STOP_THRESH_CLKS - 1))) begin
                                s_state       <= S_STOP;
                                sync_running  <= 1'b0;
                                line_clk_cnt  <= 12'd0;
                                seen_stop_low <= 1'b1;
                            end else if (pulse_armed && !rx_s2 && (low_cnt == 6'd3)) begin
                                // Next 56 us line pulse detected (glitch-filtered 4 clks LOW)
                                line_start_pulse <= 1'b1;
                                line_clk_cnt     <= 12'd0;
                                line_id          <= line_id + 8'd1;
                                wd_cnt           <= 12'd0;
                                pulse_armed      <= 1'b0;
                            end else begin
                                if (wd_cnt >= WATCHDOG_CLKS) begin
                                    sync_lost_err <= 1'b1;
                                    s_state       <= S_STOP;
                                    sync_running  <= 1'b0;
                                    seen_stop_low <= 1'b0;
                                end else begin
                                    wd_cnt <= wd_cnt + 12'd1;
                                end
                            end
                        end

                        default: s_state <= S_STOP;
                    endcase
                end
            end
        end
    endgenerate

endmodule
