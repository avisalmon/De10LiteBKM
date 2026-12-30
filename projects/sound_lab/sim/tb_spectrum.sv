// The live spectrum, end to end: a source (the sine, then the piano file) -> spectrum (4:1 average, window, fft_r2,
// log) -> the bar memory -> spectrum_screen, drawn into picture files to look at (logs/spectrum_*.ppm).
// Checked in numbers: a 440 Hz sine peaks in bar 9 (9.2 x 47.7 Hz) at the height a full-scale tone must have, far
// bars stay empty; 1760 Hz peaks in bar 37; half the volume is 8 steps (6 dB) lower; the piano's A4 shows its
// fundamental in bar 9 and its second harmonic near bar 18; knocked out of step, it recovers by itself.
// sim-sources: ../src/spectrum.sv ../src/spectrum_screen.sv ../src/fft_r2.sv lib/rtl/font8x8.sv lib/rtl/ram_dp.sv lib/rtl/sine_gen.sv lib/rtl/wave_player.sv
`timescale 1ns/1ps

module tb_spectrum;

reg				clk = 0;
always #10 clk = !clk;

integer errors = 0, checks = 0;
task check(input ok, input [399:0] what);
	begin
		checks = checks + 1;
		if (!ok) begin
			errors = errors + 1;
			$display("FAIL: %0s (t=%0t)", what, $time);
		end
	end
endtask

// ---- a tick every 16 clocks, the two sources
reg	[3:0]		div = 0;
reg				tick = 0;
always @(posedge clk) begin
	div <= div + 1'b1;
	tick <= (div == 0);
end

reg				src = 0, strike = 0;
reg	[31:0]	step = 32'd38702809;
reg	[11:0]	volume = 12'd4095;
wire signed [15:0]	s_sine, s_piano;
wire				playing;
sine_gen sine(.clk(clk), .tick(tick), .step(step), .volume(volume), .sample(s_sine));
wave_player #(.ADDR_W(15), .FILE("../assets/piano.hex")) piano(.clk(clk), .tick(tick), .start(strike),
	.rate(18'd32768), .volume(volume), .playing(playing), .sample(s_piano));
wire signed [15:0]	sample = src ? s_piano : s_sine;

// ---- the design under test
wire	[6:0]		bar_addr, bar_d, rd_addr, bar_q;
wire				bar_we, done;
spectrum #(.TWIDDLE_FILE("../assets/twiddle.hex"), .HANN_FILE("../assets/hann.hex")) dut(
	.clk(clk), .rst(1'b0), .tick(tick), .sample(sample), .bar_addr(bar_addr), .bar_d(bar_d), .bar_we(bar_we), .done(done),
	.dbg_in(), .dbg_out());
ram_dp #(.WIDTH(7), .AW(7)) bars_ram(.wr_clk(clk), .wr_addr(bar_addr), .wr_d(bar_d), .we(bar_we),
	.rd_clk(clk), .rd_addr(rd_addr), .rd_q(bar_q));

reg				vsync = 1;
reg	[31:0]	pxl_x = 0, pxl_y = 0;
reg	[2:0]		mode = 0;
reg	[15:0]	hz_bcd = 16'h0440;
wire	[3:0]		r, g, b;
spectrum_screen screen(.clk(clk), .vsync(vsync), .pxl_x(pxl_x), .pxl_y(pxl_y), .mode(mode), .hz_bcd(hz_bcd),
	.bar_addr(rd_addr), .bar_q(bar_q), .Red(r), .Green(g), .Blue(b));

// the bars as written
reg	[6:0]		bars [0:127];
integer			spectra = 0, i;
initial for (i = 0; i < 128; i = i + 1) bars[i] = 0;
always @(posedge clk) begin
	if (bar_we) bars[bar_addr] = bar_d;
	if (done) spectra = spectra + 1;
end

task wait_spectra(input integer count);
	integer target;
	begin
		target = spectra + count;
		wait (spectra == target);
		repeat (4) @(posedge clk);
	end
endtask

integer p, h, best;
task find_peak(input integer from, input integer to);
	integer k;
	begin
		best = from;
		for (k = from; k <= to; k = k + 1)
			if (bars[k] > bars[best]) best = k;
		p = best;
	end
endtask

task render(input [799:0] name);
	integer f, px, py;
	begin
		vsync = 0;
		repeat (4) @(posedge clk);
		vsync = 1;
		f = $fopen(name, "w");
		$fwrite(f, "P3\n640 480\n15\n");
		for (py = 0; py < 480; py = py + 1)
			for (px = 0; px < 640; px = px + 1) begin
				@(posedge clk); #1;
				pxl_x = px; pxl_y = py;
				@(negedge clk);
				$fwrite(f, "%0d %0d %0d\n", r, g, b);
			end
		$fclose(f);
	end
endtask


initial begin
	// ---- a 440 Hz sine at full volume
	wait_spectra(3);
	find_peak(0, 127);
	$display("440 Hz: peak in bar %0d, height %0d; bar 60 = %0d", p, bars[p], bars[60]);
	check(p == 9, "440 Hz peaks in bar 9");
	check(bars[9] >= 84 && bars[9] <= 90, "a full-scale tone is about 88 high");
	check(bars[60] <= 8 && bars[120] <= 8, "far bars stay empty");

	// ---- 1760 Hz
	step = 32'd154811237; hz_bcd = 16'h1760;
	wait_spectra(3);
	$display("1760 Hz: bar 37 = %0d, bar 36 = %0d, bar 38 = %0d", bars[37], bars[36], bars[38]);
	check(bars[37] >= 84 && bars[37] >= bars[36] && bars[37] >= bars[38], "1760 Hz peaks in bar 37");
	render("../logs/spectrum_sine.ppm");

	// ---- half the volume: 6 dB = 8 steps lower, once the bar has had time to fall
	h = bars[37];
	volume = 12'd2048;
	wait_spectra(14);
	$display("half volume: bar 37 = %0d (was %0d)", bars[37], h);
	check(h - bars[37] >= 7 && h - bars[37] <= 9, "half the volume is 8 steps lower");

	// ---- knocked out of step (as a bad start-up could): the FFT loses count of its samples and would wait for
	//      ever; the watchdog starts both again and the spectrum comes back
	wait (dut.collecting && dut.n == 8'd100);
	force dut.fft.cnt = 8'd3;
	@(posedge clk);
	release dut.fft.cnt;
	h = spectra;
	wait_spectra(4);
	find_peak(30, 45);
	$display("after the knock: peak in bar %0d, height %0d", p, bars[p]);
	check(p == 37 && bars[37] >= 76, "the spectrum recovers after losing step");

	// ---- the piano file, struck once: its fundamental and second harmonic
	volume = 12'd4095; src = 1; mode = 3'd1; hz_bcd = 16'h0440;
	@(posedge clk); strike <= 1;
	@(posedge clk); strike <= 0;
	wait_spectra(100);											// the sine's bars fall away (one step per spectrum)
	@(posedge clk); strike <= 1;
	@(posedge clk); strike <= 0;
	wait_spectra(5);
	find_peak(4, 14);
	$display("piano: fundamental in bar %0d (%0d), bars 17..19 = %0d %0d %0d", p, bars[p], bars[17], bars[18], bars[19]);
	check(p == 9, "the piano's A4 has its fundamental in bar 9");
	check(bars[18] > 30 || bars[19] > 30, "and a second harmonic near bar 18");
	render("../logs/spectrum_piano.ppm");

	$display("%0d checks", checks);
	if (errors == 0 && checks == 8) $display("PASS");
	else $display("FAIL: %0d errors in %0d checks", errors, checks);
	$finish;
end

endmodule
