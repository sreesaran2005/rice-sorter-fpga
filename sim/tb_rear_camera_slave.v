`timescale 1ns / 1ps

module tb_rear_camera_slave;
    reg clk = 0;
    reg rst_n = 0;
    always #12.5 clk = ~clk;

    reg        sync_running = 0;
    reg        line_start_pulse = 0;
    reg        line_end_pulse = 0;
    reg [7:0]  line_id = 0;
    reg        sync_lost_err = 0;
    reg        cam_data_valid = 0;
    reg [62:0] cam_defect_63b = 0;
    reg [47:0] cam_exp_data = 0;
    reg        rx_valid = 0, rx_crc_err = 0, rx_frame_err = 0;
    reg [7:0]  rx_ctrl = 0, rx_line_id = 0;
    reg [62:0] rx_defect_63b = 0;
    reg [47:0] rx_exp_data = 0;
    reg        tx_done = 0;

    wire       cam_line_trig, rx_en, rx_expect_ack, tx_start, tx_is_ack;
    wire [7:0] tx_ctrl, tx_line_id;
    wire       buf_line_clear, buf_front_we, buf_rear_we;
    wire [62:0] buf_front_defect, buf_rear_defect;
    wire [47:0] buf_front_exp, buf_rear_exp;
    wire       slave_ready, comm_ok;
    wire [15:0] rx_ok_cnt, rx_err_cnt, rx_timeout_cnt, line_mismatch_cnt;

    rear_camera_slave #(.TURNAROUND_CLKS(4), .RX_TIMEOUT_CLKS(50)) dut (
        .clk               (clk),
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
        .line_mismatch_cnt (line_mismatch_cnt)
    );

    integer err_cnt = 0;

    initial begin
        rst_n = 0; #50; rst_n = 1; #25;
        sync_running = 1;

        // 1. Valid reception + matching line ID -> ACK (0xA*)
        @(negedge clk); line_id = 8'h10; line_start_pulse = 1;
        @(posedge clk); @(negedge clk); line_start_pulse = 0;
        #50;
        @(negedge clk); cam_defect_63b = 63'h0001; cam_data_valid = 1;
        @(posedge clk); @(negedge clk); cam_data_valid = 0;
        #50;
        @(negedge clk);
        rx_ctrl = 8'h59; rx_line_id = 8'h10; rx_defect_63b = 63'h0002; rx_valid = 1;
        @(posedge clk); @(negedge clk); rx_valid = 0;
        wait (tx_start);
        if (tx_ctrl[7:4] !== 4'hA || !comm_ok || rx_ok_cnt !== 16'd1) begin
            $display("FAIL Valid RX ACK: tx_ctrl=%02h comm_ok=%b", tx_ctrl, comm_ok);
            err_cnt = err_cnt + 1;
        end else $display("PASS Rear Slave valid RX + ACK generation");
        @(negedge clk); tx_done = 1; @(posedge clk); @(negedge clk); tx_done = 0;

        // 2. CRC error -> NACK (0x5*)
        @(negedge clk); line_id = 8'h11; line_start_pulse = 1;
        @(posedge clk); @(negedge clk); line_start_pulse = 0;
        #50;
        @(negedge clk); rx_crc_err = 1; @(posedge clk); @(negedge clk); rx_crc_err = 0;
        wait (tx_start);
        if (tx_ctrl[7:4] !== 4'h5 || rx_err_cnt !== 16'd1) begin
            $display("FAIL CRC NACK: tx_ctrl=%02h err_cnt=%0d", tx_ctrl, rx_err_cnt);
            err_cnt = err_cnt + 1;
        end else $display("PASS Rear Slave CRC error NACK generation");
        @(negedge clk); tx_done = 1; @(posedge clk); @(negedge clk); tx_done = 0;

        // 3. RX timeout
        @(negedge clk); line_id = 8'h12; line_start_pulse = 1;
        @(posedge clk); @(negedge clk); line_start_pulse = 0;
        #1600;
        if (rx_timeout_cnt !== 16'd1) begin
            $display("FAIL RX timeout count=%0d", rx_timeout_cnt);
            err_cnt = err_cnt + 1;
        end else $display("PASS Rear Slave RX timeout handled cleanly");

        if (err_cnt == 0) $display("TB_REAR_CAMERA_SLAVE: ALL TESTS PASSED");
        else $fatal(1, "TB_REAR_CAMERA_SLAVE FAILED");
        $finish;
    end
endmodule
