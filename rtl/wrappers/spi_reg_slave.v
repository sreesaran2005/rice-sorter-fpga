//------------------------------------------------------------------------------
// Module      : spi_reg_slave
// Description : Lightweight single-clock-domain (40 MHz oversampled) SPI Mode-0
//               register interface slave for Phase 3.8 board wrappers.
//               Supports 16-bit transactions:
//                 Bit[15]   : 1 = Write, 0 = Read
//                 Bits[14:8]: 7-bit register byte/word address
//                 Bits[7:0] : Write data (during Write) / Read data returned
//                             on MISO during subsequent 8 SCK cycles (or same
//                             frame in fixed 24-bit [CMD(8)|ADDR(8)|DATA(16)]).
//               Uses a clean 24-bit SPI frame (SCK <= 4 MHz):
//                 Byte 0 [23:16]: {rw_bit(1), 1'b0, addr[5:0]} (rw_bit: 1=Write, 0=Read)
//                 Bytes 1-2 [15:0]: 16-bit WDATA on MOSI / 16-bit RDATA on MISO
//               Zero async CDC clocks: SCK/CS_N/MOSI are 2-FF synced to clk_40m.
//------------------------------------------------------------------------------
`timescale 1ns / 1ps

module spi_reg_slave (
    input  wire        clk,
    input  wire        rst_n,

    // Physical 4-wire SPI pins (Mode 0: CPOL=0, CPHA=0, SCK <= 4 MHz @ 40 MHz)
    input  wire        spi_cs_n,
    input  wire        spi_sck,
    input  wire        spi_mosi,
    output reg         spi_miso,

    // Internal parallel register bus (clk domain)
    output reg         reg_we,
    output reg  [5:0]  reg_addr,
    output reg  [15:0] reg_wdata,
    input  wire [15:0] reg_rdata
);

    // 3-stage / 2-stage synchronizers to avoid metastability on clk_40m
    reg [2:0] cs_sync;
    reg [2:0] sck_sync;
    reg [1:0] mosi_sync;

    wire cs_active  = !cs_sync[1];
    wire sck_rising = (sck_sync[2:1] == 2'b01);
    wire sck_falling= (sck_sync[2:1] == 2'b10);
    wire mosi_s     = mosi_sync[1];

    reg [4:0]  bit_cnt;
    reg        rw_is_write;
    reg [15:0] rx_shift;
    reg [15:0] tx_shift;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cs_sync     <= 3'b111;
            sck_sync    <= 3'b000;
            mosi_sync   <= 2'b00;
            bit_cnt     <= 5'd0;
            rw_is_write <= 1'b0;
            reg_we      <= 1'b0;
            reg_addr    <= 6'd0;
            reg_wdata   <= 16'd0;
            rx_shift    <= 16'd0;
            tx_shift    <= 16'd0;
            spi_miso    <= 1'b0;
        end else begin
            cs_sync   <= {cs_sync[1:0], spi_cs_n};
            sck_sync  <= {sck_sync[1:0], spi_sck};
            mosi_sync <= {mosi_sync[0], spi_mosi};
            reg_we    <= 1'b0;

            if (!cs_active) begin
                bit_cnt     <= 5'd0;
                rw_is_write <= 1'b0;
                spi_miso    <= 1'b0;
            end else begin
                if (sck_rising) begin
                    rx_shift <= {rx_shift[14:0], mosi_s};

                    if (bit_cnt == 5'd0) begin
                        rw_is_write <= mosi_s;
                    end else if (bit_cnt == 5'd7) begin
                        // Capture 6-bit address at end of header byte
                        reg_addr <= {rx_shift[4:0], mosi_s};
                    end else if (bit_cnt == 5'd23) begin
                        if (rw_is_write) begin
                            reg_wdata <= {rx_shift[14:0], mosi_s};
                            reg_we    <= 1'b1;
                        end
                    end

                    bit_cnt <= bit_cnt + 5'd1;
                end

                // Load combinational reg_rdata right after bit 7 capture (at falling edge of bit 7 or bit_cnt==8 pre-shift)
                if (sck_falling) begin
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
