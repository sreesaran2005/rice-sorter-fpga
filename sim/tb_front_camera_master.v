`timescale 1ns / 1ps

module tb_front_camera_master;
    reg clk = 0;
    reg rst_n = 0;
    always #12.5 clk = ~clk;

    reg        ack_enable = 1;
    reg        sync_running = 0;
    reg        line_start_pulse = 0;
    reg        line_end_pulse = 0;
    reg [7:0]  line_id = 0;
    reg        cam_data_valid = 0;
    reg [62:0] cam_defect_63b = 0;
    reg [47:0] cam_exp_data = 0;
    reg        tx_busy = 0;
    reg        tx_done = 0;
    reg        rx_valid = 0;
    reg        rx_crc_err = 0;
    reg        rx_frame_err = 0;
    reg [7:0]  rx_ctrl = 0;
    reg [7:0]  rx_line_id = 0;

    wire       cam_line_trig, tx_start, tx_is_ack, rx_en, rx_expect_ack;
    wire [7:0] tx_ctrl, tx_line_id;
    wire [62:0] tx_defect_63b;
    wire [1:0] tx_exp_cnt;
    wire [47:0] tx_exp_data;
    wire       link_ok, link_fault;
    wire [15:0] tx_frame_cnt, ack_ok_cnt, ack_err_cnt, cam_timeout_cnt;

    front_camera_master #(
        .DATA_TIMEOUT_CLKS (40),
        .ACK_TIMEOUT_CLKS  (20),
        .MAX_CONSEC_ERR    (2)
    ) dut (
        .clk              (clk),
        .rst_n            (rst_n),
        .ack_enable       (ack_enable),
        .test_mode        (1'b0),
        .exp_cnt_cfg      (2'b01),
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
        .cam_timeout_cnt  (cam_timeout_cnt)
    );

    integer err_cnt = 0;

    initial begin
        rst_n = 0; #50; rst_n = 1; #25;
        sync_running = 1;

        // 1. Normal capture -> TX -> valid ACK
        @(negedge clk); line_id = 8'h07; line_start_pulse = 1;
        @(posedge clk); @(negedge clk); line_start_pulse = 0;
        #50;
        @(negedge clk); cam_defect_63b = 63'h1234_5678_9ABC_DEF1; cam_data_valid = 1;
        @(posedge clk); @(negedge clk); cam_data_valid = 0;
        wait (tx_start);
        if (tx_defect_63b !== 63'h1234_5678_9ABC_DEF1 || tx_line_id !== 8'h07) begin
            $display("FAIL TX payload mismatch"); err_cnt = err_cnt + 1;
        end
        #100;
        @(negedge clk); tx_done = 1; @(posedge clk); @(negedge clk); tx_done = 0;
        wait (rx_en);
        #50;
        @(negedge clk); rx_ctrl = 8'hAD; rx_line_id = 8'h07; rx_valid = 1;
        @(posedge clk); @(negedge clk); rx_valid = 0;
        #50;
        if (!link_ok || ack_ok_cnt !== 16'd1) begin
            $display("FAIL Normal ACK check"); err_cnt = err_cnt + 1;
        end else $display("PASS Front Master normal line + ACK");

        // 2. Camera timeout + consecutive ACK timeout -> link_fault
        repeat (2) begin
            @(negedge clk); line_id = line_id + 1; line_start_pulse = 1;
            @(posedge clk); @(negedge clk); line_start_pulse = 0;
            wait (tx_start);
            #50;
            @(negedge clk); tx_done = 1; @(posedge clk); @(negedge clk); tx_done = 0;
            wait (rx_en);
            #700; // exceed ACK_TIMEOUT_CLKS=20
        end
        if (!link_fault || cam_timeout_cnt !== 16'd2 || ack_err_cnt !== 16'd2) begin
            $display("FAIL Fault/Timeout check: fault=%b cam_to=%0d ack_err=%0d",
                     link_fault, cam_timeout_cnt, ack_err_cnt);
            err_cnt = err_cnt + 1;
        end else $display("PASS Front Master camera timeout & link_fault escalation");

        if (err_cnt == 0) $display("TB_FRONT_CAMERA_MASTER: ALL TESTS PASSED");
        else $fatal(1, "TB_FRONT_CAMERA_MASTER FAILED");
        $finish;
    end
endmodule
