// The answer counter, used by the checker's self-test.
module counter #(parameter int MAX = 9) (
	input logic clk, reset, en, output logic [3:0] value, output logic carry);
	always_ff @(posedge clk) begin
		if (reset)   value <= 4'd0;
		else if (en) value <= (value == MAX) ? 4'd0 : value + 4'd1;
	end
	assign carry = en && (value == MAX);
endmodule
