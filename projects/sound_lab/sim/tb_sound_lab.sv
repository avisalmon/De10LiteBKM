// Sound Lab's own blocks: note_select (every row of its table against the formula, the buttons, hold to repeat,
// the two ends) and volume_ctrl (off, the eight levels 6 dB apart, the ramp between them), then the whole
// chain note_select -> sine_gen -> i2s_tx: the frequency that reaches the amplifier's pins, counted on the bits.
// Last, the piano file itself (assets/piano.hex) through wave_player at A4's speed: how long it plays and its peak.
// sim-sources: ../src/note_select.sv ../src/volume_ctrl.sv lib/rtl/sine_gen.sv lib/rtl/i2s_tx.sv lib/rtl/wave_player.sv
`timescale 1ns/1ps

module tb_sound_lab;

localparam real FS = 48828.125;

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

// ---- note_select with short timers: hold 40 clocks, repeat every 10
reg				up = 0, down = 0, nrst = 0;
wire	[5:0]		note;
wire	[31:0]	step;
wire	[15:0]	hz_bcd;
wire	[17:0]	ratio;
wire				stroke;
integer			strokes = 0;
note_select #(.HOLD(40), .REPEAT(10)) notes(.clk(clk), .rst(nrst), .up(up), .down(down), .note(note), .stroke(stroke),
	.step(step), .ratio(ratio), .hz_bcd(hz_bcd));
always @(posedge clk) if (stroke) strokes = strokes + 1;

// ---- volume_ctrl, a tick every 2 clocks
reg				vtick = 0;
reg	[2:0]		level = 0;
wire	[11:0]	volume;
wire				sound_on;
integer			vmax_step = 0, vprev = 0;
volume_ctrl vol(.clk(clk), .tick(vtick), .level(level), .on(sound_on), .volume(volume));
always @(posedge clk) begin
	if (volume - vprev > vmax_step) vmax_step = volume - vprev;
	if (vprev - volume > vmax_step) vmax_step = vprev - volume;
	vprev = volume;
end
always @(posedge clk) vtick <= !vtick;

// ---- the chain
wire				tick, lrc, bclk, din, sd;
wire signed [15:0]	sample;
reg	[11:0]	chain_vol = 12'd4095;
sine_gen sine(.clk(clk), .tick(tick), .step(step), .volume(chain_vol), .sample(sample));
i2s_tx #(.DIV(8)) i2s(.clk(clk), .enable(1'b1), .sample(sample), .sample_tick(tick),
	.i2s_lrc(lrc), .i2s_bclk(bclk), .i2s_din(din), .i2s_sd(sd));

// ---- the piano file, a tick every 16 clocks
reg				ptick = 0, pstart = 0;
reg	[3:0]		pdiv = 0;
wire				pplaying;
wire signed [15:0]	psample;
integer			pticks = 0, ppeak = 0;
wave_player #(.ADDR_W(15), .FILE("../assets/piano.hex")) piano(.clk(clk), .tick(ptick), .start(pstart),
	.rate(18'd32768), .volume(12'd4095), .playing(pplaying), .sample(psample));
always @(posedge clk) begin
	pdiv <= pdiv + 1'b1;
	ptick <= (pdiv == 0);
	if (ptick && pplaying) pticks = pticks + 1;
	if (psample > ppeak) ppeak = psample;
	if (-psample > ppeak) ppeak = -psample;
end

// what the amplifier receives on the left channel
reg	[31:0]	sh = 0;
reg				lrc_q = 1;
reg signed [15:0]	heard = 0, heard_prev = 0;
integer			frames = 0, cycles = 0;
always @(posedge bclk) begin
	if (lrc !== lrc_q) begin
		if (lrc_q == 0) begin
			heard_prev = heard;
			heard = sh[30:15];
			frames = frames + 1;
			if (heard_prev < 0 && heard >= 0) cycles = cycles + 1;
		end
		sh = 0;
		lrc_q = lrc;
	end
	else
		sh = {sh[30:0], din};
end

task press(input integer is_up, input integer clocks);
	begin
		@(posedge clk);
		if (is_up) up <= 1; else down <= 1;
		repeat (clocks) @(posedge clk);
		up <= 0; down <= 0;
		repeat (4) @(posedge clk);
	end
endtask

integer	n, hz, d;
real		f, want;

initial begin
	repeat (4) @(posedge clk);
	check(note == 12 && step == 32'd38702809 && hz_bcd == 16'h0440, "starts on A4, 440 Hz");

	// down to the bottom: 12 presses reach A3, more do nothing
	for (n = 0; n < 14; n = n + 1) press(0, 5);
	check(note == 0 && hz_bcd == 16'h0220, "stops at A3, 220 Hz");
	check(strokes == 14, "every press is a stroke, also at the end");

	// every row on the way up
	for (n = 0; n <= 36; n = n + 1) begin
		check(note == n, "one press, one semitone");
		f = 220.0 * $pow(2.0, n / 12.0);
		want = f * 4294967296.0 / FS;
		check(step - want < 0.51 && want - step < 0.51, "step = f * 2^32 / fs");
		hz = hz_bcd[15:12] * 1000 + hz_bcd[11:8] * 100 + hz_bcd[7:4] * 10 + hz_bcd[3:0];
		check(hz - f < 0.51 && f - hz < 0.51, "the digits are the frequency in Hz");
		want = 32768.0 * f / 440.0;
		check(ratio - want < 0.51 && want - ratio < 0.51, "ratio = 32768 * f / 440");
		press(1, 5);
	end
	check(note == 36 && hz_bcd == 16'h1760, "stops at A6, 1760 Hz");

	// hold: one step at once, the next after HOLD, then one every REPEAT
	press(0, 39);
	check(note == 35, "a press shorter than HOLD is one step");
	press(0, 40 + 10 * 3 + 5);
	check(note == 35 - 5, "held: 1 + 1 after HOLD + 3 repeats");
	check(strokes == 14 + 37 + 1 + 5, "a stroke per press and per repeat");

	// reset: back to A4 from wherever it is
	@(posedge clk); nrst <= 1;
	@(posedge clk); nrst <= 0;
	repeat (3) @(posedge clk);
	check(note == 12 && hz_bcd == 16'h0440, "reset puts the note on A4");
	for (n = 0; n < 18; n = n + 1) press(1, 5);
	check(note == 30, "and the buttons work from there");

	// both buttons: nothing
	@(posedge clk); up <= 1; down <= 1;
	repeat (120) @(posedge clk);
	up <= 0; down <= 0;
	repeat (4) @(posedge clk);
	check(note == 30, "both buttons do nothing");

	// ---- volume_ctrl: off, the eight levels (6 dB apart), no jumps, off again
	check(volume == 0 && !sound_on, "level 0: silent and off");
	for (n = 1; n <= 7; n = n + 1) begin
		level = n;
		repeat (700) @(posedge clk);
		check(volume == ((n == 7) ? 4095 : (32 << n)) && sound_on, "each level is twice the one below");
	end
	level = 3'd0;
	repeat (8) @(posedge clk);
	check(sound_on && volume > 3900, "going off: still on while the volume ramps down");
	repeat (700) @(posedge clk);
	check(volume == 0 && !sound_on, "then silent and off");
	check(vmax_step <= 16, "the volume never jumps more than 16 per sample");

	// ---- the chain: back to A4 (note 30 -> 12), then count what the amplifier hears for 0.1 s
	for (n = 0; n < 18; n = n + 1) press(0, 5);
	check(note == 12, "back on A4");
	repeat (2000) @(posedge clk);
	frames = 0; cycles = 0;
	wait (frames == 4883);
	$display("A4: %0d cycles in %0d samples at the amplifier's pins", cycles, frames);
	check(cycles == 44 || cycles == 45, "440 Hz reaches the amplifier: 44 cycles in 0.1 s");

	// ---- the piano: 32,768 stored samples at half speed = 65,534 output samples, peak 30,000
	@(posedge clk); pstart <= 1;
	@(posedge clk); pstart <= 0;
	@(posedge clk); #1;
	check(pplaying, "the piano starts");
	wait (!pplaying);
	repeat (40) @(posedge clk);
	$display("piano: %0d output samples, peak %0d", pticks, ppeak);
	check(pticks == 65534, "the whole file plays: 1.342 s");
	check(ppeak > 29900 && ppeak <= 30000, "the file's peak arrives whole");
	check(psample == 0, "silent after the end");

	$display("%0d checks", checks);
	if (errors == 0 && checks == 175) $display("PASS");
	else $display("FAIL: %0d errors in %0d checks", errors, checks);
	$finish;
end

endmodule
