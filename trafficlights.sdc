# trafficlights.sdc
# TimeQuest Timing Constraints for Traffic Light Controller

# Create base clock - 256Hz (3.90625ms period)
create_clock -name {clk} -period 3906.250 -waveform { 0.000 1953.125 } [get_ports {clk}]

# Derive PLL clocks (if any)
derive_pll_clocks

# Derive clock uncertainty
derive_clock_uncertainty

# Set input delays for keys
set_input_delay -clock {clk} -max 2.0 [get_ports {keys[*]}]
set_input_delay -clock {clk} -min 1.0 [get_ports {keys[*]}]
set_input_delay -clock {clk} -max 2.0 [get_ports {rst_n}]
set_input_delay -clock {clk} -min 1.0 [get_ports {rst_n}]

# Set output delays for LEDs and displays
set_output_delay -clock {clk} -max 2.0 [get_ports {leds[*]}]
set_output_delay -clock {clk} -min 1.0 [get_ports {leds[*]}]
set_output_delay -clock {clk} -max 2.0 [get_ports {seg*_bcd[*]}]
set_output_delay -clock {clk} -min 1.0 [get_ports {seg*_bcd[*]}]
set_output_delay -clock {clk} -max 2.0 [get_ports {speaker}]
set_output_delay -clock {clk} -min 1.0 [get_ports {speaker}]

# Set false paths for asynchronous inputs
set_false_path -from [get_ports {keys[*]}]
set_false_path -from [get_ports {rst_n}]

# Set multicycle paths for counter logic
set_multicycle_path -setup 2 -from [get_registers {*counter*}] -to [get_registers {*timer*}]
set_multicycle_path -hold 1 -from [get_registers {*counter*}] -to [get_registers {*timer*}]