// Lesson 2: the 7-segment display. Four switches, SW[3:0], make a number 0 .. 15; HEX0 shows it as 0 .. 9, A .. F.
//
// The top module only connects things: the digit decoder itself is the module hex7seg (in hex7seg.sv), and the
// line "hex7seg digit0 (...)" below puts one copy of it into the chip, wired to SW[3:0] and HEX0.

module seg_top (
	input  logic [9:0] SW,
	output logic [9:0] LEDR,
	output logic [7:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5
);

	assign LEDR[3:0] = SW[3:0];   // the same number in binary, on the LEDs above the switches
	assign LEDR[9:4] = '0;

	hex7seg digit0 (.value(SW[3:0]), .seg(HEX0));   // one decoder: SW[3:0] in, HEX0 out

	// The other displays stay dark: 1 turns a segment off on this board, and 8'hFF is eight 1s.
	assign HEX1 = 8'hFF;
	assign HEX2 = 8'hFF;
	assign HEX3 = 8'hFF;
	assign HEX4 = 8'hFF;
	assign HEX5 = 8'hFF;

endmodule
