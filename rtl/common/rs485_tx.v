//------------------------------------------------------------------------------
// Module      : rs485_tx
// Description : Half-duplex RS-485 Frame Transmitter using 10 Mbps Manchester
//               encoding and CRC-16-CCITT.
//               Supports:
//               - Forward Data Frame: 8b Preamble(0xFE) + 8b Ctrl + 8b LineID
//                                     + 64b Defect(63b+1b) + (0..48b) Exp + 16b CRC16
//               - Reverse ACK Frame : 8b Preamble(0xFE) + 8b AckStatus
//                                     + 8b EchoLineID + 16b CRC16
//------------------------------------------------------------------------------
`timescale 1ns / 1ps

module rs485_tx #(
    parameter integer HALF_BIT_CLKS = 2,
    parameter integer DE_LEAD_CLKS  = 4,   // 100 ns RS-485 driver enable lead-in
    parameter integer DE_HOLD_CLKS  = 4    // 100 ns RS-485 driver release trailer
) (
    input  wire        clk,
    input  wire        rst_n,

    // Transmit trigger and payload
    input  wire        tx_start,       // 1-cycle start pulse
    input  wire        tx_is_ack,      // 0 = Forward Data Frame, 1 = Reverse ACK Frame
    input  wire [7:0]  tx_ctrl,        // Ctrl byte (or ACK status byte when tx_is_ack=1)
    input  wire [7:0]  tx_line_id,     // Rolling 8-bit Line ID
    input  wire [62:0] tx_defect_63b,  // 63-bit defective-grain vector
    input  wire [1:0]  tx_exp_cnt,     // 00=0b, 01=16b, 10=32b, 11=48b
    input  wire [47:0] tx_exp_data,    // Up to 48 expansion bits (MSB-aligned)

    // Status
    output reg         tx_busy,
    output reg         tx_done,        // 1-cycle pulse when frame + DE release done

    // RS-485 Transceiver interface
    output wire        rs485_txd,      // To transceiver DI pin
    output reg         rs485_de        // To transceiver DE pin (Active High)
);

    localparam [2:0] ST_IDLE       = 3'd0,
                     ST_DE_LEAD    = 3'd1,
                     ST_PREAMBLE   = 3'd2,
                     ST_BODY       = 3'd3,
                     ST_CRC        = 3'd4,
                     ST_DE_HOLD    = 3'd5;

    reg [2:0]   state;
    reg [3:0]   guard_cnt;

    // Max body = 8 (ctrl) + 8 (line_id) + 64 (defect) + 48 (exp) = 128 bits
    reg [127:0] body_shift;
    reg [7:0]   pre_shift;
    reg [15:0]  crc_shift;
    reg [7:0]   bit_rem;
    reg         is_ack_lat;

    // Manchester encoder interface
    reg         enc_bit_valid;
    reg         enc_bit_in;
    wire        enc_next_req;
    wire        enc_busy;

    // CRC-16 interface
    reg         crc_init;
    reg         crc_bit_en;
    reg         crc_bit_in;
    wire [15:0] crc_val;

    crc16_ccitt u_crc16 (
        .clk     (clk),
        .rst_n   (rst_n),
        .init    (crc_init),
        .bit_en  (crc_bit_en),
        .bit_in  (crc_bit_in),
        .crc_out (crc_val),
        .crc_ok  ()
    );

    manchester_enc #(
        .HALF_BIT_CLKS (HALF_BIT_CLKS)
    ) u_manch_enc (
        .clk          (clk),
        .rst_n        (rst_n),
        .bit_valid    (enc_bit_valid),
        .bit_in       (enc_bit_in),
        .next_bit_req (enc_next_req),
        .manch_out    (rs485_txd),
        .busy         (enc_busy)
    );

    // Determine body bit length for forward vs ACK frames
    function [7:0] calc_body_bits;
        input       is_ack;
        input [1:0] exp_cnt;
        begin
            if (is_ack) begin
                calc_body_bits = 8'd16; // 8b AckStatus + 8b EchoLineID
            end else begin
                case (exp_cnt)
                    2'b00: calc_body_bits = 8'd80;  // 8+8+64+0
                    2'b01: calc_body_bits = 8'd96;  // 8+8+64+16
                    2'b10: calc_body_bits = 8'd112; // 8+8+64+32
                    2'b11: calc_body_bits = 8'd128; // 8+8+64+48
                endcase
            end
        end
    endfunction

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state         <= ST_IDLE;
            guard_cnt     <= 4'd0;
            body_shift    <= 128'd0;
            pre_shift     <= 8'hFE;
            crc_shift     <= 16'd0;
            bit_rem       <= 8'd0;
            is_ack_lat    <= 1'b0;
            enc_bit_valid <= 1'b0;
            enc_bit_in    <= 1'b1;
            crc_init      <= 1'b1;
            crc_bit_en    <= 1'b0;
            crc_bit_in    <= 1'b0;
            tx_busy       <= 1'b0;
            tx_done       <= 1'b0;
            rs485_de      <= 1'b0;
        end else begin
            tx_done    <= 1'b0;
            crc_init   <= 1'b0;
            crc_bit_en <= 1'b0;

            case (state)
                ST_IDLE: begin
                    rs485_de      <= 1'b0;
                    enc_bit_valid <= 1'b0;
                    tx_busy       <= 1'b0;
                    crc_init      <= 1'b1;

                    if (tx_start) begin
                        is_ack_lat <= tx_is_ack;
                        pre_shift  <= 8'hFE;
                        if (tx_is_ack) begin
                            body_shift <= {tx_ctrl, tx_line_id, 112'd0};
                        end else begin
                            // Note: tx_ctrl[5:4] encodes tx_exp_cnt on wire
                            body_shift <= {
                                tx_ctrl[7:6], tx_exp_cnt, tx_ctrl[3:0],
                                tx_line_id,
                                {1'b0, tx_defect_63b},
                                tx_exp_data
                            };
                        end
                        bit_rem   <= calc_body_bits(tx_is_ack, tx_exp_cnt);
                        guard_cnt <= 4'd0;
                        rs485_de  <= 1'b1;
                        tx_busy   <= 1'b1;
                        state     <= ST_DE_LEAD;
                    end
                end

                ST_DE_LEAD: begin
                    crc_init <= 1'b1;
                    if (guard_cnt >= (DE_LEAD_CLKS - 1)) begin
                        // Present Preamble Bit 7 (MSB of 0xFE = 1)
                        enc_bit_in    <= pre_shift[7];
                        enc_bit_valid <= 1'b1;
                        bit_rem       <= 8'd8; // 8 preamble bits
                        state         <= ST_PREAMBLE;
                    end else begin
                        guard_cnt <= guard_cnt + 4'd1;
                    end
                end

                ST_PREAMBLE: begin
                    if (enc_next_req) begin
                        if (bit_rem > 8'd1) begin
                            pre_shift  <= {pre_shift[6:0], 1'b0};
                            enc_bit_in <= pre_shift[6];
                            bit_rem    <= bit_rem - 8'd1;
                        end else begin
                            // Transition immediately to Body MSB
                            enc_bit_in <= body_shift[127];
                            crc_bit_in <= body_shift[127];
                            crc_bit_en <= 1'b1;
                            bit_rem    <= calc_body_bits(is_ack_lat, body_shift[125:124]);
                            state      <= ST_BODY;
                        end
                    end
                end

                ST_BODY: begin
                    if (enc_next_req) begin
                        if (bit_rem > 8'd1) begin
                            body_shift <= {body_shift[126:0], 1'b0};
                            enc_bit_in <= body_shift[126];
                            crc_bit_in <= body_shift[126];
                            crc_bit_en <= 1'b1;
                            bit_rem    <= bit_rem - 8'd1;
                        end else begin
                            // All body bits have been fed to CRC; crc_val is valid now!
                            crc_shift  <= crc_val;
                            enc_bit_in <= crc_val[15];
                            bit_rem    <= 8'd16;
                            state      <= ST_CRC;
                        end
                    end
                end

                ST_CRC: begin
                    if (enc_next_req) begin
                        if (bit_rem > 8'd1) begin
                            crc_shift  <= {crc_shift[14:0], 1'b0};
                            enc_bit_in <= crc_shift[14];
                            bit_rem    <= bit_rem - 8'd1;
                        end else begin
                            // Last CRC bit just started in encoder; drop bit_valid after
                            // encoder finishes current bit
                            enc_bit_valid <= 1'b0;
                            guard_cnt     <= 4'd0;
                            state         <= ST_DE_HOLD;
                        end
                    end
                end

                ST_DE_HOLD: begin
                    if (!enc_busy) begin
                        if (guard_cnt >= (DE_HOLD_CLKS - 1)) begin
                            rs485_de <= 1'b0;
                            tx_busy  <= 1'b0;
                            tx_done  <= 1'b1;
                            state    <= ST_IDLE;
                        end else begin
                            guard_cnt <= guard_cnt + 4'd1;
                        end
                    end
                end

                default: state <= ST_IDLE;
            endcase
        end
    end

endmodule
