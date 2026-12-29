#===============================================================================
# Provisional XDC Constraints for Rice Sorter Camera Node (Front or Rear)
# IMPORTANT: Package pin locations (PACKAGE_PIN) are intentionally omitted/commented
# until the exact Xilinx FPGA part/package and schematic pinout are confirmed.
#===============================================================================

# 40 MHz System Clock (25.000 ns period)
create_clock -period 25.000 -name clk_40m -waveform {0.000 12.500} [get_ports clk_40m]

# Provisional 3.3V LVCMOS IO standard for external RS-485 transceivers & drivers
# set_property IOSTANDARD LVCMOS33 [get_ports {clk_40m rst_n}]
# set_property IOSTANDARD LVCMOS33 [get_ports {sync_rs485_* data_rs485_*}]
# set_property IOSTANDARD LVCMOS33 [get_ports {ejector_out[*]}]

# Asynchronous RS-485 RX input false path (synchronized internally via 2-FF stage)
set_false_path -from [get_ports data_rs485_rxd]
# On Rear node only:
# set_false_path -from [get_ports sync_rs485_rxd]
