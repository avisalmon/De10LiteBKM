// The answer top, used by the checker's self-test.
// Lesson 3: a seconds counter. Three kinds of blocks, wired together here (a "hierarchy"):
//
//   MAX10_CLK1_50 --> [ tick_gen ] --tick--> [ counter ] --value--> [ hex7seg ] --> HEX0
//      50 MHz          one tick a second       0 .. 9                 the digit
//
// The top only connects blocks. Each block is a module in its own file, and each line below that starts with a
// module's name puts one copy of that block into the chip. KEY0 (pressed) starts again from 0.

module count_top #(
	parameter int TICKS = 50_000_000      // clocks per second (the checker uses a small number to simulate fast)
) (
	input  logic       MAX10_CLK1_50,     // the board's 50 MHz clock
	input  logic [1:0] KEY,               // the two push buttons: 0 while pressed
	input  logic [9:0] SW,
	output logic [9:0] LEDR,
	output logic [7:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5
);

	logic clk, reset, tick;
	assign clk   = MAX10_CLK1_50;
	assign reset = ~KEY[0];               // pressed = 0, so ~ makes reset 1 while KEY0 is held

	tick_gen #(.TICKS(TICKS)) second (.clk(clk), .reset(reset), .tick(tick));

	logic [3:0] ones;
	logic       ones_carry;
	counter #(.MAX(9)) ones_counter (.clk(clk), .reset(reset), .en(tick), .value(ones), .carry(ones_carry));

	hex7seg digit0 (.value(ones), .seg(HEX0));

	// LEDR0 changes at every tick: it blinks, so you can see the seconds even if the counter is wrong.
	logic blink;
	always_ff @(posedge clk) begin
		if (reset)     blink <= 1'b0;
		else if (tick) blink <= ~blink;
	end
	assign LEDR[0]   = blink;
	assign LEDR[9:1] = '0;

	logic [3:0] tens;
	counter #(.MAX(5)) tens_counter (.clk(clk), .reset(reset), .en(ones_carry), .value(tens), .carry());
	hex7seg digit1 (.value(tens), .seg(HEX1));
	assign HEX2 = 8'hFF;
	assign HEX3 = 8'hFF;
	assign HEX4 = 8'hFF;
	assign HEX5 = 8'hFF;

endmodule
