//------------------------------------------------------------------------------
// Module      : front_camera_master
// Description : Master Control FSM for the Front Line-Scan Camera FPGA.
//               Coordinates per-line capture triggered by sync_controller,
//               waits for 63-bit defect vector, initiates RS-485 Manchester
//               packet transmission, and monitors Rear Slave ACK/NACK/timeout.
//------------------------------------------------------------------------------
`timescale 1ns / 1ps

module front_camera_master #(
    parameter integer DATA_TIMEOUT_CLKS = 1500, // 37.5 us max wait for Front pixels
    parameter integer ACK_TIMEOUT_CLKS  = 400,  // 10.0 us max wait for Rear ACK
    parameter integer MAX_CONSEC_ERR    = 8
) (
    input  wire        clk,
    input  wire        rst_n,

    // Configuration
    input  wire        ack_enable,        // 1: request Rear ACK per line
    input  wire        test_mode,
    input  wire [1:0]  exp_cnt_cfg,       // 00:0b, 01:16b, 10:32b, 11:48b

    // Sync Controller interface (IS_MASTER=1)
    input  wire        sync_running,
    input  wire        line_start_pulse,
    input  wire        line_end_pulse,
    input  wire [7:0]  line_id,

    // Local Front Camera 63-bit processing interface
    output reg         cam_line_trig,
    input  wire        cam_data_valid,
    input  wire [62:0] cam_defect_63b,
    input  wire [47:0] cam_exp_data,

    // RS-485 TX interface
    output reg         tx_start,
    output wire        tx_is_ack,
    output reg  [7:0]  tx_ctrl,
    output reg  [7:0]  tx_line_id,
    output reg  [62:0] tx_defect_63b,
    output reg  [1:0]  tx_exp_cnt,
    output reg  [47:0] tx_exp_data,
    input  wire        tx_busy,
    input  wire        tx_done,

    // RS-485 RX interface (for Rear ACK)
    output reg         rx_en,
    output wire        rx_expect_ack,
    input  wire        rx_valid,
    input  wire        rx_crc_err,
    input  wire        rx_frame_err,
    input  wire [7:0]  rx_ctrl,
    input  wire [7:0]  rx_line_id,

    // Diagnostics & Status
    output reg         link_ok,
    output reg         link_fault,
    output reg  [15:0] tx_frame_cnt,
    output reg  [15:0] ack_ok_cnt,
    output reg  [15:0] ack_err_cnt,
    output reg  [15:0] cam_timeout_cnt
);

    localparam [2:0] FC_IDLE      = 3'd0,
                     FC_WAIT_DATA = 3'd1,
                     FC_TX_DATA   = 3'd2,
                     FC_WAIT_ACK  = 3'd3;

    reg [2:0]  state;
    reg [11:0] timer_cnt;
    reg [7:0]  cur_line_id;
    reg [3:0]  consec_err;

    assign tx_is_ack     = 1'b0; // Master always sends Forward frames
    assign rx_expect_ack = 1'b1; // Master always expects ACK frames

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state           <= FC_IDLE;
            timer_cnt       <= 12'd0;
            cur_line_id     <= 8'd0;
            consec_err      <= 4'd0;
            cam_line_trig   <= 1'b0;
            tx_start        <= 1'b0;
            tx_ctrl         <= 8'd0;
            tx_line_id      <= 8'd0;
            tx_defect_63b   <= 63'd0;
            tx_exp_cnt      <= 2'b01;
            tx_exp_data     <= 48'd0;
            rx_en           <= 1'b0;
            link_ok         <= 1'b0;
            link_fault      <= 1'b0;
            tx_frame_cnt    <= 16'd0;
            ack_ok_cnt      <= 16'd0;
            ack_err_cnt     <= 16'd0;
            cam_timeout_cnt <= 16'd0;
        end else begin
            cam_line_trig <= 1'b0;
            tx_start      <= 1'b0;

            if (!sync_running) begin
                state <= FC_IDLE;
                rx_en <= 1'b0;
            end else begin
                case (state)
                    FC_IDLE: begin
                        rx_en <= 1'b0;
                        if (line_start_pulse) begin
                            cam_line_trig <= 1'b1;
                            cur_line_id   <= line_id;
                            timer_cnt     <= 12'd0;
                            state         <= FC_WAIT_DATA;
                        end
                    end

                    FC_WAIT_DATA: begin
                        timer_cnt <= timer_cnt + 12'd1;
                        if (cam_data_valid) begin
                            tx_ctrl       <= {2'b01, exp_cnt_cfg, 1'b1, 1'b0, test_mode, ack_enable};
                            tx_line_id    <= cur_line_id;
                            tx_defect_63b <= cam_defect_63b;
                            tx_exp_cnt    <= exp_cnt_cfg;
                            tx_exp_data   <= cam_exp_data;
                            tx_start      <= 1'b1;
                            if (tx_frame_cnt != 16'hFFFF) tx_frame_cnt <= tx_frame_cnt + 16'd1;
                            state         <= FC_TX_DATA;
                        end else if (timer_cnt >= DATA_TIMEOUT_CLKS) begin
                            // Camera pixel pipeline timed out -> send fault-flagged frame
                            if (cam_timeout_cnt != 16'hFFFF) cam_timeout_cnt <= cam_timeout_cnt + 16'd1;
                            tx_ctrl       <= {2'b01, exp_cnt_cfg, 1'b0, 1'b1, test_mode, ack_enable};
                            tx_line_id    <= cur_line_id;
                            tx_defect_63b <= 63'd0;
                            tx_exp_cnt    <= exp_cnt_cfg;
                            tx_exp_data   <= 48'd0;
                            tx_start      <= 1'b1;
                            if (tx_frame_cnt != 16'hFFFF) tx_frame_cnt <= tx_frame_cnt + 16'd1;
                            state         <= FC_TX_DATA;
                        end
                    end

                    FC_TX_DATA: begin
                        if (tx_done) begin
                            if (ack_enable) begin
                                rx_en     <= 1'b1;
                                timer_cnt <= 12'd0;
                                state     <= FC_WAIT_ACK;
                            end else begin
                                link_ok <= 1'b1;
                                state   <= FC_IDLE;
                            end
                        end
                    end

                    FC_WAIT_ACK: begin
                        timer_cnt <= timer_cnt + 12'd1;
                        if (rx_valid && (rx_line_id == cur_line_id) && (rx_ctrl[7:4] == 4'hA)) begin
                            rx_en      <= 1'b0;
                            link_ok    <= 1'b1;
                            link_fault <= 1'b0;
                            consec_err <= 4'd0;
                            if (ack_ok_cnt != 16'hFFFF) ack_ok_cnt <= ack_ok_cnt + 16'd1;
                            state      <= FC_IDLE;
                        end else if (rx_valid || rx_crc_err || rx_frame_err ||
                                     (timer_cnt >= ACK_TIMEOUT_CLKS) || line_end_pulse) begin
                            rx_en <= 1'b0;
                            if (ack_err_cnt != 16'hFFFF) ack_err_cnt <= ack_err_cnt + 16'd1;
                            if (consec_err >= (MAX_CONSEC_ERR - 1)) begin
                                link_fault <= 1'b1;
                                link_ok    <= 1'b0;
                            end else begin
                                consec_err <= consec_err + 4'd1;
                            end
                            state <= FC_IDLE;
                        end
                    end

                    default: state <= FC_IDLE;
                endcase
            end
        end
    end

endmodule
