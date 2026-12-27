// The answer state machine (task 2, four digits), used by the checker's self-test.
// lock_fsm: a combination lock, as a state machine. Enter the code one digit at a time: set the digit on the
// switches, press "enter". The right three digits in a row open the lock; a wrong digit starts again from the top.
//
//    IDLE --C1--> GOT1 --C2--> GOT2 --C3--> OPEN      (any wrong digit: back to IDLE; reset: back to IDLE)
//
// Lesson 4: the state machine itself is right. Something outside it is not: find it with Signal Tap.
// Task 2: make the code four digits long (C4 = 1): one more state.

module lock_fsm #(
	parameter logic [3:0] C1 = 4'd3,      // the code: 3, 1, 4
	parameter logic [3:0] C2 = 4'd1,
	parameter logic [3:0] C3 = 4'd4,
	parameter logic [3:0] C4 = 4'd1
) (
	input  logic       clk,
	input  logic       reset,             // 1 = lock again (back to IDLE)
	input  logic       enter,             // 1 = take the digit now
	input  logic [3:0] digit,             // the digit on the switches
	output logic [2:0] state_num,         // the state as a number, for the display
	output logic       is_open
);

	// The states get names; Quartus picks the bits (and draws them in the State Machine Viewer).
	typedef enum logic [2:0] {IDLE, GOT1, GOT2, GOT3, OPEN} state_t;
	state_t state;

	always_ff @(posedge clk) begin
		if (reset)
			state <= IDLE;
		else if (enter) begin
			case (state)
				IDLE:    if (digit == C1) state <= GOT1; else state <= IDLE;
				GOT1:    if (digit == C2) state <= GOT2; else state <= IDLE;
				GOT2:    if (digit == C3) state <= GOT3; else state <= IDLE;
				GOT3:    if (digit == C4) state <= OPEN; else state <= IDLE;
				OPEN:    state <= OPEN;       // stays open until reset (KEY0)
				default: state <= IDLE;
			endcase
		end
	end

	assign state_num = state;
	assign is_open   = (state == OPEN);

endmodule
