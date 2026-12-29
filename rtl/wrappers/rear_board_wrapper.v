//------------------------------------------------------------------------------
// Module      : rear_board_wrapper
// Description : Provisional Phase 3.8 board-level wrapper for Rear FPGA.
//               Wraps unmodified rear_node_top with a 40 MHz single-domain SPI
//               configuration/telemetry register bank, hardware driver enable
//               interlock (hw_drv_en), and compact board pinout (112 physical
//               user I/Os vs. 372 raw RTL port bits).
//------------------------------------------------------------------------------
`timescale 1ns / 1ps

module rear_board_wrapper #(
    parameter integer LINE_PERIOD_CLKS = 2240,
    parameter integer HALF_BIT_CLKS    = 2,
    parameter integer USE_PIXEL_BINNER = 1,
    parameter integer DELAY_DEPTH      = 512,
    parameter integer DELAY_ADDR_W     = 9,
    parameter integer DEF_ON_LINES     = 125,
    parameter integer DEF_OFF_LINES    = 90,
    parameter [7:0]   DEF_THRESH       = 8'd100
) (
    input  wire        clk_40m,
    input  wire        rst_n,

    // Hardware Safety Interlock Input & Active-HIGH Driver Enable Output
    input  wire        force_ejector_off,
    output reg         hw_drv_en,

    // 4-Tap Camera Physical Interface (width/standard PENDING HW-04..07)
    input  wire        pix_valid,
    input  wire [31:0] pix_data_4tap,
    output wire        cam_line_trig,

    // 5m RS-485 Physical Interface (SYNC_DIFF RX + DATA_DIFF Half-Duplex)
    input  wire        sync_rs485_rxd,
    output wire        data_rs485_txd,
    output wire        data_rs485_dir,
    input  wire        data_rs485_rxd,

    // 63 Simultaneous Ejector Driver Outputs
    output wire [62:0] ejector_out,

    // Board Status LEDs / PLC Alarms
    output wire        sync_running,
    output wire        sync_lost_err,
    output wire        comm_ok,

    // 4-Wire Board Config & Telemetry SPI Bus (SCK <= 4 MHz)
    input  wire        spi_cs_n,
    input  wire        spi_sck,
    input  wire        spi_mosi,
    output wire        spi_miso
);

    // Internal Configuration Registers (reset to safe industrial defaults)
    reg [1:0]              cfg_merge_mode;
    reg                    cfg_failsafe_front_zero;
    reg                    cfg_soft_force_off;
    reg [7:0]              cfg_defect_thresh;
    reg [DELAY_ADDR_W-1:0] cfg_flight_delay_lines;
    reg [9:0]              cfg_pulse_on_lines;
    reg [9:0]              cfg_close_guard_lines;

    // Telemetry wires from untouched rear_node_top (latched / exposed over SPI & ILA)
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

    spi_reg_slave u_spi_regs (
        .clk       (clk_40m),
        .rst_n     (rst_n),
        .spi_cs_n  (spi_cs_n),
        .spi_sck   (spi_sck),
        .spi_mosi  (spi_mosi),
        .spi_miso  (spi_miso),
        .reg_we    (reg_we),
        .reg_addr  (reg_addr),
        .reg_wdata (reg_wdata),
        .reg_rdata (reg_rdata)
    );

    // Hardware Driver Enable (active ONLY when reset is released, E-stop clear, soft-off clear)
    always @(posedge clk_40m or negedge rst_n) begin
        if (!rst_n) begin
            hw_drv_en <= 1'b0;
        end else begin
            hw_drv_en <= !(force_ejector_off || cfg_soft_force_off || sync_lost_err);
        end
    end

    // Register Write Bank
    always @(posedge clk_40m or negedge rst_n) begin
        if (!rst_n) begin
            cfg_merge_mode          <= 2'b00; // OR merge
            cfg_failsafe_front_zero <= 1'b0;  // Rear fallback
            cfg_soft_force_off      <= 1'b0;
            cfg_defect_thresh       <= DEF_THRESH;
            cfg_flight_delay_lines  <= {DELAY_ADDR_W{1'b0}};
            cfg_pulse_on_lines      <= DEF_ON_LINES[9:0];
            cfg_close_guard_lines   <= DEF_OFF_LINES[9:0];
            merged_defect_snap      <= 63'd0;
            update_seen_flag        <= 1'b0;
        end else begin
            if (merged_valid) begin
                merged_defect_snap <= merged_defect_lat;
            end
            if (ejector_update_pulse) begin
                update_seen_flag <= 1'b1;
            end

            if (reg_we) begin
                case (reg_addr)
                    6'h00: begin
                        cfg_merge_mode          <= reg_wdata[1:0];
                        cfg_failsafe_front_zero <= reg_wdata[2];
                        cfg_soft_force_off      <= reg_wdata[3];
                        if (reg_wdata[4]) update_seen_flag <= 1'b0; // W1C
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

    // Register Read Mux
    always @(*) begin
        case (reg_addr)
            6'h00: reg_rdata = {11'd0, update_seen_flag, cfg_soft_force_off, cfg_failsafe_front_zero, cfg_merge_mode};
            6'h01: reg_rdata = {8'd0, cfg_defect_thresh};
            6'h02: reg_rdata = {{(16-DELAY_ADDR_W){1'b0}}, cfg_flight_delay_lines};
            6'h03: reg_rdata = {6'd0, cfg_pulse_on_lines};
            6'h04: reg_rdata = {6'd0, cfg_close_guard_lines};
            6'h08: reg_rdata = {11'd0, hw_drv_en, force_ejector_off, comm_ok, sync_lost_err, sync_running};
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

    // Preserve untouched core RTL
    rear_node_top #(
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
        .force_ejector_off    (force_ejector_off || cfg_soft_force_off),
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
