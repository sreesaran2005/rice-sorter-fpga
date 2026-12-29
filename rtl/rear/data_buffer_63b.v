//------------------------------------------------------------------------------
// Module      : data_buffer_63b
// Description : Double-buffered 63-bit + Expansion Data Buffer and Merge Logic.
//               - Staging registers capture Front (remote) and Rear (local)
//                 63-bit defect vectors asynchronously during the 56 us window.
//               - On line_latch_pulse (near end of 56 us line), all 63 bits are
//                 merged and latched simultaneously into the output shadow
//                 register on a single 40 MHz clock edge.
//               - Missing Front data falls back safely to Rear-only (or zero)
//                 depending on failsafe_front_zero without stalling ejectors.
//------------------------------------------------------------------------------
`timescale 1ns / 1ps

module data_buffer_63b #(
    parameter integer NUM_CHANNELS = 63
) (
    input  wire                    clk,
    input  wire                    rst_n,

    // Configuration
    input  wire [1:0]              merge_mode,         // 00:OR, 01:AND, 10:FRONT, 11:REAR
    input  wire                    failsafe_front_zero,// 1: treat missing Front as 0; 0: use Rear on Front miss

    // Staging inputs during active 56 us line
    input  wire                    line_clear,         // Clear staging at line start
    input  wire                    front_we,           // Front 63-bit packet valid pulse
    input  wire [NUM_CHANNELS-1:0] front_defect_in,
    input  wire [47:0]             front_exp_in,
    input  wire                    rear_we,            // Rear 63-bit local processing valid pulse
    input  wire [NUM_CHANNELS-1:0] rear_defect_in,
    input  wire [47:0]             rear_exp_in,

    // Simultaneous latch trigger (common to all 63 channels)
    input  wire                    line_latch_pulse,

    // Latched outputs for Ejector Control
    output reg  [NUM_CHANNELS-1:0] merged_defect_out,
    output reg  [47:0]             merged_exp_out,
    output reg                     merged_valid,       // 1-cycle strobe on latch
    output reg                     front_present_lat,  // Front data arrived this line
    output reg                     rear_present_lat,   // Rear data arrived this line
    output reg  [15:0]             front_miss_cnt,
    output reg  [15:0]             rear_miss_cnt
);

    reg [NUM_CHANNELS-1:0] stage_front_defect;
    reg [47:0]             stage_front_exp;
    reg                    stage_front_valid;

    reg [NUM_CHANNELS-1:0] stage_rear_defect;
    reg [47:0]             stage_rear_exp;
    reg                    stage_rear_valid;

    reg [NUM_CHANNELS-1:0] next_merged;

    // Combinational merge calculation honoring missing-data policy
    always @(*) begin
        if (!stage_front_valid && !stage_rear_valid) begin
            next_merged = {NUM_CHANNELS{1'b0}};
        end else if (!stage_front_valid) begin
            // Front packet missing/timeout/CRC error
            if (failsafe_front_zero || (merge_mode == 2'b10) || (merge_mode == 2'b01)) begin
                next_merged = {NUM_CHANNELS{1'b0}};
            end else begin
                next_merged = stage_rear_defect;
            end
        end else if (!stage_rear_valid) begin
            if ((merge_mode == 2'b11) || (merge_mode == 2'b01)) begin
                next_merged = {NUM_CHANNELS{1'b0}};
            end else begin
                next_merged = stage_front_defect;
            end
        end else begin
            case (merge_mode)
                2'b00:   next_merged = stage_front_defect | stage_rear_defect; // OR (standard)
                2'b01:   next_merged = stage_front_defect & stage_rear_defect; // AND
                2'b10:   next_merged = stage_front_defect;                     // FRONT ONLY
                2'b11:   next_merged = stage_rear_defect;                      // REAR ONLY
                default: next_merged = stage_front_defect | stage_rear_defect;
            endcase
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            stage_front_defect <= {NUM_CHANNELS{1'b0}};
            stage_front_exp    <= 48'd0;
            stage_front_valid  <= 1'b0;
            stage_rear_defect  <= {NUM_CHANNELS{1'b0}};
            stage_rear_exp     <= 48'd0;
            stage_rear_valid   <= 1'b0;
            merged_defect_out  <= {NUM_CHANNELS{1'b0}};
            merged_exp_out     <= 48'd0;
            merged_valid       <= 1'b0;
            front_present_lat  <= 1'b0;
            rear_present_lat   <= 1'b0;
            front_miss_cnt     <= 16'd0;
            rear_miss_cnt      <= 16'd0;
        end else begin
            merged_valid <= 1'b0;

            if (line_latch_pulse) begin
                // Simultaneous 63-bit output update on single clock edge
                merged_defect_out <= next_merged;
                merged_exp_out    <= stage_front_valid ? stage_front_exp : stage_rear_exp;
                merged_valid      <= 1'b1;
                front_present_lat <= stage_front_valid;
                rear_present_lat  <= stage_rear_valid;

                if (!stage_front_valid && (front_miss_cnt != 16'hFFFF)) begin
                    front_miss_cnt <= front_miss_cnt + 16'd1;
                end
                if (!stage_rear_valid && (rear_miss_cnt != 16'hFFFF)) begin
                    rear_miss_cnt <= rear_miss_cnt + 16'd1;
                end

                // Auto-clear staging after latch ready for next line
                stage_front_valid <= 1'b0;
                stage_rear_valid  <= 1'b0;
            end else begin
                if (line_clear) begin
                    stage_front_defect <= {NUM_CHANNELS{1'b0}};
                    stage_front_exp    <= 48'd0;
                    stage_front_valid  <= 1'b0;
                    stage_rear_defect  <= {NUM_CHANNELS{1'b0}};
                    stage_rear_exp     <= 48'd0;
                    stage_rear_valid   <= 1'b0;
                end else begin
                    if (front_we) begin
                        stage_front_defect <= front_defect_in;
                        stage_front_exp    <= front_exp_in;
                        stage_front_valid  <= 1'b1;
                    end
                    if (rear_we) begin
                        stage_rear_defect <= rear_defect_in;
                        stage_rear_exp    <= rear_exp_in;
                        stage_rear_valid  <= 1'b1;
                    end
                end
            end
        end
    end

endmodule
