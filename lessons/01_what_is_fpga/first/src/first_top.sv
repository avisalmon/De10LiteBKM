// Your first circuit: the board's switches drive its red LEDs.
//
//   SW[0] .. SW[9]     the 10 slide switches       (up = 1, down = 0)
//   LEDR[0] .. LEDR[9] the 10 red LEDs above them  (1 = on)
//
// The names SW and LEDR are the board's own: the project (first.qsf) already ties each one to its pin.
// Every assign line is a real wire (or a gate) inside the chip, and all of them work at the same time.

module first_top (
	input  logic [9:0] SW,
	output logic [9:0] LEDR
);

	// Ten wires: each switch drives the LED above it. This works as it is: compile it and put it on the board.
	assign LEDR[0] = SW[0];
	assign LEDR[1] = SW[1];
	assign LEDR[2] = SW[2];
	assign LEDR[3] = SW[3];
	assign LEDR[4] = SW[4];
	assign LEDR[5] = SW[5];
	assign LEDR[6] = SW[6];
	assign LEDR[7] = SW[7];
	assign LEDR[8] = SW[8];
	assign LEDR[9] = SW[9];

	// Then the lesson page asks you to turn LEDR[5] .. LEDR[9] into gates. Change those lines here.

endmodule
