// Unit test of lib/rtl/wave_player.sv with a 64-sample file (wave_test.hex: sample i = 500 * i - 16000, a ramp):
// at rate 1 every stored sample comes out, at rate 1/2 the samples between are the midpoints, at rate 2 every
// second one, at an odd rate every output is on the line; it stops at the end and is silent; volume scales;
// start plays it again, also in the middle of a run.
// sim-sources: lib/rtl/wave_player.sv
`timescale 1ns/1ps

module tb_wave_player;

reg					clk = 0;
reg					tick = 0, start = 0;
reg	[17:0]		rate = 18'd65536;
reg	[11:0]		volume = 12'd4095;
wire					playing;
wire signed [15:0]	sample;

wave_player #(.ADDR_W(6), .LEN(64), .FILE("wave_test.hex")) dut (.*);

always #10 clk = !clk;

integer errors = 0, checks = 0;
task check(input ok, input [319:0] what);
	begin
		checks = checks + 1;
		if (!ok) begin
			errors = errors + 1;
			$display("FAIL: %0s (t=%0t) sample=%0d", what, $time, sample);
		end
	end
endtask

task one_sample;
	begin
		@(posedge clk); tick <= 1;
		@(posedge clk); tick <= 0;
		repeat (12) @(posedge clk);
	end
endtask

task strike;
	begin
		@(posedge clk); start <= 1;
		@(posedge clk); start <= 0;
		@(posedge clk); #1;
	end
endtask

// the value the ramp has at position p (in 1/65536 of a sample), times volume / 4096, rounded down
function integer line(input integer p, input integer vol);
	integer v;
	begin
		v = 500 * (p >>> 16) - 16000 + ((500 * (p & 65535)) >>> 16);
		line = (v * vol) >>> 12;
	end
endfunction

integer n, p, count;

task play(input integer r, input integer vol, input [319:0] what);
	begin
		rate = r; volume = vol;
		strike;
		p = 0; count = 0;
		while (playing) begin
			one_sample;
			check(sample === line(p, vol), what);
			p = p + r;
			count = count + 1;
		end
		one_sample;
		check(sample === 0 && !playing, "silent after the end");
	end
endtask

initial begin
	repeat (4) @(posedge clk);
	one_sample;
	check(sample === 0 && !playing, "silent before the first start");

	play(65536, 4095, "rate 1: every stored sample");
	check(count == 63, "rate 1: 63 samples, then the end");
	play(32768, 4095, "rate 1/2: the midpoints");
	check(count == 126, "rate 1/2: twice as long");
	play(131072, 4095, "rate 2: every second sample");
	check(count == 32, "rate 2: half as long");
	play(69433, 4095, "a semitone up: on the line");
	play(65536, 2048, "half volume");
	play(65536, 0, "volume 0");

	// start again in the middle of a run
	rate = 65536; volume = 4095;
	strike;
	for (n = 0; n < 20; n = n + 1) one_sample;
	check(sample === line(19 * 65536, 4095), "20 samples in");
	strike;
	one_sample;
	check(sample === line(0, 4095) && playing, "start in the middle plays from the beginning");

	$display("%0d checks", checks);
	if (errors == 0 && checks == 419) $display("PASS");
	else $display("FAIL: %0d errors in %0d checks", errors, checks);
	$finish;
end

endmodule
