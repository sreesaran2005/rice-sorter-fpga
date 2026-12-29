create_clock -period 25.000 -name front_clk [get_ports clk_40m]
set_false_path -from [get_ports data_rs485_rxd] -to [get_pins u_rs485_rx/u_manch_dec/rx_s1_reg/D]
