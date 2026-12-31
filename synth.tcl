# Out-of-context synthesis and implementation. From the repository root:
#   vivado -mode batch -source scripts/synth.tcl
#   vivado -mode batch -source scripts/synth.tcl -tclargs <part>
set part [expr {$argc > 0 ? [lindex $argv 0] : "xc7a35tcpg236-1"}]
file mkdir vivado_out
read_verilog [glob rtl/*.v]
read_xdc -mode out_of_context scripts/clock.xdc
synth_design -top matrix_multiplier_3x3 -part $part -mode out_of_context
opt_design
place_design
route_design
report_utilization    -file vivado_out/utilization.rpt
report_timing_summary -file vivado_out/timing.rpt
