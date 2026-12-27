// The checker's own testbench for lesson 1: all 1024 switch positions.
// Used by check_first.py; the student never edits this file.
// Default: the starter (every LED follows its switch). -D GATES: the lesson's task (LEDR[0..4] wires,
// LEDR[9] AND, LEDR[8] OR, LEDR[7] XOR of SW[9], SW[8]; LEDR[6] NOT SW[9]; LEDR[5] = SW[7] ? SW[6] : SW[5]).
// sim-sources: ../src/first_top.sv
`timescale 1ns/1ns

module tb_first;

	logic [9:0] SW;
	logic [9:0] LEDR;
	logic [9:0] want;
	integer i, n, errors = 0;
	integer bad [0:9];

	first_top dut (.SW(SW), .LEDR(LEDR));

	initial begin
		for (n = 0; n < 10; n = n + 1) bad[n] = 0;
		for (i = 0; i < 1024; i = i + 1) begin
			SW = i[9:0];
			#1;
			want = SW;
`ifdef GATES
			want[9] = SW[9] & SW[8];
			want[8] = SW[9] | SW[8];
			want[7] = SW[9] ^ SW[8];
			want[6] = ~SW[9];
			want[5] = SW[7] ? SW[6] : SW[5];
`endif
			for (n = 0; n < 10; n = n + 1)
				if (LEDR[n] !== want[n]) bad[n] = bad[n] + 1;
		end
		for (n = 0; n < 10; n = n + 1)
			if (bad[n] != 0) begin
				$display("WRONG LEDR[%0d] in %0d of the 1024 switch positions", n, bad[n]);
				errors = errors + 1;
			end
		if (errors == 0) $display("PASS: every LED is right in all 1024 switch positions");
		else             $display("FAIL: %0d LED(s) wrong", errors);
		$stop;
	end

endmodule
