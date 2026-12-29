//------------------------------------------------------------------------------
// Module      : manchester_dec
// Description : 4x Oversampled Digital Manchester Decoder (10 Mbps @ 40 MHz).
//               Synchronizes on Preamble + SFD = 8'hFE (7x '1' bits followed by
//               1x '0' bit, creating 100 ns HIGH + falling mid-bit edge).
//               Tracks mid-bit transitions inside window [3..5] clocks
//               (nominal 4 clocks = 100 ns) and re-synchronizes every bit.
//------------------------------------------------------------------------------
`timescale 1ns / 1ps

module manchester_dec #(
    parameter integer BIT_CLKS      = 4,  // 4 cycles @ 40 MHz = 100 ns
    parameter integer MIN_PRE_EDGES = 6   // Min alternating half-bit edges for lock
) (
    input  wire clk,
    input  wire rst_n,
    input  wire rx_en,         // Enable decoder (deassert during local TX)
    input  wire rx_in,         // Asynchronous RS-485 receiver input
    output reg  frame_start,   // 1-cycle pulse when 0xFE SFD lock completes
    output reg  bit_valid,     // 1-cycle pulse for each decoded payload bit
    output reg  bit_out,       // Decoded NRZ payload bit
    output reg  eof_pulse,     // 1-cycle pulse on clean end-of-frame idle
    output reg  manch_err      // 1-cycle pulse on coding/bus-stuck error
);

    localparam [1:0] ST_IDLE        = 2'd0,
                     ST_PREAMBLE    = 2'd1,
                     ST_DECODE_DATA = 2'd2;

    reg [1:0] state;

    // 2-stage synchronizer + edge detector
    (* ASYNC_REG = "TRUE" *) reg rx_s1, rx_s2;
    reg rx_prev;
    wire rx_edge = rx_s2 ^ rx_prev;
    wire rx_rise = (~rx_prev) & rx_s2;
    wire rx_fall = rx_prev & (~rx_s2);

    reg [4:0] clk_cnt;
    reg [4:0] pre_edge_cnt;
    reg [3:0] idle_high_cnt;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_s1         <= 1'b1;
            rx_s2         <= 1'b1;
            rx_prev       <= 1'b1;
            state         <= ST_IDLE;
            clk_cnt       <= 5'd0;
            pre_edge_cnt  <= 5'd0;
            idle_high_cnt <= 4'd0;
            frame_start   <= 1'b0;
            bit_valid     <= 1'b0;
            bit_out       <= 1'b0;
            eof_pulse     <= 1'b0;
            manch_err     <= 1'b0;
        end else begin
            // Synchronize input
            rx_s1   <= rx_in;
            rx_s2   <= rx_s1;
            rx_prev <= rx_s2;

            // Default 1-cycle output pulses
            frame_start <= 1'b0;
            bit_valid   <= 1'b0;
            eof_pulse   <= 1'b0;
            manch_err   <= 1'b0;

            if (!rx_en) begin
                state         <= ST_IDLE;
                clk_cnt       <= 5'd0;
                pre_edge_cnt  <= 5'd0;
                idle_high_cnt <= 4'd0;
            end else begin
                case (state)
                    ST_IDLE: begin
                        // Require bus steady HIGH for >= 4 clocks before arming
                        if (rx_s2 == 1'b1) begin
                            if (idle_high_cnt < 4'd8) begin
                                idle_high_cnt <= idle_high_cnt + 4'd1;
                            end
                        end else if (rx_fall && (idle_high_cnt >= 4'd4)) begin
                            // First falling edge of 0xFE Bit 7 ('1' -> first half is 0)
                            state         <= ST_PREAMBLE;
                            clk_cnt       <= 5'd1;
                            pre_edge_cnt  <= 5'd1;
                            idle_high_cnt <= 4'd0;
                        end else begin
                            idle_high_cnt <= 4'd0;
                        end
                    end

                    ST_PREAMBLE: begin
                        if (rx_edge) begin
                            // Fast half-bit edge (nominal 2 clocks: accept 1..3)
                            if (clk_cnt >= 5'd1 && clk_cnt <= 5'd3) begin
                                clk_cnt <= 5'd1;
                                if (pre_edge_cnt < 5'd31) begin
                                    pre_edge_cnt <= pre_edge_cnt + 5'd1;
                                end
                            end else if ((clk_cnt >= 5'd4 && clk_cnt <= 5'd5) &&
                                         rx_fall &&
                                         (pre_edge_cnt >= MIN_PRE_EDGES)) begin
                                // Double-wide HIGH (4 clks) followed by falling edge:
                                // Exact mid-bit transition of SFD Bit 0 ('0') of 0xFE!
                                state       <= ST_DECODE_DATA;
                                clk_cnt     <= 5'd1;
                                frame_start <= 1'b1;
                            end else begin
                                // Invalid preamble spacing -> abort back to IDLE
                                state         <= ST_IDLE;
                                clk_cnt       <= 5'd0;
                                pre_edge_cnt  <= 5'd0;
                                idle_high_cnt <= 4'd0;
                            end
                        end else begin
                            if (clk_cnt >= 5'd6) begin
                                state         <= ST_IDLE;
                                clk_cnt       <= 5'd0;
                                pre_edge_cnt  <= 5'd0;
                                idle_high_cnt <= 4'd0;
                            end else begin
                                clk_cnt <= clk_cnt + 5'd1;
                            end
                        end
                    end

                    ST_DECODE_DATA: begin
                        if (rx_edge) begin
                            if (clk_cnt <= (BIT_CLKS - 2)) begin
                                // Bit-boundary transition (clk_cnt == 1 or 2): ignore & continue
                                clk_cnt <= clk_cnt + 5'd1;
                            end else if (clk_cnt >= (BIT_CLKS - 1) && clk_cnt <= (BIT_CLKS + 1)) begin
                                // Mid-bit transition window [3..5], nominal 4:
                                // Decode bit and re-lock counter to 1
                                bit_out   <= rx_rise ? 1'b1 : 1'b0;
                                bit_valid <= 1'b1;
                                clk_cnt   <= 5'd1;
                            end else begin
                                // Late edge outside window
                                manch_err     <= 1'b1;
                                state         <= ST_IDLE;
                                clk_cnt       <= 5'd0;
                                idle_high_cnt <= 4'd0;
                            end
                        end else begin
                            if (clk_cnt >= (BIT_CLKS + 2)) begin
                                // 6 clocks without mid-bit transition
                                if (rx_s2 == 1'b1) begin
                                    eof_pulse <= 1'b1;
                                end else begin
                                    manch_err <= 1'b1;
                                end
                                state         <= ST_IDLE;
                                clk_cnt       <= 5'd0;
                                idle_high_cnt <= (rx_s2 == 1'b1) ? 4'd4 : 4'd0;
                            end else begin
                                clk_cnt <= clk_cnt + 5'd1;
                            end
                        end
                    end

                    default: begin
                        state <= ST_IDLE;
                    end
                endcase
            end
        end
    end

endmodule
