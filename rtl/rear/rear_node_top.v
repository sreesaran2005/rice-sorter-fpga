//------------------------------------------------------------------------------
// Module      : rear_node_top
// Description : Top-level RTL for the Rear Line-Scan Camera FPGA (Slave + Ejector).
//               Integrates Sync Controller (Slave), Rear Camera Slave FSM,
//               RS-485 RX/TX, 63-bit Double-Buffered Merger, and 63-Channel
//               Pneumatic Ejector Controller.
//------------------------------------------------------------------------------
`timescale 1ns / 1ps

module rear_node_top #(
    parameter integer LINE_PERIOD_CLKS = 2240, // 56 us @ 40 MHz (or 4480 @ 80 MHz)
    parameter integer HALF_BIT_CLKS    = 2,    // 2 clks/half-bit (10 Mbps @ 40 MHz, 20 Mbps @ 80 MHz)
    parameter integer USE_PIXEL_BINNER = 1,
    parameter integer DELAY_DEPTH      = 512,
    parameter integer DELAY_ADDR_W     = 9,
    parameter integer DEF_ON_LINES     = 125,  // 7.00 ms
    parameter integer DEF_OFF_LINES    = 90    // 5.04 ms
) (
    input  wire                    clk_40m,
    input  wire                    rst_n,

    // Configuration
    input  wire [1:0]              merge_mode,
    input  wire                    failsafe_front_zero,
    input  wire                    force_ejector_off,
    input  wire [7:0]              defect_thresh,
    input  wire [DELAY_ADDR_W-1:0] flight_delay_lines,
    input  wire [9:0]              pulse_on_lines,
    input  wire [9:0]              close_guard_lines,

    // 4-Tap Pixel Interface (when USE_PIXEL_BINNER == 1)
    input  wire                    pix_valid,
    input  wire [31:0]             pix_data_4tap,

    // Direct 63-bit Defect Interface (when USE_PIXEL_BINNER == 0)
    input  wire                    ext_data_valid,
    input  wire [62:0]             ext_defect_63b,
    input  wire [47:0]             ext_exp_data,

    // Camera Trigger Output
    output wire                    cam_line_trig,

    // Pair 1: SYNC RS-485 Receiver Pin (Unidirectional: tie transceiver /RE=GND externally)
    input  wire                    sync_rs485_rxd,

    // Pair 2: DATA RS-485 Transceiver Pins (3.3V LVCMOS Half-Duplex, DE=/RE merged!)
    output wire                    data_rs485_txd,
    output wire                    data_rs485_dir, // 1 = TX (DE=1,/RE=1), 0 = RX (DE=0,/RE=0)
    input  wire                    data_rs485_rxd,

    // 63 Pneumatic Ejector Outputs (Simultaneously Updated)
    output wire [62:0]             ejector_out,
    output wire                    ejector_update_pulse,

    // Status & Diagnostics
    output wire                    sync_running,
    output wire                    sync_lost_err,
    output wire                    comm_ok,
    output wire [62:0]             merged_defect_lat,
    output wire                    merged_valid,
    output wire [15:0]             rx_ok_cnt,
    output wire [15:0]             rx_err_cnt,
    output wire [15:0]             rx_timeout_cnt
);

    wire        line_start_pulse;
    wire        line_end_pulse;
    wire [7:0]  line_id;

    wire        cam_data_valid;
    wire [62:0] cam_defect_63b;
    wire [47:0] cam_exp_data;

    wire        rx_en;
    wire        rx_expect_ack;
    wire        rx_valid;
    wire        rx_crc_err;
    wire        rx_frame_err;
    wire [7:0]  rx_ctrl;
    wire [7:0]  rx_line_id;
    wire [62:0] rx_defect_63b;
    wire [47:0] rx_exp_data;

    wire        tx_start;
    wire        tx_is_ack;
    wire [7:0]  tx_ctrl;
    wire [7:0]  tx_line_id;
    wire        tx_done;

    wire        buf_line_clear;
    wire        buf_front_we;
    wire [62:0] buf_front_defect;
    wire [47:0] buf_front_exp;
    wire        buf_rear_we;
    wire [62:0] buf_rear_defect;
    wire [47:0] buf_rear_exp;

    wire        slave_ready;
    wire        data_rs485_de_int;
    wire        data_rs485_re_n_int;
    assign data_rs485_dir = data_rs485_de_int;

    sync_controller #(
        .IS_MASTER        (0),
        .LINE_PERIOD_CLKS (LINE_PERIOD_CLKS)
    ) u_sync_slave (
        .clk              (clk_40m),
        .rst_n            (rst_n),
        .master_run_en    (1'b0),
        .sync_tx_out      (),
        .sync_tx_de       (),
        .sync_rx_in       (sync_rs485_rxd),
        .sync_rx_re_n     (),
        .sync_running     (sync_running),
        .line_start_pulse (line_start_pulse),
        .line_end_pulse   (line_end_pulse),
        .line_clk_cnt     (),
        .line_id          (line_id),
        .sync_lost_err    (sync_lost_err)
    );

    generate
        if (USE_PIXEL_BINNER != 0) begin : gen_binner
            wire [15:0] bad_pix_cnt;
            pixel_binner_63ch u_binner (
                .clk            (clk_40m),
                .rst_n          (rst_n),
                .line_start     (cam_line_trig),
                .pix_valid      (pix_valid),
                .pix_data       (pix_data_4tap),
                .defect_thresh  (defect_thresh),
                .defect_valid   (cam_data_valid),
                .defect_63b     (cam_defect_63b),
                .defect_pix_cnt (bad_pix_cnt)
            );
            assign cam_exp_data = {bad_pix_cnt, 32'd0};
        end else begin : gen_direct
            assign cam_data_valid = ext_data_valid;
            assign cam_defect_63b = ext_defect_63b;
            assign cam_exp_data   = ext_exp_data;
        end
    endgenerate

    rear_camera_slave u_rc_slave (
        .clk               (clk_40m),
        .rst_n             (rst_n),
        .sync_running      (sync_running),
        .line_start_pulse  (line_start_pulse),
        .line_end_pulse    (line_end_pulse),
        .line_id           (line_id),
        .sync_lost_err     (sync_lost_err),
        .cam_line_trig     (cam_line_trig),
        .cam_data_valid    (cam_data_valid),
        .cam_defect_63b    (cam_defect_63b),
        .cam_exp_data      (cam_exp_data),
        .rx_en             (rx_en),
        .rx_expect_ack     (rx_expect_ack),
        .rx_valid          (rx_valid),
        .rx_crc_err        (rx_crc_err),
        .rx_frame_err      (rx_frame_err),
        .rx_ctrl           (rx_ctrl),
        .rx_line_id        (rx_line_id),
        .rx_defect_63b     (rx_defect_63b),
        .rx_exp_data       (rx_exp_data),
        .tx_start          (tx_start),
        .tx_is_ack         (tx_is_ack),
        .tx_ctrl           (tx_ctrl),
        .tx_line_id        (tx_line_id),
        .tx_done           (tx_done),
        .buf_line_clear    (buf_line_clear),
        .buf_front_we      (buf_front_we),
        .buf_front_defect  (buf_front_defect),
        .buf_front_exp     (buf_front_exp),
        .buf_rear_we       (buf_rear_we),
        .buf_rear_defect   (buf_rear_defect),
        .buf_rear_exp      (buf_rear_exp),
        .slave_ready       (slave_ready),
        .comm_ok           (comm_ok),
        .rx_ok_cnt         (rx_ok_cnt),
        .rx_err_cnt        (rx_err_cnt),
        .rx_timeout_cnt    (rx_timeout_cnt),
        .line_mismatch_cnt ()
    );

    rs485_rx #(
        .BIT_CLKS (2 * HALF_BIT_CLKS)
    ) u_rs485_rx (
        .clk           (clk_40m),
        .rst_n         (rst_n),
        .rx_en         (rx_en),
        .expect_ack    (rx_expect_ack),
        .rs485_rxd     (data_rs485_rxd),
        .rs485_re_n    (data_rs485_re_n_int),
        .rx_valid      (rx_valid),
        .rx_crc_err    (rx_crc_err),
        .rx_frame_err  (rx_frame_err),
        .rx_ctrl       (rx_ctrl),
        .rx_line_id    (rx_line_id),
        .rx_defect_63b (rx_defect_63b),
        .rx_exp_cnt    (),
        .rx_exp_data   (rx_exp_data)
    );

    rs485_tx #(
        .HALF_BIT_CLKS (HALF_BIT_CLKS)
    ) u_rs485_tx (
        .clk           (clk_40m),
        .rst_n         (rst_n),
        .tx_start      (tx_start),
        .tx_is_ack     (tx_is_ack),
        .tx_ctrl       (tx_ctrl),
        .tx_line_id    (tx_line_id),
        .tx_defect_63b (63'd0),
        .tx_exp_cnt    (2'b00),
        .tx_exp_data   (48'd0),
        .tx_busy       (),
        .tx_done       (tx_done),
        .rs485_txd     (data_rs485_txd),
        .rs485_de      (data_rs485_de_int)
    );

    data_buffer_63b u_buf_63b (
        .clk                 (clk_40m),
        .rst_n               (rst_n),
        .merge_mode          (merge_mode),
        .failsafe_front_zero (failsafe_front_zero),
        .line_clear          (buf_line_clear),
        .front_we            (buf_front_we),
        .front_defect_in     (buf_front_defect),
        .front_exp_in        (buf_front_exp),
        .rear_we             (buf_rear_we),
        .rear_defect_in      (buf_rear_defect),
        .rear_exp_in         (buf_rear_exp),
        .line_latch_pulse    (line_end_pulse),
        .merged_defect_out   (merged_defect_lat),
        .merged_exp_out      (),
        .merged_valid        (merged_valid),
        .front_present_lat   (),
        .rear_present_lat    (),
        .front_miss_cnt      (),
        .rear_miss_cnt       ()
    );

    ejector_control #(
        .NUM_EJECTORS     (63),
        .LINE_PERIOD_CLKS (LINE_PERIOD_CLKS),
        .DELAY_DEPTH      (DELAY_DEPTH),
        .DELAY_ADDR_W     (DELAY_ADDR_W),
        .DEF_ON_LINES     (DEF_ON_LINES),
        .DEF_OFF_LINES    (DEF_OFF_LINES)
    ) u_ejector_ctrl (
        .clk                  (clk_40m),
        .rst_n                (rst_n),
        .eject_enable         (sync_running),
        .force_all_off        (force_ejector_off || sync_lost_err),
        .flight_delay_lines   (flight_delay_lines),
        .pulse_on_lines       (pulse_on_lines),
        .close_guard_lines    (close_guard_lines),
        .decision_valid       (merged_valid),
        .decision_63b         (merged_defect_lat),
        .ejector_out          (ejector_out),
        .ejector_update_pulse (ejector_update_pulse),
        .total_fire_count     ()
    );

endmodule
