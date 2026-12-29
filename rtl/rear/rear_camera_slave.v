//------------------------------------------------------------------------------
// Module      : rear_camera_slave
// Description : Slave Control FSM for the Rear Line-Scan Camera FPGA.
//               Waits for Front Master synchronization (SYNC_DIFF), captures
//               Rear 4096-pixel defect output, receives Front's Manchester
//               RS-485 packet, validates CRC/LineID, sends ACK/NACK, and drives
//               the 63-bit double-buffered merger.
//------------------------------------------------------------------------------
`timescale 1ns / 1ps

module rear_camera_slave #(
    parameter integer TURNAROUND_CLKS = 10,   // 250 ns bus turnaround before ACK
    parameter integer RX_TIMEOUT_CLKS = 1800  // 45 us max wait for Front packet
) (
    input  wire        clk,
    input  wire        rst_n,

    // Sync Controller interface (IS_MASTER=0)
    input  wire        sync_running,
    input  wire        line_start_pulse,
    input  wire        line_end_pulse,
    input  wire [7:0]  line_id,
    input  wire        sync_lost_err,

    // Local Rear Camera 63-bit processing interface
    output reg         cam_line_trig,
    input  wire        cam_data_valid,
    input  wire [62:0] cam_defect_63b,
    input  wire [47:0] cam_exp_data,

    // RS-485 RX interface
    output reg         rx_en,
    output wire        rx_expect_ack,
    input  wire        rx_valid,
    input  wire        rx_crc_err,
    input  wire        rx_frame_err,
    input  wire [7:0]  rx_ctrl,
    input  wire [7:0]  rx_line_id,
    input  wire [62:0] rx_defect_63b,
    input  wire [47:0] rx_exp_data,

    // RS-485 TX interface (for Reverse ACK/NACK)
    output reg         tx_start,
    output wire        tx_is_ack,
    output reg  [7:0]  tx_ctrl,
    output reg  [7:0]  tx_line_id,
    input  wire        tx_done,

    // 63-bit Data Buffer interface
    output reg         buf_line_clear,
    output reg         buf_front_we,
    output reg  [62:0] buf_front_defect,
    output reg  [47:0] buf_front_exp,
    output reg         buf_rear_we,
    output reg  [62:0] buf_rear_defect,
    output reg  [47:0] buf_rear_exp,

    // Status & Diagnostics
    output reg         slave_ready,
    output reg         comm_ok,
    output reg  [15:0] rx_ok_cnt,
    output reg  [15:0] rx_err_cnt,
    output reg  [15:0] rx_timeout_cnt,
    output reg  [15:0] line_mismatch_cnt
);

    localparam [2:0] RC_STOP       = 3'd0,
                     RC_WAIT_LINE  = 3'd1,
                     RC_ACTIVE     = 3'd2,
                     RC_TURNAROUND = 3'd3,
                     RC_SEND_ACK   = 3'd4;

    reg [2:0]  state;
    reg [11:0] wd_cnt;
    reg [4:0]  turn_cnt;
    reg [7:0]  cur_line_id;
    reg        ack_is_ok;
    reg        ack_line_match;

    assign rx_expect_ack = 1'b0; // Slave expects Forward Data frames
    assign tx_is_ack     = 1'b1; // Slave only transmits ACK/NACK frames

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state             <= RC_STOP;
            wd_cnt            <= 12'd0;
            turn_cnt          <= 5'd0;
            cur_line_id       <= 8'd0;
            ack_is_ok         <= 1'b0;
            ack_line_match    <= 1'b0;
            cam_line_trig     <= 1'b0;
            rx_en             <= 1'b0;
            tx_start          <= 1'b0;
            tx_ctrl           <= 8'd0;
            tx_line_id        <= 8'd0;
            buf_line_clear    <= 1'b0;
            buf_front_we      <= 1'b0;
            buf_front_defect  <= 63'd0;
            buf_front_exp     <= 48'd0;
            buf_rear_we       <= 1'b0;
            buf_rear_defect   <= 63'd0;
            buf_rear_exp      <= 48'd0;
            slave_ready       <= 1'b0;
            comm_ok           <= 1'b0;
            rx_ok_cnt         <= 16'd0;
            rx_err_cnt        <= 16'd0;
            rx_timeout_cnt    <= 16'd0;
            line_mismatch_cnt <= 16'd0;
        end else begin
            cam_line_trig  <= 1'b0;
            tx_start       <= 1'b0;
            buf_line_clear <= 1'b0;
            buf_front_we   <= 1'b0;
            buf_rear_we    <= 1'b0;

            if (!sync_running) begin
                state       <= RC_STOP;
                rx_en       <= 1'b0;
                slave_ready <= 1'b0;
            end else begin
                slave_ready <= 1'b1;

                // Capture Rear camera's own processed defect vector whenever ready
                if (cam_data_valid && (state != RC_STOP) && (state != RC_WAIT_LINE)) begin
                    buf_rear_we     <= 1'b1;
                    buf_rear_defect <= cam_defect_63b;
                    buf_rear_exp    <= cam_exp_data;
                end

                case (state)
                    RC_STOP: begin
                        rx_en <= 1'b0;
                        if (sync_running) begin
                            if (line_start_pulse) begin
                                cam_line_trig  <= 1'b1;
                                buf_line_clear <= 1'b1;
                                cur_line_id    <= line_id;
                                rx_en          <= 1'b1;
                                wd_cnt         <= 12'd0;
                                state          <= RC_ACTIVE;
                            end else begin
                                state <= RC_WAIT_LINE;
                            end
                        end
                    end

                    RC_WAIT_LINE: begin
                        rx_en <= 1'b0;
                        if (line_start_pulse) begin
                            cam_line_trig  <= 1'b1;
                            buf_line_clear <= 1'b1;
                            cur_line_id    <= line_id;
                            rx_en          <= 1'b1;
                            wd_cnt         <= 12'd0;
                            state          <= RC_ACTIVE;
                        end
                    end

                    RC_ACTIVE: begin
                        wd_cnt <= wd_cnt + 12'd1;

                        if (rx_valid) begin
                            rx_en <= 1'b0;
                            if (rx_line_id == cur_line_id) begin
                                buf_front_we     <= 1'b1;
                                buf_front_defect <= rx_defect_63b;
                                buf_front_exp    <= rx_exp_data;
                                ack_is_ok        <= 1'b1;
                                ack_line_match   <= 1'b1;
                                comm_ok          <= 1'b1;
                                if (rx_ok_cnt != 16'hFFFF) rx_ok_cnt <= rx_ok_cnt + 16'd1;
                            end else begin
                                // Line ID mismatch -> reject stale/misaligned packet
                                ack_is_ok      <= 1'b0;
                                ack_line_match <= 1'b0;
                                comm_ok        <= 1'b0;
                                if (line_mismatch_cnt != 16'hFFFF) line_mismatch_cnt <= line_mismatch_cnt + 16'd1;
                            end

                            if (rx_ctrl[0]) begin
                                // Master requested ACK/NACK reply
                                turn_cnt <= 5'd0;
                                state    <= RC_TURNAROUND;
                            end else begin
                                state    <= RC_WAIT_LINE;
                            end
                        end else if (rx_crc_err || rx_frame_err) begin
                            rx_en          <= 1'b0;
                            ack_is_ok      <= 1'b0;
                            ack_line_match <= 1'b0;
                            comm_ok        <= 1'b0;
                            if (rx_err_cnt != 16'hFFFF) rx_err_cnt <= rx_err_cnt + 16'd1;
                            turn_cnt <= 5'd0;
                            state    <= RC_TURNAROUND;
                        end else if ((wd_cnt >= RX_TIMEOUT_CLKS) || line_end_pulse) begin
                            rx_en   <= 1'b0;
                            comm_ok <= 1'b0;
                            if (rx_timeout_cnt != 16'hFFFF) rx_timeout_cnt <= rx_timeout_cnt + 16'd1;
                            state   <= RC_WAIT_LINE;
                        end else if (line_start_pulse) begin
                            // Resynchronize cleanly if new line starts unexpectedly
                            cam_line_trig  <= 1'b1;
                            buf_line_clear <= 1'b1;
                            cur_line_id    <= line_id;
                            wd_cnt         <= 12'd0;
                        end
                    end

                    RC_TURNAROUND: begin
                        if (line_end_pulse || line_start_pulse) begin
                            state <= RC_WAIT_LINE;
                        end else if (turn_cnt >= (TURNAROUND_CLKS - 1)) begin
                            tx_ctrl    <= {ack_is_ok ? 4'hA : 4'h5, ack_is_ok, ack_line_match, sync_lost_err, 1'b1};
                            tx_line_id <= cur_line_id;
                            tx_start   <= 1'b1;
                            state      <= RC_SEND_ACK;
                        end else begin
                            turn_cnt <= turn_cnt + 5'd1;
                        end
                    end

                    RC_SEND_ACK: begin
                        if (tx_done || line_end_pulse || line_start_pulse) begin
                            state <= RC_WAIT_LINE;
                        end
                    end

                    default: state <= RC_STOP;
                endcase
            end
        end
    end

endmodule
