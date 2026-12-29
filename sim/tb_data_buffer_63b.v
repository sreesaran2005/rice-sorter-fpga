`timescale 1ns / 1ps

module tb_data_buffer_63b;
    reg         clk = 0;
    reg         rst_n = 0;
    always #12.5 clk = ~clk;

    reg [1:0]   merge_mode = 2'b00;
    reg         failsafe_front_zero = 1'b0;
    reg         line_clear = 0;
    reg         front_we = 0;
    reg [62:0]  front_defect_in = 0;
    reg [47:0]  front_exp_in = 0;
    reg         rear_we = 0;
    reg [62:0]  rear_defect_in = 0;
    reg [47:0]  rear_exp_in = 0;
    reg         line_latch_pulse = 0;

    wire [62:0] merged_defect_out;
    wire [47:0] merged_exp_out;
    wire        merged_valid;
    wire        front_present_lat, rear_present_lat;
    wire [15:0] front_miss_cnt, rear_miss_cnt;

    data_buffer_63b dut (
        .clk                 (clk),
        .rst_n               (rst_n),
        .merge_mode          (merge_mode),
        .failsafe_front_zero (failsafe_front_zero),
        .line_clear          (line_clear),
        .front_we            (front_we),
        .front_defect_in     (front_defect_in),
        .front_exp_in        (front_exp_in),
        .rear_we             (rear_we),
        .rear_defect_in      (rear_defect_in),
        .rear_exp_in         (rear_exp_in),
        .line_latch_pulse    (line_latch_pulse),
        .merged_defect_out   (merged_defect_out),
        .merged_exp_out      (merged_exp_out),
        .merged_valid        (merged_valid),
        .front_present_lat   (front_present_lat),
        .rear_present_lat    (rear_present_lat),
        .front_miss_cnt      (front_miss_cnt),
        .rear_miss_cnt       (rear_miss_cnt)
    );

    integer err_cnt = 0;

    task pulse_latch;
        begin
            @(negedge clk); line_latch_pulse = 1;
            @(posedge clk); @(negedge clk); line_latch_pulse = 0;
            #1;
        end
    endtask

    initial begin
        rst_n = 0; #50; rst_n = 1; #50;

        // 1. Test OR merge arriving at different times -> must NOT update until latch
        @(negedge clk);
        rear_we        = 1;
        rear_defect_in = 63'h0000_0000_0000_000F;
        @(posedge clk); @(negedge clk); rear_we = 0;
        #1;
        if (merged_defect_out !== 63'd0) begin
            $display("FAIL: Output changed prematurely before line_latch_pulse");
            err_cnt = err_cnt + 1;
        end

        @(negedge clk);
        front_we        = 1;
        front_defect_in = 63'h4000_0000_0000_00F0;
        front_exp_in    = 48'hABCD_1234_0000;
        @(posedge clk); @(negedge clk); front_we = 0;
        pulse_latch();
        if (merged_defect_out !== 63'h4000_0000_0000_00FF || !front_present_lat || !rear_present_lat) begin
            $display("FAIL OR merge: got %016h", merged_defect_out);
            err_cnt = err_cnt + 1;
        end else begin
            $display("PASS OR merge: 0x%016h latched simultaneously", merged_defect_out);
        end

        // 2. Test AND merge
        merge_mode = 2'b01;
        @(negedge clk);
        front_we = 1; front_defect_in = 63'h0000_0000_0000_00FF;
        rear_we  = 1; rear_defect_in  = 63'h0000_0000_0000_0F0F;
        @(posedge clk); @(negedge clk); front_we = 0; rear_we = 0;
        pulse_latch();
        if (merged_defect_out !== 63'h0000_0000_0000_000F) begin
            $display("FAIL AND merge: got %016h", merged_defect_out);
            err_cnt = err_cnt + 1;
        end else begin
            $display("PASS AND merge: 0x%016h", merged_defect_out);
        end

        // 3. Missing Front data fallback (failsafe_front_zero=0 -> keeps Rear in OR mode)
        merge_mode = 2'b00;
        failsafe_front_zero = 1'b0;
        @(negedge clk);
        rear_we = 1; rear_defect_in = 63'h1111_2222_3333_4444;
        @(posedge clk); @(negedge clk); rear_we = 0;
        pulse_latch();
        if (merged_defect_out !== 63'h1111_2222_3333_4444 || front_miss_cnt !== 16'd1) begin
            $display("FAIL Missing Front fallback: out=%016h miss=%0d", merged_defect_out, front_miss_cnt);
            err_cnt = err_cnt + 1;
        end else begin
            $display("PASS Missing Front fallback preserved Rear data (miss_cnt=%0d)", front_miss_cnt);
        end

        if (err_cnt == 0) $display("TB_DATA_BUFFER_63B: ALL TESTS PASSED");
        else $fatal(1, "TB_DATA_BUFFER_63B FAILED with %0d errors", err_cnt);
        $finish;
    end
endmodule
