#===============================================================================
# PROVISIONAL XDC TEMPLATE - FRONT FPGA BOARD WRAPPER (front_board_wrapper)
# STATUS: PROVISIONAL TEMPLATE - DO NOT USE FOR HARDWARE BITSTREAM GENERATION
#   - FPGA part/package (HW-01), speed grade (HW-02), VCCO (HW-03) are PENDING.
#   - Camera I/O timing & electrical standard (HW-04..HW-07) are PENDING.
#   - RS-485 transceiver/isolation timing skew (HW-08..HW-09) is PENDING.
#   - Physical PACKAGE_PIN locations MUST remain unassigned until PCB/SoM lock.
#===============================================================================

# 1. System Clock Constraints (40.000 MHz XO, <= +/-50 ppm)
create_clock -period 25.000 -name clk_40m -waveform {0.000 12.500} [get_ports clk_40m]
# Optional uncertainty placeholder (refine once jitter/MMCM specs known)
set_clock_uncertainty -setup 0.300 [get_clocks clk_40m]
set_clock_uncertainty -hold  0.150 [get_clocks clk_40m]

# 2. Asynchronous Reset & Control Inputs (2-FF synced or manual switches)
set_false_path -from [get_ports rst_n]
set_false_path -from [get_ports {run_enable_pin ack_enable_pin test_mode_pin}]

# 3. SPI Configuration & Telemetry Bus (<= 4 MHz, 2-FF oversampled in clk_40m)
set_false_path -from [get_ports {spi_cs_n spi_sck spi_mosi}]
set_false_path -to   [get_ports spi_miso]

# 4. 5m RS-485 Link Interfaces (SYNC_DIFF TX, DATA_DIFF Half-Duplex)
# RX input is internally 2-FF synchronized in manchester_dec
set_false_path -from [get_ports data_rs485_rxd]
# Placeholders for RS-485 TX output timing once PHY t_pd & board delay known (PENDING HW-08)
# set_output_delay -clock clk_40m -max <TBD> [get_ports {sync_rs485_txd data_rs485_txd data_rs485_dir}]
# set_output_delay -clock clk_40m -min <TBD> [get_ports {sync_rs485_txd data_rs485_txd data_rs485_dir}]
set_false_path -to [get_ports {sync_rs485_txd data_rs485_txd data_rs485_dir}]

# 5. Status LEDs / PLC Diagnostic Outputs
set_false_path -to [get_ports {sync_running link_ok link_fault}]

# 6. Camera Interface Timing Placeholders (PENDING HW-04..HW-07)
# Replace false_path placeholders with exact sensor/deserializer t_co / t_su values:
# set_input_delay  -clock clk_40m -max <TBD> [get_ports {pix_valid pix_data_4tap[*]}]
# set_input_delay  -clock clk_40m -min <TBD> [get_ports {pix_valid pix_data_4tap[*]}]
# set_output_delay -clock clk_40m -max <TBD> [get_ports cam_line_trig]
# set_output_delay -clock clk_40m -min <TBD> [get_ports cam_line_trig]

#-------------------------------------------------------------------------------
# 7. PENDING PACKAGE PINS, IOSTANDARDs & BANK CONFIG (DO NOT UNCOMMENT EARLY)
#-------------------------------------------------------------------------------
# set_property CFGBVS         <PENDING_VCCO_OR_GND> [current_design]
# set_property CONFIG_VOLTAGE <PENDING_3V3_OR_2V5>  [current_design]
# set_property BITSTREAM.CONFIG.UNUSEDPIN Pullnone [current_design]
#
# set_property PACKAGE_PIN <PENDING> [get_ports clk_40m]        ;# Must be MRCC/SRCC
# set_property IOSTANDARD  <PENDING> [get_ports clk_40m]
# set_property PACKAGE_PIN <PENDING> [get_ports rst_n]
# set_property IOSTANDARD  <PENDING> [get_ports rst_n]
#
# RS-485 Bank (3.3V HR VCCO preferred, PENDING HW-03/HW-08):
# set_property PACKAGE_PIN <PENDING> [get_ports sync_rs485_txd]
# set_property PACKAGE_PIN <PENDING> [get_ports data_rs485_txd]
# set_property PACKAGE_PIN <PENDING> [get_ports data_rs485_dir]
# set_property PACKAGE_PIN <PENDING> [get_ports data_rs485_rxd]
# set_property IOSTANDARD  <PENDING> [get_ports {sync_rs485_txd data_rs485_*}]
#
# Camera Bank (3.3V / 2.5V LVDS_25 / 1.8V Sub-LVDS, PENDING HW-03..HW-07):
# set_property PACKAGE_PIN <PENDING> [get_ports {pix_data_4tap[*]}]
# set_property PACKAGE_PIN <PENDING> [get_ports pix_valid]
# set_property PACKAGE_PIN <PENDING> [get_ports cam_line_trig]
# set_property IOSTANDARD  <PENDING> [get_ports {pix_data_4tap[*] pix_valid cam_line_trig}]
#
# SPI & Status GPIO (3.3V HR preferred, PENDING HW-03):
# set_property PACKAGE_PIN <PENDING> [get_ports {spi_cs_n spi_sck spi_mosi spi_miso}]
# set_property PACKAGE_PIN <PENDING> [get_ports {run_enable_pin ack_enable_pin test_mode_pin sync_running link_ok link_fault}]
# set_property IOSTANDARD  <PENDING> [get_ports {spi_* run_enable_pin ack_enable_pin test_mode_pin sync_running link_ok link_fault}]
