// =================================================================
// EECE 320 Project 2: Tarneeb Controller
//
// Hierarchy:
//   tarneeb_controller            top level (spec interface)
//   ├── tarneeb_fsm               control: states, Moore control outputs
//   └── tarneeb_datapath          storage, counters, scoring, result
//       └── tarneeb_referee       reused from Project 1
// =================================================================


// -----------------------------------------------------------------
// Top level: only wires the FSM to the datapath
// -----------------------------------------------------------------
module tarneeb_controller (
    input        clk,
    input        reset,
    input        start,
    input  [7:0] card,
    input  [1:0] tarneeb,
    output       team_a_wins,
    output       team_b_wins
);
    // control (FSM -> datapath)
    wire init_game;     // clear scores, trick counter, leader
    wire load_card;     // shift the current card into the card registers
    wire eval_trick;    // capture the referee's result (actual winning player)
    wire update;        // update score, leader, trick counter
    wire show_result;   // enable the winning-team outputs

    // status (datapath -> FSM)
    wire last_round;    // the trick being played is the 13th

    tarneeb_fsm u_fsm (
        .clk(clk), .reset(reset), .start(start),
        .last_round(last_round),
        .init_game(init_game), .load_card(load_card),
        .eval_trick(eval_trick), .update(update),
        .show_result(show_result)
    );

    tarneeb_datapath u_dp (
        .clk(clk), .reset(reset),
        .card(card), .tarneeb(tarneeb),
        .init_game(init_game), .load_card(load_card),
        .eval_trick(eval_trick), .update(update),
        .show_result(show_result),
        .last_round(last_round),
        .team_a_wins(team_a_wins), .team_b_wins(team_b_wins)
    );

endmodule


// -----------------------------------------------------------------
// FSM: exactly three always blocks, Moore control outputs
// -----------------------------------------------------------------
module tarneeb_fsm (
    input      clk,
    input      reset,
    input      start,
    input      last_round,
    output reg init_game,
    output reg load_card,
    output reg eval_trick,
    output reg update,
    output reg show_result
);
    // State encoding (3-bit binary, 8 states)
    localparam IDLE   = 3'd0,
               L0     = 3'd1,   // load 1st card of the trick
               L1     = 3'd2,
               L2     = 3'd3,
               L3     = 3'd4,   // load 4th card
               EVAL   = 3'd5,   // capture referee result
               UPDATE = 3'd6,   // score + leader + trick counter
               DONE   = 3'd7;   // hold result until start or reset

    reg [2:0] state, next_state;

    // 1) State register (clocked, synchronous active-high reset)
    always @(posedge clk) begin
        if (reset == 1'b1) begin
            state <= IDLE;
        end else begin
            state <= next_state; 
        end
    end

    // 2) Next-state logic (combinational)
    always @(*) begin
        next_state = state;  // default: stay
        case (state)
            IDLE, DONE : // if start == 1'b0, the default keeps it where it is
                if (start == 1'b1)
                    next_state = L0; 
            L0         : next_state = L1;
            L1         : next_state = L2;
            L2         : next_state = L3;
            L3         : next_state = EVAL;
            EVAL       : next_state = UPDATE; 
            UPDATE     : 
                if (last_round == 1'b1) 
                    next_state = DONE; 
                else 
                    next_state = L0; 
        endcase
    end

    // 3) Output logic (combinational, depends on state only)
    always @(*) begin
        init_game   = 1'b0;  // defaults (so that no latches are inferred) 
        load_card   = 1'b0;
        eval_trick  = 1'b0;
        update      = 1'b0;
        show_result = 1'b0;
        case (state)
            IDLE           : init_game = 1'b1;
            L0, L1, L2, L3 : load_card = 1'b1;
            EVAL           : eval_trick = 1'b1;  
            UPDATE         : update = 1'b1; 
            DONE           : 
            begin 
                init_game = 1'b1; 
                show_result = 1'b1; 
            end
        endcase
    end

endmodule


// -----------------------------------------------------------------
// Datapath: registers, counters, referee, winner translation
// -----------------------------------------------------------------
module tarneeb_datapath (
    input        clk,
    input        reset,
    input  [7:0] card,
    input  [1:0] tarneeb,
    input        init_game,
    input        load_card,
    input        eval_trick,
    input        update,
    input        show_result,
    output       last_round,
    output       team_a_wins,
    output       team_b_wins
);
    // Card registers, in play order (c0 = card of the leading player)
    reg  [7:0] c0, c1, c2, c3;

    // Game state
    reg  [1:0] leader;        // player who leads the current trick
    reg  [1:0] win_player;    // actual winning player of the current trick
    reg  [3:0] trick_count;   // completed tricks, 0..13
    reg  [3:0] score_a;       // tricks won by team A (players 0, 2)
    reg  [3:0] score_b;       // tricks won by team B (players 1, 3)
    reg        a_won;         // latched final result

    // Referee output: position within play order, not a player id
    wire [1:0] win_pos;
    wire      unused_valid;  // cards are assumed legal; ignored

    tarneeb_referee u_ref (
        .card0(c0), .card1(c1), .card2(c2), .card3(c3),
        .tarneeb(tarneeb),
        .winner(win_pos),
        .valid(unused_valid)
    );

    // Card registers: shift in one card in every load cycle
    always @(posedge clk) begin
        if (reset||init_game) begin
            c0 <=8'd0;
            c1 <=8'd0;
            c2 <=8'd0;
            c3 <=8'd0;
        end
// if either of the condition is true, we clear the cards registers and initialize all cards to zero
        else if (load_card)begin
            c0 <= c1;
            c1 <= c2;
            c2 <= c3;
            c3 <= card;
        end
    end

    // Game registers: reset / init / evaluate / update
    // (evaluate is done here too: eval_trick and update are never high together)
    always @(posedge clk) begin
        if (reset) begin
            leader      <= 2'd0;
            win_player  <= 2'd0;
            trick_count <= 4'd0;
            score_a     <= 4'd0;
            score_b     <= 4'd0;
            a_won       <= 1'b0;
        end
        else if (init_game) begin
            leader      <= 2'd0;
            win_player  <= 2'd0;
            trick_count <= 4'd0;
            score_a     <= 4'd0;
            score_b     <= 4'd0;
            // a_won is NOT cleared here, so DONE keeps the result
        end
        else if (eval_trick) begin
            // referee gives a position in play order; add the leader to get the actual player
            win_player <= leader + win_pos;
        end
        else if (update) begin
            // win_player[0] = 0 -> team A, 1 -> team B
            if (win_player[0] == 1'b0)
                score_a <= score_a + 1'b1;
            else
                score_b <= score_b + 1'b1;

            // the trick winner leads the next trick
            leader      <= win_player;
            trick_count <= trick_count + 1'b1;

            // on the 13th trick, latch the final result
            // (scores only update at this same edge, so add the last point by hand)
            if (last_round) begin
                if (win_player[0] == 1'b0)
                    a_won <= (score_a + 1'b1) > score_b;
                else
                    a_won <= score_a > (score_b + 1'b1);
            end
        end
    end

    // Status to FSM
    assign last_round = (trick_count == 4'd12);

    // Outputs: only driven while the FSM is in DONE
    assign team_a_wins = show_result && a_won;
    assign team_b_wins = show_result && !a_won;

endmodule


// =================================================================
// Tarneeb Referee (Project 1)
// =================================================================


// ---------------------------------------------------------------
// Top level
// ---------------------------------------------------------------

module tarneeb_referee (
    input  [7:0] card0, card1, card2, card3,
    input  [1:0] tarneeb,
    output [1:0] winner,
    output       valid
);
    wire       inputs_valid;
    wire [1:0] winner_candidate;

    input_validator u_val (
        .card0(card0), .card1(card1), .card2(card2), .card3(card3),
        .valid(inputs_valid)
    ); // outputs into inputs_valid

    trick_evaluator u_eval (
        .card0(card0), .card1(card1), .card2(card2), .card3(card3),
        .tarneeb(tarneeb),
        .winner(winner_candidate)
    ); // outputs into winner_candidate

    assign valid  = inputs_valid;
    // Logic: winner is winner_candidate if valid, otherwise return 2'b00
    assign winner = valid ? winner_candidate : 2'b00;

endmodule

// ---------------------------------------------------------------
// Input validation
// ---------------------------------------------------------------

/*
By convention, we consider invalid input to be (valid = 0, winner = 00) such that:
    - any rank is < 2 or > 14
    - any two cards are identical (same rank and same suit) 
Reference: circuit specification, section 3.3 (project handout). 
Note: the reason why duplicates are invalid is because a deck has only ONE of each card. 
*/

module input_validator (
    input  [7:0] card0, card1, card2, card3,
    output       valid
);
    // This function validates that ranks in 2..14 and no duplicate cards are present 
    wire ok0, ok1, ok2, ok3;
    wire ranks_ok;
    wire no_dupes;

    rank_checker rc0 (.card(card0), .ok(ok0));
    rank_checker rc1 (.card(card1), .ok(ok1));
    rank_checker rc2 (.card(card2), .ok(ok2));
    rank_checker rc3 (.card(card3), .ok(ok3));

    // Check if all ranks are legal (4 ok's)
    assign ranks_ok = ({ok0, ok1, ok2, ok3} == 4'b1111) ? 1'b1 : 1'b0;

    // Check eza fi duplicates, i.e. compare all 6 pairs (01, 02, 03, 12, 13, 23) on the full 8 bits
    assign no_dupes = (card0 != card1) && (card0 != card2) && (card0 != card3) && 
                      (card1 != card2) && (card1 != card3) && (card2 != card3);

    assign valid = ranks_ok & no_dupes;

endmodule

// ---------------------------------------------------------------
// ---------------------------------------------------------------

module rank_checker (
    input  [7:0] card,
    output reg ok
);
    // This function validates the rank of an individual card, i.e. checks if 2 <= card[7:2] <= 14
    // Note the ranks in Tarneeb: 2 < 3 < ... < 10 < J(11) < Q(12) < K(13) < A(14).
    wire [5:0] rank = card[7:2]; // for readability

    always @(*) begin // keep in mind that always @(*) forces ok to be a reg
        if ((rank >= 6'd2) && (rank <= 6'd14))
            ok = 1'b1;
        else
            ok = 1'b0;
    end

endmodule

// ---------------------------------------------------------------
// Input and game outcome evaluation
// ---------------------------------------------------------------

module trick_evaluator (
    input  [7:0] card0, card1, card2, card3,
    input  [1:0] tarneeb,
    output [1:0] winner
);
    /*
    "A trick consists of four cards played in sequence, one by each player. 
    The first card played determines the lead suit."
    -- Relevant Tarneeb Rules (Section 2)
    */
    // This function evaluates the outcome (winner) of any given trick. 
    wire [1:0] lead = card0[1:0];

    wire b1, b2, b3; // intermediate variables to store whether challenger beat current best
    wire [7:0] best01, best012;
    wire [1:0] idx01,  idx012;

    // Round 1: card1 vs card0 (so best over indices 0 and 1)
    card_beats cb1 (.challenger(card1), .best(card0),
                    .lead(lead), .tarneeb(tarneeb), .beats(b1)); // output feeds into b1
    assign best01 = b1 ? card1 : card0; 
    assign idx01  = b1 ? 2'd1  : 2'd0;

    // Round 2: card2 vs best card so far (so best over indices 0, 1, and 2)
    card_beats cb2 (.challenger(card2), .best(best01),
                    .lead(lead), .tarneeb(tarneeb), .beats(b2));
    assign best012 = b2 ? card2 : best01;
    assign idx012  = b2 ? 2'd2  : idx01; 

    // Round 3: card3 vs best card so far (so best over indices 0, 1, 2, and 3)
    card_beats cb3 (.challenger(card3), .best(best012),
                    .lead(lead), .tarneeb(tarneeb), .beats(b3));
    
    assign winner = b3 ? 2'd3 : idx012;

endmodule

// ---------------------------------------------------------------
// ---------------------------------------------------------------

module card_beats (
    input  [7:0] challenger, // the new card being compared
    input  [7:0] best,       // the current winning card
    input  [1:0] lead,       // lead suit
    input  [1:0] tarneeb,    // trump suit aka "tarneeb"
    output reg   beats
);
    // This functions outputs 1 if the challenger beats the current best card under the tarneeb rules
    wire [1:0] c_suit = challenger[1:0];
    wire [1:0] b_suit = best[1:0];
    wire [5:0] c_rank = challenger[7:2];
    wire [5:0] b_rank = best[7:2];

    /*
    Consider the comparison rules (I don't know Tarneeb and am very bad at card games so I need the memo): 

        1. Challenger is tarneeb
            Case 1: Best is not tarneeb -> challenger wins (keep in mind that any trump beats any non-trump)
            Case 2: Best is also tarneeb -> challenger wins only if its rank is higher.

        2. Challenger is the lead suit (and not tarneeb)
            Case 1: Best is tarneeb -> challenger loses. A non-trump can't beat a trump.
            Case 2: Best is also lead suit -> challenger wins only if its rank is higher.

        3. Challenger is neither tarneeb nor lead
            No matter what: Challenger always loses, whatever its rank.
    
    Keep in mind that best is always either tarneeb or lead suit (as card0 starts).
    */

    // Note: conditions 2 & 3 are grouped together in one check
    always @(*) begin
        beats = 1'b0;
        if((c_suit == tarneeb) && (b_suit != tarneeb)) begin
            beats = 1'b1;
        end
        else if((c_suit == b_suit) && (c_rank > b_rank)) begin
            beats = 1'b1;
        end
    end
endmodule