// =================================================================
// EECE 320 Project 2: self-checking testbench
// Instantiates only tarneeb_controller.
// Inputs change on falling edges; outputs are checked after rising edges.
// =================================================================

module tarneeb_controller_TB ();
    reg        clk, reset, start;
    reg  [7:0] card;
    reg  [1:0] tarneeb;
    wire       team_a_wins, team_b_wins;

    integer pass_count, fail_count;

    tarneeb_controller UUT (
        .clk(clk), .reset(reset), .start(start),
        .card(card), .tarneeb(tarneeb),
        .team_a_wins(team_a_wins), .team_b_wins(team_b_wins)
    );

    // 10 ns clock: rising edges at 5, 15, 25, ...
    initial clk = 1'b0;
    always #5 clk = ~clk;

    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(0, tarneeb_controller_TB);
    end

    // ---------------------------------------------------------------
    // Tasks (allowed in this project)
    // ---------------------------------------------------------------

    // Compare outputs against expected values and count the result
    task check_outputs;
        input       exp_a, exp_b;
        input [8*40-1:0] label;
        begin
            // TODO
        end
    endtask

    // Synchronous reset for one cycle
    task do_reset;
        begin
            // TODO
        end
    endtask

    // One-cycle start pulse (accepted on the next rising edge)
    task do_start;
        begin
            // TODO
        end
    endtask

    // Play one trick: 4 load cycles + E + U, cards given in play order
    task play_trick;
        input [7:0] k0, k1, k2, k3;
        begin
            // TODO 
        end
    endtask

    // ---------------------------------------------------------------
    // Test sequence
    // ---------------------------------------------------------------
    initial begin
        pass_count = 0;
        fail_count = 0;
        reset = 1'b0; start = 1'b0; card = 8'h00; tarneeb = 2'b11;

        do_reset;

        // TODO Game 1: Team A wins 7-6
        // TODO Game 2: Team B wins 7-6 (different tarneeb)
        // TODO Game 3: one team wins 13-0
        // TODO: all four players lead at least once (across games)
        // TODO: reset during card loading, then a full game
        // TODO: reset after >= 1 completed trick, then a full game
        // TODO: second game after completion without reset
        // TODO: start asserted mid-game is ignored
        // TODO: result stable for several cycles after edge 78
        // TODO: final trick decides the winner

        $display("--------------------------------");
        $display("Passed: %0d  Failed: %0d", pass_count, fail_count);
        $display("--------------------------------");
        $finish;
    end

endmodule
