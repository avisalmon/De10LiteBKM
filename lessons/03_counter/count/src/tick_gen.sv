// tick_gen: a one-clock pulse, "tick", every TICKS clocks. With the board's 50 MHz clock and TICKS = 50_000_000,
// that is one tick per second. This module is complete: read it, don't change it.
//
// How: a register "count" goes 0, 1, 2 ... TICKS-1 and back to 0, one step at every rising edge of clk.
// tick is 1 during the single clock where count is at TICKS-1, so it lasts 20 ns once a second.

module tick_gen #(
	parameter int TICKS = 50_000_000      // clocks between two ticks (the top sets it)
) (
	input  logic clk,                     // the 50 MHz clock
	input  logic reset,                   // 1 = start again from 0
	output logic tick                     // 1 for one clock, every TICKS clocks
);

	// $clog2(TICKS) = how many bits it takes to count up to TICKS: 26 for 50 million.
	logic [$clog2(TICKS)-1:0] count;

	always_ff @(posedge clk) begin        // everything in here happens only at a rising edge of clk
		if (reset || count == TICKS - 1)
			count <= '0;                  // '0 = all bits 0
		else
			count <= count + 1'b1;
	end

	assign tick = (count == TICKS - 1);

endmodule
