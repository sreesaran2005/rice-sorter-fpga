#===============================================================================
# PROVISIONAL XDC CONSTRAINTS - REAR CAMERA FPGA (rear_node_top)
# STATUS: PROVISIONAL - DO NOT USE FOR BITSTREAM GENERATION
#   - FPGA part, package, and I/O bank voltages (VCCO) are PENDING.
#   - No PACKAGE_PIN or final IOSTANDARD assignments are defined here.
#===============================================================================

# 40 MHz System Clock (25.000 ns period)
create_clock -period 25.000 -name clk_40m -waveform {0.000 12.500} [get_ports clk_40m]

# Asynchronous Reset & Remote RS-485 Inputs (internally 2-FF synchronized)
set_false_path -from [get_ports rst_n]
set_false_path -from [get_ports sync_rs485_rxd]
set_false_path -from [get_ports data_rs485_rxd]

# 63-Channel Solenoid Driver Outputs (simultaneously registered; ms-scale valves)
# Tight PCB skew matching is optional; false-path avoids bogus I/O timing failures
# until board trace/driver delays are defined.
set_false_path -to [get_ports {ejector_out[*]}]

#-------------------------------------------------------------------------------
# PENDING HARDWARE PINOUT & IOSTANDARD (Uncomment & populate after Phase 3.2)
#-------------------------------------------------------------------------------
# set_property PACKAGE_PIN <TBD> [get_ports clk_40m]
# set_property IOSTANDARD  <TBD> [get_ports clk_40m]
# set_property PACKAGE_PIN <TBD> [get_ports rst_n]
# set_property IOSTANDARD  <TBD> [get_ports rst_n]
# set_property PACKAGE_PIN <TBD> [get_ports sync_rs485_rxd]
# set_property PACKAGE_PIN <TBD> [get_ports data_rs485_txd]
# set_property PACKAGE_PIN <TBD> [get_ports data_rs485_dir]
# set_property PACKAGE_PIN <TBD> [get_ports data_rs485_rxd]
# set_property IOSTANDARD  <TBD> [get_ports {sync_rs485_rxd data_rs485_*}]
# set_property PACKAGE_PIN <TBD> [get_ports {ejector_out[*]}] ;# 63 pins PENDING
# set_property IOSTANDARD  <TBD> [get_ports {ejector_out[*]}]
# Camera interface pins (pix_data_4tap[*], pix_valid, cam_line_trig): PENDING
