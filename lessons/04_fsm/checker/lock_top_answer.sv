// The answer top (task 1), used by the checker's self-test.
// Lesson 4: a combination lock on the board.
//
//   SW3 .. SW0  the digit (HEX5 shows it)        KEY1  enter the digit        KEY0  lock again
//   HEX0        the state number                  LEDR  all on when the lock is open
//
// The code is 3, 1, 4. Try it on the board. Does it open? Lesson 4's page shows how to look inside with Signal Tap.

module lock_top #(
	parameter int DEBOUNCE = 500_000      // for press_detect (the checker simulates with a small number)
) (
	input  logic       MAX10_CLK1_50,
	input  logic [1:0] KEY,
	input  logic [9:0] SW,
	output logic [9:0] LEDR,
	output logic [7:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5
);

	logic clk, reset, enter, is_open;
	logic [2:0] state_num;
	assign clk   = MAX10_CLK1_50;
	assign reset = ~KEY[0];

	press_detect #(.DEBOUNCE(DEBOUNCE)) enter_key (.clk(clk), .key_n(KEY[1]), .press(enter));

	lock_fsm fsm (.clk(clk), .reset(reset), .enter(enter), .digit(SW[3:0]), .state_num(state_num), .is_open(is_open));

	hex7seg show_digit (.value(SW[3:0]), .seg(HEX5));
	hex7seg show_state (.value({1'b0, state_num}), .seg(HEX0));
	assign {HEX1, HEX2, HEX3, HEX4} = {4{8'hFF}};
	assign LEDR = is_open ? 10'h3FF : 10'h000;

endmodule
