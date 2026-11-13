// snake_text.sv - Snake: the letters on the screen, one pixel at a time.
//
// Every piece of text sits in a box. The score bar: the labels (1x), the score and the level (2x), the best score
// (1x), the numbers left-aligned under their labels. Three lines over the field: A (4x) the title "SNAKE" waving in
// rainbow colours, "OOPS!", "GAME OVER"; B and C (2x) "PRESS START", "READY?", "GO!", "PAUSED", "LEVEL n!",
// "NEW BEST!". And the points that rise from a fruit just eaten (1x, "+10" ... "+50", the star's "+100").
// For a pixel (x, y) the module finds its box, the character and the pixel in the 8 x 8 glyph. The screen asks
// twice: at the pixel and one pixel up-left (two for the 4x letters), which gives every letter its drop shadow.
// ***********************************************
`default_nettype none

module snake_text (
	input		wire	[8:0]		x,				// art pixel 0..319 (more: no text)
	input		wire	[7:0]		y,				// 0..239
	input		wire	[2:0]		mode,
	input		wire	[9:0]		st_t,
	input		wire				pause_show,
	input		wire	[7:0]		anim,
	input		wire	[6:0]		lvl_t,
	input		wire	[3:0]		level,
	input		wire	[23:0]	score, best,	// BCD
	input		wire				new_best,
	input		wire	[5:0]		pop_t,
	input		wire	[4:0]		pop_x,
	input		wire	[3:0]		pop_y,
	input		wire	[3:0]		pop_v,
	output	wire				on,
	output	wire	[2:0]		cls,			// the colour, C_* below
	output	wire	[3:0]		ci				// the character's place in its line (the rainbow letters)
	);

	localparam	[2:0]	M_TITLE = 3'd0, M_READY = 3'd1, M_PLAY = 3'd2, M_OOPS = 3'd3, M_OVER = 3'd4;
	localparam	[9:0]	GO_T = 10'd80, OVER_ARM = 10'd60;		// as in snake_logic
	localparam	[5:0]	POP_T = 6'd40;
	localparam	[2:0]	C_WHITE = 3'd0, C_YELLOW = 3'd1, C_RAINBOW = 3'd2, C_RED = 3'd3, C_GREEN = 3'd4,
						C_ORANGE = 3'd5;
	localparam	[3:0]	S_NONE = 4'd0, S_SNAKE = 4'd1, S_OOPS = 4'd2, S_OVER = 4'd3, S_PRESS = 4'd4,
						S_READY = 4'd5, S_GO = 4'd6, S_PAUSED = 4'd7, S_LEVEL = 4'd8, S_BEST = 4'd9;

	// ---------------------------------------------------------------- the strings
	function automatic [7:0] hud_lbl(input [4:0] i);		// "SCORE" at 0, "LEVEL" at 13, "BEST" at 19
		logic	[183:0]	t;
		t = {"SCORE", {8{8'h20}}, "LEVEL ", "BEST"};
		hud_lbl = (i > 5'd22) ? 8'h20 : t[183 - 8*i -: 8];
	endfunction

	function automatic [3:0] s_len(input [3:0] s);
		case (s)
		S_SNAKE, S_OOPS:		s_len = 4'd5;
		S_OVER, S_BEST:		s_len = 4'd9;
		S_PRESS:				s_len = 4'd11;
		S_READY, S_PAUSED:	s_len = 4'd6;
		S_GO:					s_len = 4'd3;
		S_LEVEL:				s_len = 4'd8;
		default:				s_len = 4'd0;
		endcase
	endfunction

	function automatic [7:0] s_ch(input [3:0] s, input [3:0] i, input [3:0] lv);
		logic	[87:0]	t;		// up to 11 characters, the first in the top byte
		case (s)
		S_SNAKE:		t = {"SNAKE", 48'd0};
		S_OOPS:		t = {"OOPS!", 48'd0};
		S_OVER:		t = {"GAME OVER", 16'd0};
		S_PRESS:		t = "PRESS START";
		S_READY:		t = {"READY?", 40'd0};
		S_GO:			t = {"GO!", 64'd0};
		S_PAUSED:	t = {"PAUSED", 40'd0};
		S_LEVEL:		t = {"LEVEL ", 4'h3, lv, "!", 24'd0};
		S_BEST:		t = {"NEW BEST!", 16'd0};
		default:		t = 88'd0;
		endcase
		s_ch = (i > 4'd10) ? 8'h20 : t[87 - 8*i -: 8];
	endfunction

	function automatic [2:0] s_cls(input [3:0] s);
		case (s)
		S_SNAKE, S_BEST:	s_cls = C_RAINBOW;
		S_OOPS, S_OVER:	s_cls = C_RED;
		S_READY:				s_cls = C_YELLOW;
		S_GO:					s_cls = C_GREEN;
		S_LEVEL:				s_cls = C_ORANGE;
		default:				s_cls = C_WHITE;
		endcase
	endfunction

	// a six-digit BCD number, left-aligned: character k (blank after its last digit)
	function automatic [7:0] num_ch(input [23:0] v, input [2:0] k);
		logic	[2:0]		lz;		// leading zeros (the last digit is always shown)
		logic	[3:0]		j;
		if (v[23:4] == 20'd0)		lz = 3'd5;
		else if (v[23:8] == 16'd0)	lz = 3'd4;
		else if (v[23:12] == 12'd0)	lz = 3'd3;
		else if (v[23:16] == 8'd0)	lz = 3'd2;
		else if (v[23:20] == 4'd0)	lz = 3'd1;
		else								lz = 3'd0;
		j = {1'b0, k} + {1'b0, lz};
		case (j)
		4'd0:		num_ch = {4'h3, v[23:20]};
		4'd1:		num_ch = {4'h3, v[19:16]};
		4'd2:		num_ch = {4'h3, v[15:12]};
		4'd3:		num_ch = {4'h3, v[11:8]};
		4'd4:		num_ch = {4'h3, v[7:4]};
		4'd5:		num_ch = {4'h3, v[3:0]};
		default:	num_ch = 8'h20;
		endcase
	endfunction

	function automatic [7:0] pop_ch(input [3:0] v, input [1:0] i);	// "+10" ... "+50", "+100"
		logic	[31:0]	t;
		t = (v == 4'd10) ? "+100" : {"+", 4'h3, v, "0", 8'h20};
		pop_ch = t[31 - 8*i -: 8];
	endfunction

	// ---------------------------------------------------------------- the lines over the field
	logic	[3:0]		sa, sb, sc;
	always_comb begin
		case (mode)
		M_TITLE:	sa = S_SNAKE;
		M_OOPS:	sa = S_OOPS;
		M_OVER:	sa = S_OVER;
		default:	sa = S_NONE;
		endcase
		case (mode)
		M_TITLE:	sb = anim[5] ? S_NONE : S_PRESS;
		M_READY:	sb = pause_show ? S_PAUSED : (st_t < GO_T) ? S_READY : S_GO;
		M_PLAY:	sb = pause_show ? S_PAUSED : (lvl_t != 7'd0) ? S_LEVEL : S_NONE;
		M_OVER:	sb = new_best ? S_BEST : S_NONE;
		default:	sb = S_NONE;
		endcase
		sc = (mode == M_OVER && st_t >= OVER_ARM && !anim[5]) ? S_PRESS : S_NONE;
	end
	wire	[3:0]		la = s_len(sa), lb = s_len(sb), lc = s_len(sc);
	wire	[8:0]		ax0 = 9'd160 - {1'b0, la, 4'b0000};		// centred: 160 - len * 32 / 2
	wire	[8:0]		bx0 = 9'd160 - {2'b00, lb, 3'b000};
	wire	[8:0]		cx0 = 9'd160 - {2'b00, lc, 3'b000};

	// ---------------------------------------------------------------- the main channel: the box under (x, y)
	logic				m_in;
	logic	[7:0]		m_ch;
	logic	[2:0]		m_row, m_col, m_cls;
	logic	[3:0]		m_ci;
	logic	[8:0]		rx;
	logic	[7:0]		ry, y0;
	logic	[3:0]		i;
	logic	[4:0]		wt;
	always_comb begin
		m_in = 1'b0; m_ch = 8'h20; m_row = 3'd0; m_col = 3'd0; m_cls = C_WHITE; m_ci = 4'd0;
		rx = 9'd0; ry = 8'd0; y0 = 8'd0; i = 4'd0; wt = 5'd0;
		if (y >= 8'd3 && y < 8'd11) begin								// the score bar's labels, 1x
			rx = x - 9'd40; ry = y - 8'd3;
			if (rx < 9'd184) begin
				m_in = 1'b1; m_ch = hud_lbl(rx[7:3]); m_row = ry[2:0]; m_col = rx[2:0];
			end
		end else if (y >= 8'd14 && y < 8'd30 && x < 9'd176) begin		// the score and the level, 2x
			ry = y - 8'd14; m_cls = C_YELLOW; m_row = ry[3:1];
			if (x >= 9'd156) begin
				rx = x - 9'd156;
				if (rx < 9'd16) begin m_in = 1'b1; m_ch = {4'h3, level}; m_col = rx[3:1]; end
			end else begin
				rx = x - 9'd40;
				if (rx < 9'd96) begin m_in = 1'b1; m_ch = num_ch(score, rx[6:4]); m_col = rx[3:1]; end
			end
		end else if (y >= 8'd18 && y < 8'd26) begin						// the best score, 1x
			rx = x - 9'd192; ry = y - 8'd18;
			if (rx < 9'd48) begin
				m_in = 1'b1; m_cls = C_YELLOW; m_ch = num_ch(best, rx[5:3]); m_row = ry[2:0]; m_col = rx[2:0];
			end
		end else if (y >= 8'd56 && y < 8'd104 && sa != S_NONE) begin	// line A, 4x
			rx = x - ax0;
			i = rx[8:5];
			wt = anim[6:2] + {i[2:0], 2'b00} + {i[3:0], 1'b0};		// the title's wave: 6 steps per letter
			y0 = (sa == S_SNAKE) ? 8'd60 + {5'd0, wt[4] ? ~wt[3:1] : wt[3:1]} : 8'd64;
			ry = y - y0;
			if (rx < {la, 5'b00000} && ry < 8'd32) begin
				m_in = 1'b1; m_ch = s_ch(sa, i, level); m_row = ry[4:2]; m_col = rx[4:2];
				m_cls = s_cls(sa); m_ci = i;
			end
		end else if (y >= 8'd112 && y < 8'd128 && sb != S_NONE) begin	// line B, 2x
			rx = x - bx0; ry = y - 8'd112;
			i = rx[7:4];
			if (rx < {1'b0, lb, 4'b0000}) begin
				m_in = 1'b1; m_ch = s_ch(sb, i, level); m_row = ry[3:1]; m_col = rx[3:1];
				m_cls = s_cls(sb); m_ci = i;
			end
		end else if (y >= 8'd136 && y < 8'd152 && sc != S_NONE) begin	// line C, 2x
			rx = x - cx0; ry = y - 8'd136;
			i = rx[7:4];
			if (rx < {1'b0, lc, 4'b0000}) begin
				m_in = 1'b1; m_ch = s_ch(sc, i, level); m_row = ry[3:1]; m_col = rx[3:1];
				m_cls = s_cls(sc); m_ci = i;
			end
		end
	end

	// ---------------------------------------------------------------- the points rising from the eaten fruit
	wire	[5:0]		age = POP_T - pop_t;									// 0..39 frames
	wire	[2:0]		p_len = (pop_v == 4'd10) ? 3'd4 : 3'd3;
	wire	[8:0]		p_x0 = 9'd22 + {1'b0, pop_x, 3'b000} + {2'b00, pop_x, 2'b00} - {4'd0, p_len, 2'b00};
	wire	[7:0]		p_y0 = 8'd36 + {1'b0, pop_y, 3'b000} + {2'b00, pop_y, 2'b00} - {3'd0, age[5:1]};
	wire	[8:0]		prx = x - p_x0;
	wire	[7:0]		pry = y - p_y0;
	// they show only while playing: not while paused, never in the score bar, never touching "LEVEL n!"
	wire				p_clash = (sb == S_LEVEL) && (p_y0 > 8'd104) && (p_y0 < 8'd128)
						&& (p_x0 < bx0 + {1'b0, lb, 4'b0000}) && (p_x0 + {3'd0, p_len, 3'b000} > bx0);
	wire				p_in = (pop_t != 6'd0) && (mode == M_PLAY) && !pause_show && !p_clash && (y >= 8'd32)
						&& (prx < {3'd0, p_len, 3'b000}) && (pry < 8'd8);
	wire	[7:0]		p_ch = pop_ch(pop_v, prx[4:3]);

	// ---------------------------------------------------------------- the glyphs
	wire	[7:0]		m_bits, p_bits;
	font8x8 font_m(.ch(m_ch), .row(m_row), .bits(m_bits));
	font8x8 font_p(.ch(p_ch), .row(pry[2:0]), .bits(p_bits));
	wire				m_on = m_in && m_bits[m_col];
	wire				p_on = p_in && p_bits[prx[2:0]];
	assign on  = m_on || p_on;
	assign cls = p_on ? ((pop_v == 4'd10) ? C_RAINBOW : C_WHITE) : m_cls;
	assign ci  = p_on ? {2'b00, prx[4:3]} : m_ci;
endmodule

`default_nettype wire
