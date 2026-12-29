#===============================================================================
# Rear Camera FPGA (Slave + 63-Ch Ejector Controller) - Vivado Project Script
# Top Module : rear_node_top
# FPGA Part  : PENDING (pass confirmed part via -tclargs <XILINX_PART>)
# Usage      : vivado -mode batch -source scripts/create_rear_project.tcl -tclargs <PART>
#===============================================================================

set proj_name "rice_sorter_rear_fpga"
set proj_dir  "./vivado_rear"
set part_name "PENDING"

if { $argc >= 1 } {
    set part_name [lindex $argv 0]
}

if { $part_name eq "PENDING" || $part_name eq "" } {
    puts "ERROR: Rear FPGA part number is PENDING hardware confirmation."
    puts "       Do not synthesize without a confirmed Xilinx FPGA part/package/speed grade."
    puts "       Usage: vivado -mode batch -source scripts/create_rear_project.tcl -tclargs <XILINX_PART>"
    return -code error "FPGA_PART_PENDING"
}

create_project $proj_name $proj_dir -part $part_name -force

# Add Common and Rear RTL sources ONLY (do NOT add rice_sorter_top)
add_files -norecurse [glob ./rtl/common/*.v]
add_files -norecurse [glob ./rtl/rear/*.v]

# Add Rear-specific simulation testbenches
add_files -fileset sim_1 -norecurse ./sim/tb_rear_camera_slave.v
add_files -fileset sim_1 -norecurse ./sim/tb_data_buffer_63b.v
add_files -fileset sim_1 -norecurse ./sim/tb_ejector_control.v
add_files -fileset sim_1 -norecurse ./sim/tb_sync_controller.v
add_files -fileset sim_1 -norecurse ./sim/tb_rs485_link.v
add_files -fileset sim_1 -norecurse ./sim/tb_manchester.v
add_files -fileset sim_1 -norecurse ./sim/tb_crc16_ccitt.v
add_files -fileset sim_1 -norecurse ./sim/tb_pixel_binner_63ch.v

# Add PROVISIONAL Rear constraints (no package pins assigned yet)
add_files -fileset constrs_1 -norecurse ./constraints/rear_fpga_provisional.xdc

set_property top rear_node_top [current_fileset]
set_property top tb_rear_camera_slave [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1

puts "Rear FPGA Vivado project '$proj_name' created for part '$part_name' (Top: rear_node_top)."
