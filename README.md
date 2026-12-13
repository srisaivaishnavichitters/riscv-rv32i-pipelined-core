# 5-Stage Pipelined RV32I Core

A compact, synthesizable SystemVerilog implementation of a 32-bit, in-order RISC-V core. The design has IF, ID, EX, MEM, and WB stages, EX/MEM and MEM/WB forwarding, load-use interlocking, and EX-stage control-flow redirection with pipeline flushing.

## Supported instructions

The core implements the RV32I integer arithmetic/logical instructions, `LUI`, `AUIPC`, `JAL`, `JALR`, all six conditional branches, and signed/unsigned byte, halfword, and word loads and stores. It assumes instruction memory is combinational and data-memory reads are combinational; data addresses are byte addresses, reads return the containing aligned 32-bit word, and stores use byte write strobes. Misaligned halfword/word accesses and exceptions/CSRs/interrupts are not implemented.

## Run the test

Install Icarus Verilog, then run:

```sh
make test
```

The testbench checks ALU-result forwarding, a load-use stall, a taken-branch flush, LUI generation, and JAL link forwarding by running a short machine-code program and checking its data-memory results. The same test runs automatically in GitHub Actions for pushes and pull requests.

## Memory interface

`imem_addr` is the current fetch PC and `imem_rdata` is the instruction at that address. `dmem_addr` is the byte address for the active MEM-stage access. For stores, `dmem_wdata` is shifted to match `dmem_wstrb`; for loads, provide the aligned 32-bit word containing `dmem_addr`.
