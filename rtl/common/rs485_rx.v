//------------------------------------------------------------------------------
// Module      : rs485_rx
// Description : Half-duplex RS-485 Frame Receiver using 10 Mbps Manchester
//               decoder and CRC-16-CCITT verification.
//               Supports both Forward Data Frames (80..128b + 16b CRC) and
//               Reverse ACK Frames (16b + 16b CRC), plus receive timeout guard.
//------------------------------------------------------------------------------
`timescale 1ns / 1ps

module rs485_rx #(
    parameter integer BIT_CLKS         = 4,
    parameter integer FRAME_TIMEOUT_CK = 800  // 20 us max frame duration @ 40 MHz
) (
    input  wire        clk,
    input  wire        rst_n,

    // Control
    input  wire        rx_en,          // Enable RX (deassert during own TX)
    input  wire        expect_ack,     // 0 = Expect Forward Data Frame, 1 = Expect ACK

    // RS-485 Transceiver interface
    input  wire        rs485_rxd,      // From transceiver RO pin
    output wire        rs485_re_n,     // To transceiver /RE pin (Active Low)

    // Decoded outputs (valid on rx_valid pulse)
    output reg         rx_valid,       // 1-cycle pulse: valid frame + CRC OK
    output reg         rx_crc_err,     // 1-cycle pulse: CRC-16 mismatch
    output reg         rx_frame_err,   // 1-cycle pulse: Manchester / length / timeout error
    output reg  [7:0]  rx_ctrl,        // Ctrl byte (or ACK status byte)
    output reg  [7:0]  rx_line_id,     // Received Line ID
    output reg  [62:0] rx_defect_63b,  // Received 63-bit defect vector
    output reg  [1:0]  rx_exp_cnt,     // Received expansion word count (0..3)
    output reg  [47:0] rx_exp_data     // Received expansion bits (MSB-aligned)
);

    localparam [1:0] ST_WAIT_SOF  = 2'd0,
                     ST_RECV_BITS = 2'd1,
                     ST_CHECK_CRC = 2'd2;

    reg [1:0]   state;
    reg [7:0]   bit_cnt;
    reg [7:0]   expected_bits;
    reg [143:0] rx_shift;       // Holds up to 128b body + 16b CRC
    reg [10:0]  timeout_cnt;
    reg         exp_ack_lat;

    wire        dec_frame_start;
    wire        dec_bit_valid;
    wire        dec_bit_out;
    wire        dec_eof;
    wire        dec_manch_err;

    reg         crc_init;
    wire        crc_bit_en;
    wire        crc_bit_in;
    wire [15:0] crc_val;
    wire        crc_ok;

    assign rs485_re_n = ~rx_en;
    assign crc_bit_en = (state == ST_RECV_BITS) && dec_bit_valid && !dec_manch_err && (timeout_cnt < FRAME_TIMEOUT_CK);
    assign crc_bit_in = dec_bit_out;

    manchester_dec #(
        .BIT_CLKS (BIT_CLKS)
    ) u_manch_dec (
        .clk         (clk),
        .rst_n       (rst_n),
        .rx_en       (rx_en),
        .rx_in       (rs485_rxd),
        .frame_start (dec_frame_start),
        .bit_valid   (dec_bit_valid),
        .bit_out     (dec_bit_out),
        .eof_pulse   (dec_eof),
        .manch_err   (dec_manch_err)
    );

    crc16_ccitt u_crc16 (
        .clk     (clk),
        .rst_n   (rst_n),
        .init    (crc_init),
        .bit_en  (crc_bit_en),
        .bit_in  (crc_bit_in),
        .crc_out (crc_val),
        .crc_ok  (crc_ok)
    );

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state         <= ST_WAIT_SOF;
            bit_cnt       <= 8'd0;
            expected_bits <= 8'd112;
            rx_shift      <= 144'd0;
            timeout_cnt   <= 11'd0;
            exp_ack_lat   <= 1'b0;
            crc_init      <= 1'b1;
            rx_valid      <= 1'b0;
            rx_crc_err    <= 1'b0;
            rx_frame_err  <= 1'b0;
            rx_ctrl       <= 8'd0;
            rx_line_id    <= 8'd0;
            rx_defect_63b <= 63'd0;
            rx_exp_cnt    <= 2'd0;
            rx_exp_data   <= 48'd0;
        end else begin
            rx_valid     <= 1'b0;
            rx_crc_err   <= 1'b0;
            rx_frame_err <= 1'b0;
            crc_init     <= 1'b0;

            if (!rx_en) begin
                state       <= ST_WAIT_SOF;
                bit_cnt     <= 8'd0;
                timeout_cnt <= 11'd0;
                crc_init    <= 1'b1;
            end else begin
                case (state)
                    ST_WAIT_SOF: begin
                        crc_init    <= 1'b1;
                        timeout_cnt <= 11'd0;
                        bit_cnt     <= 8'd0;
                        if (dec_frame_start) begin
                            exp_ack_lat   <= expect_ack;
                            expected_bits <= expect_ack ? 8'd32 : 8'd96; // Default 0 exp until Ctrl decoded
                            rx_shift      <= 144'd0;
                            state         <= ST_RECV_BITS;
                        end
                    end

                    ST_RECV_BITS: begin
                        timeout_cnt <= timeout_cnt + 11'd1;

                        if (dec_manch_err || (timeout_cnt >= FRAME_TIMEOUT_CK)) begin
                            rx_frame_err <= 1'b1;
                            state        <= ST_WAIT_SOF;
                        end else if (dec_bit_valid) begin
                            rx_shift   <= {rx_shift[142:0], dec_bit_out};
                            bit_cnt    <= bit_cnt + 8'd1;

                            // Once Ctrl byte (first 8 bits) is complete on a Forward frame,
                            // extract exp_cnt = bits [5:4] of Ctrl (currently rx_shift[4:3] before shift?
                            // After shifting bit index 7 (bit_cnt==7), Ctrl[5:4] are rx_shift[4:3] -> wait:
                            // Bit 0=Ctrl[7], Bit 1=Ctrl[6], Bit 2=Ctrl[5], Bit 3=Ctrl[4]..Bit 7=Ctrl[0].
                            // At bit_cnt == 7 (8th bit arriving now):
                            // rx_shift[4] holds Ctrl[5], rx_shift[3] holds Ctrl[4]!)
                            if (!exp_ack_lat && (bit_cnt == 8'd7)) begin
                                case (rx_shift[4:3])
                                    2'b00: expected_bits <= 8'd96;  // 80 + 16 CRC
                                    2'b01: expected_bits <= 8'd112; // 96 + 16 CRC
                                    2'b10: expected_bits <= 8'd128; // 112 + 16 CRC
                                    2'b11: expected_bits <= 8'd144; // 128 + 16 CRC
                                endcase
                            end

                            if ((bit_cnt + 8'd1) == expected_bits) begin
                                state <= ST_CHECK_CRC;
                            end
                        end else if (dec_eof) begin
                            // Premature EOF before expected_bits arrived
                            rx_frame_err <= 1'b1;
                            state        <= ST_WAIT_SOF;
                        end
                    end

                    ST_CHECK_CRC: begin
                        // 1 cycle after final dec_bit_valid: crc_ok is updated
                        if (crc_ok) begin
                            rx_valid <= 1'b1;
                            if (exp_ack_lat) begin
                                // 32 bits in rx_shift[31:0]: {AckStatus[7:0], EchoLineID[7:0], CRC16[15:0]}
                                rx_ctrl       <= rx_shift[31:24];
                                rx_line_id    <= rx_shift[23:16];
                                rx_defect_63b <= 63'd0;
                                rx_exp_cnt    <= 2'd0;
                                rx_exp_data   <= 48'd0;
                            end else begin
                                case (expected_bits)
                                    8'd96: begin
                                        // [95:88]=Ctrl, [87:80]=LineID, [79:16]=64b Defect, [15:0]=CRC
                                        rx_ctrl       <= rx_shift[95:88];
                                        rx_line_id    <= rx_shift[87:80];
                                        rx_defect_63b <= rx_shift[78:16];
                                        rx_exp_cnt    <= 2'b00;
                                        rx_exp_data   <= 48'd0;
                                    end
                                    8'd112: begin
                                        // [111:104]=Ctrl, [103:96]=LineID, [95:32]=64b Defect, [31:16]=16b Exp, [15:0]=CRC
                                        rx_ctrl       <= rx_shift[111:104];
                                        rx_line_id    <= rx_shift[103:96];
                                        rx_defect_63b <= rx_shift[94:32];
                                        rx_exp_cnt    <= 2'b01;
                                        rx_exp_data   <= {rx_shift[31:16], 32'd0};
                                    end
                                    8'd128: begin
                                        rx_ctrl       <= rx_shift[127:120];
                                        rx_line_id    <= rx_shift[119:112];
                                        rx_defect_63b <= rx_shift[110:48];
                                        rx_exp_cnt    <= 2'b10;
                                        rx_exp_data   <= {rx_shift[47:16], 16'd0};
                                    end
                                    default: begin // 144
                                        rx_ctrl       <= rx_shift[143:136];
                                        rx_line_id    <= rx_shift[135:128];
                                        rx_defect_63b <= rx_shift[126:64];
                                        rx_exp_cnt    <= 2'b11;
                                        rx_exp_data   <= rx_shift[63:16];
                                    end
                                endcase
                            end
                        end else begin
                            rx_crc_err <= 1'b1;
                        end
                        state <= ST_WAIT_SOF;
                    end

                    default: state <= ST_WAIT_SOF;
                endcase
            end
        end
    end

endmodule
