// The whole design in a simulator: the real top with stand-ins for the Altera IP and the display chain
// (sim/top_stubs.sv), a model of the INMP441 microphone on the header pins, and the PC's letters on the USB link.
// Real rates: a window is 1024 samples of 1024 clocks, so every line of the analyzer costs 2.1 million clocks.
// The run: S with loopback (tones 3 and 5), U (a tone is skipped), H (the tone stays), loopback off (the
// microphone model hears the speaker at 1/16: GAIN -24 dB), A (ALL: the microphone, then loopback, then hold), M
// (the eye-scan line), Z (freeze), S again with the joystick and the A button, R, and ALL chosen by the switches.
// Checked here: the modes, the tones, hold, GAIN, the digits, the LEDs, the header pins (the amplifier is shut
// down in loopback), the lines' count.
// Every line the design prints goes to logs/top_sim.log; sim/board_check.py --log reads it and redoes each
// loopback window's arithmetic with the model: the numbers must be the same.
// Slow (the whole design at the real rate, 27 million clocks): about an hour.
// sim-sources: ../src/sound_lab_top.sv ../src/mic_analyzer.sv ../src/fft2_1024.sv ../src/analyzer_screen.sv ../src/multitone.sv ../src/spectrum.sv ../src/spectrum_screen.sv ../src/fft_r2.sv ../src/note_select.sv ../src/volume_ctrl.sv lib/rtl/i2s_tx.sv lib/rtl/i2s_rx.sv lib/rtl/sine_gen.sv lib/rtl/wave_player.sv lib/rtl/debounce.sv lib/rtl/seven_segment.sv lib/rtl/bin2bcd.sv lib/rtl/font8x8.sv lib/rtl/ram_dp.sv lib/rtl/line_printer.sv lib/rtl/tx_mux.sv lib/rtl/byte_cdc.sv ./top_stubs.sv
`timescale 1ns/1ps

module tb_top;

reg		clk = 0;
always #10 clk = !clk;

reg	[9:0]		SW = 10'd0;
wire	[9:0]		LEDR;
wire	[7:0]		HEX0, HEX1, HEX2, HEX3, HEX4, HEX5;
wire	[3:0]		VGA_R_nc, VGA_G_nc, VGA_B_nc;
wire				VGA_HS_nc, VGA_VS_nc;
wire	[15:0]	ARDUINO_IO_nc;
wire	[35:0]	GPIO;
sound_lab_top dut(.MAX10_CLK1_50(clk), .MAX10_CLK2_50(clk), .SW(SW), .LEDR(LEDR), .HEX0(HEX0), .HEX1(HEX1),
	.HEX2(HEX2), .HEX3(HEX3), .HEX4(HEX4), .HEX5(HEX5), .VGA_R(VGA_R_nc), .VGA_G(VGA_G_nc), .VGA_B(VGA_B_nc),
	.VGA_HS(VGA_HS_nc), .VGA_VS(VGA_VS_nc), .ARDUINO_IO(ARDUINO_IO_nc), .GPIO(GPIO));
// the files, seen from sim/; short button times
defparam dut.analyzer.TWIDDLE_FILE = "../assets/twiddle1024.hex";
defparam dut.analyzer.HANN_FILE = "../assets/hann1024.bin";
defparam dut.analyzer.LOG_FILE = "../assets/log_lut.hex";
defparam dut.analyzer.EXP_FILE = "../assets/exp_lut.hex";
defparam dut.multi.FILE = "../assets/multitone.hex";
defparam dut.piano.FILE = "../assets/piano.hex";
defparam dut.spec.TWIDDLE_FILE = "../assets/twiddle.hex";
defparam dut.spec.HANN_FILE = "../assets/hann.hex";
defparam dut.deb.STEADY = 500;

integer errors = 0, checks = 0;
task check(input ok, input [479:0] what);
	begin
		checks = checks + 1;
		if (!ok) begin
			errors = errors + 1;
			$display("FAIL: %0s (t=%0t)", what, $time);
		end
	end
endtask

// ---- the microphone: an I2S slave on the header (SCK = GPIO[30], WS = GPIO[31], SD = GPIO[32]), L/R to GND.
//      It hears the speaker's sample at 1/16 of its own full scale (s << 4), one frame late.
pullup(GPIO[32]);
wire		sck = GPIO[30], ws = GPIO[31];
reg		sck_m = 0, ws_m = 1, ws_r = 1, ws_cur = 1;
reg		sd_val = 1'bz;
assign	GPIO[32] = sd_val;
reg	[23:0]	word = 0;
integer	bitc = 99;
always @(sck) sck_m <= #5 sck;
always @(ws) ws_m <= #5 ws;
always @(posedge sck_m) ws_r <= ws_m;
always @(negedge sck_m) begin
	if (ws_r !== ws_cur) begin
		ws_cur = ws_r;
		bitc = 0;
		if (!ws_cur) word = {{4{dut.sample[15]}}, dut.sample, 4'd0};
	end
	if (!ws_cur && bitc < 24) sd_val <= #5 word[23 - bitc];
	else sd_val <= #5 1'bz;
	bitc = bitc + 1;
end

// ---- the PC: what the design prints, and letters to it
integer	f, n_mic = 0, n_eye = 0, n_spec = 0, col = 0;
reg	[31:0]	head = 0;
always @(posedge dut.clk_25) if (dut.uart.tx_valid) begin
	$fwrite(f, "%c", dut.uart.tx_data);
	if (dut.uart.tx_data != 8'h0D) $write("%c", dut.uart.tx_data);
	if (dut.uart.tx_data == 8'h0A) $fflush;
	if (col < 4) head = {head[23:0], dut.uart.tx_data};
	col = col + 1;
	if (dut.uart.tx_data == 8'h0A) begin
		if (head == "MIC ") n_mic = n_mic + 1;
		if (head == "EYE ") n_eye = n_eye + 1;
		if (head == "SPEC") n_spec = n_spec + 1;
		col = 0;
	end
end

task letter(input [7:0] c);
	begin
		@(posedge dut.clk_25);
		dut.uart.rx_data = c;
		dut.uart.rx_valid = 1;
		@(posedge dut.clk_25);
		dut.uart.rx_valid = 0;
		repeat (20) @(posedge clk);
	end
endtask

// wait for `count` more lines of the analyzer; the numbers of the last one are then in the design's registers
task lines(input integer count);
	integer target, t;
	begin
		target = n_mic + count;
		for (t = 0; t < 40_000_000 && n_mic < target; t = t + 1) @(posedge clk);
		if (n_mic < target) begin
			$display("FAIL: no line from the analyzer for 40 million clocks");
			$fclose(f);
			$finish;
		end
		repeat (20) @(posedge clk);
	end
endtask

task press(input integer which, input integer clocks);		// 0 = A, 1 = left, 2 = right
	begin
		@(posedge clk);
		if (which == 0) dut.pad.A = 1;
		if (which == 1) dut.pad.Left = 1;
		if (which == 2) dut.pad.Right = 1;
		repeat (clocks) @(posedge clk);
		dut.pad.A = 0;
		dut.pad.Left = 0;
		dut.pad.Right = 0;
		repeat (1200) @(posedge clk);
	end
endtask

integer	k0, g0;

initial begin
	f = $fopen("../logs/top_sim.log", "w");
	wait (!dut.rst);
	repeat (2000) @(posedge clk);
	check(dut.mode == 2'd0 && !dut.an_on, "starts as the switches say: the sine");
	check(GPIO[30] === GPIO[27] && GPIO[31] === GPIO[26], "the microphone gets the amplifier's two clocks");

	// ---- SCAN in loopback: the first two tones
	letter("L");
	letter("S");
	check(dut.mode == 2'd2 && dut.loopback && dut.level == 3'd3, "S: SCAN at level 3, L: loopback");
	lines(1);
	check(dut.sc_k == 8'd3 && dut.volume == 12'd256, "the first tone is bin 3, the volume is 256");
	check(dut.sc_gain == -8'sd12 && !dut.sc_nomic, "loopback: the gain is -12 dB");
	check(HEX5 == 8'hFF && HEX4 == 8'hFF && HEX3 == 8'hFF, "the digits: no volume, no leading zeros");
	check(GPIO[29] === 1'b0, "loopback: the amplifier is shut down");
	lines(1);
	check(dut.sc_k == 8'd5 && dut.sc_gain == -8'sd12, "then bin 5");
	check(dut.tone_k == 8'd7 && HEX2 == 8'hB0 && HEX1 == 8'hB0 && HEX0 == 8'h99, "the tone now: bin 7 = 334 Hz, on the digits");

	// ---- U: one tone up; H: it stays
	letter("U");
	check(dut.tone_k == 8'd9, "U: one tone up");
	lines(1);
	check(dut.sc_k == 8'd9, "the tone after U was measured");
	letter("H");
	check(dut.an_hold && LEDR[8], "H: hold, LEDR[8]");
	lines(1);
	check(dut.sc_k == 8'd11 && dut.tone_k == 8'd11, "on hold the tone stays");

	// ---- the microphone instead of the loopback: the model hears 1/16
	letter("L");
	check(!dut.loopback && GPIO[29] === 1'b1, "L again: the microphone, the amplifier is on");
	lines(2);
	check(dut.sc_k == 8'd11 && dut.sc_gain == -8'sd24 && !dut.sc_nomic && !LEDR[7], "the microphone: -24 dB");
	check(dut.sc_sinad > 8'sd40 && dut.sc_grade == 2'd0, "a clean copy: GOOD");

	// ---- ALL: the microphone, then loopback, then hold
	letter("A");
	check(dut.mode == 2'd3 && !dut.an_hold, "A: ALL, hold is off again");
	lines(1);
	check(dut.sc_k == 8'd0 && dut.sc_gain == -8'sd24 && dut.sc_flat == 7'd0, "ALL through the microphone: -24 dB, flat");
	check(HEX2 == 8'h88 && HEX1 == 8'hC7 && HEX0 == 8'hC7 && HEX3 == 8'hFF, "the digits say ALL");
	letter("L");
	lines(2);
	check(dut.sc_gain == -8'sd12 && dut.sc_flat == 7'd0 && dut.sc_grade == 2'd0, "ALL in loopback: -12 dB, flat, GOOD");
	g0 = dut.sc_sinad;
	letter("H");
	lines(1);
	check(dut.an_hold && dut.sc_sinad == g0, "ALL on hold: the numbers stay");

	// ---- Z: the picture stands still
	letter("Z");
	k0 = dut.analyzer.n;
	repeat (5000) @(posedge clk);
	check(dut.freeze && dut.analyzer.n == k0, "Z: the analyzer takes no more samples");
	letter("Z");
	repeat (3000) @(posedge clk);
	check(!dut.freeze && dut.analyzer.n != k0, "Z again: it goes on");

	// ---- M: the microphone's timing
	letter("M");
	repeat (20000) @(posedge clk);
	check(n_eye == 1, "M: one EYE line");

	// ---- SCAN again, the joystick and the A button
	letter("S");
	check(dut.mode == 2'd2 && dut.loopback && !dut.an_hold, "S: SCAN, the loopback stays, hold is off");
	lines(1);
	k0 = dut.tone_k;
	press(2, 1500);
	check(dut.tone_k == k0 + 2, "the joystick to the right: one tone up");
	press(1, 1500);
	press(1, 1500);
	check(dut.tone_k == k0 - 2, "twice to the left: two tones down");
	press(0, 1500);
	check(dut.an_hold, "the A button: hold");
	check(dut.note == 6'd12, "and the note of the sine mode did not move");

	// ---- R: back to the switches; then ALL by the switches at level 5
	letter("R");
	repeat (100) @(posedge clk);
	check(dut.test == 3'd0 && !dut.loopback && dut.mode == 2'd0, "R: the test is over, the loopback is off");
	SW = 10'b101_00000_11;
	lines(1);
	check(dut.mode == 2'd3 && dut.volume == 12'd1024 && dut.sc_gain == -8'sd24, "ALL by the switches, level 5");
	check(LEDR[6:0] == 7'b0011111, "the volume bar");

	$fclose(f);
	$display("%0d checks, %0d MIC lines, %0d EYE, %0d SPEC", checks, n_mic, n_eye, n_spec);
	if (errors == 0 && checks == 32 && n_mic >= 12) $display("PASS");
	else $display("FAIL: %0d errors in %0d checks", errors, checks);
	$finish;
end

endmodule
