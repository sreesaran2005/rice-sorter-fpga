//------------------------------------------------------------------------------
// Module      : ejector_control
// Description : 63-Channel Pneumatic Ejector Control Module.
//               Addresses pneumatic valve dynamics:
//                 - Valve open time  ~ 6 ms (~107.1 lines @ 56 us)
//                 - Valve close time ~ 5 ms (~89.3 lines @ 56 us)
//                 - Total transition ~ 11 ms (~196.4 lines)
//               Safety & Determinism Features:
//               1) Programmable BRAM flight-delay ring buffer (0..511 lines).
//               2) Per-channel valve protection FSM (63 independent channels):
//                  - Coalesces multi-line grain hits into one clean actuation
//                    pulse of duration pulse_on_lines (>= 6 ms).
//                  - Enforces close_guard_lines (>= 5 ms) recovery time.
//               3) Autonomous STOP-drain tick: if SYNC/decision_valid stops
//                  (e.g. operator STOP), active valves finish their pulse on
//                  an internal 56 us clock divider instead of freezing HIGH.
//               4) Synchronous simultaneous 63-bit registered output update.
//------------------------------------------------------------------------------
`timescale 1ns / 1ps

module ejector_control #(
    parameter integer NUM_EJECTORS     = 63,
    parameter integer LINE_PERIOD_CLKS = 2240, // 56 us @ 40 MHz
    parameter integer DELAY_DEPTH      = 512,  // Power of 2; max ~28.6 ms flight delay
    parameter integer DELAY_ADDR_W     = 9,
    parameter integer DEF_ON_LINES     = 125,  // 125 * 56 us = 7.00 ms (> 6 ms open)
    parameter integer DEF_OFF_LINES    = 90    // 90  * 56 us = 5.04 ms (> 5 ms close)
) (
    input  wire                    clk,
    input  wire                    rst_n,

    // System run/enable (inhibits new fires on STOP while allowing safe drain)
    input  wire                    eject_enable,
    input  wire                    force_all_off,      // Emergency / fault shutoff

    // Runtime-tunable timing parameters (in 56 us line intervals)
    input  wire [DELAY_ADDR_W-1:0] flight_delay_lines, // 0 = bypass delay
    input  wire [9:0]              pulse_on_lines,     // 0 uses DEF_ON_LINES
    input  wire [9:0]              close_guard_lines,  // 0 uses DEF_OFF_LINES

    // Synchronized 63-bit decision input (1 pulse per 56 us line)
    input  wire                    decision_valid,
    input  wire [NUM_EJECTORS-1:0] decision_63b,

    // Simultaneous 63-channel ejector outputs
    output reg  [NUM_EJECTORS-1:0] ejector_out,
    output reg                     ejector_update_pulse,
    output reg  [15:0]             total_fire_count
);

    // Circular BRAM delay line for optical-to-nozzle time-of-flight alignment
    reg  [NUM_EJECTORS-1:0] delay_mem [0:DELAY_DEPTH-1];
    reg  [DELAY_ADDR_W-1:0] wr_ptr;
    wire [DELAY_ADDR_W-1:0] rd_ptr;

    reg  [NUM_EJECTORS-1:0] delayed_vec;
    reg                     delayed_valid;

    assign rd_ptr = wr_ptr - flight_delay_lines;

    integer k;
    initial begin
        for (k = 0; k < DELAY_DEPTH; k = k + 1) begin
            delay_mem[k] = {NUM_EJECTORS{1'b0}};
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr        <= {DELAY_ADDR_W{1'b0}};
            delayed_vec   <= {NUM_EJECTORS{1'b0}};
            delayed_valid <= 1'b0;
        end else begin
            delayed_valid <= 1'b0;
            if (decision_valid) begin
                delay_mem[wr_ptr] <= decision_63b;
                if (flight_delay_lines == {DELAY_ADDR_W{1'b0}}) begin
                    delayed_vec <= decision_63b;
                end else begin
                    delayed_vec <= delay_mem[rd_ptr];
                end
                wr_ptr        <= wr_ptr + {{(DELAY_ADDR_W-1){1'b0}}, 1'b1};
                delayed_valid <= 1'b1;
            end
        end
    end

    wire [9:0] eff_on_lines  = (pulse_on_lines    != 10'd0) ? pulse_on_lines    : DEF_ON_LINES[9:0];
    wire [9:0] eff_off_lines = (close_guard_lines != 10'd0) ? close_guard_lines : DEF_OFF_LINES[9:0];

    // Autonomous drain tick generator: fires if decision_valid stops (> LINE_PERIOD_CLKS + 16)
    // and then every LINE_PERIOD_CLKS so active valves never freeze HIGH on STOP.
    reg [12:0] drain_cnt;
    reg        drain_active;
    wire       drain_tick = !delayed_valid &&
                            ((!drain_active && (drain_cnt >= (LINE_PERIOD_CLKS + 16))) ||
                             ( drain_active && (drain_cnt >= (LINE_PERIOD_CLKS - 1))));

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            drain_cnt    <= 13'd0;
            drain_active <= 1'b0;
        end else if (force_all_off) begin
            drain_cnt    <= 13'd0;
            drain_active <= 1'b0;
        end else if (delayed_valid) begin
            drain_cnt    <= 13'd0;
            drain_active <= 1'b0;
        end else if (drain_tick) begin
            drain_cnt    <= 13'd0;
            drain_active <= 1'b1;
        end else if (|ejector_out || (drain_cnt < (LINE_PERIOD_CLKS + 32))) begin
            drain_cnt <= drain_cnt + 13'd1;
        end
    end

    // Per-channel valve state machines (63 parallel instances)
    localparam [1:0] V_IDLE        = 2'd0,
                     V_OPEN        = 2'd1,
                     V_CLOSE_GUARD = 2'd2;

    reg  [1:0]              ch_state [0:NUM_EJECTORS-1];
    reg  [9:0]              ch_timer [0:NUM_EJECTORS-1];
    wire [NUM_EJECTORS-1:0] fire_start_vec;

    genvar g;
    generate
        for (g = 0; g < NUM_EJECTORS; g = g + 1) begin : gen_fire_det
            assign fire_start_vec[g] = (ch_state[g] == V_IDLE) && delayed_vec[g];
        end
    endgenerate

    wire step_fsm = delayed_valid || drain_tick;

    integer i;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ejector_out          <= {NUM_EJECTORS{1'b0}};
            ejector_update_pulse <= 1'b0;
            total_fire_count     <= 16'd0;
            for (i = 0; i < NUM_EJECTORS; i = i + 1) begin
                ch_state[i] <= V_IDLE;
                ch_timer[i] <= 10'd0;
            end
        end else begin
            ejector_update_pulse <= 1'b0;

            if (force_all_off) begin
                ejector_out <= {NUM_EJECTORS{1'b0}};
                for (i = 0; i < NUM_EJECTORS; i = i + 1) begin
                    ch_state[i] <= V_IDLE;
                    ch_timer[i] <= 10'd0;
                end
            end else if (step_fsm) begin
                // Update all 63 channels simultaneously on this single clock tick
                ejector_update_pulse <= 1'b1;
                for (i = 0; i < NUM_EJECTORS; i = i + 1) begin
                    case (ch_state[i])
                        V_IDLE: begin
                            if (delayed_valid && eject_enable && delayed_vec[i]) begin
                                ch_state[i]    <= V_OPEN;
                                ch_timer[i]    <= eff_on_lines - 10'd1;
                                ejector_out[i] <= 1'b1;
                            end else begin
                                ejector_out[i] <= 1'b0;
                            end
                        end

                        V_OPEN: begin
                            if (ch_timer[i] == 10'd0) begin
                                ejector_out[i] <= 1'b0;
                                if (eff_off_lines == 10'd0) begin
                                    ch_state[i] <= V_IDLE;
                                end else begin
                                    ch_state[i] <= V_CLOSE_GUARD;
                                    ch_timer[i] <= eff_off_lines - 10'd1;
                                end
                            end else begin
                                ejector_out[i] <= 1'b1;
                                ch_timer[i]    <= ch_timer[i] - 10'd1;
                            end
                        end

                        V_CLOSE_GUARD: begin
                            ejector_out[i] <= 1'b0;
                            if (ch_timer[i] == 10'd0) begin
                                ch_state[i] <= V_IDLE;
                            end else begin
                                ch_timer[i] <= ch_timer[i] - 10'd1;
                            end
                        end

                        default: begin
                            ch_state[i]    <= V_IDLE;
                            ch_timer[i]    <= 10'd0;
                            ejector_out[i] <= 1'b0;
                        end
                    endcase
                end

                if (delayed_valid && eject_enable && (|fire_start_vec) && (total_fire_count != 16'hFFFF)) begin
                    total_fire_count <= total_fire_count + 16'd1;
                end
            end
        end
    end

endmodule
