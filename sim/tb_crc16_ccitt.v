`timescale 1ns / 1ps

module tb_crc16_ccitt;
    reg         clk = 0;
    reg         rst_n = 0;
    reg         init = 0;
    reg         bit_en = 0;
    reg         bit_in = 0;
    wire [15:0] crc_out;
    wire        crc_ok;

    always #12.5 clk = ~clk; // 40 MHz

    crc16_ccitt dut (
        .clk     (clk),
        .rst_n   (rst_n),
        .init    (init),
        .bit_en  (bit_en),
        .bit_in  (bit_in),
        .crc_out (crc_out),
        .crc_ok  (crc_ok)
    );

    integer err_cnt = 0;

    task feed_byte;
        input [7:0] b;
        integer k;
        begin
            for (k = 7; k >= 0; k = k - 1) begin
                @(negedge clk);
                bit_en = 1'b1;
                bit_in = b[k];
                @(posedge clk);
            end
            @(negedge clk);
            bit_en = 1'b0;
        end
    endtask

    reg [7:0] test_str [0:8];
    reg [15:0] computed_crc;
    integer i;

    initial begin
        // Standard CCITT-FALSE check vector: ASCII "123456789" -> 0x29B1
        test_str[0] = "1"; test_str[1] = "2"; test_str[2] = "3";
        test_str[3] = "4"; test_str[4] = "5"; test_str[5] = "6";
        test_str[6] = "7"; test_str[7] = "8"; test_str[8] = "9";

        rst_n = 0;
        #50;
        rst_n = 1;
        @(negedge clk);
        init = 1;
        @(posedge clk);
        @(negedge clk);
        init = 0;

        for (i = 0; i < 9; i = i + 1) begin
            feed_byte(test_str[i]);
        end
        #1;
        computed_crc = crc_out;
        if (computed_crc !== 16'h29B1) begin
            $display("FAIL: CRC('123456789') = 0x%04h, expected 0x29B1", computed_crc);
            err_cnt = err_cnt + 1;
        end else begin
            $display("PASS: CRC('123456789') = 0x%04h", computed_crc);
        end

        // Feed computed CRC MSB-first -> residual must be 0x0000 (crc_ok == 1)
        feed_byte(computed_crc[15:8]);
        feed_byte(computed_crc[7:0]);
        #1;
        if (!crc_ok || crc_out !== 16'h0000) begin
            $display("FAIL: Residual CRC = 0x%04h, crc_ok=%b", crc_out, crc_ok);
            err_cnt = err_cnt + 1;
        end else begin
            $display("PASS: Residual CRC = 0x0000 (crc_ok=1)");
        end

        // Corrupt 1 bit and verify crc_ok == 0
        @(negedge clk);
        init = 1;
        @(posedge clk);
        @(negedge clk);
        init = 0;
        for (i = 0; i < 9; i = i + 1) begin
            feed_byte((i == 4) ? (test_str[i] ^ 8'h01) : test_str[i]);
        end
        feed_byte(computed_crc[15:8]);
        feed_byte(computed_crc[7:0]);
        #1;
        if (crc_ok) begin
            $display("FAIL: Single-bit error was NOT detected!");
            err_cnt = err_cnt + 1;
        end else begin
            $display("PASS: Single-bit error detected (residual 0x%04h)", crc_out);
        end

        if (err_cnt == 0) $display("TB_CRC16_CCITT: ALL TESTS PASSED");
        else $fatal(1, "TB_CRC16_CCITT FAILED with %0d errors", err_cnt);
        $finish;
    end
endmodule
