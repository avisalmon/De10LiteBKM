// hex7seg: one hex digit (0 .. 15) drawn on the 7 segments of one display.
//
//        a
//      f   b
//        g
//      e   c
//        d     .dp
//
// seg[0] is segment a ... seg[6] is g, seg[7] the dot. On the DE10-Lite a segment lights when its pin is 0
// ("active low"), so the table lists the segments that should be ON (1), and the last line flips every bit.

module hex7seg (
	input  logic [3:0] value,
	output logic [7:0] seg
);

	logic [6:0] on;   // on[6] is g ... on[0] is a: 1 = this segment lights

	always_comb begin
		case (value)
			//            gfedcba
			4'h0: on = 7'b0111111;
			4'h1: on = 7'b0000110;
			4'h2: on = 7'b1011011;
			4'h3: on = 7'b1001111;
			4'h4: on = 7'b1100110;
			4'h5: on = 7'b1101101;
			4'h6: on = 7'b1111101;
			4'h7: on = 7'b0000111;
			4'h8: on = 7'b1111111;
			4'h9: on = 7'b1101111;
			4'hA: on = 7'b1110111;
			4'hB: on = 7'b1111100;
			4'hC: on = 7'b0111001;
			4'hD: on = 7'b1011110;
			4'hE: on = 7'b1111001;
			4'hF: on = 7'b1110001;
			default: on = 7'b0000000;
		endcase
	end

	assign seg = {1'b1, ~on};   // the dot stays off; ~ flips every bit, because 0 lights a segment on this board

endmodule
