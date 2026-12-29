//------------------------------------------------------------------------------
// Module      : spi_reg_slave_v2
// Description : Hardened Phase 3.10 single-clock-domain (40 MHz) SPI Mode-0
//               register slave fixing the Phase 3.9 CS_N/SCK pipeline skew bug
//               and locking transactions after 24 SCK edges.
//
//               Key Hardening vs. spi_reg_slave.v:
//               1) 3-stage sck_sync + 2-stage cs_sync with frame_reset gated by
//                  (cs_sync[1] && !sck_rising) so a fast CS_N deassertion (>= 5 ns
//                  after the 24th SCK rising edge) NEVER drops the final write bit.
//               2) 2-stage mosi_sync aligned identically with sck_sync[1] sampling.
//               3) Saturating frame_done guard (>24 SCK edges within one CS_N=0
//                  window cannot wrap bit_cnt or corrupt registers).
//               4) Active-HIGH spi_miso_oe output enable for optional tri-state
//                  shared SPI MISO buses.
//               5) Provisional maximum SCK limit: <= 2.0 MHz @ 40 MHz clk_40m
//                  (provides >= 150 ns MISO setup headroom after FPGA T_co & PCB).
//------------------------------------------------------------------------------
`timescale 1ns / 1ps

module spi_reg_slave_v2 (
    input  wire        clk,
    input  wire        rst_n,

    // Physical SPI Mode-0 Interface (CPOL=0, CPHA=0, provisional max SCK = 2.0 MHz)
    input  wire        spi_cs_n,
    input  wire        spi_sck,
    input  wire        spi_mosi,
    output reg         spi_miso,
    output wire        spi_miso_oe,

    // Internal Parallel Register Bus (clk_40m domain)
    output reg         reg_we,
    output reg  [5:0]  reg_addr,
    output reg  [15:0] reg_wdata,
    input  wire [15:0] reg_rdata
);

    (* ASYNC_REG = "TRUE" *) reg [1:0] cs_sync;
    (* ASYNC_REG = "TRUE" *) reg [2:0] sck_sync;
    (* ASYNC_REG = "TRUE" *) reg [1:0] mosi_sync;

    wire sck_rising  = (sck_sync[2:1] == 2'b01);
    wire sck_falling = (sck_sync[2:1] == 2'b10);
    wire mosi_s      = mosi_sync[1];

    // Hold frame active until BOTH CS_N is synchronized HIGH AND any coincident
    // sck_rising edge captured before/with CS_N rise has been processed.
    wire frame_reset = cs_sync[1] && !sck_rising;
    assign spi_miso_oe = !cs_sync[1];

    reg [4:0]  bit_cnt;
    reg        frame_done;
    reg        rw_is_write;
    reg [15:0] rx_shift;
    reg [15:0] tx_shift;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cs_sync     <= 2'b11;
            sck_sync    <= 3'b000;
            mosi_sync   <= 2'b00;
            bit_cnt     <= 5'd0;
            frame_done  <= 1'b0;
            rw_is_write <= 1'b0;
            reg_we      <= 1'b0;
            reg_addr    <= 6'd0;
            reg_wdata   <= 16'd0;
            rx_shift    <= 16'd0;
            tx_shift    <= 16'd0;
            spi_miso    <= 1'b0;
        end else begin
            cs_sync   <= {cs_sync[0], spi_cs_n};
            sck_sync  <= {sck_sync[1:0], spi_sck};
            mosi_sync <= {mosi_sync[0], spi_mosi};
            reg_we    <= 1'b0;

            if (frame_reset) begin
                bit_cnt     <= 5'd0;
                frame_done  <= 1'b0;
                rw_is_write <= 1'b0;
                spi_miso    <= 1'b0;
            end else begin
                if (sck_rising && !frame_done) begin
                    rx_shift <= {rx_shift[14:0], mosi_s};

                    if (bit_cnt == 5'd0) begin
                        rw_is_write <= mosi_s;
                    end else if (bit_cnt == 5'd7) begin
                        reg_addr <= {rx_shift[4:0], mosi_s};
                    end else if (bit_cnt == 5'd23) begin
                        if (rw_is_write) begin
                            reg_wdata <= {rx_shift[14:0], mosi_s};
                            reg_we    <= 1'b1;
                        end
                        frame_done <= 1'b1; // Lock out trailing glitch/extra clocks
                    end

                    bit_cnt <= bit_cnt + 5'd1;
                end

                if (sck_falling && !frame_done) begin
                    if (bit_cnt == 5'd8) begin
                        tx_shift <= reg_rdata;
                        spi_miso <= reg_rdata[15];
                    end else if (bit_cnt > 5'd8 && bit_cnt < 5'd24) begin
                        tx_shift <= {tx_shift[14:0], 1'b0};
                        spi_miso <= tx_shift[14];
                    end else begin
                        spi_miso <= 1'b0;
                    end
                end
            end
        end
    end

endmodule
