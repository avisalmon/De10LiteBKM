// counter: counts 0, 1, 2 ... MAX, then starts again at 0, one step each time "en" is 1 at a clock edge.
// Lesson 3: this module is only half done. It counts, but it never goes back to 0 after MAX, and its carry
// output is always 0. Your two tasks are the two TODO lines below.

module counter #(
	parameter int MAX = 9                 // the last value before going back to 0 (9 for a decimal digit)
) (
	input  logic       clk,               // the 50 MHz clock
	input  logic       reset,             // 1 = go to 0
	input  logic       en,                // 1 = count one step at this clock edge (the tick)
	output logic [3:0] value,             // the count, 0 .. MAX
	output logic       carry              // 1 for one clock when the count goes from MAX back to 0
);

	always_ff @(posedge clk) begin
		if (reset)
			value <= 4'd0;
		else if (en)
			value <= value + 4'd1;        // TODO 1: after MAX, go back to 0 instead
	end

	assign carry = 1'b0;                  // TODO 2 (task 2): 1 exactly when this counter steps from MAX to 0

endmodule
