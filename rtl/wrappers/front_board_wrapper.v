//------------------------------------------------------------------------------
// Module      : front_board_wrapper
// Description : Provisional Phase 3.8 board-level wrapper for Front FPGA.
//               Wraps unmodified front_node_top with a 40 MHz single-domain
//               SPI configuration/telemetry register bank and board-safe
//               pin mapping (50 physical user I/Os vs. 216 raw RTL ports).
//------------------------------------------------------------------------------
`timescale 1ns / 1ps

module front_board_wrapper #(
    parameter integer LINE_PERIOD_CLKS = 2240,
    parameter integer HALF_BIT_CLKS    = 2,
    parameter integer USE_PIXEL_BINNER = 1,
    parameter [7:0]   DEF_THRESH       = 8'd100,
    parameter [1:0]   DEF_EXP_CNT_CFG  = 2'd1
) (
    input  wire        clk_40m,
    input  wire        rst_n,

    // Board Control Pins (combined safely with optional SPI overrides)
    input  wire        run_enable_pin,
    input  wire        ack_enable_pin,
    input  wire        test_mode_pin,

    // 4-Tap Camera Physical Interface (width/standard PENDING HW-04..07)
    input  wire        pix_valid,
    input  wire [31:0] pix_data_4tap,
    output wire        cam_line_trig,

    // 5m RS-485 Physical Interface (SYNC_DIFF TX + DATA_DIFF Half-Duplex)
    output wire        sync_rs485_txd,
    output wire        data_rs485_txd,
    output wire        data_rs485_dir,
    input  wire        data_rs485_rxd,

    // Board Status LEDs / PLC Flags
    output wire        sync_running,
    output wire        link_ok,
    output wire        link_fault,

    // 4-Wire Board Control & Telemetry SPI Bus (SCK <= 4 MHz)
    input  wire        spi_cs_n,
    input  wire        spi_sck,
    input  wire        spi_mosi,
    output wire        spi_miso
);

    // Internal Configuration Registers (reset to safe operational defaults)
    reg [7:0] cfg_defect_thresh;
    reg [1:0] cfg_exp_cnt;
    reg       cfg_spi_override;
    reg       cfg_soft_run_en;
    reg       cfg_soft_ack_en;
    reg       cfg_soft_test_mode;

    // Telemetry wires from untouched front_node_top
    wire [15:0] tx_frame_cnt;
    wire [15:0] ack_ok_cnt;
    wire [15:0] ack_err_cnt;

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

    // Register Write Logic (Addr 0x00: control, Addr 0x01: threshold/exp)
    always @(posedge clk_40m or negedge rst_n) begin
        if (!rst_n) begin
            cfg_defect_thresh  <= DEF_THRESH;
            cfg_exp_cnt        <= DEF_EXP_CNT_CFG;
            cfg_spi_override   <= 1'b0;
            cfg_soft_run_en    <= 1'b0;
            cfg_soft_ack_en    <= 1'b1;
            cfg_soft_test_mode <= 1'b0;
        end else if (reg_we) begin
            case (reg_addr)
                6'h00: begin
                    cfg_spi_override   <= reg_wdata[0];
                    cfg_soft_run_en    <= reg_wdata[1];
                    cfg_soft_ack_en    <= reg_wdata[2];
                    cfg_soft_test_mode <= reg_wdata[3];
                end
                6'h01: begin
                    cfg_defect_thresh  <= reg_wdata[7:0];
                    cfg_exp_cnt        <= reg_wdata[9:8];
                end
                default: ;
            endcase
        end
    end

    // Register Read Mux
    always @(*) begin
        case (reg_addr)
            6'h00: reg_rdata = {12'd0, cfg_soft_test_mode, cfg_soft_ack_en, cfg_soft_run_en, cfg_spi_override};
            6'h01: reg_rdata = {6'd0, cfg_exp_cnt, cfg_defect_thresh};
            6'h08: reg_rdata = {13'd0, link_fault, link_ok, sync_running};
            6'h09: reg_rdata = tx_frame_cnt;
            6'h0A: reg_rdata = ack_ok_cnt;
            6'h0B: reg_rdata = ack_err_cnt;
            default: reg_rdata = 16'h0000;
        endcase
    end

    // Hardware pin run_enable always safety-gates soft run_enable when override is off
    wire eff_run_en    = cfg_spi_override ? (run_enable_pin && cfg_soft_run_en) : run_enable_pin;
    wire eff_ack_en    = cfg_spi_override ? cfg_soft_ack_en    : ack_enable_pin;
    wire eff_test_mode = cfg_spi_override ? cfg_soft_test_mode : test_mode_pin;

    // Preserve untouched core RTL
    front_node_top #(
        .LINE_PERIOD_CLKS (LINE_PERIOD_CLKS),
        .HALF_BIT_CLKS    (HALF_BIT_CLKS),
        .USE_PIXEL_BINNER (USE_PIXEL_BINNER)
    ) u_front_core (
        .clk_40m        (clk_40m),
        .rst_n          (rst_n),
        .run_enable     (eff_run_en),
        .ack_enable     (eff_ack_en),
        .test_mode      (eff_test_mode),
        .exp_cnt_cfg    (cfg_exp_cnt),
        .defect_thresh  (cfg_defect_thresh),
        .pix_valid      (pix_valid),
        .pix_data_4tap  (pix_data_4tap),
        .ext_data_valid (1'b0),
        .ext_defect_63b (63'd0),
        .ext_exp_data   (48'd0),
        .cam_line_trig  (cam_line_trig),
        .sync_rs485_txd (sync_rs485_txd),
        .data_rs485_txd (data_rs485_txd),
        .data_rs485_dir (data_rs485_dir),
        .data_rs485_rxd (data_rs485_rxd),
        .sync_running   (sync_running),
        .link_ok        (link_ok),
        .link_fault     (link_fault),
        .tx_frame_cnt   (tx_frame_cnt),
        .ack_ok_cnt     (ack_ok_cnt),
        .ack_err_cnt    (ack_err_cnt)
    );

endmodule
