//------------------------------------------------------------------------------
// Module      : manchester_enc
// Description : 10 Mbps IEEE 802.3 Manchester Encoder for 40 MHz system clock.
//               - HALF_BIT_CLKS = 2 (50 ns half-bit, 100 ns full bit = 10 Mbps)
//               - Logic '1' : LOW for first half-bit, HIGH for second half-bit
//               - Logic '0' : HIGH for first half-bit, LOW for second half-bit
//               - Idle output is HIGH (matches RS-485 fail-safe mark state)
//------------------------------------------------------------------------------
`timescale 1ns / 1ps

module manchester_enc #(
    parameter integer HALF_BIT_CLKS = 2  // 2 cycles @ 40 MHz = 50 ns/half-bit
) (
    input  wire clk,
    input  wire rst_n,
    input  wire bit_valid,     // High while upstream has a bit ready to send
    input  wire bit_in,        // Next NRZ bit to encode
    output reg  next_bit_req,  // 1-cycle pulse requesting next bit from upstream
    output reg  manch_out,     // Encoded Manchester serial output
    output reg  busy           // High while actively encoding a bit
);

    localparam integer BIT_CLKS = 2 * HALF_BIT_CLKS;

    reg [3:0] clk_cnt;
    reg       cur_bit;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            clk_cnt      <= 4'd0;
            cur_bit      <= 1'b1;
            next_bit_req <= 1'b0;
            manch_out    <= 1'b1;
            busy         <= 1'b0;
        end else begin
            next_bit_req <= 1'b0;

            if (!busy) begin
                if (bit_valid) begin
                    cur_bit   <= bit_in;
                    clk_cnt   <= 4'd1;
                    busy      <= 1'b1;
                    manch_out <= ~bit_in; // Cycle 0: first half-bit
                end else begin
                    manch_out <= 1'b1;    // Idle mark state
                end
            end else begin
                if (clk_cnt == 4'd0) begin
                    if (bit_valid) begin
                        cur_bit   <= bit_in;
                        clk_cnt   <= 4'd1;
                        manch_out <= ~bit_in; // Cycle 0 of next bit
                    end else begin
                        busy      <= 1'b0;
                        clk_cnt   <= 4'd0;
                        manch_out <= 1'b1;
                    end
                end else begin
                    // Cycle 1..(HALF_BIT_CLKS-1) -> ~cur_bit;
                    // Cycle HALF_BIT_CLKS..(BIT_CLKS-1) -> cur_bit
                    if (clk_cnt < HALF_BIT_CLKS) begin
                        manch_out <= ~cur_bit;
                    end else begin
                        manch_out <= cur_bit;
                    end

                    // Request next bit at (BIT_CLKS - 2) so upstream shifts on
                    // (BIT_CLKS - 1) and new bit_in is stable at clk_cnt == 0
                    if (clk_cnt == (BIT_CLKS - 2)) begin
                        next_bit_req <= 1'b1;
                    end

                    if (clk_cnt == (BIT_CLKS - 1)) begin
                        clk_cnt <= 4'd0;
                    end else begin
                        clk_cnt <= clk_cnt + 4'd1;
                    end
                end
            end
        end
    end

endmodule
