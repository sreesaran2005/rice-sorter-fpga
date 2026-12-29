`timescale 1ns / 1ps

module tb_pixel_binner_63ch;
    reg         clk = 0;
    reg         rst_n = 0;
    always #12.5 clk = ~clk;

    reg         line_start = 0;
    reg         pix_valid = 0;
    reg [31:0]  pix_data = 32'hFFFF_FFFF;
    reg [7:0]   defect_thresh = 8'd100;

    wire        defect_valid;
    wire [62:0] defect_63b;
    wire [15:0] defect_pix_cnt;

    pixel_binner_63ch dut (
        .clk            (clk),
        .rst_n          (rst_n),
        .line_start     (line_start),
        .pix_valid      (pix_valid),
        .pix_data       (pix_data),
        .defect_thresh  (defect_thresh),
        .defect_valid   (defect_valid),
        .defect_63b     (defect_63b),
        .defect_pix_cnt (defect_pix_cnt)
    );

    integer err_cnt = 0;
    integer beat, t, pix_idx;
    reg [31:0] word4;

    initial begin
        rst_n = 0; #50; rst_n = 1; #25;

        // Line 1: Defect at pixel 0 (Ch 0), pixel 65 (Ch 1), pixel 4029 (Ch 61), pixel 4030 (Ch 62), pixel 4095 (Ch 62)
        @(negedge clk);
        line_start = 1;
        @(posedge clk);
        @(negedge clk);
        line_start = 0;

        for (beat = 0; beat < 1024; beat = beat + 1) begin
            @(negedge clk);
            pix_valid = 1'b1;
            for (t = 0; t < 4; t = t + 1) begin
                pix_idx = beat * 4 + t;
                if (pix_idx == 0 || pix_idx == 65 || pix_idx == 4029 || pix_idx == 4030 || pix_idx == 4095)
                    word4[t*8 +: 8] = 8'd25;
                else
                    word4[t*8 +: 8] = 8'd210;
            end
            pix_data = word4;
            @(posedge clk);
        end
        @(negedge clk);
        pix_valid = 1'b0;

        @(posedge clk); #1;
        if (defect_63b !== ((63'd1 << 0) | (63'd1 << 1) | (63'd1 << 61) | (63'd1 << 62)) ||
            defect_pix_cnt !== 16'd5) begin
            $display("FAIL Line 1: defect_63b=0x%016h cnt=%0d", defect_63b, defect_pix_cnt);
            err_cnt = err_cnt + 1;
        end else begin
            $display("PASS Line 1: 4096-px exact boundary mapping Ch0/Ch1/Ch61/Ch62 (bad_pix=%0d)", defect_pix_cnt);
        end

        if (err_cnt == 0) $display("TB_PIXEL_BINNER_63CH: ALL TESTS PASSED");
        else $fatal(1, "TB_PIXEL_BINNER_63CH FAILED");
        $finish;
    end
endmodule
