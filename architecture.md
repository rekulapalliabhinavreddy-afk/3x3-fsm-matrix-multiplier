# Architecture

The design is a finite state machine with datapath (FSMD). The controller knows nothing about data values, and the datapath contains no sequencing.

## Schedule

```text
for row in 0..2                      outer loop
    for k in 0..2                    inner loop
        MULTIPLY    product[col] <= A[row][k] * B[k][col]     col = 0, 1, 2
        ACCUMULATE  acc[col]     <= (k == 0 ? 0 : acc[col]) + product[col]
                    if k == 2: C[row][col] <= final sum
```

A[row][k] is shared by all three lanes; each lane has its own B element.

## States

| State | Cycles | Action |
|---|---|---|
| IDLE | - | Wait for `start` |
| LOAD | 1 | Capture operands, clear counters |
| MULTIPLY | 9 x 1 | Register three products |
| ACCUMULATE | 9 x 1 | Add products; store the row on its last term |
| DONE | 1 | Pulse `done` |

## Latency

`done` is sampled high 20 clock edges after the edge that samples `start`:

`1 (LOAD) + 9 x 2 (MULTIPLY, ACCUMULATE) + 1 (DONE) = 20`

The latency does not depend on the data. The testbench checks it on every operation. A new `start` is accepted one cycle after DONE, so the minimum interval between operations is 21 cycles.

## Number widths

A signed product fits in `2*DATA_W` bits. The largest sum of three is `3 * 2^(2*DATA_W-2)`, which fits in the `2*DATA_W + 2` bits provided.

## Design decisions

- **Three multipliers.** One per result column lets the A element be shared, so only one 9-to-1 selector is needed on the A side.
- **Separate MULTIPLY and ACCUMULATE states.** The product register splits the multiplier and adder into different cycles, which shortens the critical path.
- **First term loads the accumulator.** `acc_first` replaces a separate clear cycle.
- **Moore outputs.** `busy` and `done` depend only on the state register, so they cannot glitch in response to inputs.
- **Results have their own registers.** `c_flat` stays stable after `done`. During the next operation the rows are overwritten one at a time, so read the result before then.
- **Illegal states recover.** The `default` branch returns to IDLE.
