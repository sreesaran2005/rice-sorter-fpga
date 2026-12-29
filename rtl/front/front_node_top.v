//------------------------------------------------------------------------------
// Module      : front_node_top
// Description : Top-level RTL for the Front Line-Scan Camera FPGA (Master).
//               Integrates Sync Controller (Master), Front Camera Master FSM,
//               optional 4096-px multi-tap Binner, RS-485 TX, and RS-485 RX.
//------------------------------------------------------------------------------
`timescale 1ns / 1ps

module front_node_top #(
    parameter integer LINE_PERIOD_CLKS = 2240, // 56 us @ 40 MHz (or 4480 @ 80 MHz)
    parameter integer HALF_BIT_CLKS    = 2,    // 2 clks/half-bit (10 Mbps @ 40 MHz, 20 Mbps @ 80 MHz)
    parameter integer USE_PIXEL_BINNER = 1     // 1: 4-tap 4096px binner, 0: direct 63b port
) (
    input  wire        clk_40m,
    input  wire        rst_n,

    // Control & Config
    input  wire        run_enable,
    input  wire        ack_enable,
    input  wire        test_mode,
    input  wire [1:0]  exp_cnt_cfg,
    input  wire [7:0]  defect_thresh,

    // 4-Tap Pixel Interface (active when USE_PIXEL_BINNER == 1)
    input  wire        pix_valid,
    input  wire [31:0] pix_data_4tap,

    // Direct 63-bit Defect Interface (active when USE_PIXEL_BINNER == 0)
    input  wire        ext_data_valid,
    input  wire [62:0] ext_defect_63b,
    input  wire [47:0] ext_exp_data,

    // Camera Trigger Output
    output wire        cam_line_trig,

    // Pair 1: SYNC RS-485 TX Pin (Unidirectional: tie transceiver DE=3.3V externally)
    output wire        sync_rs485_txd,

    // Pair 2: DATA RS-485 Transceiver Pins (3.3V LVCMOS Half-Duplex, DE=/RE merged!)
    output wire        data_rs485_txd,
    output wire        data_rs485_dir, // 1 = TX (DE=1,/RE=1), 0 = RX (DE=0,/RE=0)
    input  wire        data_rs485_rxd,

    // Status & Diagnostics
    output wire        sync_running,
    output wire        link_ok,
    output wire        link_fault,
    output wire [15:0] tx_frame_cnt,
    output wire [15:0] ack_ok_cnt,
    output wire [15:0] ack_err_cnt
);

    wire        line_start_pulse;
    wire        line_end_pulse;
    wire [7:0]  line_id;

    wire        cam_data_valid;
    wire [62:0] cam_defect_63b;
    wire [47:0] cam_exp_data;

    wire        tx_start;
    wire        tx_is_ack;
    wire [7:0]  tx_ctrl;
    wire [7:0]  tx_line_id;
    wire [62:0] tx_defect_63b;
    wire [1:0]  tx_exp_cnt;
    wire [47:0] tx_exp_data;
    wire        tx_busy;
    wire        tx_done;

    wire        rx_en;
    wire        rx_expect_ack;
    wire        rx_valid;
    wire        rx_crc_err;
    wire        rx_frame_err;
    wire [7:0]  rx_ctrl;
    wire [7:0]  rx_line_id;

    wire        data_rs485_de_int;
    wire        data_rs485_re_n_int;
    // Drive DIR=1 during TX; DIR=0 otherwise (RX enabled when rx_en=1 or idle listen)
    assign data_rs485_dir = data_rs485_de_int;

    sync_controller #(
        .IS_MASTER        (1),
        .LINE_PERIOD_CLKS (LINE_PERIOD_CLKS)
    ) u_sync_master (
        .clk              (clk_40m),
        .rst_n            (rst_n),
        .master_run_en    (run_enable),
        .sync_tx_out      (sync_rs485_txd),
        .sync_tx_de       (),
        .sync_rx_in       (1'b0),
        .sync_rx_re_n     (),
        .sync_running     (sync_running),
        .line_start_pulse (line_start_pulse),
        .line_end_pulse   (line_end_pulse),
        .line_clk_cnt     (),
        .line_id          (line_id),
        .sync_lost_err    ()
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

    front_camera_master u_fc_master (
        .clk              (clk_40m),
        .rst_n            (rst_n),
        .ack_enable       (ack_enable),
        .test_mode        (test_mode),
        .exp_cnt_cfg      (exp_cnt_cfg),
        .sync_running     (sync_running),
        .line_start_pulse (line_start_pulse),
        .line_end_pulse   (line_end_pulse),
        .line_id          (line_id),
        .cam_line_trig    (cam_line_trig),
        .cam_data_valid   (cam_data_valid),
        .cam_defect_63b   (cam_defect_63b),
        .cam_exp_data     (cam_exp_data),
        .tx_start         (tx_start),
        .tx_is_ack        (tx_is_ack),
        .tx_ctrl          (tx_ctrl),
        .tx_line_id       (tx_line_id),
        .tx_defect_63b    (tx_defect_63b),
        .tx_exp_cnt       (tx_exp_cnt),
        .tx_exp_data      (tx_exp_data),
        .tx_busy          (tx_busy),
        .tx_done          (tx_done),
        .rx_en            (rx_en),
        .rx_expect_ack    (rx_expect_ack),
        .rx_valid         (rx_valid),
        .rx_crc_err       (rx_crc_err),
        .rx_frame_err     (rx_frame_err),
        .rx_ctrl          (rx_ctrl),
        .rx_line_id       (rx_line_id),
        .link_ok          (link_ok),
        .link_fault       (link_fault),
        .tx_frame_cnt     (tx_frame_cnt),
        .ack_ok_cnt       (ack_ok_cnt),
        .ack_err_cnt      (ack_err_cnt),
        .cam_timeout_cnt  ()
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
        .tx_defect_63b (tx_defect_63b),
        .tx_exp_cnt    (tx_exp_cnt),
        .tx_exp_data   (tx_exp_data),
        .tx_busy       (tx_busy),
        .tx_done       (tx_done),
        .rs485_txd     (data_rs485_txd),
        .rs485_de      (data_rs485_de_int)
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
        .rx_defect_63b (),
        .rx_exp_cnt    (),
        .rx_exp_data   ()
    );

endmodule
