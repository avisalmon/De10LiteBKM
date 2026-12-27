// The checker's reference answer for lesson 1 (never copied to the student).
module first_top (
	input  logic [9:0] SW,
	output logic [9:0] LEDR
);
	assign LEDR[4:0] = SW[4:0];               // the starter's wires, kept
	assign LEDR[9] = SW[9] & SW[8];           // AND
	assign LEDR[8] = SW[9] | SW[8];           // OR
	assign LEDR[7] = SW[9] ^ SW[8];           // XOR
	assign LEDR[6] = ~SW[9];                  // NOT
	assign LEDR[5] = SW[7] ? SW[6] : SW[5];   // 2:1 mux, SW[7] chooses
endmodule
