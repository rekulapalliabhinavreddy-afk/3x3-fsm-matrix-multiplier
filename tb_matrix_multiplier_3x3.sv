//------------------------------------------------------------------------------
// tb_matrix_multiplier_3x3.sv
// Self-checking testbench with golden model, latency check and reset tests.
//------------------------------------------------------------------------------
`timescale 1ns/1ps

module tb_matrix_multiplier_3x3;
    parameter  DATA_W   = 8;
    parameter  NUM_RAND = 500;
    localparam RESULT_W = 2*DATA_W + 2;
    localparam LATENCY  = 20;   // edges from start sampled to done sampled:
                                // LOAD(1) + 9 x (MULTIPLY+ACCUMULATE)(18) + DONE(1)

    logic                  clk = 0, rst_n = 0, start = 0;
    logic [9*DATA_W-1:0]   a_flat = 0, b_flat = 0;
    wire  [9*RESULT_W-1:0] c_flat;
    wire                   busy, done;

    // Stimulus is driven with "<= #1" so it always changes just after the clock
    // edge; results then do not depend on simulator event ordering.
    always #5 clk = ~clk;

    matrix_multiplier_3x3 #(.DATA_W(DATA_W)) dut (.*);

    longint A [9];
    longint B [9];
    longint G [9];                                   // golden result
    int     errors = 0, checks = 0, done_count = 0;

    always @(posedge clk) if (rst_n && done) done_count++;

    task automatic fail(input string msg);
        errors++;
        $display("[%0t] ERROR: %s", $time, msg);
    endtask

    function automatic longint c_elem(input int idx);
        logic signed [RESULT_W-1:0] v;
        v = c_flat[idx*RESULT_W +: RESULT_W];
        return longint'(v);
    endfunction

    // Golden reference model: textbook triple loop
    task automatic golden();
        for (int r = 0; r < 3; r++)
            for (int c = 0; c < 3; c++) begin
                G[r*3+c] = 0;
                for (int n = 0; n < 3; n++) G[r*3+c] += A[r*3+n] * B[n*3+c];
            end
    endtask

    task automatic drive_operands();
        for (int i = 0; i < 9; i++) begin
            a_flat[i*DATA_W +: DATA_W] <= #1 A[i][DATA_W-1:0];
            b_flat[i*DATA_W +: DATA_W] <= #1 B[i][DATA_W-1:0];
        end
    endtask

    task automatic check_result(input string name);
        if ($isunknown(c_flat)) fail({name, ": X/Z on c_flat"});
        for (int i = 0; i < 9; i++) begin
            checks++;
            if (c_elem(i) != G[i])
                fail($sformatf("%s C[%0d][%0d]: got %0d, expected %0d",
                               name, i/3, i%3, c_elem(i), G[i]));
        end
    endtask

    // One complete operation; expects G to be set.
    task automatic run_op(input string name);
        int cycles, d0;
        d0 = done_count;
        drive_operands();
        start <= #1 1;
        @(posedge clk);                              // start is sampled here
        start <= #1 0;
        @(posedge clk);                              // LOAD captures operands here
        if (!busy) fail({name, ": busy not asserted"});
        a_flat <= #1 '1; b_flat <= #1 '1;                  // later input changes must not matter
        cycles = 1;
        while (!done && cycles < 100) begin @(posedge clk); cycles++; end
        if (!done)                   fail({name, ": timeout waiting for done"});
        else if (cycles != LATENCY)  fail($sformatf("%s: latency %0d, expected %0d", name, cycles, LATENCY));
        check_result(name);
        @(posedge clk);
        if (done || busy)            fail({name, ": done/busy still high after DONE"});
        if (done_count != d0 + 1)    fail({name, ": done was not a single pulse"});
        check_result({name, " (held)"});
    endtask

    task automatic fill(input longint va, input longint vb);
        for (int i = 0; i < 9; i++) begin A[i] = va; B[i] = vb; end
    endtask

    function automatic longint rand_elem();
        logic signed [DATA_W-1:0] v;
        v = $urandom;
        return longint'(v);
    endfunction

    task automatic fill_random();
        for (int i = 0; i < 9; i++) begin A[i] = rand_elem(); B[i] = rand_elem(); end
    endtask

    localparam longint MAXV = (64'sd1 <<< (DATA_W-1)) - 1;
    localparam longint MINV = -(64'sd1 <<< (DATA_W-1));
    int d1;

    initial begin
        repeat (3) @(posedge clk);
        #1 if (busy !== 0 || done !== 0 || c_flat !== 0) fail("outputs not cleared by reset");
        rst_n <= #1 1;
        @(posedge clk);

        // 1. Hand-computed answer, independent of the golden model
        for (int i = 0; i < 9; i++) begin A[i] = i + 1; B[i] = 9 - i; end
        G[0] = 30;  G[1] = 24;  G[2] = 18;
        G[3] = 84;  G[4] = 69;  G[5] = 54;
        G[6] = 138; G[7] = 114; G[8] = 90;
        if (DATA_W >= 5) run_op("known answer");     // operands go up to 9

        // 2. Directed cases
        fill(0, 0);       golden(); run_op("zero");
        fill_random();
        for (int i = 0; i < 9; i++) A[i] = (i % 4 == 0);
        golden();         run_op("identity");
        fill(MINV, MINV); golden(); run_op("min*min");
        fill(MINV, MAXV); golden(); run_op("min*max");
        fill(MAXV, MAXV); golden(); run_op("max*max");
        $display("  done: directed            checks=%0d errors=%0d", checks, errors);

        // 3. Random matrices with random idle time
        repeat (NUM_RAND) begin
            fill_random(); golden(); run_op("random");
            repeat ($urandom_range(0, 3)) @(posedge clk);
        end
        $display("  done: random              checks=%0d errors=%0d", checks, errors);

        // 4. start pulses while busy are ignored
        fill_random(); golden();
        d1 = done_count;
        fork
            run_op("start while busy");
            begin
                repeat (5) @(posedge clk);
                start <= #1 1;
                repeat (3) @(posedge clk);
                start <= #1 0;
            end
        join
        repeat (30) @(posedge clk);
        if (done_count != d1 + 1) fail("start while busy launched an operation");
        $display("  done: start while busy    checks=%0d errors=%0d", checks, errors);

        // 5. Reset in every cycle of the operation, then recover
        for (int n = 1; n <= LATENCY; n++) begin
            fill_random(); drive_operands();
            start <= #1 1; @(posedge clk); start <= #1 0;
            repeat (n - 1) @(posedge clk);
            rst_n <= #1 0;
            @(posedge clk);
            #1 if (busy !== 0 || done !== 0 || c_flat !== 0) fail($sformatf("reset at cycle %0d", n));
            rst_n <= #1 1;
            d1 = done_count;
            repeat (25) @(posedge clk);
            if (done_count != d1) fail("done after an aborted operation");
            fill_random(); golden(); run_op("after reset");
        end
        $display("  done: reset during op     checks=%0d errors=%0d", checks, errors);

        if (errors == 0) $display("TEST PASSED (%0d checks)", checks);
        else             $display("TEST FAILED: %0d errors", errors);
        $finish;
    end

    initial begin
        #10ms;
        $display("TEST FAILED: global timeout");
        $finish;
    end

    initial if ($test$plusargs("DUMP")) begin
        $dumpfile("tb_matrix_multiplier_3x3.vcd");
        $dumpvars(0, tb_matrix_multiplier_3x3);
    end
endmodule
