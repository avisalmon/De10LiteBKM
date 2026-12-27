// The checker's reference top for task 2 (never copied to the student).
module seg_top (input logic [9:0] SW, output logic [9:0] LEDR, output logic [7:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5);
	assign LEDR[3:0] = SW[3:0];
	assign LEDR[9:4] = '0;
	hex7seg digit0 (.value(SW[3:0]), .seg(HEX0));
	hex7seg digit1 (.value(SW[7:4]), .seg(HEX1));
	assign HEX2 = 8'hFF; assign HEX3 = 8'hFF; assign HEX4 = 8'hFF; assign HEX5 = 8'hFF;
endmodule
