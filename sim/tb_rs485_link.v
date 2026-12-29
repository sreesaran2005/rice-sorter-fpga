`timescale 1ns / 1ps

module tb_rs485_link;
    reg clk = 0;
    reg rst_n = 0;
    always #12.5 clk = ~clk;

    reg        tx_start = 0;
    reg        tx_is_ack = 0;
    reg [7:0]  tx_ctrl = 0;
    reg [7:0]  tx_line_id = 0;
    reg [62:0] tx_defect_63b = 0;
    reg [1:0]  tx_exp_cnt = 2'b01;
    reg [47:0] tx_exp_data = 0;
    wire       tx_busy, tx_done;
    wire       rs485_txd, rs485_de;

    reg        rx_en = 1;
    reg        expect_ack = 0;
    reg        corrupt_wire = 0;
    reg        break_wire = 0;
    wire       bus_line = break_wire ? 1'b1 : (rs485_de ? (rs485_txd ^ corrupt_wire) : 1'b1);
    wire       rs485_re_n;
    wire       rx_valid, rx_crc_err, rx_frame_err;
    wire [7:0] rx_ctrl, rx_line_id;
    wire [62:0] rx_defect_63b;
    wire [1:0] rx_exp_cnt;
    wire [47:0] rx_exp_data;

    rs485_tx u_tx (
        .clk           (clk),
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
        .rs485_txd     (rs485_txd),
        .rs485_de      (rs485_de)
    );

    rs485_rx u_rx (
        .clk           (clk),
        .rst_n         (rst_n),
        .rx_en         (rx_en),
        .expect_ack    (expect_ack),
        .rs485_rxd     (bus_line),
        .rs485_re_n    (rs485_re_n),
        .rx_valid      (rx_valid),
        .rx_crc_err    (rx_crc_err),
        .rx_frame_err  (rx_frame_err),
        .rx_ctrl       (rx_ctrl),
        .rx_line_id    (rx_line_id),
        .rx_defect_63b (rx_defect_63b),
        .rx_exp_cnt    (rx_exp_cnt),
        .rx_exp_data   (rx_exp_data)
    );

    integer err_cnt = 0;
    reg got_valid, got_crc, got_ferr;

    always @(posedge clk) begin
        if (rx_valid)     got_valid <= 1'b1;
        if (rx_crc_err)   got_crc   <= 1'b1;
        if (rx_frame_err) got_ferr  <= 1'b1;
    end

    task run_fwd_test;
        input [1:0]  exp_cnt;
        input [7:0]  lid;
        input [62:0] def63;
        input [47:0] expd;
        begin
            got_valid = 0; got_crc = 0; got_ferr = 0;
            expect_ack    = 0;
            tx_is_ack     = 0;
            tx_ctrl       = {2'b01, exp_cnt, 4'b1001};
            tx_line_id    = lid;
            tx_defect_63b = def63;
            tx_exp_cnt    = exp_cnt;
            tx_exp_data   = expd;
            @(negedge clk);
            tx_start = 1;
            @(posedge clk);
            @(negedge clk);
            tx_start = 0;
            wait (tx_done);
            #500;
            if (!got_valid || got_crc || got_ferr ||
                rx_line_id !== lid || rx_defect_63b !== def63 || rx_exp_cnt !== exp_cnt) begin
                $display("FAIL Fwd(exp=%0d): valid=%b crc=%b ferr=%b lid=%0h def=%0h",
                         exp_cnt, got_valid, got_crc, got_ferr, rx_line_id, rx_defect_63b);
                err_cnt = err_cnt + 1;
            end else begin
                $display("PASS Fwd(exp=%0d): lid=0x%02h def=0x%016h exp=0x%012h",
                         exp_cnt, rx_line_id, rx_defect_63b, rx_exp_data);
            end
        end
    endtask

    initial begin
        rst_n = 0;
        #100;
        rst_n = 1;
        #100;

        // Forward frames across 0, 16, 32, and 48 expansion bits
        run_fwd_test(2'b00, 8'h11, 63'h7AAA_BBBB_CCCC_DDDD, 48'h0);
        run_fwd_test(2'b01, 8'h22, 63'h4000_0000_0000_0001, 48'hCAFE_0000_0000);
        run_fwd_test(2'b10, 8'h33, 63'h1234_5678_9ABC_DEF0, 48'hDEAD_BEEF_0000);
        run_fwd_test(2'b11, 8'h44, 63'h7FFF_FFFF_FFFF_FFFF, 48'h1122_3344_5566);

        // Reverse ACK frame
        got_valid = 0; got_crc = 0; got_ferr = 0;
        expect_ack = 1;
        tx_is_ack  = 1;
        tx_ctrl    = 8'hAD;
        tx_line_id = 8'h44;
        @(negedge clk); tx_start = 1;
        @(posedge clk); @(negedge clk); tx_start = 0;
        wait (tx_done); #400;
        if (!got_valid || rx_ctrl !== 8'hAD || rx_line_id !== 8'h44) begin
            $display("FAIL ACK: valid=%b ctrl=%02h lid=%02h", got_valid, rx_ctrl, rx_line_id);
            err_cnt = err_cnt + 1;
        end else begin
            $display("PASS ACK: ctrl=0x%02h lid=0x%02h", rx_ctrl, rx_line_id);
        end

        // CRC corruption test (flip one mid-bit during body)
        got_valid = 0; got_crc = 0; got_ferr = 0;
        expect_ack    = 0;
        tx_is_ack     = 0;
        tx_ctrl       = 8'h59;
        tx_line_id    = 8'h55;
        tx_defect_63b = 63'h0F0F_0F0F_0F0F_0F0F;
        tx_exp_cnt    = 2'b01;
        tx_exp_data   = 48'hABCD_0000_0000;
        @(negedge clk); tx_start = 1;
        @(posedge clk); @(negedge clk); tx_start = 0;
        #3000;
        corrupt_wire = 1'b1; #100; corrupt_wire = 1'b0;
        wait (tx_done); #500;
        if (!got_crc || got_valid) begin
            $display("FAIL CRC Error Injection: got_crc=%b got_valid=%b", got_crc, got_valid);
            err_cnt = err_cnt + 1;
        end else begin
            $display("PASS CRC Error Injection detected cleanly");
        end

        // Frame break / timeout test
        got_valid = 0; got_crc = 0; got_ferr = 0;
        @(negedge clk); tx_start = 1;
        @(posedge clk); @(negedge clk); tx_start = 0;
        #2500;
        break_wire = 1'b1;
        wait (tx_done); #1000;
        break_wire = 1'b0;
        if (!got_ferr || got_valid) begin
            $display("FAIL Frame Break Error: got_ferr=%b got_valid=%b", got_ferr, got_valid);
            err_cnt = err_cnt + 1;
        end else begin
            $display("PASS Frame Break / Truncation detected cleanly");
        end

        if (err_cnt == 0) $display("TB_RS485_LINK: ALL TESTS PASSED");
        else $fatal(1, "TB_RS485_LINK FAILED with %0d errors", err_cnt);
        $finish;
    end
endmodule
