//------------------------------------------------------------------------------
// Module      : front_board_wrapper_v2
// Description : Phase 3.10 Hardened Front FPGA Board Wrapper.
//               Integrates:
//               - Untouched core rtl/front/front_node_top.v
//               - Hardened spi_reg_slave_v2 (CS_N/SCK race fixed, <= 2 MHz SCK)
//               - ext_input_sync (2-FF ASYNC_REG + asymmetric debounce) on
//                 run_enable_pin, ack_enable_pin, and test_mode_pin.
//------------------------------------------------------------------------------
`timescale 1ns / 1ps

module front_board_wrapper_v2 #(
    parameter integer LINE_PERIOD_CLKS = 2240,
    parameter integer HALF_BIT_CLKS    = 2,
    parameter integer USE_PIXEL_BINNER = 1,
    parameter integer SW_DEB_CLKS      = 40000, // 1.00 ms @ 40 MHz hardware switch debounce
    parameter [7:0]   DEF_THRESH       = 8'd100,
    parameter [1:0]   DEF_EXP_CNT_CFG  = 2'd1
) (
    input  wire        clk_40m,
    input  wire        rst_n,

    input  wire        run_enable_pin,
    input  wire        ack_enable_pin,
    input  wire        test_mode_pin,

    input  wire        pix_valid,
    input  wire [31:0] pix_data_4tap,
    output wire        cam_line_trig,

    output wire        sync_rs485_txd,
    output wire        data_rs485_txd,
    output wire        data_rs485_dir,
    input  wire        data_rs485_rxd,

    output wire        sync_running,
    output wire        link_ok,
    output wire        link_fault,

    input  wire        spi_cs_n,
    input  wire        spi_sck,
    input  wire        spi_mosi,
    output wire        spi_miso
);

    wire run_en_sync;
    wire ack_en_sync;
    wire test_mode_sync;

    // run_enable_pin: debounced START (1 ms), FAST STOP (50 ns)
    ext_input_sync #(
        .RESET_VAL         (1'b0),
        .ASSERT_DEB_CLKS   (SW_DEB_CLKS),
        .DEASSERT_DEB_CLKS (1)
    ) u_sync_run_en (
        .clk      (clk_40m),
        .rst_n    (rst_n),
        .async_in (run_enable_pin),
        .sync_out (run_en_sync)
    );

    ext_input_sync #(
        .RESET_VAL         (1'b1),
        .ASSERT_DEB_CLKS   (SW_DEB_CLKS),
        .DEASSERT_DEB_CLKS (SW_DEB_CLKS)
    ) u_sync_ack_en (
        .clk      (clk_40m),
        .rst_n    (rst_n),
        .async_in (ack_enable_pin),
        .sync_out (ack_en_sync)
    );

    ext_input_sync #(
        .RESET_VAL         (1'b0),
        .ASSERT_DEB_CLKS   (SW_DEB_CLKS),
        .DEASSERT_DEB_CLKS (SW_DEB_CLKS)
    ) u_sync_test_mode (
        .clk      (clk_40m),
        .rst_n    (rst_n),
        .async_in (test_mode_pin),
        .sync_out (test_mode_sync)
    );

    reg [7:0] cfg_defect_thresh;
    reg [1:0] cfg_exp_cnt;
    reg       cfg_spi_override;
    reg       cfg_soft_run_en;
    reg       cfg_soft_ack_en;
    reg       cfg_soft_test_mode;

    wire [15:0] tx_frame_cnt;
    wire [15:0] ack_ok_cnt;
    wire [15:0] ack_err_cnt;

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

    always @(*) begin
        case (reg_addr)
            6'h00: reg_rdata = {12'd0, cfg_soft_test_mode, cfg_soft_ack_en, cfg_soft_run_en, cfg_spi_override};
            6'h01: reg_rdata = {6'd0, cfg_exp_cnt, cfg_defect_thresh};
            6'h08: reg_rdata = {10'd0, test_mode_sync, ack_en_sync, run_en_sync, link_fault, link_ok, sync_running};
            6'h09: reg_rdata = tx_frame_cnt;
            6'h0A: reg_rdata = ack_ok_cnt;
            6'h0B: reg_rdata = ack_err_cnt;
            default: reg_rdata = 16'h0000;
        endcase
    end

    wire eff_run_en    = cfg_spi_override ? (run_en_sync && cfg_soft_run_en) : run_en_sync;
    wire eff_ack_en    = cfg_spi_override ? cfg_soft_ack_en    : ack_en_sync;
    wire eff_test_mode = cfg_spi_override ? cfg_soft_test_mode : test_mode_sync;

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
