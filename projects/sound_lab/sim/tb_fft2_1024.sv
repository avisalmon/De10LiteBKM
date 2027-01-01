// Unit test of src/fft2_1024.sv against the bit-exact model (assets/analyzer_model.py, fft1024).
// Make the vectors first: python projects/sound_lab/assets/analyzer_model.py expect
// sim/fft2_in.hex: a count, then per vector 1024 pairs {a 18, b 18}; sim/fft2_out.hex: a count, then per vector
// bins 0..511 as {a_re, a_im, b_re, b_im} (18 bits each). Every bit of every bin must match.
// Fed three ways: one pair per clock, one pair every 4 clocks, and after a start that `rst` throws away.
// sim-sources: ../src/fft2_1024.sv
`timescale 1ns/1ps

module tb_fft2_1024;

reg		clk = 0;
always #10 clk = !clk;

reg					rst = 0, in_valid = 0;
reg signed [17:0]	in_a = 0, in_b = 0;
wire				out_valid, busy;
wire	[8:0]		out_k;
wire signed [17:0]	a_re, a_im, b_re, b_im;
fft2_1024 #(.TWIDDLE_FILE("../assets/twiddle1024.hex")) dut(.clk(clk), .rst(rst), .in_valid(in_valid), .in_a(in_a),
	.in_b(in_b), .out_valid(out_valid), .out_k(out_k), .out_a_re(a_re), .out_a_im(a_im), .out_b_re(b_re),
	.out_b_im(b_im), .busy(busy));

localparam NV = 5;									// vectors in the files
reg	[35:0]	vin [0:NV * 1024];
reg	[71:0]	vout [0:NV * 512];
integer	nv, v, n, errors = 0, checks = 0, got, t_last_in, t_done, clk_cnt = 0, e0;

always @(posedge clk) clk_cnt = clk_cnt + 1;

task check(input ok, input [319:0] what);
	begin
		checks = checks + 1;
		if (!ok) begin
			errors = errors + 1;
			if (errors < 20) $display("FAIL: %0s (vector %0d, bin %0d, t=%0t)", what, v, got, $time);
		end
	end
endtask

task feed(input integer count, input integer gap);
	integer i, g;
	begin
		for (i = 0; i < count; i = i + 1) begin
			{in_a, in_b} <= vin[1 + v * 1024 + i];
			in_valid <= 1;
			@(posedge clk);
			in_valid <= 0;
			for (g = 0; g < gap; g = g + 1) @(posedge clk);
		end
		t_last_in = clk_cnt;
	end
endtask

// out_valid comes one clock after the bin: compare as it comes
always @(posedge clk) if (out_valid) begin
	check(out_k == got, "bins in order");
	check({a_re, a_im, b_re, b_im} === vout[1 + v * 512 + got], "the bin's value");
	if (got < 3 && v == 0 && {a_re, a_im, b_re, b_im} !== vout[1 + v * 512 + got])
		$display("  bin %0d: got %h, model %h", got, {a_re, a_im, b_re, b_im}, vout[1 + v * 512 + got]);
	got = got + 1;
	if (got == 512) t_done = clk_cnt;
end

initial begin
	$readmemh("fft2_in.hex", vin);
	$readmemh("fft2_out.hex", vout);
	nv = vin[0];
	if (nv != NV || vout[0] != NV) begin
		$display("FAIL: no vectors, or not %0d: run analyzer_model.py expect", NV);
		$finish;
	end
	repeat (3) @(posedge clk);
	for (v = 0; v < nv; v = v + 1) begin
		got = 0;
		e0 = errors;
		if (v == 2) begin								// a start thrown away
			feed(300, 0);
			rst <= 1;
			@(posedge clk);
			rst <= 0;
			@(posedge clk);
			check(!busy, "rst: waiting for sample 0 again");
		end
		feed(1024, (v == 1) ? 3 : 0);
		check(busy, "busy after the last sample");
		while (got < 512) @(posedge clk);
		@(posedge clk);
		check(!busy, "idle after the last bin");
		$display("vector %0d: 512 bins, %0d clocks from the last sample to the last bin, %0s", v,
			t_done - t_last_in, (errors == e0) ? "all bits equal" : "WRONG");
	end
	$display("%0d checks", checks);
	if (errors == 0 && checks == nv * 1026 + 1) $display("PASS");
	else $display("FAIL: %0d errors in %0d checks", errors, checks);
	$finish;
end

initial begin
	#20_000_000;
	$display("FAIL: timeout");
	$finish;
end

endmodule
