// The checker's own testbench for lesson 2 (check_seg.py runs it; the student never edits it).
// Default (--fix): the student's hex7seg against the reference for all 16 values, segment by segment.
// -D TOP (--hex1): the student's seg_top for all 256 values of SW[7:0]: HEX0 shows SW[3:0], HEX1 shows SW[7:4],
// HEX2 .. HEX5 dark.
// sim-sources: ../src/hex7seg.sv ../src/seg_top.sv ./hex7seg_ok.sv
`timescale 1ns/1ns

module tb_seg;
	logic [9:0] SW = '0;
	logic [3:0] v;
	logic [7:0] got, want, want1;
	logic [9:0] LEDR;
	logic [7:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5;
	integer i, s, errors = 0;
	string names = "abcdefg";

	hex7seg     dut (.value(v), .seg(got));
	hex7seg_ok  ref0 (.value(v), .seg(want));
	hex7seg_ok  ref1 (.value(SW[7:4]), .seg(want1));
	seg_top     top (.SW(SW), .LEDR(LEDR), .HEX0(HEX0), .HEX1(HEX1), .HEX2(HEX2), .HEX3(HEX3), .HEX4(HEX4), .HEX5(HEX5));

	initial begin
`ifndef TOP
		for (i = 0; i < 16; i = i + 1) begin
			v = i[3:0]; #1;
			for (s = 0; s < 7; s = s + 1)
				if (got[s] !== want[s]) begin
					$display("WRONG digit %0h: segment %s should be %s", i, names.substr(s, s), want[s] ? "off" : "on");
					errors = errors + 1;
				end
			if (got[7] !== 1'b1) begin $display("WRONG digit %0h: the dot should be off", i); errors = errors + 1; end
		end
`else
		for (i = 0; i < 256; i = i + 1) begin
			SW = {2'b00, i[7:0]}; v = i[3:0]; #1;
			if (HEX0 !== want) begin $display("WRONG HEX0 with SW[3:0]=%0h", i[3:0]); errors = errors + 1; end
			if (HEX1 !== want1) begin $display("WRONG HEX1 with SW[7:4]=%0h", i[7:4]); errors = errors + 1; end
			if ({HEX2, HEX3, HEX4, HEX5} !== 32'hFFFFFFFF) begin $display("WRONG HEX2-HEX5 should stay dark"); errors = errors + 1; end
		end
`endif
		if (errors == 0) $display("PASS");
		else             $display("FAIL: %0d wrong", errors);
		$stop;
	end
endmodule
