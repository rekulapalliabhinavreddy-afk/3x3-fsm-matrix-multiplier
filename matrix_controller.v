//------------------------------------------------------------------------------
// matrix_controller.v
// FSM that sequences the 3x3 matrix multiplier datapath.
//
//   IDLE -> LOAD -> (MULTIPLY -> ACCUMULATE) x 9 -> DONE -> IDLE
//
// The nine passes are 3 result rows (row) x 3 terms per dot product (k).
//------------------------------------------------------------------------------
`timescale 1ns/1ps
`default_nettype none

module matrix_controller (
    input  wire       clk,
    input  wire       rst_n,     // synchronous, active low
    input  wire       start,     // sampled only while busy = 0
    // Datapath control
    output wire       load_en,   // capture operands
    output wire       mult_en,   // register the three products
    output wire       acc_en,    // add products to the accumulators
    output wire       acc_first, // first term: load instead of add
    output wire       store_en,  // last term: write the result row
    output reg  [1:0] row,
    output reg  [1:0] k,
    // Status
    output wire       busy,      // high in every state except IDLE
    output wire       done       // one-cycle pulse; results are valid
);
    localparam [2:0]
        IDLE       = 3'd0,
        LOAD       = 3'd1,
        MULTIPLY   = 3'd2,
        ACCUMULATE = 3'd3,
        DONE       = 3'd4;

    reg [2:0] state, next_state;

    wire last_k   = (k   == 2'd2);
    wire last_row = (row == 2'd2);

    // State register
    always @(posedge clk)
        if (!rst_n) state <= IDLE;
        else        state <= next_state;

    // Next-state logic
    always @(*) begin
        next_state = state;
        case (state)
            IDLE:       if (start) next_state = LOAD;
            LOAD:       next_state = MULTIPLY;
            MULTIPLY:   next_state = ACCUMULATE;
            ACCUMULATE: next_state = (last_k && last_row) ? DONE : MULTIPLY;
            DONE:       next_state = IDLE;
            default:    next_state = IDLE;
        endcase
    end

    // Loop counters: k is the inner loop, row the outer loop
    always @(posedge clk) begin
        if (!rst_n || state == LOAD) begin
            k   <= 2'd0;
            row <= 2'd0;
        end else if (state == ACCUMULATE) begin
            k <= last_k ? 2'd0 : k + 2'd1;
            if (last_k) row <= last_row ? 2'd0 : row + 2'd1;
        end
    end

    // Moore outputs
    assign load_en   = (state == LOAD);
    assign mult_en   = (state == MULTIPLY);
    assign acc_en    = (state == ACCUMULATE);
    assign acc_first = (k == 2'd0);
    assign store_en  = acc_en & last_k;
    assign busy      = (state != IDLE);
    assign done      = (state == DONE);
endmodule

`default_nettype wire
