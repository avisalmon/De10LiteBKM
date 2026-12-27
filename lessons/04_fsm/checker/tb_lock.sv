// The checker's own testbench for lesson 4 (check_lock.py runs it; the student never edits it).
// Default (--edge): the student's lock_top (DEBOUNCE = 4) with real-looking presses of KEY1, each held for 60
// clocks: 3, 1, 4 must open the lock (LEDR all on); 3, 1, 5 must not.
// -D FOUR (--four): the code is four digits, 3 1 4 1: 3 1 4 must not open, 3 1 4 1 must, 3 1 4 2 must not.
// sim-sources: ../src/press_detect.sv ../src/lock_fsm.sv ../src/hex7seg.sv ../src/lock_top.sv
`timescale 1ns/1ns

module tb_lock;
	logic clk = 0;
	always #5 clk = ~clk;
	logic [1:0] KEY = 2'b11;
	logic [9:0] SW = '0, LEDR;
	logic [7:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5;
	integer errors = 0;

	lock_top #(.DEBOUNCE(4)) dut (.MAX10_CLK1_50(clk), .KEY(KEY), .SW(SW), .LEDR(LEDR),
		.HEX0(HEX0), .HEX1(HEX1), .HEX2(HEX2), .HEX3(HEX3), .HEX4(HEX4), .HEX5(HEX5));

	task automatic lock_again;
		KEY[0] = 0; repeat (20) @(posedge clk); KEY[0] = 1; repeat (20) @(posedge clk);
	endtask

	// set the digit, press KEY1 and hold it 60 clocks (a person holds it ~0.1 s = 5 million clocks), let go
	task automatic enter(input [3:0] d);
		SW[3:0] = d; repeat (10) @(posedge clk);
		KEY[1] = 0; repeat (60) @(posedge clk);
		KEY[1] = 1; repeat (60) @(posedge clk);
	endtask

	task automatic expect_open(input logic want, input string seq);
		#1;
		if (want && LEDR !== 10'h3FF) begin $display("WRONG the code %s should open the lock, but it stays closed", seq); errors = errors + 1; end
		if (!want && LEDR !== 10'h000) begin $display("WRONG the code %s should not open the lock, but it opened", seq); errors = errors + 1; end
	endtask

	initial begin
		repeat (5) @(posedge clk);
		lock_again;
`ifndef FOUR
		enter(3); enter(1); enter(4); expect_open(1, "3 1 4");
		lock_again; expect_open(0, "(after KEY0)");
		enter(3); enter(1); enter(5); expect_open(0, "3 1 5");
		lock_again;
		enter(3); enter(1); enter(4); expect_open(1, "3 1 4 (a second time)");
`else
		enter(3); enter(1); enter(4); expect_open(0, "3 1 4 (only three digits now)");
		enter(1); expect_open(1, "3 1 4 1");
		lock_again;
		enter(3); enter(1); enter(4); enter(2); expect_open(0, "3 1 4 2");
		lock_again;
		enter(3); enter(1); enter(4); enter(1); expect_open(1, "3 1 4 1 (a second time)");
`endif
		if (errors == 0) $display("PASS");
		else             $display("FAIL: %0d wrong", errors);
		$stop;
	end
endmodule
