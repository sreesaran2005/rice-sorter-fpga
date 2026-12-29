#===============================================================================
# Xilinx Vivado Project Creation Tcl Script (Non-Part-Specific Template)
# Usage: vivado -mode batch -source scripts/create_project.tcl
# Replace <PART_NUMBER> (e.g. xc7a35tftg256-1) with your target Xilinx FPGA.
#===============================================================================

set proj_name "rice_sorter_vivado"
set proj_dir  "./vivado_proj"
set part_name "xc7a35tftg256-1" ;# PROVISIONAL placeholder - update to actual board FPGA

create_project $proj_name $proj_dir -part $part_name -force

# Add Common, Front, Rear, and Top RTL sources
add_files -norecurse [glob ./rtl/common/*.v]
add_files -norecurse [glob ./rtl/front/*.v]
add_files -norecurse [glob ./rtl/rear/*.v]
add_files -norecurse [glob ./rtl/top/*.v]

# Add Simulation Testbenches
add_files -fileset sim_1 -norecurse [glob ./sim/*.v]

# Add Provisional Constraints
add_files -fileset constrs_1 -norecurse ./constraints/rice_sorter_provisional.xdc

set_property top rice_sorter_top [current_fileset]
set_property top tb_rice_sorter_top [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
puts "Vivado project '$proj_name' created successfully."
