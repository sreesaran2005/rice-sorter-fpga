#===============================================================================
# PROVISIONAL XDC TEMPLATE - REAR FPGA BOARD WRAPPER (rear_board_wrapper)
# STATUS: PROVISIONAL TEMPLATE - DO NOT USE FOR HARDWARE BITSTREAM GENERATION
#   - FPGA part/package (HW-01), speed grade (HW-02), VCCO (HW-03) are PENDING.
#   - Camera I/O timing & electrical standard (HW-04..HW-07) are PENDING.
#   - RS-485 transceiver/isolation timing skew (HW-08..HW-09) is PENDING.
#   - Solenoid driver polarity, isolation & PSU specs (HW-10..HW-12) are PENDING.
#   - Physical PACKAGE_PIN locations MUST remain unassigned until PCB/SoM lock.
#===============================================================================

# 1. System Clock Constraints (40.000 MHz XO, <= +/-50 ppm)
create_clock -period 25.000 -name clk_40m -waveform {0.000 12.500} [get_ports clk_40m]
set_clock_uncertainty -setup 0.300 [get_clocks clk_40m]
set_clock_uncertainty -hold  0.150 [get_clocks clk_40m]

# 2. Asynchronous Reset & Hardware E-Stop Interlock
set_false_path -from [get_ports rst_n]
set_false_path -from [get_ports force_ejector_off]

# 3. SPI Configuration & Telemetry Bus (<= 4 MHz, 2-FF oversampled in clk_40m)
set_false_path -from [get_ports {spi_cs_n spi_sck spi_mosi}]
set_false_path -to   [get_ports spi_miso]

# 4. 5m RS-485 Link Interfaces (SYNC_DIFF RX, DATA_DIFF Half-Duplex)
set_false_path -from [get_ports {sync_rs485_rxd data_rs485_rxd}]
# Placeholders for RS-485 ACK TX timing once PHY t_pd known (PENDING HW-08)
# set_output_delay -clock clk_40m -max <TBD> [get_ports {data_rs485_txd data_rs485_dir}]
# set_output_delay -clock clk_40m -min <TBD> [get_ports {data_rs485_txd data_rs485_dir}]
set_false_path -to [get_ports {data_rs485_txd data_rs485_dir}]

# 5. 63-Channel Solenoid Driver Outputs & Hardware Enable Interlock
# Updated simultaneously by registered outputs (ms-scale pneumatic valves)
set_false_path -to [get_ports {ejector_out[*] hw_drv_en}]
set_false_path -to [get_ports {sync_running sync_lost_err comm_ok}]

# 6. Camera Interface Timing Placeholders (PENDING HW-04..HW-07)
# Replace placeholders once Rear camera sensor/deserializer timings are confirmed:
# set_input_delay  -clock clk_40m -max <TBD> [get_ports {pix_valid pix_data_4tap[*]}]
# set_input_delay  -clock clk_40m -min <TBD> [get_ports {pix_valid pix_data_4tap[*]}]
# set_output_delay -clock clk_40m -max <TBD> [get_ports cam_line_trig]
# set_output_delay -clock clk_40m -min <TBD> [get_ports cam_line_trig]

#-------------------------------------------------------------------------------
# 7. PENDING PACKAGE PINS, IOSTANDARDs & BANK CONFIG (DO NOT UNCOMMENT EARLY)
#-------------------------------------------------------------------------------
# Mandatory pre-configuration pull-down protection rule for 63 ejectors:
# Tie physical PUDC_B pin HIGH to VCCO_0 so internal pull-ups stay disabled
# during power-up/configuration while external 10k pull-downs hold valves OFF.
# set_property CFGBVS         <PENDING_VCCO_OR_GND> [current_design]
# set_property CONFIG_VOLTAGE <PENDING_3V3_OR_2V5>  [current_design]
#
# set_property PACKAGE_PIN <PENDING> [get_ports clk_40m]        ;# Must be MRCC/SRCC
# set_property IOSTANDARD  <PENDING> [get_ports clk_40m]
# set_property PACKAGE_PIN <PENDING> [get_ports rst_n]
# set_property IOSTANDARD  <PENDING> [get_ports rst_n]
#
# RS-485 Bank (3.3V HR VCCO preferred, PENDING HW-03/HW-08):
# set_property PACKAGE_PIN <PENDING> [get_ports sync_rs485_rxd]
# set_property PACKAGE_PIN <PENDING> [get_ports data_rs485_txd]
# set_property PACKAGE_PIN <PENDING> [get_ports data_rs485_dir]
# set_property PACKAGE_PIN <PENDING> [get_ports data_rs485_rxd]
# set_property IOSTANDARD  <PENDING> [get_ports {sync_rs485_rxd data_rs485_*}]
#
# Camera Bank (3.3V / 2.5V LVDS_25 / 1.8V Sub-LVDS, PENDING HW-03..HW-07):
# set_property PACKAGE_PIN <PENDING> [get_ports {pix_data_4tap[*]}]
# set_property PACKAGE_PIN <PENDING> [get_ports pix_valid]
# set_property PACKAGE_PIN <PENDING> [get_ports cam_line_trig]
# set_property IOSTANDARD  <PENDING> [get_ports {pix_data_4tap[*] pix_valid cam_line_trig}]
#
# Ejector Banks (63 outputs split across 2 contiguous 50-pin HR banks, PENDING HW-01/HW-03/HW-10):
# set_property PACKAGE_PIN <PENDING> [get_ports {ejector_out[31:0]}]   ;# Bank A (32 ch)
# set_property PACKAGE_PIN <PENDING> [get_ports {ejector_out[62:32]}]  ;# Bank B (31 ch)
# set_property PACKAGE_PIN <PENDING> [get_ports {force_ejector_off hw_drv_en}]
# set_property IOSTANDARD  <PENDING> [get_ports {ejector_out[*] force_ejector_off hw_drv_en}]
#
# SPI & Status LEDs (3.3V HR preferred, PENDING HW-03):
# set_property PACKAGE_PIN <PENDING> [get_ports {spi_cs_n spi_sck spi_mosi spi_miso}]
# set_property PACKAGE_PIN <PENDING> [get_ports {sync_running sync_lost_err comm_ok}]
# set_property IOSTANDARD  <PENDING> [get_ports {spi_* sync_running sync_lost_err comm_ok}]
