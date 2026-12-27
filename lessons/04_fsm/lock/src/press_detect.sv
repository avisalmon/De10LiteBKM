// press_detect: turns a push button into one clean pulse, one clock long, for each press. Complete: use it as it is.
//
//   key_n   the button's pin: 0 while pressed (like KEY0 and KEY1 on the board)
//   press   1 for exactly one clock when the button goes down, however long it is held
//
// Inside: two registers bring the button into the clock's world (a "synchronizer"); a counter waits until the
// button has stayed the same for DEBOUNCE clocks (a mechanical button bounces for a few ms when pressed); then a
// register remembers the last steady level, and "press" is 1 in the one clock where it changes from up to down.

module press_detect #(
	parameter int DEBOUNCE = 500_000      // clocks the button must stay steady: 10 ms at 50 MHz
) (
	input  logic clk,
	input  logic key_n,
	output logic press
);

	logic s1, s2;                         // the synchronizer
	always_ff @(posedge clk) begin
		s1 <= ~key_n;                     // 1 = pressed
		s2 <= s1;
	end

	logic [$clog2(DEBOUNCE+1)-1:0] count = '0;
	logic steady = 1'b0;                  // the debounced level: 1 = pressed
	logic steady_was = 1'b0;
	always_ff @(posedge clk) begin
		if (s2 == steady)
			count <= '0;
		else if (count == DEBOUNCE - 1) begin
			count  <= '0;
			steady <= s2;
		end else
			count <= count + 1'b1;
		steady_was <= steady;
	end

	assign press = steady & ~steady_was;  // up last clock, down now: one clock long

endmodule
