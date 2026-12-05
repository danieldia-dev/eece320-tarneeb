// =================================================================
// EECE 320 Project 2: self-checking testbench
// Instantiates only tarneeb_controller.
// Note: inputs change on falling edges; outputs are checked after rising edges.
// =================================================================

module tarneeb_controller_TB ();
    reg        clk, reset, start;
    reg  [7:0] card;
    reg  [1:0] tarneeb;
    wire       team_a_wins, team_b_wins;

    integer pass_count, fail_count;

    // winners[k] = player who should win trick k (k = 0..12)
    reg [1:0] winners [0:12];

    integer k;                       // loop variable for the test sequence
    reg     enable_midgame_start;    // should we perform this special test during the game
    reg     inject_start_this_trick; // should we raise start during the current trick

    tarneeb_controller UUT (
        .clk(clk), .reset(reset), .start(start),
        .card(card), .tarneeb(tarneeb),
        .team_a_wins(team_a_wins), .team_b_wins(team_b_wins)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(0, tarneeb_controller_TB);
    end

    // ---------------------------------------------------------------
    // Compare both outputs against expected values
    // ---------------------------------------------------------------
    task check_outputs;
        input exp_a, exp_b;
        input [8*48-1:0] label; // string is stored as a plain bit vector with 8 bits per character
        begin
            if ((team_a_wins === exp_a) && (team_b_wins === exp_b)) begin
                pass_count = pass_count + 1;
            end else begin
                $display("FAIL: %0s  expected (A,B)=(%b,%b), got (%b,%b) at t=%0t",
                         label, exp_a, exp_b, team_a_wins, team_b_wins, $time);
                fail_count = fail_count + 1;
            end
        end
    endtask

    // ---------------------------------------------------------------
    // Build one trick from the four cards of one rank.
    // The tarneeb-suit card goes at `position` (play order), so it wins.
    // The other three suits fill the remaining positions in order.
    // ---------------------------------------------------------------
    task build_trick;
        input  [5:0] rank;
        input  [1:0] position;
        input  [1:0] tarneeb;
        output [7:0] k0, k1, k2, k3;
        reg    [7:0] slot [0:3];
        reg    [1:0] s;
        integer i;
        begin
            slot[position] = {rank, tarneeb};
            s = 2'd0;
            for (i = 0; i < 4; i = i + 1) begin
                if (i != position) begin
                    if (s == tarneeb) s = s + 1'b1;      // skip the tarneeb suit
                    slot[i] = {rank, s};
                    s = s + 1'b1;
                end
            end
            k0 = slot[0]; k1 = slot[1]; k2 = slot[2]; k3 = slot[3];
        end
    endtask

    // ---------------------------------------------------------------
    // Reset for one cycle
    // ---------------------------------------------------------------
    task do_reset;
        begin
            @(negedge clk) reset = 1'b1;
            @(negedge clk) reset = 1'b0;
        end
    endtask

    // ---------------------------------------------------------------
    // Start pulse: raised on a falling edge, accepted on the next rising
    // edge (edge 0). `play_trick` lowers it on the following falling edge.
    // ---------------------------------------------------------------
    task do_start;
        input [1:0] t;
        begin
            @(negedge clk) begin
                tarneeb = t;
                start   = 1'b1;
            end
        end
    endtask

    // ---------------------------------------------------------------
    // Play one trick: 4 load cycles, then E and U (card ignored).
    // Outputs must stay low the whole time.
    // ---------------------------------------------------------------
    task play_trick;
        input [7:0] k0, k1, k2, k3;
        begin
            @(negedge clk) begin
                start = 1'b0;
                card  = k0;
            end
            check_outputs(1'b0, 1'b0, "outputs low during game");
            @(negedge clk) begin
                card = k1;
                if (inject_start_this_trick)
                    start = 1'b1;           // mid-game start pulse (must be ignored)
            end
            @(negedge clk) begin
                card  = k2;
                start = 1'b0;
                inject_start_this_trick = 1'b0;
            end
            @(negedge clk) card = k3;
            @(negedge clk) card = 8'h00;   // E cycle (ignored)
            check_outputs(1'b0, 1'b0, "outputs low during game");
            @(negedge clk) card = 8'h00;   // U cycle (ignored)
            check_outputs(1'b0, 1'b0, "outputs low after E edge");
        end
    endtask

    // ---------------------------------------------------------------
    // Play a full game from winners[0..12] and check the result.
    // Expected result comes from the chosen winners (game rules),
    // never from the circuit.
    // ---------------------------------------------------------------
    task play_game;
        input [1:0] t;
        input [8*48-1:0] label;
        reg   [1:0] leader;
        reg   [1:0] position;
        reg   [7:0] k0, k1, k2, k3;
        integer     trick, score_a, score_b;
        reg         exp_a;
        begin
            leader  = 2'd0;
            score_a = 0;
            score_b = 0;
            do_start(t);
            for (trick = 0; trick < 13; trick = trick + 1) begin
                position = winners[trick] - leader; // 2-bit, wraps mod 4
                build_trick(trick + 2, position, t, k0, k1, k2, k3);
                if (enable_midgame_start && trick == 5)
                    inject_start_this_trick = 1'b1;
                play_trick(k0, k1, k2, k3);
                if (winners[trick][0] == 1'b0) score_a = score_a + 1;
                else                           score_b = score_b + 1;
                leader = winners[trick];
            end
            exp_a = (score_a > score_b);

            // edge 78: result appears
            @(posedge clk) #1;
            check_outputs(exp_a, !exp_a, label);
            // result must hold
            repeat (5) begin
                @(posedge clk) #1;
                check_outputs(exp_a, !exp_a, "result holds");
            end
            $display("%0s: expected %0d-%0d (%0s)", label, score_a, score_b,
                     exp_a ? "team A" : "team B");
        end
    endtask

    // ---------------------------------------------------------------
    // Test lead-suit winning according to Table 1 of the project handout.
    // Plays 13 tricks to verify that when no tarneeb card is played,
    // the highest card of the lead suit wins the trick, even when an
    // off-suit card has a higher rank.
    // ---------------------------------------------------------------
    task test_lead_suit_final;
        reg [1:0] leader, position;
        reg [7:0] k0, k1, k2, k3;
        integer i;
        begin
            leader = 2'd0;
            do_start(2'b11);                     // spades are tarneeb
            for (i = 0; i < 10; i = i + 1) begin // the first 10 tricks
                position = (i + 1) - leader;
                build_trick(i + 2, position, 2'b11, k0, k1, k2, k3);
                play_trick(k0, k1, k2, k3);
                leader = (i + 1) % 4;
            end
            play_trick(8'h38, 8'h3B, 8'h31, 8'h32); // trick 11: player 3 wins
            play_trick(8'h35, 8'h37, 8'h36, 8'h33); // trick 12: player 0 wins
            // score up to now is 6-6
            play_trick(8'h34, 8'h39, 8'h3A, 8'h30); // trick 13: no tarneeb played, K clubs beats off-suit aces and Q clubs
            @(posedge clk) #1;                      // check the result right after the final update
            check_outputs(1'b1, 1'b0, "Lead suit decides final trick");
            repeat (5) begin
                @(posedge clk) #1;
                check_outputs(1'b1, 1'b0, "Lead suit result holds");
            end
        end
    endtask

    // ---------------------------------------------------------------
    // Test sequence
    // ---------------------------------------------------------------
    initial begin
        pass_count = 0;
        fail_count = 0;
        reset = 1'b0; start = 1'b0; card = 8'h00; tarneeb = 2'b11;
        enable_midgame_start    = 1'b0;
        inject_start_this_trick = 1'b0;
        do_reset;

        // Game 1: winners 1,2,3,0,... (all four players lead), trick 13 -> player 1
        //         6-6 after 12 tricks, team B wins 7-6 on the last trick
        for (k = 0; k < 13; k = k + 1) winners[k] = k + 1;   // truncates to 2 bits
        winners[12] = 2'd1;
        play_game(2'b11, "Game 1: team B 7-6, tarneeb spades");

        // Game 2 (no reset in between): same, but trick 13 -> player 2, team A wins 7-6
        winners[12] = 2'd2;
        play_game(2'b10, "Game 2: team A 7-6, tarneeb hearts");

        // Game 3: player 0 wins every trick, team A 13-0
        for (k = 0; k < 13; k = k + 1) winners[k] = 2'd0;
        play_game(2'b01, "Game 3: team A 13-0, tarneeb diamonds");

        // Game 4: player 1 wins every trick (team B), team B 13-0
        for (k = 0; k < 13; k = k + 1) winners[k] = 2'd1;
        play_game(2'b00, "Game 4: team B 13-0, tarneeb clubs");

        // Reset during card loading, then a full game
        do_start(2'b11);
        @(negedge clk) begin
            start = 1'b0;
            card  = 8'h08;
        end
        @(negedge clk) card = 8'h09;
        do_reset;
        check_outputs(1'b0, 1'b0, "Reset during loading");
        for (k = 0; k < 13; k = k + 1) winners[k] = 2'd0;
        play_game(2'b11, "New game after loading reset");

        // Reset after one completed trick, then a full game
        do_start(2'b10);
        play_trick(8'h08, 8'h09, 8'h0A, 8'h0B);
        @(posedge clk) #1;
        check_outputs(1'b0, 1'b0, "After first trick");
        do_reset;
        check_outputs(1'b0, 1'b0, "Reset after completed trick");
        for (k = 0; k < 13; k = k + 1) winners[k] = 2'd1;
        play_game(2'b10, "New game after second-trick reset");

        // Start pulse in the middle of a game (must be ignored)
        enable_midgame_start = 1'b1;
        for (k = 0; k < 13; k = k + 1) winners[k] = k + 1;
        winners[12] = 2'd2;
        play_game(2'b11, "Midgame start ignored");
        enable_midgame_start = 1'b0;

        // Reset while the result is shown
        check_outputs(1'b1, 1'b0, "Winner visible before reset");
        do_reset;
        #1;
        check_outputs(1'b0, 1'b0, "Reset clears shown result");

        // Game that uses the handout's Table 1 tricks (lead-suit win)
        test_lead_suit_final;

        $display("--------------------------------");
        $display("Passed: %0d  Failed: %0d", pass_count, fail_count);
        $display("--------------------------------");
        $finish;
    end

endmodule