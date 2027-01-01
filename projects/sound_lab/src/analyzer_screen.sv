// The mic analyzer's screen: the speaker's spectrum against the microphone's, the response curve, the numbers
//
// 640 x 480, text in 8x8 glyphs drawn x2 (40 columns x 30 rows). From x = 64 a bin (47.68 Hz) is 2 pixels wide:
// bins 0..255 = 0..12.2 kHz. Top plot: the speaker's bars grow up from the axis at y = 184, the microphone's grow
// down from y = 186, 100 pixels = 72 dB; a microphone bar's colour is its class: the tone, a harmonic, the rest.
// Bottom plot (y = 304..431): the response, one dot per tone, 0 dB = the strongest tone at y = 312, 2.33 pixels
// per dB down; the dot's colour is the tone's grade, darker when it is of the sweep before; small dots are the
// noise between the tones. SCAN: a darker column marks the tone. Right: SINAD 0..60 dB as a meter over three zones.
// The two memories answer one clock after their address, so the address is the bin of the pixel to the right.
// The numbers are latched during vsync and turned into decimal digits in registers: nothing changes in a picture.
// The model is assets/analyzer_model.py (render); sim/tb_analyzer_screen.sv draws 14 screens and compares each
// picture with the model's by its hash.
// ***********************************************

module analyzer_screen (
	input					clk,				// 25 MHz, the pixel clock
	input					vsync,			// 0 between two pictures: the numbers are taken then
	input		[31:0]	pxl_x,			// the pixel being drawn: 0..639 visible
	input		[31:0]	pxl_y,			// 0..479 visible
	input					mode_all,		// 0 = SCAN, 1 = ALL
	input					hold,				// hold is on
	input					loop,				// the loopback test is on: the analyzer hears the speaker's own samples
	input					sc_have,			// the numbers are of a measured window
	input					sc_quiet,		// SCAN: the last window was silence
	input		[7:0]		sc_k,				// SCAN: the tone the numbers are of, a bin
	input					sc_nomic,		// no microphone
	input					sc_clip,			// a sample was at the limit
	input signed [7:0]	sc_gain,			// dB, -99..99
	input		[9:0]		sc_thd,			// 0.1 %, 0..999; 1023 = none (shown as --.-)
	input signed [7:0]	sc_sinad,		// dB, -99..99
	input		[6:0]		sc_flat,			// +- dB, 0..99
	input		[1:0]		sc_grade,		// 0 GOOD, 1 FAIR, 2 POOR
	output	[7:0]		bar_addr,		// to the bar memory: the bin of the next pixel
	input		[15:0]	bar_q,			// one clock later: {speaker bar 7, microphone bar 7, class 2}
	output	[7:0]		resp_addr,		// to the response memory: the same bin
	input		[11:0]	resp_q,			// one clock later: {kind 2 (1 tone, 2 noise), grade 2, dim 1, y offset 7}
	output	[3:0]		Red,				// the colour of the pixel at pxl_x, pxl_y, in the same clock: red
	output	[3:0]		Green,			// green
	output	[3:0]		Blue				// blue
	);

localparam [11:0] BG = 12'h012, GRID = 12'h235, AXIS = 12'h68A, TEXT = 12'hFFF, TITLE = 12'hFC0, VALUE = 12'h8EF;
localparam [11:0] TONE = 12'h3D5, HARM = 12'hF93, NOISE = 12'h46A, CURSOR = 12'h330;
localparam [11:0] GOOD = 12'h3D5, FAIR = 12'hFC0, POOR = 12'hF44;				// the grades
localparam [11:0] GOOD_D = 12'h153, FAIR_D = 12'h551, POOR_D = 12'h523;		// the same at about a third
localparam [11:0] ZONE_G = 12'h143, ZONE_F = 12'h442, ZONE_P = 12'h423;		// the meter's zones
localparam [9:0] X0 = 10'd64, X1 = 10'd576;				// the plots, left and right
localparam [8:0] YC = 9'd184;									// the bars' axis: rows 184 and 185
localparam [8:0] BOX_T = 9'd80, BOX_B = 9'd288;			// the bars' box: rows 80..287
localparam [8:0] R_T = 9'd304, R_B = 9'd431;				// the response box: its top and bottom lines
localparam [9:0] MX0 = 10'd596, MX1 = 10'd620;			// the meter
localparam [8:0] MY0 = 9'd96, MY1 = 9'd416;

// ---- the numbers, taken between two pictures, then as digits (two clocks later; the picture starts much later)
reg				MODE = 0, HOLD = 0, LOOP = 0, HAVE = 0, QUIET = 0, NOMIC = 0, CLIP = 0;
reg	[7:0]		K = 0;
reg signed [7:0]	GAIN = 0, SINAD = 0;
reg	[9:0]		THD = 0;
reg	[6:0]		FLAT = 0;
reg	[1:0]		GRADE = 0;
always @(posedge clk) if (!vsync) begin
	MODE <= mode_all;
	HOLD <= hold;
	LOOP <= loop;
	HAVE <= sc_have;
	QUIET <= sc_quiet;
	NOMIC <= sc_nomic;
	CLIP <= sc_clip;
	K <= sc_k;
	GAIN <= sc_gain;
	SINAD <= sc_sinad;
	THD <= sc_thd;
	FLAT <= sc_flat;
	GRADE <= sc_grade;
end

wire	[25:0]	hz_p = K * 18'd195313 + 26'd2048;			// Hz = k x 47.68, rounded
wire	[7:0]		g_neg = -GAIN, s_neg = -SINAD;
wire	[6:0]		g_abs = GAIN[7] ? g_neg[6:0] : GAIN[6:0];
wire	[6:0]		s_abs = SINAD[7] ? s_neg[6:0] : SINAD[6:0];
wire	[5:0]		s60 = SINAD[7] ? 6'd0 : (SINAD > 8'sd60) ? 6'd60 : SINAD[5:0];
wire	[16:0]	hq_p = s60 * 11'd1365 + 17'd128;			// the meter: 320 rows = 60 dB
reg	[13:0]	hz_r = 0;
wire	[19:0]	hz_w;
wire	[7:0]		g_w, s_w, f_w;
wire	[11:0]	t_w;
bin2bcd #(.BITS(14), .DIGITS(5)) hz_dec(.bin(hz_r), .bcd(hz_w));
bin2bcd #(.BITS(7), .DIGITS(2)) g_dec(.bin(g_abs), .bcd(g_w));
bin2bcd #(.BITS(7), .DIGITS(2)) s_dec(.bin(s_abs), .bcd(s_w));
bin2bcd #(.BITS(7), .DIGITS(2)) f_dec(.bin(FLAT), .bcd(f_w));
bin2bcd #(.BITS(10), .DIGITS(3)) t_dec(.bin(THD), .bcd(t_w));
reg	[19:0]	HZ = 0;
reg	[7:0]		GD = 0, SD = 0, FD = 0;						// two decimal digits each
reg	[11:0]	TD = 0;
reg	[8:0]		HQ = 0;											// the meter's height in rows, 0..320
always @(posedge clk) begin
	hz_r <= hz_p[25:12];
	HZ <= hz_w;
	GD <= g_w;
	SD <= s_w;
	FD <= f_w;
	TD <= t_w;
	HQ <= hq_p[16:8];
end

wire	[11:0]	grade_rgb = (GRADE == 2'd0) ? GOOD : (GRADE == 2'd1) ? FAIR : POOR;
wire				st_on = LOOP || NOMIC || CLIP || HOLD || QUIET;	// the status line: the first of these that is true
wire	[2:0]		st = !st_on ? 3'd5 : LOOP ? 3'd0 : NOMIC ? 3'd1 : CLIP ? 3'd2 : HOLD ? 3'd3 : 3'd4;
wire	[11:0]	st_rgb = LOOP ? VALUE : NOMIC ? POOR : CLIP ? FAIR : HOLD ? VALUE : AXIS;

// ---- the text
function automatic [319:0] text_line(input [4:0] r, input all, input [2:0] st);
	case (r)
		5'd1:    text_line = all ? " MIC ANALYZER  SW 11 ALL       127 TONES" : " MIC ANALYZER  SW 10 SCAN             HZ";
		5'd3:    text_line = all ? " GAIN     DB FLAT +-   DB SINAD     DB  " : " GAIN     DB  THD   .  %  SINAD     DB  ";
		5'd4:
			case (st)
				3'd0:    text_line = " LOOPBACK: THE MIC IS NOT USED      QUAL";
				3'd1:    text_line = " NO MIC: THE SIGNAL NEVER CHANGES   QUAL";
				3'd2:    text_line = " CLIP: TURN THE VOLUME DOWN         QUAL";
				3'd3:    text_line = " HOLD                               QUAL";
				3'd4:    text_line = " QUIET: LISTENING TO THE ROOM       QUAL";
				default: text_line = "                                    QUAL";
			endcase
		5'd7:    text_line = " SPK                                    ";
		5'd8:    text_line = " TX                                     ";
		5'd14:   text_line = " MIC                                    ";
		5'd15:   text_line = " RX                                     ";
		5'd18:   text_line = "    RESPONSE: HOW MUCH ARRIVES          ";
		5'd19:   text_line = "   0                                    ";
		5'd22:   text_line = " -20                                    ";
		5'd25:   text_line = " -40                                    ";
		5'd28:   text_line = "    0   2K   4K    6K   8K   10K  12K HZ";
		5'd29:   text_line = all ? " A HOLD           TONES NOISE+DIST      " : " A HOLD  <> STEP     TONE HARM NOISE    ";
		default: text_line = {40{8'h20}};
	endcase
endfunction

wire	[9:0]		x = pxl_x[9:0];
wire	[8:0]		y = pxl_y[8:0];
wire	[5:0]		col = x[9:4];
wire	[4:0]		row = y[8:4];
wire	[319:0]	line = text_line(row, MODE, st);

function automatic [7:0] dig(input [3:0] d);
	dig = 8'h30 + {4'd0, d};
endfunction
// -99..99 in three cells, the sign next to the number
wire	[7:0]		g_sign = GAIN[7] ? "-" : "+";
wire	[7:0]		s_sign = SINAD[7] ? "-" : " ";
wire	[23:0]	g_txt = (GD[7:4] == 4'd0) ? {8'h20, g_sign, dig(GD[3:0])} : {g_sign, dig(GD[7:4]), dig(GD[3:0])};
wire	[23:0]	s_txt = (SD[7:4] == 4'd0) ? {8'h20, s_sign, dig(SD[3:0])} : {s_sign, dig(SD[7:4]), dig(SD[3:0])};
wire	[31:0]	grade_txt = (GRADE == 2'd0) ? "GOOD" : (GRADE == 2'd1) ? "FAIR" : "POOR";
wire				no_thd = (THD == 10'd1023);					// no harmonic of the tone fits on the screen

reg	[7:0]		ch;
reg	[11:0]	ink;
always @(*) begin
	ch = (col < 6'd40) ? line[(39 - col)*8 +: 8] : 8'h20;
	ink = TEXT;
	case (row)
		5'd1: begin
			ink = (col < 6'd15) ? TITLE : (col < 6'd31) ? TEXT : VALUE;
			if (!MODE)											// the tone in Hz, leading zeros blank
				case (col)
					6'd32: ch = (HZ[19:16] != 4'd0) ? dig(HZ[19:16]) : 8'h20;
					6'd33: ch = (HZ[19:12] != 8'd0) ? dig(HZ[15:12]) : 8'h20;
					6'd34: ch = (HZ[19:8] != 12'd0) ? dig(HZ[11:8]) : 8'h20;
					6'd35: ch = (HZ[19:4] != 16'd0) ? dig(HZ[7:4]) : 8'h20;
					6'd36: ch = dig(HZ[3:0]);
					default: ;
				endcase
		end
		5'd3: begin
			if ((col >= 6'd6 && col <= 6'd11) || (col >= 6'd18 && col <= 6'd24) || (col >= 6'd32 && col <= 6'd37))
				ink = VALUE;
			case (col)
				6'd6:  ch = g_txt[23:16];
				6'd7:  ch = g_txt[15:8];
				6'd8:  ch = g_txt[7:0];
				6'd18: if (!MODE) ch = no_thd ? "-" : (TD[11:8] != 4'd0) ? dig(TD[11:8]) : 8'h20;	// THD: tens of a percent
				6'd19: if (!MODE) ch = no_thd ? "-" : dig(TD[7:4]);
				6'd20: if (MODE) ch = (FD[7:4] != 4'd0) ? dig(FD[7:4]) : 8'h20;			// FLAT: tens of dB
				6'd21: ch = MODE ? dig(FD[3:0]) : no_thd ? "-" : dig(TD[3:0]);
				6'd32: ch = s_txt[23:16];
				6'd33: ch = s_txt[15:8];
				6'd34: ch = s_txt[7:0];
				default: ;
			endcase
		end
		5'd4:  ink = (col < 6'd36) ? st_rgb : TEXT;
		5'd7:  ink = VALUE;
		5'd14: ink = TONE;
		5'd8, 5'd15, 5'd19, 5'd22, 5'd25: ink = AXIS;
		5'd27: begin
			ink = grade_rgb;
			if (col >= 6'd36 && col < 6'd40) ch = grade_txt[(39 - col)*8 +: 8];
		end
		5'd29:
			if (col < 6'd18) ink = AXIS;
			else if (MODE) ink = (col <= 6'd22) ? TONE : NOISE;
			else ink = (col <= 6'd24) ? TONE : (col <= 6'd29) ? HARM : NOISE;
		default: ;
	endcase
end

wire	[7:0]		bits;
font8x8 font(.ch(ch), .row(y[3:1]), .bits(bits));
wire				glyph = bits[x[3:1]];

// ---- the two plots
wire				in_x = (x >= X0) && (x < X1);
wire	[9:0]		xb = x - X0;
wire	[7:0]		bin = xb[8:1];											// the bin of this pixel
wire	[9:0]		ahead = x + 10'd1 - X0;
assign bar_addr = ahead[8:1];
assign resp_addr = ahead[8:1];

wire				in_bars = (y >= BOX_T) && (y < BOX_B);
wire				in_resp = (y >= R_T) && (y <= R_B);
wire	[6:0]		hs = bar_q[15:9], hm = bar_q[8:2];
wire	[1:0]		cls = bar_q[1:0];
wire	[8:0]		up_s = YC - y;											// rows above the axis
wire	[8:0]		dn_m = y - (YC + 9'd2);								// rows under it
wire				spk_bar = in_x && (y < YC) && (up_s <= {2'd0, hs});
wire				mic_bar = in_x && (y >= YC + 9'd2) && (dn_m < {2'd0, hm});

wire	[1:0]		kind = resp_q[11:10], dg = resp_q[9:8];
wire				dim = resp_q[7];
wire	[8:0]		yd = R_T + {2'd0, resp_q[6:0]};					// the dot's row
wire				in_dots = in_x && (y > R_T) && (y < R_B);
wire				tone_dot = in_dots && (kind == 2'd1) && (y + 9'd1 >= yd) && (y <= yd + 9'd1);		// 3 rows
wire				noise_dot = in_dots && (kind == 2'd2) && (y >= yd) && (y <= yd + 9'd1);			// 2 rows
wire	[11:0]	dot_rgb = dim ? ((dg == 2'd0) ? GOOD_D : (dg == 2'd1) ? FAIR_D : POOR_D) :
							((dg == 2'd0) ? GOOD : (dg == 2'd1) ? FAIR : POOR);

wire				cursor = in_x && !MODE && HAVE && !QUIET && (y >= BOX_T) && (y <= R_B) &&
							({1'b0, bin} + 9'd1 >= {1'b0, K}) && ({1'b0, bin} <= {1'b0, K} + 9'd1);
wire				v_grid = (in_bars || in_resp) &&
							(x == 10'd148 || x == 10'd232 || x == 10'd316 || x == 10'd400 || x == 10'd483 || x == 10'd567);
wire				h_grid = in_x && (y == 9'd312 || y == 9'd359 || y == 9'd405);			// 0, -20, -40 dB
wire				axis = (in_x && (y == YC || y == YC + 9'd1 || y == R_T || y == R_B)) ||
							((x == X0 - 10'd1) && (in_bars || in_resp));

// ---- the quality meter
wire				in_m = (x >= MX0) && (x < MX1) && (y >= MY0) && (y < MY1);
wire	[8:0]		up_q = MY1 - y;										// rows above the meter's foot
wire	[8:0]		my = MY1 - HQ;											// the row of the value
wire				marker = (x >= MX0 - 10'd6) && (x < MX1 + 10'd6) && (y + 9'd2 >= my) && (y < my + 9'd2);
wire	[11:0]	zone = (up_q > 9'd160) ? ZONE_G : (up_q > 9'd80) ? ZONE_F : ZONE_P;		// 30 dB, 15 dB

reg	[11:0]	rgb;
always @(*) begin											// the lowest first
	rgb = BG;
	if (v_grid || h_grid) rgb = GRID;
	if (cursor) rgb = CURSOR;
	if (spk_bar) rgb = VALUE;
	if (mic_bar) rgb = (cls == 2'd0) ? TONE : (cls == 2'd1) ? HARM : NOISE;
	if (tone_dot) rgb = dot_rgb;
	if (noise_dot) rgb = NOISE;
	if (axis) rgb = AXIS;
	if (in_m) rgb = (up_q <= HQ) ? grade_rgb : zone;
	if (marker) rgb = TEXT;
	if (glyph) rgb = ink;
end

assign Red   = rgb[11:8];
assign Green = rgb[7:4];
assign Blue  = rgb[3:0];

endmodule
