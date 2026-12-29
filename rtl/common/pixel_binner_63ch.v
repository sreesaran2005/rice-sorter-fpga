//------------------------------------------------------------------------------
// Module      : pixel_binner_63ch
// Description : 4096-Pixel Multi-Tap Line-Scan Defect Binner (4 pixels/clk @ 40 MHz)
//               - Processes 4096 pixels in 1024 clocks (25.6 us @ 40 MHz).
//               - Zero-divider incremental channel tracker:
//                 Channels 0..61 cover 65 pixels each (0..4029);
//                 Channel 62 covers 66 pixels (4030..4095). Total = 4096.
//------------------------------------------------------------------------------
`timescale 1ns / 1ps

module pixel_binner_63ch #(
    parameter integer PIXELS_PER_LINE = 4096,
    parameter integer TAPS_PER_CLK    = 4,
    parameter integer PIX_BITS        = 8,
    parameter integer NUM_CHANNELS    = 63
) (
    input  wire                              clk,
    input  wire                              rst_n,
    input  wire                              line_start,
    input  wire                              pix_valid,
    input  wire [TAPS_PER_CLK*PIX_BITS-1:0]  pix_data,
    input  wire [PIX_BITS-1:0]               defect_thresh,
    output reg                               defect_valid,
    output reg  [NUM_CHANNELS-1:0]           defect_63b,
    output reg  [15:0]                       defect_pix_cnt
);

    localparam integer TOTAL_BEATS = PIXELS_PER_LINE / TAPS_PER_CLK; // 1024

    reg [10:0] beat_cnt;
    reg [5:0]  ch_idx;       // Current ejector channel (0..62)
    reg [6:0]  pix_in_ch;    // Pixel offset within current channel (0..64)
    reg [NUM_CHANNELS-1:0] accum_63b;
    reg [15:0] accum_cnt;

    wire [5:0] base_ch  = line_start ? 6'd0 : ch_idx;
    wire [6:0] base_off = line_start ? 7'd0 : pix_in_ch;

    integer t;
    reg [PIX_BITS-1:0] cur_pix_val;
    reg [7:0]          sum_off;
    reg [5:0]          tap_ch;
    reg [NUM_CHANNELS-1:0] beat_or_mask;
    reg [2:0]          beat_bad_cnt;
    reg [7:0]          next_off_calc;
    reg [5:0]          next_ch_calc;

    always @(*) begin
        beat_or_mask = {NUM_CHANNELS{1'b0}};
        beat_bad_cnt = 3'd0;
        for (t = 0; t < TAPS_PER_CLK; t = t + 1) begin
            cur_pix_val = pix_data[t*PIX_BITS +: PIX_BITS];
            sum_off     = {1'b0, base_off} + t[7:0];
            if (base_ch == 6'd62) begin
                tap_ch = 6'd62;
            end else if (sum_off >= 8'd65) begin
                tap_ch = base_ch + 6'd1;
            end else begin
                tap_ch = base_ch;
            end

            if (cur_pix_val < defect_thresh) begin
                beat_or_mask[tap_ch] = 1'b1;
                beat_bad_cnt         = beat_bad_cnt + 3'd1;
            end
        end

        next_off_calc = {1'b0, base_off} + TAPS_PER_CLK[7:0];
        if (base_ch == 6'd62) begin
            next_ch_calc  = 6'd62;
            next_off_calc = 8'd0;
        end else if (next_off_calc >= 8'd65) begin
            next_ch_calc  = base_ch + 6'd1;
            next_off_calc = next_off_calc - 8'd65;
        end else begin
            next_ch_calc  = base_ch;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            beat_cnt       <= 11'd0;
            ch_idx         <= 6'd0;
            pix_in_ch      <= 7'd0;
            accum_63b      <= {NUM_CHANNELS{1'b0}};
            accum_cnt      <= 16'd0;
            defect_valid   <= 1'b0;
            defect_63b     <= {NUM_CHANNELS{1'b0}};
            defect_pix_cnt <= 16'd0;
        end else begin
            defect_valid <= 1'b0;
            if (line_start) begin
                if (pix_valid) begin
                    beat_cnt  <= 11'd1;
                    ch_idx    <= next_ch_calc;
                    pix_in_ch <= next_off_calc[6:0];
                    accum_63b <= beat_or_mask;
                    accum_cnt <= {13'd0, beat_bad_cnt};
                end else begin
                    beat_cnt  <= 11'd0;
                    ch_idx    <= 6'd0;
                    pix_in_ch <= 7'd0;
                    accum_63b <= {NUM_CHANNELS{1'b0}};
                    accum_cnt <= 16'd0;
                end
            end else if (pix_valid && (beat_cnt < TOTAL_BEATS)) begin
                accum_63b <= accum_63b | beat_or_mask;
                accum_cnt <= accum_cnt + {13'd0, beat_bad_cnt};
                ch_idx    <= next_ch_calc;
                pix_in_ch <= next_off_calc[6:0];

                if (beat_cnt == (TOTAL_BEATS - 1)) begin
                    defect_valid   <= 1'b1;
                    defect_63b     <= accum_63b | beat_or_mask;
                    defect_pix_cnt <= accum_cnt + {13'd0, beat_bad_cnt};
                    beat_cnt       <= beat_cnt + 11'd1;
                end else begin
                    beat_cnt <= beat_cnt + 11'd1;
                end
            end
        end
    end

endmodule
