// Unit test of lib/rtl/sine_gen.sv against a floating-point sine: the wave's shape at full volume (every sample
// within the 1024-point table's step of the exact sine), its frequency (zero crossings per second), the volume
// scale (half, a small one, zero) and that nothing overflows at the peaks.
// sim-sources: lib/rtl/sine_gen.sv
`timescale 1ns/1ps

module tb_sine_gen;

localparam real FS = 48828.125;
localparam real PI = 3.14159265358979;

reg					clk = 0;
reg					tick = 0;
reg	[31:0]		step = 0;
reg	[11:0]		volume = 0;
wire signed [15:0]	sample;

sine_gen dut (.*);

always #10 clk = !clk;

integer errors = 0, checks = 0;

task check(input ok, input [319:0] what);
	begin
		checks = checks + 1;
		if (!ok) begin
			errors = errors + 1;
			$display("FAIL: %0s (t=%0t)", what, $time);
		end
	end
endtask

real		ph, want, err, worst;
integer	n, crossings, peak, low;
reg signed [15:0] prev;

// one sample: a tick, then 8 clocks for the pipeline (4 are needed)
task one_sample;
	begin
		@(posedge clk); tick <= 1;
		@(posedge clk); tick <= 0;
		repeat (8) @(posedge clk);
	end
endtask

task run(input real freq, input integer vol, input integer count, input real tol);
	begin
		step = $rtoi(freq * 4294967296.0 / FS + 0.5);
		volume = vol;
		worst = 0; crossings = 0; peak = -40000; low = 40000;
		// settle, then line the model's phase up with the generator's
		one_sample;
		ph = dut.phase / 4294967296.0;
		prev = sample;
		for (n = 0; n < count; n = n + 1) begin
			one_sample;
			// the sample now on the output belongs to the phase after this tick
			ph = ph + step / 4294967296.0;
			if (ph >= 1.0) ph = ph - 1.0;
			want = 32767.0 * $sin(2.0 * PI * ph) * vol / 4096.0;
			err = sample - want;
			if (err < 0) err = -err;
			if (err > worst) worst = err;
			if (prev < 0 && sample >= 0) crossings = crossings + 1;
			if (sample > peak) peak = sample;
			if (sample < low) low = sample;
			prev = sample;
		end
		$display("f=%0.2f Hz vol=%0d: worst error %0.1f, peak %0d, low %0d, %0d cycles in %0d samples",
			freq, vol, worst, peak, low, crossings, count);
		check(worst <= tol, "sample close to the exact sine");
	end
endtask

initial begin
	// 440 Hz, full volume, 0.2 s: 88 cycles; the table's step allows 32767 * pi / 1024 = 101 of error
	run(440.0, 4095, 9766, 104.0);
	check(crossings == 88 || crossings == 87, "440 Hz: 88 cycles in 0.2 s");
	check(peak > 32600 && peak <= 32767 && low < -32600 && low >= -32767, "full scale, no overflow");

	run(880.0, 2048, 4000, 54.0);
	check(peak > 16300 && peak < 16390, "half volume gives half the height");

	run(3000.0, 64, 2000, 3.0);
	check(peak > 500 && peak < 514, "volume 64 gives 1/64 of the height");

	run(1000.0, 0, 500, 0.5);
	check(peak == 0 && low == 0, "volume 0 is silence");

	if (errors == 0 && checks == 9) $display("PASS");
	else $display("FAIL: %0d errors in %0d checks", errors, checks);
	$finish;
end

endmodule
