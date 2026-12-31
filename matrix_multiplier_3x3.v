//------------------------------------------------------------------------------
// matrix_multiplier_3x3.v
// Signed 3x3 matrix multiplier, C = A * B. Top level and datapath.
//
// Three multiply-accumulate lanes, one per result column, compute one result
// row at a time:   for row, for k:  acc[col] += A[row][k] * B[k][col]
//
// Matrices are flattened row-major with element [0][0] in the least
// significant bits: element [r][c] is slice (3*r + c).
//
// Hold a_flat and b_flat stable from start through the following cycle (LOAD).
// c_flat is valid when done pulses and holds until the next operation writes it.
//------------------------------------------------------------------------------
`timescale 1ns/1ps
`default_nettype none

module matrix_multiplier_3x3 #(
    parameter DATA_W   = 8,
    parameter RESULT_W = 2*DATA_W + 2        // three products: cannot overflow
)(
    input  wire                   clk,
    input  wire                   rst_n,     // synchronous, active low
    input  wire                   start,
    input  wire [9*DATA_W-1:0]    a_flat,
    input  wire [9*DATA_W-1:0]    b_flat,
    output wire [9*RESULT_W-1:0]  c_flat,
    output wire                   busy,
    output wire                   done
);
    wire       load_en, mult_en, acc_en, acc_first, store_en;
    wire [1:0] row, k;

    matrix_controller u_ctrl (
        .clk       (clk),
        .rst_n     (rst_n),
        .start     (start),
        .load_en   (load_en),
        .mult_en   (mult_en),
        .acc_en    (acc_en),
        .acc_first (acc_first),
        .store_en  (store_en),
        .row       (row),
        .k         (k),
        .busy      (busy),
        .done      (done)
    );

    // Operand registers
    reg [9*DATA_W-1:0] a_reg, b_reg;
    always @(posedge clk) begin
        if (!rst_n) begin
            a_reg <= {(9*DATA_W){1'b0}};
            b_reg <= {(9*DATA_W){1'b0}};
        end else if (load_en) begin
            a_reg <= a_flat;
            b_reg <= b_flat;
        end
    end

    // A[row][k] is shared by all three lanes
    wire [3:0] a_idx = {2'b00, row} * 4'd3 + {2'b00, k};
    wire signed [DATA_W-1:0] a_elem = a_reg[a_idx*DATA_W +: DATA_W];

    genvar col;
    generate
        for (col = 0; col < 3; col = col + 1) begin : g_lane
            // B[k][col]
            wire [3:0] b_idx = {2'b00, k} * 4'd3 + col;
            wire signed [DATA_W-1:0] b_elem = b_reg[b_idx*DATA_W +: DATA_W];

            reg  signed [2*DATA_W-1:0] product;      // MULTIPLY register
            reg  signed [RESULT_W-1:0] acc;          // ACCUMULATE register
            /* verilator lint_off WIDTHEXPAND */
            wire signed [RESULT_W-1:0] product_ext = product;   // sign-extends
            /* verilator lint_on WIDTHEXPAND */
            wire signed [RESULT_W-1:0] acc_next =
                acc_first ? product_ext : acc + product_ext;

            always @(posedge clk) begin
                if (!rst_n) begin
                    product <= {(2*DATA_W){1'b0}};
                    acc     <= {RESULT_W{1'b0}};
                end else begin
                    if (mult_en) product <= a_elem * b_elem;
                    if (acc_en)  acc     <= acc_next;
                end
            end

            // Result registers C[0..2][col]
            reg [RESULT_W-1:0] c0, c1, c2;
            always @(posedge clk) begin
                if (!rst_n) begin
                    c0 <= {RESULT_W{1'b0}};
                    c1 <= {RESULT_W{1'b0}};
                    c2 <= {RESULT_W{1'b0}};
                end else if (store_en) begin
                    case (row)
                        2'd0:    c0 <= acc_next;
                        2'd1:    c1 <= acc_next;
                        default: c2 <= acc_next;
                    endcase
                end
            end
            assign c_flat[(0+col)*RESULT_W +: RESULT_W] = c0;
            assign c_flat[(3+col)*RESULT_W +: RESULT_W] = c1;
            assign c_flat[(6+col)*RESULT_W +: RESULT_W] = c2;
        end
    endgenerate
endmodule

`default_nettype wire
