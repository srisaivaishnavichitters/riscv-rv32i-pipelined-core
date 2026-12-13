IVERILOG ?= iverilog
VVP ?= vvp
BUILD_DIR := build
RTL := rtl/hazard_unit.sv rtl/riscv_core.sv
TESTBENCH := tb/riscv_core_tb.sv

.PHONY: test clean

test: $(BUILD_DIR)/riscv_core_tb
	$(VVP) $<

$(BUILD_DIR)/riscv_core_tb: $(RTL) $(TESTBENCH)
	mkdir -p $(BUILD_DIR)
	$(IVERILOG) -g2012 -Wall -s riscv_core_tb -o $@ $(RTL) $(TESTBENCH)

clean:
	rm -rf $(BUILD_DIR)
