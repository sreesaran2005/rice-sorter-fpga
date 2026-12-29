//------------------------------------------------------------------------------
// Module      : ext_input_sync
// Description : Phase 3.10 Dual-Stage ASYNC_REG Synchronizer + Asymmetric
//               Switch Debounce Filter for external mechanical/PLC inputs.
//               Allows instant fail-safe assertion (ASSERT_DEB_CLKS = 1 -> 2 clk
//               = 50 ns latency after 2-FF sync) while debouncing release or
//               normal control transitions against contact bounce.
//------------------------------------------------------------------------------
`timescale 1ns / 1ps

module ext_input_sync #(
    parameter [0:0]   RESET_VAL         = 1'b0,
    parameter integer ASSERT_DEB_CLKS   = 1,     // Cycles stable high before out=1 (1=fastest)
    parameter integer DEASSERT_DEB_CLKS = 40000  // Cycles stable low before out=0 (40000 = 1 ms @ 40 MHz)
) (
    input  wire clk,
    input  wire rst_n,
    input  wire async_in,
    output reg  sync_out
);

    (* ASYNC_REG = "TRUE" *) reg [1:0] sync_ff;
    wire synced = sync_ff[1];

    reg [15:0] deb_cnt;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sync_ff  <= {2{RESET_VAL}};
            sync_out <= RESET_VAL;
            deb_cnt  <= 16'd0;
        end else begin
            sync_ff <= {sync_ff[0], async_in};

            if (synced == sync_out) begin
                deb_cnt <= 16'd0;
            end else if (synced == 1'b1) begin
                if (ASSERT_DEB_CLKS <= 1 || (deb_cnt + 16'd1 >= ASSERT_DEB_CLKS[15:0])) begin
                    sync_out <= 1'b1;
                    deb_cnt  <= 16'd0;
                end else begin
                    deb_cnt <= deb_cnt + 16'd1;
                end
            end else begin
                if (DEASSERT_DEB_CLKS <= 1 || (deb_cnt + 16'd1 >= DEASSERT_DEB_CLKS[15:0])) begin
                    sync_out <= 1'b0;
                    deb_cnt  <= 16'd0;
                end else begin
                    deb_cnt <= deb_cnt + 16'd1;
                end
            end
        end
    end

endmodule
