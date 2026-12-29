`timescale 1ns / 1ps

module tb_manchester;
    reg  clk_tx = 0;
    reg  clk_rx = 0;
    reg  rst_n = 0;

    // Slightly offset 40 MHz clocks (40.00 MHz TX vs 39.996 MHz RX = 100 ppm diff)
    always #12.500 clk_tx = ~clk_tx;
    always #12.501 clk_rx = ~clk_rx;

    reg  bit_valid = 0;
    reg  bit_in = 1;
    wire next_bit_req;
    wire manch_out;
    wire enc_busy;

    reg  rx_en = 1;
    reg  force_low = 0;
    wire rx_wire = force_low ? 1'b0 : manch_out;

    wire frame_start;
    wire dec_bit_valid;
    wire dec_bit_out;
    wire eof_pulse;
    wire manch_err;

    manchester_enc #(.HALF_BIT_CLKS(2)) u_enc (
        .clk          (clk_tx),
        .rst_n        (rst_n),
        .bit_valid    (bit_valid),
        .bit_in       (bit_in),
        .next_bit_req (next_bit_req),
        .manch_out    (manch_out),
        .busy         (enc_busy)
    );

    manchester_dec #(.BIT_CLKS(4)) u_dec (
        .clk         (clk_rx),
        .rst_n       (rst_n),
        .rx_en       (rx_en),
        .rx_in       (rx_wire),
        .frame_start (frame_start),
        .bit_valid   (dec_bit_valid),
        .bit_out     (dec_bit_out),
        .eof_pulse   (eof_pulse),
        .manch_err   (manch_err)
    );

    localparam integer PAYLOAD_BITS = 64;
    reg [7:0]  preamble = 8'hFE;
    reg [63:0] tx_vec   = 64'hA55A_00FF_1234_89AB;
    reg [63:0] rx_vec;
    integer    rx_idx;
    reg        seen_sof;
    reg        seen_eof;
    reg        seen_err;
    integer    err_cnt = 0;

    always @(posedge clk_rx) begin
        if (frame_start) begin
            seen_sof = 1'b1;
            rx_idx   = PAYLOAD_BITS - 1;
            rx_vec   = 64'd0;
        end
        if (dec_bit_valid) begin
            if (rx_idx >= 0) begin
                rx_vec[rx_idx] = dec_bit_out;
                rx_idx = rx_idx - 1;
            end
        end
        if (eof_pulse) seen_eof = 1'b1;
        if (manch_err) seen_err = 1'b1;
    end

    task send_frame;
        input [63:0] data;
        integer k;
        begin
            @(negedge clk_tx);
            bit_in    = preamble[7];
            bit_valid = 1'b1;
            for (k = 6; k >= 0; k = k - 1) begin
                @(posedge clk_tx);
                while (!next_bit_req) @(posedge clk_tx);
                @(negedge clk_tx);
                bit_in = preamble[k];
            end
            for (k = 63; k >= 0; k = k - 1) begin
                @(posedge clk_tx);
                while (!next_bit_req) @(posedge clk_tx);
                @(negedge clk_tx);
                bit_in = data[k];
            end
            @(posedge clk_tx);
            while (!next_bit_req) @(posedge clk_tx);
            @(negedge clk_tx);
            bit_valid = 1'b0;
            wait (!enc_busy);
            #400;
        end
    endtask

    initial begin
        seen_sof = 0; seen_eof = 0; seen_err = 0;
        rst_n = 0;
        #100;
        rst_n = 1;
        #200;

        // Test 1: 64-bit mixed pattern across 100 ppm async clocks
        send_frame(64'hA55A_00FF_1234_89AB);
        if (!seen_sof || !seen_eof || seen_err || (rx_vec !== 64'hA55A_00FF_1234_89AB)) begin
            $display("FAIL Test1: sof=%b eof=%b err=%b rx=0x%016h", seen_sof, seen_eof, seen_err, rx_vec);
            err_cnt = err_cnt + 1;
        end else begin
            $display("PASS Test1: 64-bit Manchester decode matched (0x%016h)", rx_vec);
        end

        // Test 2: All zeros and all ones boundary stress
        seen_sof = 0; seen_eof = 0; seen_err = 0;
        send_frame(64'h0000_0000_FFFF_FFFF);
        if (!seen_sof || !seen_eof || seen_err || (rx_vec !== 64'h0000_0000_FFFF_FFFF)) begin
            $display("FAIL Test2: sof=%b eof=%b err=%b rx=0x%016h", seen_sof, seen_eof, seen_err, rx_vec);
            err_cnt = err_cnt + 1;
        end else begin
            $display("PASS Test2: All-0/All-1 stress decode matched (0x%016h)", rx_vec);
        end

        // Test 3: Bus stuck LOW error mid-frame
        seen_sof = 0; seen_eof = 0; seen_err = 0;
        fork
            send_frame(64'hFFFF_FFFF_FFFF_FFFF);
            begin
                #1500;
                force_low = 1'b1;
                #400;
                force_low = 1'b0;
            end
        join
        if (!seen_err) begin
            $display("FAIL Test3: Stuck-low Manchester error not flagged!");
            err_cnt = err_cnt + 1;
        end else begin
            $display("PASS Test3: Stuck-low Manchester error flagged cleanly");
        end

        if (err_cnt == 0) $display("TB_MANCHESTER: ALL TESTS PASSED");
        else $fatal(1, "TB_MANCHESTER FAILED with %0d errors", err_cnt);
        $finish;
    end
endmodule
