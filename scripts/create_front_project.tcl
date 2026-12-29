#===============================================================================
# Front Camera FPGA (Master) - Vivado Project Creation Script
# Top Module : front_node_top
# FPGA Part  : PENDING (pass confirmed part via -tclargs <XILINX_PART>)
# Usage      : vivado -mode batch -source scripts/create_front_project.tcl -tclargs <PART>
#===============================================================================

set proj_name "rice_sorter_front_fpga"
set proj_dir  "./vivado_front"
set part_name "PENDING"

if { $argc >= 1 } {
    set part_name [lindex $argv 0]
}

if { $part_name eq "PENDING" || $part_name eq "" } {
    puts "ERROR: Front FPGA part number is PENDING hardware confirmation."
    puts "       Do not synthesize without a confirmed Xilinx FPGA part/package/speed grade."
    puts "       Usage: vivado -mode batch -source scripts/create_front_project.tcl -tclargs <XILINX_PART>"
    return -code error "FPGA_PART_PENDING"
}

create_project $proj_name $proj_dir -part $part_name -force

# Add Common and Front RTL sources ONLY (do NOT add rice_sorter_top)
add_files -norecurse [glob ./rtl/common/*.v]
add_files -norecurse [glob ./rtl/front/*.v]

# Add Front-specific simulation testbenches
add_files -fileset sim_1 -norecurse ./sim/tb_front_camera_master.v
add_files -fileset sim_1 -norecurse ./sim/tb_sync_controller.v
add_files -fileset sim_1 -norecurse ./sim/tb_rs485_link.v
add_files -fileset sim_1 -norecurse ./sim/tb_manchester.v
add_files -fileset sim_1 -norecurse ./sim/tb_crc16_ccitt.v
add_files -fileset sim_1 -norecurse ./sim/tb_pixel_binner_63ch.v

# Add PROVISIONAL Front constraints (no package pins assigned yet)
add_files -fileset constrs_1 -norecurse ./constraints/front_fpga_provisional.xdc

set_property top front_node_top [current_fileset]
set_property top tb_front_camera_master [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1

puts "Front FPGA Vivado project '$proj_name' created for part '$part_name' (Top: front_node_top)."
