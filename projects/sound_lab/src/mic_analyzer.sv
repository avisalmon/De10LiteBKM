// The mic analyzer's core: what the speaker plays against what the microphone hears, as numbers for the screen
//
// One pair of samples at a time (pair_valid: the speaker's s, the microphone's m), in two windows of 1024 pairs:
//   W0  the room settles to the tone; each channel's largest value is found, and from it a right shift that
//       brings the channel under 2^16 (the FFT then never overflows and small signals keep their bits);
//   W1  is measured: shifted, held inside the FFT's limit, times the window (Hann in SCAN, none in ALL: all 127
//       tones fit the window exactly) and loaded into the two FFTs of fft2_1024.
// At the end of W1 the controller moves on (SCAN: the next tone, tone_k; after the last one QUIET_STEPS silent
// windows, tone_quiet, the last of them measures the room's noise; then a new sweep) and the analysis of that W1
// runs while the next W0 goes by: the FFT (27,137 clocks), then bins 0..511 stream out, 3 clocks each:
//   power = re^2 + im^2 of each channel -> L = 64 log2(power) (one shared log unit, 3 uses a bin) -> the two bar
//   heights and the bar's colour class -> the bar memory; sums of power: the tone (bin k and its two neighbours, or
//   the 127 tones), its harmonics 2..5, the rest; ALL: each tone's gain and its level over its neighbours, each
//   even bin's noise against the tone above it -> the response memory (`raw`).
// Then GAIN = L(mic tone) - L(speaker tone), THD from L(harmonics) - L(tone), SINAD = L(tone) - L(the rest), FLAT =
// half the spread of the gains, and two passes over `raw`: the largest tone, then each bin's place under it ->
// the screen's response memory. done = 1 clock: all of it is written.
// What is measured is what the screen shows: the harmonics and the rest are counted over bins 2..255 (up to
// 12.2 kHz). What the microphone hears above that changes no number.
// The levels are differences of L (64 = a power x2 = 3.01 dB), so nothing here divides.
// The model is assets/analyzer_model.py (class Analyzer); sim/tb_mic_analyzer.sv compares every scalar and every
// word of the three memories with it after each of 39 analyses.
// ***********************************************

module mic_analyzer #(
	parameter K_FIRST = 3,										// SCAN: the first tone, a bin (1 bin = 47.68 Hz); odd
	parameter K_LAST = 255,										// SCAN: the last tone; odd
	parameter QUIET_STEPS = 12,								// SCAN: silent windows after a sweep; the last measures the noise
	parameter TWIDDLE_FILE = "assets/twiddle1024.hex",	// the FFT's sines and cosines
	parameter HANN_FILE = "assets/hann1024.bin",			// the window: 1024 x 17 bits, 65536 = 1
	parameter LOG_FILE = "assets/log_lut.hex",			// 64 log2(1 + m/64), m = 0..63
	parameter EXP_FILE = "assets/exp_lut.hex"				// 16000 x 2^(-r/128), r = 0..127
)(
	input							clk,							// 50 MHz
	input							rst,							// 1: not in use; forget everything
	input							mode_all,					// 0 = SCAN, one tone at a time; 1 = ALL, 127 tones at once. A change starts again
	input							ev_left,						// one clock: SCAN, one tone down, measure it again
	input							ev_right,					// one clock: SCAN, one tone up, measure it again
	input							ev_hold,						// one clock: hold on / off (SCAN stays on its tone; ALL keeps its picture)
	input							pair_valid,					// one clock: s and m are the next pair; at least 8 clocks apart
	input signed	[15:0]	s,								// the speaker's sample
	input signed	[23:0]	m,								// the microphone's sample
	input				[9:0]		tag,							// a label that comes with the pair (the top: where s came from)
	output			[7:0]		tone_k,						// SCAN: the tone to play now, bin k: exactly k cycles in 1024 samples
	output						tone_quiet,					// SCAN: play silence now
	output reg					hold = 0,					// hold is on
	output						measuring,					// 0 = W0, the room settles; 1 = W1, the window that is measured
	output reg		[3:0]		lvl_spk = 0,				// the last window's shift of the speaker channel, 0..8: its level
	output reg		[3:0]		lvl_mic = 0,				// the same for the microphone: 0 = under 2^16, 8 = full scale
	output reg					sc_have = 0,				// the numbers below are of a measured tone (or of the 127)
	output reg					sc_quiet = 0,				// SCAN: the last window was silence
	output reg		[7:0]		sc_k = 0,					// SCAN: the tone the numbers are of; ALL: 0
	output reg					sc_nomic = 0,				// the microphone's samples never changed in the window: not connected
	output reg					sc_clip = 0,				// a sample was at the limit: turn the volume down
	output reg signed	[7:0]	sc_gain = 0,				// microphone over speaker, dB, -99..99 (a relative number)
	output reg		[9:0]		sc_thd = 0,					// SCAN: harmonics 2..5 over the tone, in 0.1 %, 0..999; 1023: none fits under 12.2 kHz
	output reg signed	[7:0]	sc_sinad = 0,				// the tone(s) over everything else the microphone hears, dB
	output reg		[6:0]		sc_flat = 0,				// ALL: +- dB between the strongest and the weakest tone, 238 Hz..10 kHz
	output reg		[1:0]		sc_grade = 0,				// from SINAD: 0 = GOOD (30 dB or more), 1 = FAIR (15 dB or more), 2 = POOR
	output reg		[9:0]		sc_tag = 0,					// the label of the first pair of the window the numbers are of
	output reg					done = 0,					// one clock: the analysis of a window is over, all is written
	input							scr_clk,						// the screen's clock (25 MHz), for the two memories it reads
	input				[7:0]		bar_addr,					// bin 0..255
	output			[15:0]	bar_q,						// one clock later: {speaker bar 7, microphone bar 7, class 2}; bars 0..100
	input				[7:0]		resp_addr,					// bin 0..255
	output			[11:0]	resp_q						// one clock later: {kind 2 (1 tone, 2 noise), grade 2, dim 1, y offset 7}; 0 = none
	);

// the numbers of assets/analyzer_model.py (python projects/sound_lab/assets/analyzer_model.py constants)
localparam signed [23:0]	XMAX = 24'sd131056;		// the FFT's input limit: 2^17 - 16
localparam signed [13:0]	BAR_K = 14'sd4281;		// bar pixels per L, Q16: 100 pixels = 72 dB
localparam signed [12:0]	DB_K = 13'sd3083;			// dB per L, Q16
localparam signed [13:0]	RESP_K = 14'sd7182;		// response pixels per L, Q16: 20 dB = 47 pixels
localparam signed [12:0]	L_FULL = 13'sd1920;		// 64 x 30: the power of a full bar
localparam signed [14:0]	GOOD_L = 15'sd628, FAIR_L = 15'sd309;		// 30 dB and 15 dB, in L
localparam [8:0]	FLAT_LO = 9'd5, FLAT_HI = 9'd209;	// FLAT looks at these tones
localparam [1:0]	C_TONE = 2'd0, C_HARM = 2'd1, C_NOISE = 2'd2;
localparam [7:0]	KF = 8'(K_FIRST), KL = 8'(K_LAST);
localparam [3:0]	QS1 = 4'(QUIET_STEPS - 1);

// ---- the controller: the two windows, the tone, hold
reg				mode_q = 0;							// the mode in use
reg				w = 0;								// the window: 0 = W0, 1 = W1
reg	[9:0]		n = 0;								// the pair within the window
reg	[7:0]		k = KF;								// SCAN: the tone
reg				quiet = 0;							// SCAN: the silent windows
reg	[3:0]		q = 0;								// SCAN: which silent window
reg	[23:0]	pk_s = 0, pk_m = 0;				// W0: the largest size so far
reg	[3:0]		shs = 0, shm = 0;					// the shifts for W1
reg signed [23:0]	m0 = 0;							// W1: the microphone's first sample
reg				nomic = 0, clip = 0;

assign tone_k = k;
assign tone_quiet = quiet;
assign measuring = w;

wire				restart = rst || (mode_all != mode_q);
wire				step_ev = (ev_left || ev_right) && !mode_q;
wire				w1_end = pair_valid && w && (n == 10'd1023) && !restart && !step_ev;

wire signed [23:0]	cs = {s, 8'd0};				// the speaker in the microphone's 24 bits
wire	[23:0]	abs_s = cs[23] ? (~cs + 1'b1) : cs;
wire	[23:0]	abs_m = m[23] ? (~m + 1'b1) : m;
wire	[23:0]	pks_0 = (n == 0) ? 24'd0 : pk_s;
wire	[23:0]	pkm_0 = (n == 0) ? 24'd0 : pk_m;
wire	[23:0]	pks_n = (abs_s > pks_0) ? abs_s : pks_0;
wire	[23:0]	pkm_n = (abs_m > pkm_0) ? abs_m : pkm_0;

function automatic [3:0] shift_for(input [23:0] p);		// the right shift that brings p under 2^16
	casez (p[23:16])
		8'b1???????: shift_for = 4'd8;
		8'b01??????: shift_for = 4'd7;
		8'b001?????: shift_for = 4'd6;
		8'b0001????: shift_for = 4'd5;
		8'b00001???: shift_for = 4'd4;
		8'b000001??: shift_for = 4'd3;
		8'b0000001?: shift_for = 4'd2;
		8'b00000001: shift_for = 4'd1;
		default:     shift_for = 4'd0;
	endcase
endfunction

// W1: shift, and hold inside the FFT's limit
wire signed [23:0]	sh_s = cs >>> shs;
wire signed [23:0]	sh_m = m >>> shm;
wire				sat_s = (sh_s > XMAX) || (sh_s < -XMAX);
wire				sat_m = (sh_m > XMAX) || (sh_m < -XMAX);
wire signed [17:0]	x_s = (sh_s > XMAX) ? XMAX[17:0] : (sh_s < -XMAX) ? -XMAX[17:0] : sh_s[17:0];
wire signed [17:0]	x_m = (sh_m > XMAX) ? XMAX[17:0] : (sh_m < -XMAX) ? -XMAX[17:0] : sh_m[17:0];
wire				near = (m[23:16] == 8'h7F) || (m[23:16] == 8'h80);		// within 0.8 % of the microphone's full scale
wire				nomic_n = (n == 0) || (nomic && (m == m0));
wire				clip_n = ((n != 0) && clip) || sat_s || sat_m || near;

wire	[8:0]		k_p2 = k + 9'd2;
wire	[7:0]		k_up = (k_p2 > {1'b0, KL}) ? KL : k_p2[7:0];
wire	[7:0]		k_down = ({1'b0, k} < {1'b0, KF} + 9'd2) ? KF : k - 8'd2;

// the window, and the two samples times it: 3 clocks from the pair to the FFT
reg	[16:0]	hann [0:1023];
initial $readmemb(HANN_FILE, hann);
reg	[16:0]	hann_q = 0, wl = 0;
always @(posedge clk) hann_q <= hann[n];

reg signed [17:0]	xs = 0, xm = 0, fft_a = 0, fft_b = 0;
reg signed [35:0]	prod_s = 0, prod_m = 0;
reg				v1 = 0, v2 = 0, fft_in_valid = 0, fft_rst = 0;
wire signed [35:0]	rs = prod_s + 36'sd32768, rm = prod_m + 36'sd32768;

always @(posedge clk) begin
	v1 <= 0;
	v2 <= v1;
	fft_in_valid <= v2;
	fft_rst <= 0;
	if (v1) begin
		prod_s <= xs * $signed({1'b0, wl});
		prod_m <= xm * $signed({1'b0, wl});
	end
	if (v2) begin
		fft_a <= rs[33:16];									// (x w + 1/2) / 65536
		fft_b <= rm[33:16];
	end
	if (ev_hold) hold <= !hold;
	if (restart) begin										// reset, or the other mode: from the first tone, W0
		mode_q <= mode_all;
		k <= KF;
		quiet <= 0;
		q <= 0;
		hold <= 0;
		n <= 0;
		w <= 0;
		pk_s <= 0;
		pk_m <= 0;
		shs <= 0;
		shm <= 0;
		m0 <= 0;
		nomic <= 0;
		clip <= 0;
		v1 <= 0;
		v2 <= 0;
		fft_in_valid <= 0;
		fft_rst <= 1;
	end
	else if (step_ev) begin									// one tone down or up: measure it from W0
		k <= quiet ? KL : ev_right ? k_up : k_down;
		quiet <= 0;
		q <= 0;
		n <= 0;
		w <= 0;
		if (w) begin											// a W1 thrown away: the FFT waits for sample 0 again
			v1 <= 0;
			v2 <= 0;
			fft_in_valid <= 0;
			fft_rst <= 1;
		end
	end
	else if (pair_valid) begin
		if (!w) begin
			pk_s <= pks_n;
			pk_m <= pkm_n;
			if (n == 10'd1023) begin
				shs <= shift_for(pks_n);
				shm <= shift_for(pkm_n);
			end
		end
		else begin
			if (n == 0) m0 <= m;
			nomic <= nomic_n;
			clip <= clip_n;
			xs <= x_s;
			xm <= x_m;
			wl <= mode_q ? 17'd65536 : hann_q;
			v1 <= 1;
		end
		n <= n + 1'b1;
		if (n == 10'd1023) begin
			w <= !w;
			if (w && !mode_q && !hold) begin				// the end of W1 in SCAN: move on
				if (!quiet) begin
					if (k < KL) k <= k + 8'd2;
					else begin
						quiet <= 1;
						q <= 0;
					end
				end
				else if (q < QS1) q <= q + 1'b1;
				else begin											// a new sweep
					quiet <= 0;
					k <= KF;
				end
			end
		end
	end
end

wire				f_valid, fft_busy_nc;
wire	[8:0]		f_k;
wire signed [17:0]	fa_re, fa_im, fb_re, fb_im;
fft2_1024 #(.TWIDDLE_FILE(TWIDDLE_FILE)) fft(.clk(clk), .rst(fft_rst), .in_valid(fft_in_valid), .in_a(fft_a), .in_b(fft_b),
	.out_valid(f_valid), .out_k(f_k), .out_a_re(fa_re), .out_a_im(fa_im), .out_b_re(fb_re), .out_b_im(fb_im),
	.busy(fft_busy_nc));

// ---- the analysis of a W1, while the next W0 goes by
localparam [2:0]	A_IDLE = 3'd0, A_CLEAR = 3'd1, A_STREAM = 3'd2, A_FIN = 3'd3, A_TOP = 3'd4, A_DRAW = 3'd5;
// what the log unit is asked for: a speaker bin, a microphone bin, a tone's two neighbours, one of the final sums
localparam [1:0]	T_S = 2'd0, T_M = 2'd1, T_N = 2'd2, T_F = 2'd3;

reg	[2:0]		ast = A_CLEAR;
reg				a_mode = 0, a_quiet = 0, a_noise = 0, a_nomic = 0, a_clip = 0;	// the window's facts, kept for its analysis
reg	[7:0]		a_k = 0;
reg	[9:0]		tag_w1 = 0;									// the label of this W1's first pair
reg signed [11:0]	a_corr = 0;								// 128 (shm - shs): what the two shifts did, in L
wire signed [4:0]	sh_d = {1'b0, shm} - {1'b0, shs};

// the powers, as the bins come (3 clocks apart)
wire	[35:0]	sq_s = fa_re * fa_re + fa_im * fa_im;
wire	[35:0]	sq_m = fb_re * fb_re + fb_im * fb_im;
reg	[35:0]	p_s = 0, p_m = 0, pm_d1 = 0, pm_d2 = 0, nb = 0;	// this bin; the mic one and two bins back; a tone's neighbours
reg	[8:0]		jj = 0;												// this bin
reg	[1:0]		ph = 0;												// 1, 2, 3: the three clocks of a bin
reg	[45:0]	ts = 0, tm = 0, hm = 0, rest = 0;		// sums: the speaker's tone, the mic's tone, its harmonics, its rest
reg	[1:0]		cls_q = 0;
wire	[36:0]	nb_sum = {1'b0, pm_d2} + {1'b0, p_m};

function automatic near1(input [8:0] j, input [10:0] c);	// bin j is within 1 of bin c
	near1 = ({2'd0, j} + 11'd1 >= c) && ({2'd0, j} <= c + 11'd1);
endfunction
function automatic harm1(input [8:0] j, input [10:0] c);	// the same for a harmonic, whose three bins must be on the screen
	harm1 = (c <= 11'd254) && near1(j, c);
endfunction
wire	[10:0]	hk2 = {2'd0, a_k, 1'b0}, hk4 = {1'b0, a_k, 2'd0};
wire	[10:0]	hk3 = hk2 + {3'd0, a_k}, hk5 = hk4 + {3'd0, a_k};
wire				is_tone_scan = near1(jj, {3'd0, a_k});
wire				is_harm = harm1(jj, hk2) || harm1(jj, hk3) || harm1(jj, hk4) || harm1(jj, hk5);
wire				is_tone_all = jj[0] && (jj >= 9'd3) && (jj <= 9'd255);
wire				sel_t = a_mode ? is_tone_all : is_tone_scan;
wire				sel_h = !a_mode && is_harm;
wire	[1:0]		cls = a_mode ? (is_tone_all ? C_TONE : C_NOISE) :
							a_quiet ? C_NOISE : is_tone_scan ? C_TONE : is_harm ? C_HARM : C_NOISE;

// ---- the log unit: L = 64 log2(x), one request a clock, the answer (l_out) two clocks later
reg				lq_v;
reg	[45:0]	lq_x;
reg	[1:0]		lq_tag;
reg	[8:0]		lq_idx;
reg	[3:0]		fc = 0;												// A_FIN: the step
always @(*) begin
	lq_v = 0;
	lq_x = 46'd0;
	lq_tag = T_S;
	lq_idx = jj;
	if (ast == A_STREAM)
		case (ph)
			2'd1: begin lq_v = 1; lq_x = {10'd0, p_s}; lq_tag = T_S; end
			2'd2: begin lq_v = 1; lq_x = {10'd0, p_m}; lq_tag = T_M; end
			2'd3: begin lq_v = 1; lq_x = {10'd0, nb}; lq_tag = T_N; end
			default: ;
		endcase
	else if (ast == A_FIN && fc < 4'd4) begin
		lq_v = 1;
		lq_tag = T_F;
		lq_idx = {5'd0, fc};
		lq_x = (fc == 4'd0) ? ts : (fc == 4'd1) ? tm : (fc == 4'd2) ? hm : rest;
	end
end

function automatic [5:0] lead(input [45:0] v);				// the place of the highest 1
	integer i;
	begin
		lead = 6'd0;
		for (i = 0; i < 46; i = i + 1)
			if (v[i]) lead = i[5:0];
	end
endfunction

reg				l1_v = 0, l2_v = 0, l1_nz = 0, l2_nz = 0;
reg	[1:0]		l1_tag = 0, l2_tag = 0, l1_cls = 0, l2_cls = 0;
reg	[8:0]		l1_idx = 0, l2_idx = 0;
reg	[5:0]		l1_e = 0, l2_e = 0;
reg	[45:0]	l1_x = 0;
wire	[45:0]	norm = l1_x << (6'd45 - l1_e);				// the highest 1 to bit 45: the 6 bits under it choose the table entry
reg	[7:0]		logt [0:63];
initial $readmemh(LOG_FILE, logt);
reg	[7:0]		logt_q = 0;
always @(posedge clk) logt_q <= logt[norm[44:39]];
wire	[11:0]	l_out = l2_nz ? {l2_e, 6'd0} + {4'd0, logt_q} : 12'd0;		// 0..2944; L(0) = 0

// a bar's height from L: 100 pixels at L_FULL, 100 pixels = 72 dB
wire signed [12:0]	bl = $signed({1'b0, l_out}) - L_FULL;
wire signed [26:0]	bp = bl * BAR_K;
wire signed [10:0]	bh = 11'sd100 + $signed(bp[26:16]);
wire	[6:0]		bar_now = bh[10] ? 7'd0 : (bh > 11'sd100) ? 7'd100 : bh[6:0];
reg				b_v = 0;
reg	[1:0]		b_tag = 0, b_cls = 0;
reg	[8:0]		b_idx = 0;
reg	[6:0]		b_out = 0, bs = 0;
reg				bar_we = 0, scr_we = 0;
reg	[7:0]		bar_wa = 0, scr_wa = 0;
reg	[15:0]	bar_wd = 0;
reg	[11:0]	scr_wd = 0;

// the levels kept, and what is made of them
reg	[11:0]	ls0 = 0, ls1 = 0, lm0 = 0, lm1 = 0;			// L of this bin and the one before: speaker, microphone
reg	[11:0]	l_ts = 0, l_tm = 0, l_hm = 0, l_an = 0;	// L of the sums
reg	[12:0]	ref_s = 0, ref_n = 0;							// SCAN: the last tone's speaker level, for the noise bins
reg signed [14:0]	gmax = 0, gmin = 0;						// ALL: the tones' largest and smallest gain
wire signed [14:0]	g_t = $signed({3'd0, lm1}) - $signed({3'd0, ls1}) + a_corr;		// the tone one bin back: its gain
wire signed [14:0]	snr_t = $signed({3'd0, lm1}) - $signed({3'd0, l_out});			// and its level over its neighbours
wire signed [14:0]	v_e = $signed({3'd0, lm1}) - $signed({3'd0, ls0}) + a_corr;		// ALL: the even bin one back, against this tone
wire signed [14:0]	v_q = $signed({3'd0, lm0}) + $signed({4'd0, lvl_mic, 7'd0}) - $signed({2'd0, ref_s});	// SCAN: a noise bin

function automatic [12:0] clamp13(input signed [14:0] v);		// into 13 bits
	clamp13 = (v > 15'sd4095) ? 13'h0FFF : (v < -15'sd4096) ? 13'h1000 : v[12:0];
endfunction
function automatic [1:0] grade(input signed [14:0] v);		// 0 GOOD, 1 FAIR, 2 POOR
	grade = (v >= GOOD_L) ? 2'd0 : (v >= FAIR_L) ? 2'd1 : 2'd2;
endfunction
function automatic signed [7:0] db(input signed [14:0] xl);	// a difference of L in whole dB, -99..99
	reg signed [27:0] p;
	reg signed [11:0] d;
	begin
		p = xl * DB_K + 28'sd32768;
		d = p[27:16];
		db = (d > 12'sd99) ? 8'sd99 : (d < -12'sd99) ? -8'sd99 : d[7:0];
	end
endfunction
function automatic [6:0] flat_db(input signed [14:0] d);		// half a spread of L in dB, 0..99
	reg signed [27:0] p;
	begin
		p = d * DB_K + 28'sd65536;
		flat_db = (p[27:17] > 11'd99) ? 7'd99 : p[23:17];
	end
endfunction

reg signed [14:0]	gain_l = 0, sinad_l = 0, thd_d = 0, dflat = 0;
reg signed [7:0]	gain_db = 0, sinad_db = 0;
reg	[1:0]		grd = 0;
reg	[6:0]		flat_n = 0;
// THD = 1000 x 2^(d / 128) for d = L(harmonics) - L(tone) < 0, in 0.1 %: a table for the fraction, a shift for the rest
wire	[14:0]	thd_n = -thd_d;
reg	[15:0]	expt [0:127];
initial $readmemh(EXP_FILE, expt);
reg	[15:0]	exp_q = 0;
always @(posedge clk) exp_q <= expt[thd_n[6:0]];
wire	[15:0]	thd_sh = exp_q >> thd_n[10:7];
wire	[15:0]	thd_v = (thd_sh + 16'd8) >> 4;
wire	[9:0]		thd_now = !thd_d[14] ? 10'd999 : (thd_n[14:7] >= 8'd14) ? 10'd0 : (thd_v > 16'd999) ? 10'd999 : thd_v[9:0];

// ---- the response memory: per bin {grade 2, value 13 (a level in L, signed)}, and its two flags
reg	[14:0]	raw [0:255];
reg	[255:0]	valid = 0, fresh = 0;							// the bin has a value; the value is of this sweep
reg	[14:0]	raw_q = 0, put_d = 0;
reg	[7:0]		put_a = 0;
reg				put_v = 0;
reg	[8:0]		pj = 0;												// the bin of the two passes (and of the clearing)
always @(posedge clk) begin
	if (put_v) raw[put_a] <= put_d;
	raw_q <= raw[pj[7:0]];
end
wire signed [12:0]	raw_v = raw_q[12:0];

// the two passes: the strongest tone, then every bin's place under it
reg signed [12:0]	top = 0;
reg				top_any = 0, p1_v = 0, d_v = 0, d_on = 0, d_dim = 0;
reg	[7:0]		p1_j = 0, d_j = 0;
reg	[1:0]		d_g = 0;
reg signed [13:0]	d_dv = 0;
wire signed [27:0]	yp = d_dv * RESP_K;
wire signed [12:0]	yy = 13'sd8 + $signed(yp[27:16]);
wire	[6:0]		y7 = yy[12] ? 7'd0 : (yy > 13'sd127) ? 7'd127 : yy[6:0];
wire	[11:0]	word = !d_on ? 12'd0 : d_j[0] ? {2'd1, d_g, d_dim, y7} : {2'd2, 3'd0, y7};

always @(posedge clk) begin
	done <= 0;
	put_v <= 0;
	bar_we <= 0;
	scr_we <= 0;

	// the log unit's stages, then the bar's
	l1_v <= lq_v;
	l1_tag <= lq_tag;
	l1_idx <= lq_idx;
	l1_cls <= cls_q;
	l1_e <= lead(lq_x);
	l1_nz <= |lq_x;
	l1_x <= lq_x;
	l2_v <= l1_v;
	l2_tag <= l1_tag;
	l2_idx <= l1_idx;
	l2_cls <= l1_cls;
	l2_e <= l1_e;
	l2_nz <= l1_nz;
	b_v <= l2_v && !l2_tag[1];								// a speaker bin or a microphone bin
	b_tag <= l2_tag;
	b_idx <= l2_idx;
	b_cls <= l2_cls;
	b_out <= bar_now;
	if (b_v && b_tag == T_S) bs <= b_out;
	if (b_v && b_tag == T_M && !b_idx[8]) begin			// both bars of a bin 0..255
		bar_we <= 1;
		bar_wa <= b_idx[7:0];
		bar_wd <= {bs, b_out, b_cls};
	end
	if (put_v) begin
		valid[put_a] <= 1'b1;
		fresh[put_a] <= 1'b1;
	end

	// the bins as they come from the FFT: the sums, the class, the neighbours of the tone one bin back
	if (ast == A_STREAM) begin
		if (ph != 2'd0) ph <= ph + 1'b1;
		if (f_valid) begin
			p_s <= sq_s;
			p_m <= sq_m;
			jj <= f_k;
			ph <= 2'd1;
		end
		if (ph == 2'd1) begin
			if (jj >= 9'd2 && !jj[8] && !sel_t) rest <= rest + p_m;		// everything else on the screen
			if (sel_t) begin
				ts <= ts + p_s;
				tm <= tm + p_m;
			end
			if (sel_h) hm <= hm + p_m;
			cls_q <= cls;
			nb <= nb_sum[36:1];
			pm_d2 <= pm_d1;
			pm_d1 <= p_m;
		end
	end

	// the log unit's answers
	if (l2_v)
		case (l2_tag)
			T_S: begin
				ls1 <= ls0;
				ls0 <= l_out;
			end
			T_M: begin
				lm1 <= lm0;
				lm0 <= l_out;
			end
			T_N: begin										// all of bin l2_idx and the bin before it is known now
				if (a_mode) begin
					if (!l2_idx[0] && l2_idx >= 9'd4 && l2_idx <= 9'd256) begin		// ALL: the bin before is a tone
						put_v <= !a_nomic;
						put_a <= l2_idx[7:0] - 8'd1;
						put_d <= {grade(snr_t), clamp13(g_t)};
						if (l2_idx > FLAT_LO && l2_idx <= FLAT_HI + 9'd1) begin
							if (g_t > gmax) gmax <= g_t;
							if (g_t < gmin) gmin <= g_t;
						end
					end
					if (l2_idx[0] && l2_idx >= 9'd3 && l2_idx <= 9'd255) begin			// ALL: the bin before is between tones
						put_v <= !a_nomic;
						put_a <= l2_idx[7:0] - 8'd1;
						put_d <= {2'd0, clamp13(v_e)};
					end
				end
				else if (a_quiet && a_noise && !l2_idx[0] && l2_idx >= 9'd2 && l2_idx <= 9'd254) begin	// SCAN: the noise
					put_v <= !a_nomic;
					put_a <= l2_idx[7:0];
					put_d <= {2'd0, clamp13(v_q)};
				end
				if (l2_idx == 9'd511) begin
					ast <= A_FIN;
					fc <= 0;
				end
			end
			default:
				case (l2_idx[1:0])
					2'd0: l_ts <= l_out;
					2'd1: l_tm <= l_out;
					2'd2: l_hm <= l_out;
					default: l_an <= l_out;
				endcase
		endcase

	case (ast)
		A_CLEAR: begin											// after a reset or a mode change: both screen memories to 0
			bar_we <= 1;
			bar_wa <= pj[7:0];
			bar_wd <= 16'd0;
			scr_we <= 1;
			scr_wa <= pj[7:0];
			scr_wd <= 12'd0;
			pj <= pj + 1'b1;
			if (pj == 9'd255) ast <= A_IDLE;
		end
		A_FIN: begin											// the sums' levels (asked at steps 0..3), then the numbers
			fc <= fc + 1'b1;
			case (fc)
				4'd6: begin
					gain_l <= $signed({3'd0, l_tm}) - $signed({3'd0, l_ts}) + a_corr;
					sinad_l <= $signed({3'd0, l_tm}) - $signed({3'd0, l_an});
					thd_d <= $signed({3'd0, l_hm}) - $signed({3'd0, l_tm});
					ref_n <= {1'b0, l_ts} + {2'd0, lvl_spk, 7'd0};
					dflat <= gmax - gmin;
				end
				4'd7: begin
					gain_db <= db(gain_l);
					sinad_db <= db(sinad_l);
					grd <= grade(sinad_l);
					flat_n <= flat_db(dflat);
				end
				4'd8: begin
					sc_nomic <= a_nomic;
					sc_clip <= a_clip;
					if (!a_mode && a_quiet) sc_quiet <= 1;
					else begin
						sc_have <= 1;
						sc_quiet <= 0;
						sc_k <= a_mode ? 8'd0 : a_k;
						sc_gain <= gain_db;
						sc_thd <= a_mode ? 10'd0 : a_k[7] ? 10'd1023 : thd_now;		// bin 128 and up: no harmonic on the screen
						sc_sinad <= sinad_db;
						sc_flat <= a_mode ? flat_n : 7'd0;
						sc_grade <= grd;
						if (!a_mode) begin						// SCAN: the tone's point on the curve
							ref_s <= ref_n;
							put_v <= !a_nomic;
							put_a <= a_k;
							put_d <= {grd, clamp13(gain_l)};
						end
					end
				end
				4'd9: begin
					ast <= A_TOP;
					pj <= 0;
					top <= 0;
					top_any <= 0;
				end
				default: ;
			endcase
		end
		A_TOP: begin											// pass 1: the strongest tone on the curve
			if (!pj[8]) pj <= pj + 1'b1;
			p1_v <= !pj[8];
			p1_j <= pj[7:0];
			if (p1_v && valid[p1_j] && p1_j[0] && p1_j >= 8'd3 && (!top_any || raw_v > top)) begin
				top <= raw_v;
				top_any <= 1;
			end
			if (pj[8] && !p1_v) begin
				ast <= A_DRAW;
				pj <= 0;
			end
		end
		A_DRAW: begin											// pass 2: every bin's place under it, to the screen's memory
			if (!pj[8]) pj <= pj + 1'b1;
			p1_v <= !pj[8];
			p1_j <= pj[7:0];
			d_v <= p1_v;
			d_j <= p1_j;
			d_on <= valid[p1_j];
			d_dim <= !fresh[p1_j];
			d_g <= raw_q[14:13];
			d_dv <= top - raw_v;
			if (d_v) begin
				scr_we <= 1;
				scr_wa <= d_j;
				scr_wd <= word;
			end
			if (pj[8] && !p1_v && !d_v && !scr_we) begin
				done <= 1;
				ast <= A_IDLE;
			end
		end
		default: ;
	endcase

	if (pair_valid && w && n == 10'd0) tag_w1 <= tag;

	// the end of a W1: its analysis starts (the FFT computes first: the bins come 25,600 clocks from now)
	if (w1_end) begin
		if (!mode_q && !hold && quiet && !(q < QS1)) fresh <= 256'd0;		// a new sweep begins: the curve is old now
		if (mode_q && hold) done <= 1;										// ALL on hold: the picture stays
		else begin
			ast <= A_STREAM;
			ph <= 0;
			a_mode <= mode_q;
			a_k <= k;
			a_quiet <= quiet;
			a_noise <= quiet && (hold || q == QS1);
			a_nomic <= nomic_n;
			a_clip <= clip_n;
			a_corr <= {sh_d, 7'd0};
			sc_tag <= tag_w1;
			lvl_spk <= shs;
			lvl_mic <= shm;
			rest <= 0;
			ts <= 0;
			tm <= 0;
			hm <= 0;
			pm_d1 <= 0;
			pm_d2 <= 0;
			gmax <= 15'sh4000;
			gmin <= 15'sh3FFF;
			l1_v <= 0;
			l2_v <= 0;
			b_v <= 0;
			p1_v <= 0;
			d_v <= 0;
		end
	end

	if (restart) begin
		ast <= A_CLEAR;
		pj <= 0;
		ph <= 0;
		l1_v <= 0;
		l2_v <= 0;
		b_v <= 0;
		p1_v <= 0;
		d_v <= 0;
		put_v <= 0;
		bar_we <= 0;
		scr_we <= 0;
		done <= 0;
		valid <= 256'd0;
		fresh <= 256'd0;
		ref_s <= 0;
		sc_tag <= 0;
		lvl_spk <= 0;
		lvl_mic <= 0;
		sc_have <= 0;
		sc_quiet <= 0;
		sc_k <= 0;
		sc_nomic <= 0;
		sc_clip <= 0;
		sc_gain <= 0;
		sc_thd <= 0;
		sc_sinad <= 0;
		sc_flat <= 0;
		sc_grade <= 0;
	end
end

// ---- the two memories the screen reads, on its own clock
ram_dp #(.WIDTH(16), .AW(8)) bar_ram(.wr_clk(clk), .wr_addr(bar_wa), .wr_d(bar_wd), .we(bar_we),
	.rd_clk(scr_clk), .rd_addr(bar_addr), .rd_q(bar_q));
ram_dp #(.WIDTH(12), .AW(8)) resp_ram(.wr_clk(clk), .wr_addr(scr_wa), .wr_d(scr_wd), .we(scr_we),
	.rd_clk(scr_clk), .rd_addr(resp_addr), .rd_q(resp_q));

endmodule
