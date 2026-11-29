# G20 => Task 20 (timer + intc)

IV = iverilog -g2005 -I include

.PHONY: test test_timer test_intc lint clean

test: test_timer test_intc

test_timer:
	$(IV) -o sim_timer tb/tb_timer.v tb/bus_checker.v rtl/timer.v && vvp sim_timer

test_intc:
	$(IV) -o sim_intc tb/tb_intc.v tb/bus_checker.v rtl/intc.v && vvp sim_intc

lint:
	verilator --lint-only -Wall -Iinclude rtl/timer.v
	verilator --lint-only -Wall -Iinclude rtl/intc.v

clean:
	rm -f sim_timer sim_intc tb_timer.vcd tb_intc.vcd