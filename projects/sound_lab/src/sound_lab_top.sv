// Sound Lab: sounds from the FPGA on a speaker (MAX98357A I2S amplifier on the 40-pin header)
//
// SW[1:0], the mode:  00 = a sine wave;  01 = a piano note played from a file in block memory
//   (assets/piano.wav);  1x = silence (to come).
// Wiring (3.3 V): pin 29 3.3 V -> Vin, pin 30 GND -> GND, pin 31 GPIO[26] -> LRC, pin 32 GPIO[27] -> BCLK,
//   pin 33 GPIO[28] -> DIN, pin 34 GPIO[29] -> SD. GAIN unconnected.
// Game pad (shield): A = a semitone up, B = a semitone down (hold to repeat), A3 220 Hz .. A6 1760 Hz.
//   In the piano mode every press also strikes the note; so does switching to it.
// SW[9:7]: the volume, 0 = off (the amplifier shuts down) .. 7 = full, 6 dB per step.
// USB (python scripts/de10.py): log = a report line every 0.7 s; screen = the picture read back;
//   send T / send P = a test tone / a piano note for 8 seconds, whatever the switches say.
// LEDR[6:0]: the volume level as a bar. HEX3..0: the frequency in Hz. HEX5..4: the volume, 0..99.
// Screen (LCD shield, and VGA): the live spectrum of what the speaker plays, 128 bars, 0 .. 6.1 kHz.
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
// It ends by itself after 8 seconds, or at once on R (F, the screen capture, and ? do not end it).
wire	[7:0]		rx_data;
wire				rx_valid;									// from the 25 MHz link: two clocks long here
reg	[1:0]		test = 0;									// 0 = off, 1 = sine, 2 = piano
reg	[28:0]	test_timer = 0;
reg				test_strike = 0, rx_d = 0;
wire				rx_new = rx_valid && !rx_d;
always @(posedge clk) begin
	rx_d <= rx_valid;
	test_strike <= 0;
	if (test != 0) test_timer <= test_timer + 1'b1;
	if (test_timer == 29'd400_000_000) test <= 0;
	if (rx_new && rx_data != "F" && rx_data != "?" && rx_data != 8'h0D && rx_data != 8'h0A) begin
		test_timer <= 0;
		test <= (rx_data == "T") ? 2'd1 : (rx_data == "P") ? 2'd2 : 2'd0;
		test_strike <= (rx_data == "P");
	end
end
wire	[2:0]		level = (test != 0) ? 3'd3 : SW[9:7];

// ---- the shield's buttons A and B, through the ADC
wire				a_raw, b_raw, btn_a, btn_b;
// The ADC runs straight from the board's oscillator, not from the PLL's 50 MHz: its own PLL, chained behind
// another one, gave readings that dropped to 0 in bursts several times a second (phantom presses). The
// buttons then cross into the PLL's clock through debounce's two registers.
gamepad pad(.clk(MAX10_CLK1_50), .a0(), .a1(), .a2(), .a3(), .a4(), .wheel(),
	.A(a_raw), .B(b_raw), .Select(), .Start(), .Right(), .Left(), .Up(), .Down());
debounce #(.N(2), .STEADY(500_000)) deb(.clk(clk), .in({b_raw, a_raw}), .out({btn_b, btn_a}));

// ---- the note and the volume
wire				tick;
wire	[5:0]		note;
wire				stroke;
wire	[31:0]	step;
wire	[17:0]	ratio;
wire	[15:0]	hz_bcd;
wire	[11:0]	volume;
wire				sound_on;
note_select notes(.clk(clk), .rst(rst), .up(btn_a), .down(btn_b), .note(note), .stroke(stroke),
	.step(step), .ratio(ratio), .hz_bcd(hz_bcd));
volume_ctrl vol(.clk(clk), .tick(tick), .level(level), .on(sound_on), .volume(volume));

// ---- the mode, and the two sound sources
reg	[1:0]		mode_s = 0, mode = 0, mode_was = 0;		// SW[1:0] through two registers
always @(posedge clk) begin
	mode_s <= (test == 2'd1) ? 2'd0 : (test == 2'd2) ? 2'd1 : SW[1:0];
	mode <= mode_s;
	mode_was <= mode;
end

wire signed [15:0]	s_sine, s_piano;
wire				piano_playing_nc;
wire				strike = (mode == 2'd1) && (stroke || mode_was != 2'd1 || test_strike);

sine_gen sine(.clk(clk), .tick(tick), .step(step), .volume(volume), .sample(s_sine));
// the file is stored at half the output rate and is the note A4: ratio (32768 at A4) is its playing speed
wave_player #(.ADDR_W(15), .FILE("assets/piano.hex")) piano(.clk(clk), .tick(tick), .start(strike),
	.rate(ratio), .volume(volume), .playing(piano_playing_nc), .sample(s_piano));

// ---- the chosen source -> I2S -> amplifier
reg signed [15:0]	sample = 0;
wire				lrc, bclk, din, sd_nc;
reg				sd = 0;
wire				mute = !sound_on;
always @(posedge clk) begin
	sd <= sound_on;
	case (mode)
		2'd0: sample <= s_sine;
		2'd1: sample <= s_piano;
		default: sample <= 16'sd0;
	endcase
end
// the transmitter never stops: its tick is the sample clock of everything here (the sources, the volume ramp,
// the spectrum), also while the amplifier is off. Only the amplifier's SD pin follows the volume.
i2s_tx #(.DIV(8)) i2s(.clk(clk), .enable(1'b1), .sample(sample), .sample_tick(tick),
	.i2s_lrc(lrc), .i2s_bclk(bclk), .i2s_din(din), .i2s_sd(sd_nc));

assign GPIO = {6'bz, sd, din, bclk, lrc, 26'bz};

// ---- the live spectrum: FFT of the sound (50 MHz) -> bar memory -> the screen (25 MHz)
wire	[6:0]		bar_wr_addr, bar_wr_d, bar_rd_addr, bar_q;
wire				bar_we, spectrum_done;
wire	[15:0]	dbg_in, dbg_out;
spectrum spec(.clk(clk), .rst(rst), .tick(tick), .sample(sample),
	.bar_addr(bar_wr_addr), .bar_d(bar_wr_d), .bar_we(bar_we), .done(spectrum_done),
	.dbg_in(dbg_in), .dbg_out(dbg_out));
ram_dp #(.WIDTH(7), .AW(7)) bars(.wr_clk(clk), .wr_addr(bar_wr_addr), .wr_d(bar_wr_d), .we(bar_we),
	.rd_clk(clk_25), .rd_addr(bar_rd_addr), .rd_q(bar_q));

// ---- a report line to the PC every 32 spectra (python scripts/de10.py log), all in hex:
//      SPEC spectra so far, BAR the loudest bar of the last one, H its height, MODE, then the signal's largest
//      value at three places: S the sound itself, I into the FFT (after the window), F out of the FFT;
//      N the note (0C = A4), AB the two buttons (2 = A, 1 = B), T the time in 1/16 s, ST the strokes so far
//      (presses and repeats: it must not move while nobody touches the buttons).
function automatic [7:0] hexc(input [3:0] v);
	hexc = (v < 10) ? 8'h30 + v : 8'h37 + v;
endfunction
function automatic [31:0] hex4(input [15:0] v);
	hex4 = {hexc(v[15:12]), hexc(v[11:8]), hexc(v[7:4]), hexc(v[3:0])};
endfunction
reg	[15:0]	n_spec = 0, pk_s = 0, secs16 = 0;		// secs16: time in 1/16 s
reg	[21:0]	sec_div = 0;
reg	[6:0]		top_bar = 0, top_h = 0;
reg	[7:0]		n_stroke = 0;
reg				report = 0;
wire	[15:0]	s_abs = sample[15] ? (~sample + 1'b1) : sample;
wire	[7:0]		p_data;
wire				p_valid, p_ready, printer_busy_nc;
always @(posedge clk) begin
	report <= 0;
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
		if (n_spec[4:0] == 5'd31) report <= 1;
		else begin top_h <= 0; top_bar <= 0; pk_s <= 0; end
	end
	if (report) begin top_h <= 0; top_bar <= 0; pk_s <= 0; end
end
line_printer #(.MAXLEN(72)) printer(.clk(clk), .send(report), .len(7'd72), .busy(printer_busy_nc),
	.text({"SPEC ", hex4(n_spec), " BAR ", hexc({1'b0, top_bar[6:4]}), hexc(top_bar[3:0]),
		" H ", hexc({1'b0, top_h[6:4]}), hexc(top_h[3:0]), " MODE ", hexc({2'b0, mode}),
		" S ", hex4(pk_s), " I ", hex4(dbg_in), " F ", hex4(dbg_out),
		" N ", hexc({2'b0, note[5:4]}), hexc(note[3:0]), " AB ", hexc({2'b0, btn_a, btn_b}), " T ", hex4(secs16),
		" ST ", hexc(n_stroke[7:4]), hexc(n_stroke[3:0])}),
	.tx_data(p_data), .tx_valid(p_valid), .tx_ready(p_ready));

wire	[31:0]	pxl_x, pxl_y;
wire	[3:0]		r, g, b;
wire	[7:0]		lcd_db;
wire				lcd_reset, lcd_wr, lcd_d_c, lcd_rd;
// mode and hz_bcd change rarely and are latched by the screen during vsync: a stale frame does no harm
spectrum_screen screen(.clk(clk_25), .vsync(VGA_VS), .pxl_x(pxl_x), .pxl_y(pxl_y), .mode({1'b0, mode}), .hz_bcd(hz_bcd),
	.bar_addr(bar_rd_addr), .bar_q(bar_q), .Red(r), .Green(g), .Blue(b));
Screens_dispaly screens(.clk_25(clk_25), .clk_100(clk_100), .Red_level(r), .Green_level(g), .Blue_level(b),
	.pxl_x(pxl_x), .pxl_y(pxl_y), .Red(VGA_R), .Green(VGA_G), .Blue(VGA_B), .h_sync(VGA_HS), .v_sync(VGA_VS),
	.lcd_db(lcd_db), .lcd_reset(lcd_reset), .lcd_wr(lcd_wr), .lcd_d_c(lcd_d_c), .lcd_rd(lcd_rd));

// ---- the PC link (25 MHz): the report lines, and the screen read back on request (python scripts/de10.py
//      screen): every 4th pixel and line of what goes to the LCD and VGA, 160 x 120. One bar per column.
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
debug_link #(.STEP(4)) debug(.clk(clk_25), .resetN(1'b1), .pxl_x(pxl_x), .pxl_y(pxl_y), .rgb({VGA_R, VGA_G, VGA_B}),
	.buttons({6'd0, btn_b, btn_a}), .key_pressed(2'b00), .SW(SW), .wheel(12'd0), .frame(frame),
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
	for (gi = 0; gi < 10; gi = gi + 1) begin : bar
		assign LEDR[gi] = (gi < 7) && (SW[9:7] > gi);
	end
endgenerate

wire	[18:0]	pct = (volume * 19'd100) >> 12;
wire	[7:0]		pbcd, h3;
bin2bcd #(.BITS(7), .DIGITS(2)) pdec(.bin(pct[6:0]), .bcd(pbcd));
seven_segment d0(.in_hex(hz_bcd[3:0]), .out_to_ss(HEX0));
seven_segment d1(.in_hex(hz_bcd[7:4]), .out_to_ss(HEX1));
seven_segment d2(.in_hex(hz_bcd[11:8]), .out_to_ss(HEX2));
seven_segment d3(.in_hex(hz_bcd[15:12]), .out_to_ss(h3));
seven_segment d4(.in_hex(pbcd[3:0]), .out_to_ss(HEX4));
seven_segment d5(.in_hex(pbcd[7:4]), .out_to_ss(HEX5));
assign HEX3 = (hz_bcd[15:12] == 0) ? 8'hFF : h3;

endmodule

`default_nettype wire
