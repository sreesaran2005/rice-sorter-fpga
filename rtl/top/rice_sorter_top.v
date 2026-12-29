//------------------------------------------------------------------------------
// Module      : rice_sorter_top
// Description : System-level Integration Module connecting Front Camera Master
//               and Rear Camera Slave across a dual-pair RS-485 bus model.
//               Note: Supports separate Front/Rear clocks and link fault/delay
//               injection for realistic 5-metre cable simulation.
//------------------------------------------------------------------------------
`timescale 1ns / 1ps

module rice_sorter_top #(
    parameter integer LINE_PERIOD_CLKS = 2240,
    parameter integer USE_PIXEL_BINNER = 0,
    parameter integer DEF_ON_LINES     = 125,
    parameter integer DEF_OFF_LINES    = 90
) (
    input  wire        front_clk_40m,
    input  wire        rear_clk_40m,
    input  wire        rst_n,

    // Master run/config controls
    input  wire        run_enable,
    input  wire        ack_enable,
    input  wire [1:0]  exp_cnt_cfg,
    input  wire [1:0]  merge_mode,
    input  wire        failsafe_front_zero,
    input  wire        force_ejector_off,
    input  wire [8:0]  flight_delay_lines,
    input  wire [9:0]  pulse_on_lines,
    input  wire [9:0]  close_guard_lines,
    input  wire [7:0]  defect_thresh,

    // Front Camera input (either 4-tap pixels or direct 63-bit vector)
    input  wire        front_pix_valid,
    input  wire [31:0] front_pix_data_4tap,
    input  wire        front_ext_valid,
    input  wire [62:0] front_ext_defect_63b,
    input  wire [47:0] front_ext_exp_data,

    // Rear Camera input (either 4-tap pixels or direct 63-bit vector)
    input  wire        rear_pix_valid,
    input  wire [31:0] rear_pix_data_4tap,
    input  wire        rear_ext_valid,
    input  wire [62:0] rear_ext_defect_63b,
    input  wire [47:0] rear_ext_exp_data,

    // Link fault injection (for verification; tie 0/1'b1 in normal operation)
    input  wire        inj_break_sync_link,
    input  wire        inj_break_data_link,
    input  wire        inj_corrupt_data_bit,

    // Outputs & Diagnostics
    output wire        front_cam_trig,
    output wire        rear_cam_trig,
    output wire [62:0] ejector_out,
    output wire        ejector_update_pulse,
    output wire [62:0] merged_defect_lat,
    output wire        merged_valid,
    output wire        front_sync_running,
    output wire        rear_sync_running,
    output wire        front_link_ok,
    output wire        front_link_fault,
    output wire        rear_comm_ok,
    output wire        rear_sync_lost_err,
    output wire [15:0] front_ack_ok_cnt,
    output wire [15:0] front_ack_err_cnt,
    output wire [15:0] rear_rx_ok_cnt,
    output wire [15:0] rear_rx_err_cnt,
    output wire [15:0] rear_rx_timeout_cnt
);

    // Pair 1: SYNC_DIFF RS-485 bus signal (unidirectional Master->Slave)
    wire sync_txd;
    wire sync_bus_wire;

    // Pair 2: DATA_DIFF half-duplex RS-485 bus signals (DE=/RE merged into DIR)
    wire f_txd, f_dir, f_rxd;
    wire r_txd, r_dir, r_rxd;
    wire data_bus_wire;

    // Physical RS-485 bus model (fail-safe idle HIGH = 1'b1)
    assign sync_bus_wire = inj_break_sync_link ? 1'b1 : sync_txd;

    assign data_bus_wire = inj_break_data_link ? 1'b1 :
                           (f_dir && !r_dir)   ? (f_txd ^ inj_corrupt_data_bit) :
                           (r_dir && !f_dir)   ? r_txd :
                           (f_dir && r_dir)    ? 1'bx : // Bus contention detection
                                                 1'b1;  // Fail-safe pull-up mark

    assign f_rxd = (!f_dir) ? data_bus_wire : 1'b1;
    assign r_rxd = (!r_dir) ? data_bus_wire : 1'b1;

    front_node_top #(
        .LINE_PERIOD_CLKS (LINE_PERIOD_CLKS),
        .USE_PIXEL_BINNER (USE_PIXEL_BINNER)
    ) u_front_node (
        .clk_40m         (front_clk_40m),
        .rst_n           (rst_n),
        .run_enable      (run_enable),
        .ack_enable      (ack_enable),
        .test_mode       (1'b0),
        .exp_cnt_cfg     (exp_cnt_cfg),
        .defect_thresh   (defect_thresh),
        .pix_valid       (front_pix_valid),
        .pix_data_4tap   (front_pix_data_4tap),
        .ext_data_valid  (front_ext_valid),
        .ext_defect_63b  (front_ext_defect_63b),
        .ext_exp_data    (front_ext_exp_data),
        .cam_line_trig   (front_cam_trig),
        .sync_rs485_txd  (sync_txd),
        .data_rs485_txd  (f_txd),
        .data_rs485_dir  (f_dir),
        .data_rs485_rxd  (f_rxd),
        .sync_running    (front_sync_running),
        .link_ok         (front_link_ok),
        .link_fault      (front_link_fault),
        .tx_frame_cnt    (),
        .ack_ok_cnt      (front_ack_ok_cnt),
        .ack_err_cnt     (front_ack_err_cnt)
    );

    rear_node_top #(
        .LINE_PERIOD_CLKS (LINE_PERIOD_CLKS),
        .USE_PIXEL_BINNER (USE_PIXEL_BINNER),
        .DEF_ON_LINES     (DEF_ON_LINES),
        .DEF_OFF_LINES    (DEF_OFF_LINES)
    ) u_rear_node (
        .clk_40m              (rear_clk_40m),
        .rst_n                (rst_n),
        .merge_mode           (merge_mode),
        .failsafe_front_zero  (failsafe_front_zero),
        .force_ejector_off    (force_ejector_off),
        .defect_thresh        (defect_thresh),
        .flight_delay_lines   (flight_delay_lines),
        .pulse_on_lines       (pulse_on_lines),
        .close_guard_lines    (close_guard_lines),
        .pix_valid            (rear_pix_valid),
        .pix_data_4tap        (rear_pix_data_4tap),
        .ext_data_valid       (rear_ext_valid),
        .ext_defect_63b       (rear_ext_defect_63b),
        .ext_exp_data         (rear_ext_exp_data),
        .cam_line_trig        (rear_cam_trig),
        .sync_rs485_rxd       (sync_bus_wire),
        .data_rs485_txd       (r_txd),
        .data_rs485_dir       (r_dir),
        .data_rs485_rxd       (r_rxd),
        .ejector_out          (ejector_out),
        .ejector_update_pulse (ejector_update_pulse),
        .sync_running         (rear_sync_running),
        .sync_lost_err        (rear_sync_lost_err),
        .comm_ok              (rear_comm_ok),
        .merged_defect_lat    (merged_defect_lat),
        .merged_valid         (merged_valid),
        .rx_ok_cnt            (rear_rx_ok_cnt),
        .rx_err_cnt           (rear_rx_err_cnt),
        .rx_timeout_cnt       (rear_rx_timeout_cnt)
    );

endmodule
