//------------------------------------------------------------------------------
// Module      : ejector_control_bram_v2
// Description : Phase 3.10 Hardened BRAM Ejector Controller.
//               Improvements over Phase 3.9 ejector_control_bram_exp.v:
//               1) Synchronous BRAM write enable gated by (rst_n && decision_valid)
//                  so no write can ever occur during reset.
//               2) 10-bit post-reset ring occupancy counter (valid_fill_cnt)
//                  invalidates all un-written delay rows after reset/startup:
//                  if valid_fill_cnt < flight_delay_lines, delayed_vec is
//                  masked to 63'd0 (zero stale post-reset valve firing!)
//                  without needing to clear all 512 BRAM rows on reset.
//               3) Retains 1 x RAMB36E1 inference, exact 1-clock latency, STOP
//                  drain, emergency force_all_off, and 63-ch FSM timing.
//------------------------------------------------------------------------------
`timescale 1ns / 1ps

module ejector_control_bram_v2 #(
    parameter integer NUM_EJECTORS     = 63,
    parameter integer LINE_PERIOD_CLKS = 2240,
    parameter integer DELAY_DEPTH      = 512,
    parameter integer DELAY_ADDR_W     = 9,
    parameter integer DEF_ON_LINES     = 125,
    parameter integer DEF_OFF_LINES    = 90
) (
    input  wire                    clk,
    input  wire                    rst_n,

    input  wire                    eject_enable,
    input  wire                    force_all_off,

    input  wire [DELAY_ADDR_W-1:0] flight_delay_lines,
    input  wire [9:0]              pulse_on_lines,
    input  wire [9:0]              close_guard_lines,

    input  wire                    decision_valid,
    input  wire [NUM_EJECTORS-1:0] decision_63b,

    output reg  [NUM_EJECTORS-1:0] ejector_out,
    output reg                     ejector_update_pulse,
    output reg  [15:0]             total_fire_count
);

    (* ram_style = "block" *) reg [NUM_EJECTORS-1:0] delay_mem [0:DELAY_DEPTH-1];
    reg  [DELAY_ADDR_W-1:0] wr_ptr;
    wire [DELAY_ADDR_W-1:0] rd_ptr = wr_ptr - flight_delay_lines;

    reg  [NUM_EJECTORS-1:0] ram_dout;
    reg                     bypass_sel;
    reg  [NUM_EJECTORS-1:0] bypass_data;
    reg                     delayed_valid;

    // Post-reset occupancy counter [0..512] preventing stale ring-buffer reads
    reg  [DELAY_ADDR_W:0]   valid_fill_cnt;
    reg                     slot_is_valid;

    integer k;
    initial begin
        for (k = 0; k < DELAY_DEPTH; k = k + 1) begin
            delay_mem[k] = {NUM_EJECTORS{1'b0}};
        end
    end

    // Dedicated synchronous RAM block with reset-gated write enable (preserves RAMB36E1)
    always @(posedge clk) begin
        if (rst_n && decision_valid) begin
            delay_mem[wr_ptr] <= decision_63b;
            ram_dout          <= delay_mem[rd_ptr];
        end
    end

    // Pointer, occupancy tracker, bypass capture, and 1-clk pipeline
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr         <= {DELAY_ADDR_W{1'b0}};
            valid_fill_cnt <= {(DELAY_ADDR_W+1){1'b0}};
            slot_is_valid  <= 1'b0;
            bypass_sel     <= 1'b0;
            bypass_data    <= {NUM_EJECTORS{1'b0}};
            delayed_valid  <= 1'b0;
        end else begin
            delayed_valid <= 1'b0;
            if (decision_valid) begin
                wr_ptr      <= wr_ptr + {{(DELAY_ADDR_W-1){1'b0}}, 1'b1};
                bypass_sel  <= (flight_delay_lines == {DELAY_ADDR_W{1'b0}});
                bypass_data <= decision_63b;

                // Row (wr_ptr - delay) was written post-reset iff valid_fill_cnt >= delay
                slot_is_valid <= (flight_delay_lines == {DELAY_ADDR_W{1'b0}}) ||
                                 (valid_fill_cnt >= {1'b0, flight_delay_lines});

                if (valid_fill_cnt < DELAY_DEPTH[DELAY_ADDR_W:0]) begin
                    valid_fill_cnt <= valid_fill_cnt + {{DELAY_ADDR_W{1'b0}}, 1'b1};
                end

                delayed_valid <= 1'b1;
            end
        end
    end

    wire [NUM_EJECTORS-1:0] delayed_vec =
        !slot_is_valid ? {NUM_EJECTORS{1'b0}} :
        bypass_sel     ? bypass_data          :
                         ram_dout;

    wire [9:0] eff_on_lines  = (pulse_on_lines    != 10'd0) ? pulse_on_lines    : DEF_ON_LINES[9:0];
    wire [9:0] eff_off_lines = (close_guard_lines != 10'd0) ? close_guard_lines : DEF_OFF_LINES[9:0];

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
