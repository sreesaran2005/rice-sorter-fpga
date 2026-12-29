
module rear_node_hw #(
    parameter integer LINE_PERIOD_CLKS = 2240,
    parameter integer HALF_BIT_CLKS = 2,
    parameter integer DELAY_DEPTH = 512,
    parameter integer DELAY_ADDR_W = 9,
    parameter integer DEF_ON_LINES = 125,
    parameter integer DEF_OFF_LINES = 90
)(
    input wire clk_40m,
    input wire rst_n,

    input wire [1:0] merge_mode,
    input wire failsafe_front_zero,
    input wire force_ejector_off,
    input wire [7:0] defect_thresh,
    input wire [DELAY_ADDR_W-1:0] flight_delay_lines,
    input wire [9:0] pulse_on_lines,
    input wire [9:0] close_guard_lines,

    input wire pix_valid,
    input wire [31:0] pix_data_4tap,

    output wire cam_line_trig,

    input wire sync_rs485_rxd,
    output wire data_rs485_txd,
    output wire data_rs485_dir,
    input wire data_rs485_rxd,

    output wire [62:0] ejector_out,
    output wire ejector_update_pulse,

    output wire sync_running,
    output wire sync_lost_err,
    output wire comm_ok,
    output wire [62:0] merged_defect_lat,
    output wire merged_valid
);

rear_node_top #(
    .LINE_PERIOD_CLKS(LINE_PERIOD_CLKS),
    .HALF_BIT_CLKS(HALF_BIT_CLKS),
    .USE_PIXEL_BINNER(1),
    .DELAY_DEPTH(DELAY_DEPTH),
    .DELAY_ADDR_W(DELAY_ADDR_W),
    .DEF_ON_LINES(DEF_ON_LINES),
    .DEF_OFF_LINES(DEF_OFF_LINES)
) u_rear (
    .clk_40m(clk_40m),
    .rst_n(rst_n),

    .merge_mode(merge_mode),
    .failsafe_front_zero(failsafe_front_zero),
    .force_ejector_off(force_ejector_off),
    .defect_thresh(defect_thresh),
    .flight_delay_lines(flight_delay_lines),
    .pulse_on_lines(pulse_on_lines),
    .close_guard_lines(close_guard_lines),

    .pix_valid(pix_valid),
    .pix_data_4tap(pix_data_4tap),

    .ext_data_valid(1'b0),
    .ext_defect_63b(63'b0),
    .ext_exp_data(48'b0),

    .cam_line_trig(cam_line_trig),

    .sync_rs485_rxd(sync_rs485_rxd),
    .data_rs485_txd(data_rs485_txd),
    .data_rs485_dir(data_rs485_dir),
    .data_rs485_rxd(data_rs485_rxd),

    .ejector_out(ejector_out),
    .ejector_update_pulse(ejector_update_pulse),

    .sync_running(sync_running),
    .sync_lost_err(sync_lost_err),
    .comm_ok(comm_ok),
    .merged_defect_lat(merged_defect_lat),
    .merged_valid(merged_valid),

    .rx_ok_cnt(),
    .rx_err_cnt(),
    .rx_timeout_cnt()
);

endmodule

