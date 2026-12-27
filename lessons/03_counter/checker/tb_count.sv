// The checker's own testbench for lesson 3 (check_count.py runs it; the student never edits it).
// Default (--wrap): the student's counter alone, with MAX = 9 and MAX = 5: reset, counting only on en, back to 0
// after MAX.
// -D TOP (--tens): also the carry, and the student's count_top (TICKS = 4) for 130 ticks: HEX0 shows the seconds'
// ones, HEX1 the tens, 00 .. 59 and around again; HEX2 .. HEX5 dark.
// sim-sources: ../src/tick_gen.sv ../src/counter.sv ../src/hex7seg.sv ../src/count_top.sv ./hex7seg_ok.sv
`timescale 1ns/1ns

module tb_count;
	logic clk = 0, reset = 1, en = 0;
	always #5 clk = ~clk;
	logic [3:0] v9, v5;
	logic c9, c5;
	integer i, n, errors = 0, shown = 0;

	counter #(.MAX(9)) d9 (.clk(clk), .reset(reset), .en(en), .value(v9), .carry(c9));
	counter #(.MAX(5)) d5 (.clk(clk), .reset(reset), .en(en), .value(v5), .carry(c5));

	task automatic bad(input string msg);
		if (shown < 6) $display("WRONG %s", msg);
		shown = shown + 1; errors = errors + 1;
	endtask

	// one clock with en = e; then compare with the expected counts
	task automatic step(input logic e);
		en = e; @(posedge clk); #1; en = 0;
	endtask

`ifdef TOP
	logic [1:0] KEY = 2'b10;   // KEY0 held (reset) at the start
	logic [9:0] SW = '0, LEDR;
	logic [7:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5, want0, want1;
	logic [3:0] w0, w1;
	count_top #(.TICKS(4)) top (.MAX10_CLK1_50(clk), .KEY(KEY), .SW(SW), .LEDR(LEDR),
		.HEX0(HEX0), .HEX1(HEX1), .HEX2(HEX2), .HEX3(HEX3), .HEX4(HEX4), .HEX5(HEX5));
	hex7seg_ok r0 (.value(w0), .seg(want0));
	hex7seg_ok r1 (.value(w1), .seg(want1));
`endif

	initial begin
		repeat (2) @(posedge clk); #1;
		if (v9 !== 4'd0) bad("after reset the counter should be 0");
		reset = 0;
		// no en: must hold
		repeat (3) @(posedge clk); #1;
		if (v9 !== 4'd0) bad("without en the counter must not count (it moved while en was 0)");
		for (i = 1; i <= 25; i = i + 1) begin
			step(1);
			if (v9 !== i % 10) bad($sformatf("MAX=9: after %0d steps the count should be %0d, it is %0d", i, i % 10, v9));
			if (v5 !== i % 6)  bad($sformatf("MAX=5: after %0d steps the count should be %0d, it is %0d", i, i % 6, v5));
			step(0);
			if (v9 !== i % 10) bad("without en the counter must not count (it moved while en was 0)");
		end
`ifdef TOP
		// carry: from 0, count to 9 and check carry at each value, with and without en
		reset = 1; @(posedge clk); #1; reset = 0;
		for (i = 0; i <= 9; i = i + 1) begin
			en = 0; #1;
			if (c9 !== 1'b0) bad($sformatf("carry should be 0 while en is 0 (count %0d)", v9));
			en = 1; #1;
			if (i == 9 && c9 !== 1'b1) bad("carry should be 1 when the count is 9 and en is 1");
			if (i != 9 && c9 !== 1'b0) bad($sformatf("carry should be 0 at count %0d", i));
			@(posedge clk); #1; en = 0;
		end
		// the whole top
		repeat (3) @(posedge clk); #1; KEY = 2'b11;
		for (n = 0; n <= 130; n = n + 1) begin
			w0 = n % 10; w1 = (n / 10) % 6; #1;
			if (HEX0 !== want0) bad($sformatf("after %0d seconds HEX0 should show %0d", n, w0));
			if (HEX1 !== want1) bad($sformatf("after %0d seconds HEX1 should show %0d", n, w1));
			if ({HEX2, HEX3, HEX4, HEX5} !== 32'hFFFFFFFF) bad("HEX2 .. HEX5 should stay dark");
			repeat (4) @(posedge clk); #1;
		end
`endif
		if (errors == 0) $display("PASS");
		else             $display("FAIL: %0d wrong", errors);
		$stop;
	end
endmodule
