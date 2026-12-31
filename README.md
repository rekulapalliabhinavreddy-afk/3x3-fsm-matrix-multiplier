# 3x3 FSM Matrix Multiplier

A signed 3x3 matrix multiplier with a separate finite state machine controller and datapath. Three multiply-accumulate lanes compute one result row at a time. Synthesizable Verilog-2005 RTL with a self-checking SystemVerilog testbench.

**Keywords:** finite state machine, FSMD, datapath, multiply-accumulate, resource sharing, Verilog, SystemVerilog, FPGA, RTL design

## Problem statement

A 3x3 matrix product needs 27 multiplications. A fully parallel design uses 27 multipliers; a fully serial design uses one but takes 27 multiply steps. This project takes a middle point, reusing three multipliers over nine steps under FSM control.

## Objectives

- Compute `C = A * B` for signed 3x3 matrices with no overflow
- Separate control (FSM) from datapath
- Provide a simple `start` / `busy` / `done` interface
- Finish in a fixed, predictable number of cycles
- Verify against a golden reference model

## Architecture

```mermaid
flowchart LR
    ST[start] --> FSM
    AB[a_flat, b_flat] --> OR[/Operand<br/>registers/]
    subgraph DP[Datapath: 3 lanes, one per result column]
        OR --> SEL[Element<br/>select] --> M[Multiply] --> P[/Product<br/>register/] --> ADD[Add] --> ACC[/Accumulator/]
        ACC --> ADD
        ADD --> C[/Result<br/>registers/]
    end
    FSM[matrix_controller] -.->|load, mult, acc, store<br/>row, k| DP
    FSM --> BD[busy, done]
    C --> CO[c_flat]
```

```mermaid
stateDiagram-v2
    [*] --> IDLE
    IDLE --> LOAD: start
    LOAD --> MULTIPLY
    MULTIPLY --> ACCUMULATE
    ACCUMULATE --> MULTIPLY: more terms or rows
    ACCUMULATE --> DONE: row = 2 and k = 2
    DONE --> IDLE
```

See [docs/architecture.md](docs/architecture.md) for the schedule and design decisions.

### Interface

| Signal | Direction | Description |
|---|---|---|
| `clk`, `rst_n` | in | Clock and synchronous active-low reset |
| `start` | in | Begins an operation; ignored while `busy` is high |
| `a_flat`, `b_flat` | in | Operands; hold from `start` through the next cycle |
| `c_flat` | out | Result; valid at `done` and held until the next operation starts writing |
| `busy` | out | High from LOAD through DONE |
| `done` | out | One-cycle pulse |

Matrices are packed row-major. Element `[r][c]` is slice `3*r + c`, with `[0][0]` in the least significant bits. Operand elements are `DATA_W` bits (default 8). Result elements are `2*DATA_W + 2` bits.

## RTL modules

| File | Role |
|---|---|
| `rtl/matrix_controller.v` | Five-state FSM, row and term counters, status outputs |
| `rtl/matrix_multiplier_3x3.v` | Top level: operand registers, three MAC lanes, result registers |

```text
rtl/      synthesizable Verilog
tb/       self-checking SystemVerilog testbench
sim/      ModelSim / QuestaSim script
scripts/  Vivado synthesis script and clock constraint
docs/     architecture notes
```

## Simulation

Run from the repository root unless noted. Add `+DUMP` to the simulator command for a VCD.

**ModelSim / QuestaSim**

```sh
cd sim
vsim -c -do "do run.do; quit -f"
```

**Vivado simulator (xsim)**

```sh
xvlog rtl/matrix_controller.v rtl/matrix_multiplier_3x3.v
xvlog -sv tb/tb_matrix_multiplier_3x3.sv
xelab tb_matrix_multiplier_3x3 -s sim
xsim sim -R
```

**Icarus Verilog 12**

```sh
iverilog -g2012 -o sim.vvp rtl/*.v tb/tb_matrix_multiplier_3x3.sv
vvp sim.vvp
```

**Verilator 5** (also runs the design with a second simulator)

```sh
verilator --binary --timing --assert -Wno-fatal rtl/*.v tb/tb_matrix_multiplier_3x3.sv --top-module tb_matrix_multiplier_3x3
./obj_dir/Vtb_matrix_multiplier_3x3
```

A successful run ends with `TEST PASSED`; any mismatch prints `ERROR` lines and `TEST FAILED`.

## Verification scenarios

| Scenario | What it checks |
|---|---|
| Known answer | Hand-computed product, independent of the golden model |
| Zero, identity, signed extremes | Sign handling and result width |
| 500 random matrix pairs | Comparison with the golden model |
| Inputs changed after LOAD | Operands are captured correctly |
| `start` while busy | Extra pulses are ignored |
| Reset in every cycle of an operation | Outputs clear, no stray `done`, next result correct |

Every operation is also checked for exact latency, a single-cycle `done`, and a stable result afterwards.

## Results status

| Item | Status |
|---|---|
| Simulation, Icarus Verilog 12.0 | Passes with `DATA_W` of 4, 8, 12 and 16 |
| Simulation, Verilator 5.020 | Passes (`DATA_W` = 8) |
| Lint, `verilator -Wall` | Clean |
| Synthesizability, Yosys 0.33 `synth_xilinx` | Elaborates and maps; no latches |
| ModelSim / QuestaSim / xsim | Commands provided, not yet run |
| Vivado utilisation, timing, power | **Not reported.** Run `scripts/synth.tcl` to generate them |
| Hardware validation | Not performed |

This repository is a self-contained implementation. It includes no figures from earlier versions of the project. Any previously reported numbers added later should be labelled with their tool, version, part and date, and kept separate from results reproduced with this code.

## FPGA implementation

`scripts/synth.tcl` runs out-of-context synthesis, placement and routing of `matrix_multiplier_3x3`:

```sh
vivado -mode batch -source scripts/synth.tcl
```

Reports are written to `vivado_out/`. The default part is an Artix-7 `xc7a35tcpg236-1`; pass another with `-tclargs <part>`. `scripts/clock.xdc` sets a 100 MHz *target*.

The parallel matrix ports total 306 bits plus control, more than small packages can bring to pins. Out-of-context mode avoids this for evaluation. On a board, wrap the module with a serial, AXI4-Lite or AXI4-Stream interface.

## Limitations and future improvements

- MULTIPLY and ACCUMULATE alternate, so each multiplier is idle half the time. Overlapping them would nearly halve the compute cycles.
- Add an AXI4-Lite or AXI4-Stream wrapper for system integration.
- Generalise to N x N with parameterized counters.
- Compare area and speed with 1-, 9- and 27-multiplier versions.
- Prove FSM properties with formal verification.

## License

MIT. See [LICENSE](LICENSE).
