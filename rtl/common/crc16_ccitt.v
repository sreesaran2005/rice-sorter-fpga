//------------------------------------------------------------------------------
// Module      : crc16_ccitt
// Description : Bit-serial CRC-16-CCITT generator and checker.
//               Polynomial: x^16 + x^12 + x^5 + 1 (0x1021), Init: 0xFFFF.
//               Processes 1 bit per clock when bit_en is asserted (MSB-first).
//               For verification, feeding data bits followed by the 16-bit
//               received CRC MSB-first yields crc_out == 16'h0000 (crc_ok = 1).
//------------------------------------------------------------------------------
`timescale 1ns / 1ps

module crc16_ccitt (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        init,      // Synchronous initialize to 0xFFFF
    input  wire        bit_en,    // Shift 1 input bit on this clock
    input  wire        bit_in,    // Serial input bit (MSB-first)
    output reg  [15:0] crc_out,   // Current CRC-16 register value
    output wire        crc_ok     // High when residual CRC == 0x0000
);

    wire feedback;
    assign feedback = crc_out[15] ^ bit_in;
    assign crc_ok   = (crc_out == 16'h0000);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            crc_out <= 16'hFFFF;
        end else if (init) begin
            crc_out <= 16'hFFFF;
        end else if (bit_en) begin
            crc_out <= {
                crc_out[14:12],
                (crc_out[11] ^ feedback),
                crc_out[10:5],
                (crc_out[4]  ^ feedback),
                crc_out[3:0],
                feedback
            };
        end
    end

endmodule
