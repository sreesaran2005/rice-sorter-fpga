//------------------------------------------------------------------------------
// Module      : rear_board_wrapper_bram_v2
// Description : Phase 3.10 Hardened Rear FPGA Board Wrapper + Corrected BRAM.
//               Integrates:
//               - rear_node_top_bram_v2 (ejector_control_bram_v2 with RAMB36E1
//                 reset-gated WE + valid_fill_cnt stale-entry suppression)
//               - spi_reg_slave_v2 (CS_N/SCK race fixed, <= 2 MHz SCK limit)
//               - ext_input_sync on force_ejector_off (50 ns fail-safe E-stop
//                 assertion, debounced release, safe reset state = 1'b1).
//------------------------------------------------------------------------------
`timescale 1ns / 1ps

module rear_board_wrapper_bram_v2 #(
    parameter integer LINE_PERIOD_CLKS = 2240,
    parameter integer HALF_BIT_CLKS    = 2,
    parameter integer USE_PIXEL_BINNER = 1,
    parameter integer DELAY_DEPTH      = 512,
    parameter integer DELAY_ADDR_W     = 9,
    parameter integer DEF_ON_LINES     = 125,
    parameter integer DEF_OFF_LINES    = 90,
    parameter integer SW_DEB_CLKS      = 40000, // 1.00 ms @ 40 MHz release debounce
    parameter [7:0]   DEF_THRESH       = 8'd100
) (
    input  wire        clk_40m,
    input  wire        rst_n,

    input  wire        force_ejector_off,
    output reg         hw_drv_en,

    input  wire        pix_valid,
    input  wire [31:0] pix_data_4tap,
    output wire        cam_line_trig,

    input  wire        sync_rs485_rxd,
    output wire        data_rs485_txd,
    output wire        data_rs485_dir,
    input  wire        data_rs485_rxd,

    output wire [62:0] ejector_out,

    output wire        sync_running,
    output wire        sync_lost_err,
    output wire        comm_ok,

    input  wire        spi_cs_n,
    input  wire        spi_sck,
    input  wire        spi_mosi,
    output wire        spi_miso
);

    wire force_off_sync;

    // E-stop assertion: immediate 2-FF (50 ns); release: debounced against bounce; reset: SAFE=1
    ext_input_sync #(
        .RESET_VAL         (1'b1),
        .ASSERT_DEB_CLKS   (1),
        .DEASSERT_DEB_CLKS (SW_DEB_CLKS)
    ) u_sync_estop (
        .clk      (clk_40m),
        .rst_n    (rst_n),
        .async_in (force_ejector_off),
        .sync_out (force_off_sync)
    );

    reg [1:0]              cfg_merge_mode;
    reg                    cfg_failsafe_front_zero;
    reg                    cfg_soft_force_off;
    reg [7:0]              cfg_defect_thresh;
    reg [DELAY_ADDR_W-1:0] cfg_flight_delay_lines;
    reg [9:0]              cfg_pulse_on_lines;
    reg [9:0]              cfg_close_guard_lines;

    wire        ejector_update_pulse;
    wire [62:0] merged_defect_lat;
    wire        merged_valid;
    wire [15:0] rx_ok_cnt;
    wire [15:0] rx_err_cnt;
    wire [15:0] rx_timeout_cnt;

    reg  [62:0] merged_defect_snap;
    reg         update_seen_flag;

    wire        reg_we;
    wire [5:0]  reg_addr;
    wire [15:0] reg_wdata;
    reg  [15:0] reg_rdata;
    wire        spi_miso_oe_unused;

    spi_reg_slave_v2 u_spi_regs (
        .clk         (clk_40m),
        .rst_n       (rst_n),
        .spi_cs_n    (spi_cs_n),
        .spi_sck     (spi_sck),
        .spi_mosi    (spi_mosi),
        .spi_miso    (spi_miso),
        .spi_miso_oe (spi_miso_oe_unused),
        .reg_we      (reg_we),
        .reg_addr    (reg_addr),
        .reg_wdata   (reg_wdata),
        .reg_rdata   (reg_rdata)
    );

    // Hardware Driver Enable (must ALSO be externally ANDed with hardwired NC E-stop loop!)
    always @(posedge clk_40m or negedge rst_n) begin
        if (!rst_n) begin
            hw_drv_en <= 1'b0;
        end else begin
            hw_drv_en <= !(force_off_sync || cfg_soft_force_off || sync_lost_err);
        end
    end

    always @(posedge clk_40m or negedge rst_n) begin
        if (!rst_n) begin
            cfg_merge_mode          <= 2'b00;
            cfg_failsafe_front_zero <= 1'b0;
            cfg_soft_force_off      <= 1'b0;
            cfg_defect_thresh       <= DEF_THRESH;
            cfg_flight_delay_lines  <= {DELAY_ADDR_W{1'b0}};
            cfg_pulse_on_lines      <= DEF_ON_LINES[9:0];
            cfg_close_guard_lines   <= DEF_OFF_LINES[9:0];
            merged_defect_snap      <= 63'd0;
            update_seen_flag        <= 1'b0;
        end else begin
            if (merged_valid)         merged_defect_snap <= merged_defect_lat;
            if (ejector_update_pulse) update_seen_flag   <= 1'b1;

            if (reg_we) begin
                case (reg_addr)
                    6'h00: begin
                        cfg_merge_mode          <= reg_wdata[1:0];
                        cfg_failsafe_front_zero <= reg_wdata[2];
                        cfg_soft_force_off      <= reg_wdata[3];
                        if (reg_wdata[4]) update_seen_flag <= 1'b0;
                    end
                    6'h01: cfg_defect_thresh      <= reg_wdata[7:0];
                    6'h02: cfg_flight_delay_lines <= reg_wdata[DELAY_ADDR_W-1:0];
                    6'h03: cfg_pulse_on_lines     <= reg_wdata[9:0];
                    6'h04: cfg_close_guard_lines  <= reg_wdata[9:0];
                    default: ;
                endcase
            end
        end
    end

    always @(*) begin
        case (reg_addr)
            6'h00: reg_rdata = {11'd0, update_seen_flag, cfg_soft_force_off, cfg_failsafe_front_zero, cfg_merge_mode};
            6'h01: reg_rdata = {8'd0, cfg_defect_thresh};
            6'h02: reg_rdata = {{(16-DELAY_ADDR_W){1'b0}}, cfg_flight_delay_lines};
            6'h03: reg_rdata = {6'd0, cfg_pulse_on_lines};
            6'h04: reg_rdata = {6'd0, cfg_close_guard_lines};
            6'h08: reg_rdata = {11'd0, hw_drv_en, force_off_sync, comm_ok, sync_lost_err, sync_running};
            6'h09: reg_rdata = rx_ok_cnt;
            6'h0A: reg_rdata = rx_err_cnt;
            6'h0B: reg_rdata = rx_timeout_cnt;
            6'h0C: reg_rdata = merged_defect_snap[15:0];
            6'h0D: reg_rdata = merged_defect_snap[31:16];
            6'h0E: reg_rdata = merged_defect_snap[47:32];
            6'h0F: reg_rdata = {1'b0, merged_defect_snap[62:48]};
            default: reg_rdata = 16'h0000;
        endcase
    end

    rear_node_top_bram_v2 #(
        .LINE_PERIOD_CLKS (LINE_PERIOD_CLKS),
        .HALF_BIT_CLKS    (HALF_BIT_CLKS),
        .USE_PIXEL_BINNER (USE_PIXEL_BINNER),
        .DELAY_DEPTH      (DELAY_DEPTH),
        .DELAY_ADDR_W     (DELAY_ADDR_W),
        .DEF_ON_LINES     (DEF_ON_LINES),
        .DEF_OFF_LINES    (DEF_OFF_LINES)
    ) u_rear_core (
        .clk_40m              (clk_40m),
        .rst_n                (rst_n),
        .merge_mode           (cfg_merge_mode),
        .failsafe_front_zero  (cfg_failsafe_front_zero),
        .force_ejector_off    (force_off_sync || cfg_soft_force_off),
        .defect_thresh        (cfg_defect_thresh),
        .flight_delay_lines   (cfg_flight_delay_lines),
        .pulse_on_lines       (cfg_pulse_on_lines),
        .close_guard_lines    (cfg_close_guard_lines),
        .pix_valid            (pix_valid),
        .pix_data_4tap        (pix_data_4tap),
        .ext_data_valid       (1'b0),
        .ext_defect_63b       (63'd0),
        .ext_exp_data         (48'd0),
        .cam_line_trig        (cam_line_trig),
        .sync_rs485_rxd       (sync_rs485_rxd),
        .data_rs485_txd       (data_rs485_txd),
        .data_rs485_dir       (data_rs485_dir),
        .data_rs485_rxd       (data_rs485_rxd),
        .ejector_out          (ejector_out),
        .ejector_update_pulse (ejector_update_pulse),
        .sync_running         (sync_running),
        .sync_lost_err        (sync_lost_err),
        .comm_ok              (comm_ok),
        .merged_defect_lat    (merged_defect_lat),
        .merged_valid         (merged_valid),
        .rx_ok_cnt            (rx_ok_cnt),
        .rx_err_cnt           (rx_err_cnt),
        .rx_timeout_cnt       (rx_timeout_cnt)
    );

endmodule
