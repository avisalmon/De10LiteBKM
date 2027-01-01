// Sound Lab: sounds from the FPGA on a speaker (MAX98357A I2S amplifier on the 40-pin header), and what a
// microphone (INMP441 I2S microphone on the same header) hears of them
//
// SW[1:0], the mode:  00 = a sine wave;  01 = a piano note played from a file in block memory
//   (assets/piano.wav);  10 = the mic analyzer, SCAN: one test tone at a time, 143 Hz .. 12.2 kHz;
//   11 = the mic analyzer, ALL: 127 tones at once. The analyzer shows the microphone's spectrum against the speaker's.
// Wiring (3.3 V), the amplifier: pin 29 3.3 V -> Vin, pin 30 GND -> GND, pin 31 GPIO[26] -> LRC,
//   pin 32 GPIO[27] -> BCLK, pin 33 GPIO[28] -> DIN, pin 34 GPIO[29] -> SD. GAIN unconnected.
//   The microphone: pin 35 GPIO[30] -> SCK, pin 36 GPIO[31] -> WS, pin 37 GPIO[32] <- SD, L/R -> GND, VDD 3.3 V.
// Game pad (shield), sine and piano: A = a semitone up, B = a semitone down (hold to repeat), A3 220 Hz ..
//   A6 1760 Hz; in the piano mode every press also strikes the note; so does switching to it.
//   The analyzer: A = hold on / off; the joystick left / right = one tone down / up (SCAN; hold it to walk).
// SW[9:7]: the volume, 0 = off (the amplifier shuts down) .. 7 = full, 6 dB per step.
// USB (python scripts/de10.py): log = report lines; screen = the picture read back;
//   send T / P / S / A = the sine / the piano / SCAN / ALL at level 3, whatever the switches say (T and P for 8
//   seconds, S and A for 64). With S and A: send H = hold, U / D = a tone up / down, L = loopback on / off (the
//   analyzer hears the speaker's own samples at a quarter of the microphone's full scale: a perfect room; the
//   amplifier is shut down meanwhile, so this test is silent), Z = freeze on / off (the analyzer takes no more
//   samples: its picture stands still for screen --full), M = a line with the microphone's timing (the eye
//   scan). send R ends it.
// LEDR[6:0]: the volume level as a bar. The analyzer: LEDR[9] = measuring, LEDR[8] = hold, LEDR[7] = no microphone.
// HEX3..0: the frequency in Hz, HEX5..4: the volume, 0..99. The analyzer: HEX4..0 the tone in Hz, or ALL.
// Screen (LCD shield, and VGA): sine and piano: the live spectrum of what the speaker plays, 128 bars, 0 .. 6.1 kHz;
//   the analyzer: the two spectra, the response curve, GAIN, THD or FLAT, SINAD and a quality meter.
// ***********************************************

`default_nettype none

module sound_lab_top (
	input	wire				MAX10_CLK1_50,		// to the ADC (the game pad)
	input	wire				MAX10_CLK2_50,		// to the PLL: everything else
	input	wire	[9:0]		SW,
	output	wire	[9:0]		LEDR,
	output	wire	[7:0]		HEX0,
	output	wire	[7:0]		HEX1,
	output	wire	[7:0]		HEX2,
	output	wire	[7:0]		HEX3,
	output	wire	[7:0]		HEX4,
	output	wire	[7:0]		HEX5,
	output	wire	[3:0]		VGA_R,
	output	wire	[3:0]		VGA_G,
	output	wire	[3:0]		VGA_B,
	output	wire			VGA_HS,
	output	wire			VGA_VS,
	output	wire	[15:0]	ARDUINO_IO,
	inout	wire	[35:0]	GPIO
	);

// ---- clocks: 50 MHz for the sound (the sample rate is made from it), 25 and 100 MHz for the screen.
// The PLL takes the board's second 50 MHz pin; the first one is left to the ADC, whose own PLL needs a clock
// pin of its own (the two PLLs cannot share one pin, and one behind the other gave bad readings: see below).
wire				clk_25, clk, clk_100, locked;
pll25 pll(.areset(1'b0), .inclk0(MAX10_CLK2_50), .c0(clk_25), .c1(clk), .c2(clk_100), .locked(locked));

// reset: until the PLL has been locked for 65,536 clocks (1.3 ms). While it settles the clock is not yet steady:
// the spectrum and its FFT must start in step, and the note must start on A4 (its power-up value did not hold).
reg	[1:0]		lock_s = 0;
reg	[16:0]	lock_cnt = 0;
wire				rst = !lock_cnt[16];
always @(posedge clk) begin
	lock_s <= {lock_s[0], locked};
	if (!lock_s[1]) lock_cnt <= 0;
	else if (rst) lock_cnt <= lock_cnt + 1'b1;
end

// test from the PC, so the sound and the picture can be checked with nobody at the board:
//   python scripts/de10.py send T   the sine at level 3, whatever the switches say
//   python scripts/de10.py send P   the piano at level 3, struck once
//   python scripts/de10.py send S   the mic analyzer, SCAN, at level 3;  send A: ALL
//   with S or A:  H = hold on / off,  U / D = a tone up / down,  L = loopback on / off,  Z = freeze on / off,
//   M = the eye-scan line
// T and P end by themselves after 8 seconds, S, A, the loopback and the freeze after 64 (every letter starts
// the time again), or at once on R (F and G, the screen capture, and ? do not end it).
wire	[7:0]		rx_data;
wire				rx_valid;									// from the 25 MHz link: two clocks long here
reg	[2:0]		test = 0;									// 0 = off, 1 = sine, 2 = piano, 3 = SCAN, 4 = ALL
reg	[31:0]	test_timer = 0;
reg				test_strike = 0, rx_d = 0;
reg				loopback = 0;								// the analyzer hears the speaker's own samples
reg				freeze = 0;									// the analyzer takes no more samples: its picture stands still
reg				usb_hold = 0, usb_up = 0, usb_down = 0, usb_eye = 0;		// one clock each
wire				rx_new = rx_valid && !rx_d;
wire				rx_key = (rx_data == "H") || (rx_data == "U") || (rx_data == "D") || (rx_data == "L") ||
							(rx_data == "Z") || (rx_data == "M");
wire				rx_an = (rx_data == "S") || (rx_data == "A");
wire	[31:0]	test_end = (test >= 3'd3 || loopback || freeze) ? 32'd3_200_000_000 : 32'd400_000_000;
always @(posedge clk) begin
	rx_d <= rx_valid;
	test_strike <= 0;
	usb_hold <= 0;
	usb_up <= 0;
	usb_down <= 0;
	usb_eye <= 0;
	if (test != 0 || loopback || freeze) test_timer <= test_timer + 1'b1;
	if (test_timer == test_end) begin
		test <= 0;
		loopback <= 0;
		freeze <= 0;
	end
	if (rx_new && rx_data != "F" && rx_data != "G" && rx_data != "?" && rx_data != 8'h0D && rx_data != 8'h0A) begin
		test_timer <= 0;
		if (rx_key) begin										// a key of the analyzer: the test goes on
			usb_hold <= (rx_data == "H");
			usb_up <= (rx_data == "U");
			usb_down <= (rx_data == "D");
			usb_eye <= (rx_data == "M");
			if (rx_data == "L") loopback <= !loopback;
			if (rx_data == "Z") freeze <= !freeze;
		end
		else begin
			test <= (rx_data == "T") ? 3'd1 : (rx_data == "P") ? 3'd2 : (rx_data == "S") ? 3'd3 :
					(rx_data == "A") ? 3'd4 : 3'd0;
			test_strike <= (rx_data == "P");
			freeze <= 0;
			if (!rx_an) loopback <= 0;
		end
	end
end
wire	[2:0]		level = (test != 0) ? 3'd3 : SW[9:7];

// ---- the mode: SW[1:0] through two registers, or the test's
reg	[1:0]		mode_s = 0, mode = 0, mode_was = 0;
always @(posedge clk) begin
	case (test)
		3'd1:    mode_s <= 2'd0;
		3'd2:    mode_s <= 2'd1;
		3'd3:    mode_s <= 2'd2;
		3'd4:    mode_s <= 2'd3;
		default: mode_s <= SW[1:0];
	endcase
	mode <= mode_s;
	mode_was <= mode;
end
wire				an_on = mode[1];							// the mic analyzer, SCAN or ALL

// ---- the shield's buttons A and B and its joystick (left, right), through the ADC
wire				a_raw, b_raw, l_raw, r_raw, btn_a, btn_b, btn_l, btn_r;
// The ADC runs straight from the board's oscillator, not from the PLL's 50 MHz: its own PLL, chained behind
// another one, gave readings that dropped to 0 in bursts several times a second (phantom presses). The
// buttons then cross into the PLL's clock through debounce's two registers.
gamepad pad(.clk(MAX10_CLK1_50), .a0(), .a1(), .a2(), .a3(), .a4(), .wheel(),
	.A(a_raw), .B(b_raw), .Select(), .Start(), .Right(r_raw), .Left(l_raw), .Up(), .Down());
debounce #(.N(4), .STEADY(500_000)) deb(.clk(clk), .in({r_raw, l_raw, b_raw, a_raw}),
	.out({btn_r, btn_l, btn_b, btn_a}));

// the analyzer's keys: A = hold, the joystick = a tone down / up; held, it steps 3 times a second
reg				btn_a_d = 0, btn_l_d = 0, btn_r_d = 0, ev_hold = 0, ev_left = 0, ev_right = 0;
reg	[23:0]	rep = 0;
always @(posedge clk) begin
	btn_a_d <= btn_a;
	btn_l_d <= btn_l;
	btn_r_d <= btn_r;
	rep <= (btn_l || btn_r) ? rep + 1'b1 : 24'd0;
	ev_hold <= an_on && ((btn_a && !btn_a_d) || usb_hold);
	ev_left <= an_on && ((btn_l && (!btn_l_d || &rep)) || usb_down);
	ev_right <= an_on && ((btn_r && (!btn_r_d || &rep)) || usb_up);
end

// ---- the note and the volume
wire				tick;
wire	[5:0]		note;
wire				stroke;
wire	[31:0]	step;
wire	[17:0]	ratio;
wire	[15:0]	hz_bcd;
wire	[11:0]	volume;
wire				sound_on;
note_select notes(.clk(clk), .rst(rst), .up(btn_a && !an_on), .down(btn_b && !an_on), .note(note), .stroke(stroke),
	.step(step), .ratio(ratio), .hz_bcd(hz_bcd));
volume_ctrl vol(.clk(clk), .tick(tick), .level(level), .on(sound_on), .volume(volume));

// ---- the sound sources: the sine (a note, or the analyzer's tone), the piano file, the 127 tones
wire signed [15:0]	s_sine, s_piano, s_multi;
wire				piano_playing_nc;
wire				strike = (mode == 2'd1) && (stroke || mode_was != 2'd1 || test_strike);
wire	[7:0]		tone_k;										// the analyzer's tone: bin k = k x 47.68 Hz
wire				tone_quiet;
wire	[9:0]		mt_idx;
wire	[31:0]	sine_step = an_on ? {2'd0, tone_k, 22'd0} : step;		// k x 2^22: exactly k cycles in 1024 samples

sine_gen sine(.clk(clk), .tick(tick), .step(sine_step), .volume(volume), .sample(s_sine));
// the file is stored at half the output rate and is the note A4: ratio (32768 at A4) is its playing speed
wave_player #(.ADDR_W(15), .FILE("assets/piano.hex")) piano(.clk(clk), .tick(tick), .start(strike),
	.rate(ratio), .volume(volume), .playing(piano_playing_nc), .sample(s_piano));
multitone multi(.clk(clk), .tick(tick), .volume(volume), .sample(s_multi), .idx(mt_idx));

// ---- the chosen source -> I2S -> amplifier
reg signed [15:0]	sample = 0;
wire				lrc, bclk, din, sd_nc;
reg				sd = 0;
wire				mute = !sound_on;
always @(posedge clk) begin
	sd <= sound_on && !loopback;							// the loopback test is silent: only the analyzer listens
	case (mode)
		2'd0:    sample <= s_sine;
		2'd1:    sample <= s_piano;
		2'd2:    sample <= tone_quiet ? 16'sd0 : s_sine;
		default: sample <= s_multi;
	endcase
end
// the transmitter never stops: its tick is the sample clock of everything here (the sources, the volume ramp,
// the spectrum, the microphone), also while the amplifier is off. Only the amplifier's SD pin follows the volume
// (and the loopback test, which needs no sound).
i2s_tx #(.DIV(8)) i2s(.clk(clk), .enable(1'b1), .sample(sample), .sample_tick(tick),
	.i2s_lrc(lrc), .i2s_bclk(bclk), .i2s_din(din), .i2s_sd(sd_nc));

// the header: the amplifier on GPIO[29:26]; the microphone takes the same two clocks on GPIO[31:30] and
// answers on GPIO[32]
assign GPIO = {4'bz, lrc, bclk, sd, din, bclk, lrc, 26'bz};

// where `sample` came from, for the analyzer's report: the sine's phase (a copy: the same steps from the same
// start) or the multitone's place in its file, moved on together with `sample` (a source takes 4 clocks from the
// tick, `sample` one more). With it the PC can redo a window's arithmetic exactly.
reg	[31:0]	sine_ph = 0;
reg	[4:0]		tick_d = 0;
reg	[9:0]		sample_tag = 0;
always @(posedge clk) begin
	if (tick) sine_ph <= sine_ph + sine_step;
	tick_d <= {tick_d[3:0], tick};
	if (tick_d[4]) sample_tag <= mode[0] ? mt_idx : sine_ph[31:22];
end

// ---- the microphone (24 bits, once per frame) and the mic analyzer
wire signed [23:0]	mic_word;
wire				mic_valid, eye_done;
wire	[63:0]	eye;
i2s_rx #(.DIV(8)) mic(.clk(clk), .bclk(bclk), .lrc(lrc), .sd(GPIO[32]), .sample(mic_word), .sample_valid(mic_valid),
	.eye(eye), .eye_done(eye_done));
// the loopback test: the speaker's own sample at a quarter of the microphone's full scale (GAIN reads -12 dB)
wire signed [23:0]	m_in = loopback ? {{2{sample[15]}}, sample, 6'd0} : mic_word;

wire				an_hold, measuring, sc_have, sc_quiet, sc_nomic, sc_clip, an_done;
wire	[3:0]		lvl_spk, lvl_mic;
wire	[7:0]		sc_k, an_bar_addr, an_resp_addr;
wire signed [7:0]	sc_gain, sc_sinad;
wire	[9:0]		sc_thd, sc_tag;
wire	[6:0]		sc_flat;
wire	[1:0]		sc_grade;
wire	[15:0]	an_bar_q;
wire	[11:0]	an_resp_q;
mic_analyzer analyzer(.clk(clk), .rst(rst || !an_on), .mode_all(mode[0]), .ev_left(ev_left), .ev_right(ev_right),
	.ev_hold(ev_hold), .pair_valid(mic_valid && !freeze), .s(sample), .m(m_in), .tag(sample_tag), .tone_k(tone_k),
	.tone_quiet(tone_quiet), .hold(an_hold), .measuring(measuring), .lvl_spk(lvl_spk), .lvl_mic(lvl_mic),
	.sc_have(sc_have), .sc_quiet(sc_quiet), .sc_k(sc_k), .sc_nomic(sc_nomic), .sc_clip(sc_clip), .sc_gain(sc_gain),
	.sc_thd(sc_thd), .sc_sinad(sc_sinad), .sc_flat(sc_flat), .sc_grade(sc_grade), .sc_tag(sc_tag), .done(an_done),
	.scr_clk(clk_25), .bar_addr(an_bar_addr), .bar_q(an_bar_q), .resp_addr(an_resp_addr), .resp_q(an_resp_q));

// ---- the live spectrum: FFT of the sound (50 MHz) -> bar memory -> the screen (25 MHz)
wire	[6:0]		bar_wr_addr, bar_wr_d, bar_rd_addr, bar_q;
wire				bar_we, spectrum_done;
wire	[15:0]	dbg_in, dbg_out;
spectrum spec(.clk(clk), .rst(rst), .tick(tick), .sample(sample),
	.bar_addr(bar_wr_addr), .bar_d(bar_wr_d), .bar_we(bar_we), .done(spectrum_done),
	.dbg_in(dbg_in), .dbg_out(dbg_out));
ram_dp #(.WIDTH(7), .AW(7)) bars(.wr_clk(clk), .wr_addr(bar_wr_addr), .wr_d(bar_wr_d), .we(bar_we),
	.rd_clk(clk_25), .rd_addr(bar_rd_addr), .rd_q(bar_q));

// ---- report lines to the PC (python scripts/de10.py log), all numbers in hex.
// Sine and piano, every 32 spectra:
//      SPEC spectra so far, BAR the loudest bar of the last one, H its height, MODE, then the signal's largest
//      value at three places: S the sound itself, I into the FFT (after the window), F out of the FFT;
//      N the note (0C = A4), AB the two buttons (2 = A, 1 = B), T the time in 1/16 s, ST the strokes so far
//      (presses and repeats: it must not move while nobody touches the buttons).
// The analyzer, after every window:
//      MIC M the mode (2 SCAN, 3 ALL), K the tone's bin, Q 1 = a silent window, G the gain in dB, T THD in 0.1 %,
//      S SINAD in dB, F FLAT in dB, GR the grade (0 GOOD, 1 FAIR, 2 POOR), NM no microphone, CL clipping,
//      HD hold, LP loopback, LV the two channels' shifts (speaker, microphone), V the volume (000..FFF),
//      PH where the window's first speaker sample came from (the sine's phase or the multitone's place),
//      N windows so far in this mode. With K (or the mode), V and PH the PC can make the window's samples again.
// On M: EYE and 16 digits, the microphone's timing (lib/rtl/i2s_rx.sv: digit p = phase p; 0 = steady).
function automatic [7:0] hexc(input [3:0] v);
	hexc = (v < 10) ? 8'h30 + v : 8'h37 + v;
endfunction
function automatic [15:0] hex2(input [7:0] v);
	hex2 = {hexc(v[7:4]), hexc(v[3:0])};
endfunction
function automatic [31:0] hex4(input [15:0] v);
	hex4 = {hexc(v[15:12]), hexc(v[11:8]), hexc(v[7:4]), hexc(v[3:0])};
endfunction
function automatic [127:0] eye_txt(input [63:0] e);		// phase 0 first
	integer ph;
	begin
		for (ph = 0; ph < 16; ph = ph + 1)
			eye_txt[8*(15 - ph) +: 8] = hexc(e[4*ph +: 4]);
	end
endfunction
reg	[15:0]	n_spec = 0, pk_s = 0, secs16 = 0, n_an = 0;		// secs16: time in 1/16 s
reg	[21:0]	sec_div = 0;
reg	[6:0]		top_bar = 0, top_h = 0;
reg	[7:0]		n_stroke = 0;
reg				report = 0, eye_report = 0;
reg	[63:0]	eye_l = 0;										// the last eye scan
wire	[15:0]	s_abs = sample[15] ? (~sample + 1'b1) : sample;
wire	[7:0]		p_data;
wire				p_valid, p_ready, printer_busy_nc;
always @(posedge clk) begin
	report <= 0;
	eye_report <= usb_eye;
	sec_div <= (sec_div == 22'd3_124_999) ? 22'd0 : sec_div + 1'b1;
	if (sec_div == 0) secs16 <= secs16 + 1'b1;
	if (s_abs > pk_s) pk_s <= s_abs;
	if (stroke) n_stroke <= n_stroke + 1'b1;
	if (bar_we && bar_wr_d > top_h) begin
		top_h <= bar_wr_d;
		top_bar <= bar_wr_addr;
	end
	if (spectrum_done) begin
		n_spec <= n_spec + 1'b1;
		if (n_spec[4:0] == 5'd31) report <= !an_on;	// the analyzer prints its own lines
		else begin top_h <= 0; top_bar <= 0; pk_s <= 0; end
	end
	if (report) begin top_h <= 0; top_bar <= 0; pk_s <= 0; end
	if (eye_done) eye_l <= eye;
	if (an_done) n_an <= n_an + 1'b1;
	if (!an_on || mode != mode_was) n_an <= 0;
end
wire	[767:0]	spec_text = {"SPEC ", hex4(n_spec), " BAR ", hexc({1'b0, top_bar[6:4]}), hexc(top_bar[3:0]),
		" H ", hexc({1'b0, top_h[6:4]}), hexc(top_h[3:0]), " MODE ", hexc({2'b0, mode}),
		" S ", hex4(pk_s), " I ", hex4(dbg_in), " F ", hex4(dbg_out),
		" N ", hexc({2'b0, note[5:4]}), hexc(note[3:0]), " AB ", hexc({2'b0, btn_a, btn_b}), " T ", hex4(secs16),
		" ST ", hexc(n_stroke[7:4]), hexc(n_stroke[3:0]), {24{8'h20}}};									// 72 characters
wire	[767:0]	mic_text = {"MIC M ", hexc({2'b0, mode}), " K ", hex2(sc_k), " Q ", hexc({3'b0, sc_quiet}),
		" G ", hex2(sc_gain), " T ", hexc({2'b0, sc_thd[9:8]}), hex2(sc_thd[7:0]), " S ", hex2(sc_sinad),
		" F ", hex2({1'b0, sc_flat}), " GR ", hexc({2'b0, sc_grade}), " NM ", hexc({3'b0, sc_nomic}),
		" CL ", hexc({3'b0, sc_clip}), " HD ", hexc({3'b0, an_hold}), " LP ", hexc({3'b0, loopback}),
		" LV ", hexc(lvl_spk), hexc(lvl_mic), " V ", hexc(volume[11:8]), hex2(volume[7:0]),
		" PH ", hexc({2'b0, sc_tag[9:8]}), hex2(sc_tag[7:0]), " N ", hex4(n_an), {8{8'h20}}};		// 88 characters
wire	[767:0]	eye_text = {"EYE ", eye_txt(eye_l), {76{8'h20}}};													// 20 characters
// a line goes out at once: the numbers are as they are in the clock of `send`
line_printer #(.MAXLEN(96)) printer(.clk(clk), .send(report || an_done || eye_report),
	.len(eye_report ? 7'd20 : an_done ? 7'd88 : 7'd72), .busy(printer_busy_nc),
	.text(eye_report ? eye_text : an_done ? mic_text : spec_text),
	.tx_data(p_data), .tx_valid(p_valid), .tx_ready(p_ready));

wire	[31:0]	pxl_x, pxl_y;
wire	[3:0]		sr, sg, sb, ar, ag, ab;
wire	[7:0]		lcd_db;
wire				lcd_reset, lcd_wr, lcd_d_c, lcd_rd;
// mode and hz_bcd change rarely and are latched by the screen during vsync: a stale frame does no harm
spectrum_screen screen(.clk(clk_25), .vsync(VGA_VS), .pxl_x(pxl_x), .pxl_y(pxl_y), .mode({1'b0, mode}), .hz_bcd(hz_bcd),
	.bar_addr(bar_rd_addr), .bar_q(bar_q), .Red(sr), .Green(sg), .Blue(sb));
// the analyzer's screen latches its numbers during vsync too; its two memories are inside the analyzer
analyzer_screen an_screen(.clk(clk_25), .vsync(VGA_VS), .pxl_x(pxl_x), .pxl_y(pxl_y), .mode_all(mode[0]),
	.hold(an_hold), .loop(loopback), .sc_have(sc_have), .sc_quiet(sc_quiet), .sc_k(sc_k), .sc_nomic(sc_nomic),
	.sc_clip(sc_clip), .sc_gain(sc_gain), .sc_thd(sc_thd), .sc_sinad(sc_sinad), .sc_flat(sc_flat),
	.sc_grade(sc_grade), .bar_addr(an_bar_addr), .bar_q(an_bar_q), .resp_addr(an_resp_addr), .resp_q(an_resp_q),
	.Red(ar), .Green(ag), .Blue(ab));
reg				an_scr = 0;									// which of the two screens, in the pixel clock
always @(posedge clk_25) an_scr <= an_on;
wire	[3:0]		r = an_scr ? ar : sr, g = an_scr ? ag : sg, b = an_scr ? ab : sb;
Screens_dispaly screens(.clk_25(clk_25), .clk_100(clk_100), .Red_level(r), .Green_level(g), .Blue_level(b),
	.pxl_x(pxl_x), .pxl_y(pxl_y), .Red(VGA_R), .Green(VGA_G), .Blue(VGA_B), .h_sync(VGA_HS), .v_sync(VGA_VS),
	.lcd_db(lcd_db), .lcd_reset(lcd_reset), .lcd_wr(lcd_wr), .lcd_d_c(lcd_d_c), .lcd_rd(lcd_rd));

// ---- the PC link (25 MHz): the report lines, and the screen read back on request (python scripts/de10.py
//      screen): every 4th pixel and line of what goes to the LCD and VGA, 160 x 120: one bar of the spectrum per
//      column. The analyzer's screen has things 2 pixels wide: screen --full reads all 640 x 480 pixels, in 16
//      such frames on shifted grids (PHASED: 'F', then 'G' 15 times; the picture must stand still).
reg	[15:0]	frame = 0;
reg				vs_d = 0;
always @(posedge clk_25) begin
	vs_d <= VGA_VS;
	if (vs_d && !VGA_VS) frame <= frame + 1'b1;
end
wire	[7:0]		p25_data, d_data, tx_data;
wire				p25_valid, p25_ready, d_valid, d_ready, tx_valid, tx_ready, beep_nc;
byte_cdc cdc(.wr_clk(clk), .wr_data(p_data), .wr_valid(p_valid), .wr_ready(p_ready),
	.rd_clk(clk_25), .rd_data(p25_data), .rd_valid(p25_valid), .rd_ready(p25_ready));
debug_link #(.STEP(4), .PHASED(1)) debug(.clk(clk_25), .resetN(1'b1), .pxl_x(pxl_x), .pxl_y(pxl_y), .rgb({VGA_R, VGA_G, VGA_B}),
	.buttons({4'd0, btn_r, btn_l, btn_b, btn_a}), .key_pressed(2'b00), .SW(SW), .wheel(12'd0), .frame(frame),
	.tx_data(d_data), .tx_valid(d_valid), .tx_ready(d_ready), .rx_data(rx_data), .rx_valid(rx_valid), .beep(beep_nc));
tx_mux mux(.clk(clk_25), .a_data(p25_data), .a_valid(p25_valid), .a_ready(p25_ready),
	.b_data(d_data), .b_valid(d_valid), .b_ready(d_ready), .tx_data(tx_data), .tx_valid(tx_valid), .tx_ready(tx_ready));
jtag_uart uart(.clk(clk_25), .resetN(1'b1), .tx_data(tx_data), .tx_valid(tx_valid), .tx_ready(tx_ready),
	.rx_data(rx_data), .rx_valid(rx_valid));

// the shield: the LCD, buzzer off, status LED on while playing
assign ARDUINO_IO = {2'b00, !mute, 1'b0, lcd_rd, lcd_d_c, lcd_wr, lcd_reset, lcd_db};

// ---- LEDs and digits
genvar gi;
generate
	for (gi = 0; gi < 7; gi = gi + 1) begin : bar
		assign LEDR[gi] = (SW[9:7] > gi);
	end
endgenerate
assign LEDR[7] = an_on && sc_nomic;
assign LEDR[8] = an_on && an_hold;
assign LEDR[9] = an_on && measuring;

wire	[18:0]	pct = (volume * 19'd100) >> 12;
wire	[25:0]	an_hz_p = tone_k * 18'd195313 + 26'd2048;		// the analyzer's tone in Hz: k x 47.68, rounded
wire	[7:0]		pbcd, h0, h1, h2, h3, h4, h5, h4a;
wire	[19:0]	an_hz;
bin2bcd #(.BITS(7), .DIGITS(2)) pdec(.bin(pct[6:0]), .bcd(pbcd));
bin2bcd #(.BITS(14), .DIGITS(5)) adec(.bin(an_hz_p[25:12]), .bcd(an_hz));
wire				scan_on = an_on && !mode[0], all_on = an_on && mode[0];
wire	[19:0]	hz5 = scan_on ? an_hz : {4'd0, hz_bcd};
seven_segment d0(.in_hex(hz5[3:0]), .out_to_ss(h0));
seven_segment d1(.in_hex(hz5[7:4]), .out_to_ss(h1));
seven_segment d2(.in_hex(hz5[11:8]), .out_to_ss(h2));
seven_segment d3(.in_hex(hz5[15:12]), .out_to_ss(h3));
seven_segment d4a(.in_hex(hz5[19:16]), .out_to_ss(h4a));
seven_segment d4(.in_hex(pbcd[3:0]), .out_to_ss(h4));
seven_segment d5(.in_hex(pbcd[7:4]), .out_to_ss(h5));
assign HEX0 = all_on ? 8'hC7 : h0;							// ALL: the letters A L L
assign HEX1 = all_on ? 8'hC7 : h1;
assign HEX2 = all_on ? 8'h88 : h2;
assign HEX3 = (all_on || hz5[19:12] == 8'd0) ? 8'hFF : h3;
assign HEX4 = !an_on ? h4 : (scan_on && hz5[19:16] != 4'd0) ? h4a : 8'hFF;
assign HEX5 = an_on ? 8'hFF : h5;

endmodule

`default_nettype wire
