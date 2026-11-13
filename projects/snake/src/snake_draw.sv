// snake_draw.sv - Snake: the picture, worked out at every pixel from the game state ("racing the beam").
//
// The art is 320 x 240; every art pixel is 2 x 2 pixels of the 640 x 480 scan. From the top: the score bar (lines
// 0..31: a sky with the sun, the score, the level, the best score and the hearts), a hedge, and inside it the field:
// 24 x 16 cells of 12 x 12 pixels (x 16..303, y 40..231). When the snake goes through the edges (wrap), the hedge
// becomes a flowerbed.
// A body cell is a round bead in its rainbow colour with a dark outline, joined to its neighbours by bars: the grid
// word says which ways the body goes. The tail's bead slides after the head. The head, the fruits, the star, the sun
// and the hearts are 16 x 16 sprites (snake_sprites.sv); the letters and their shadows come from snake_text.
// The grid RAM answers one clock late, so it is addressed with the next scan pixel (x + 1), as in Pac-Man.
// ***********************************************
`default_nettype none

module snake_draw (
	input		wire	[31:0]	pxl_x,
	input		wire	[31:0]	pxl_y,
	// the grid RAM's read port (snake_logic): address {y, x}, the word one clock later
	output	wire	[8:0]		draw_addr,
	input		wire	[7:0]		draw_q,
	// the game state (snake_logic)
	input		wire	[2:0]		mode,
	input		wire	[9:0]		st_t,
	input		wire				pause_show,
	input		wire	[7:0]		anim,
	input		wire	[4:0]		hx, tx,
	input		wire	[3:0]		hy, ty,
	input		wire	[1:0]		dir,
	input		wire	[3:0]		off,
	input		wire				tail_mv,
	input		wire				f_on, s_on,
	input		wire	[4:0]		f_x, s_x,
	input		wire	[3:0]		f_y, s_y,
	input		wire	[2:0]		f_kind,
	input		wire	[8:0]		s_t,
	input		wire	[5:0]		pop_t,
	input		wire	[4:0]		pop_x,
	input		wire	[3:0]		pop_y,
	input		wire	[3:0]		pop_v,
	input		wire	[6:0]		lvl_t,
	input		wire	[3:0]		level,
	input		wire	[1:0]		lives,
	input		wire	[23:0]	score, best,
	input		wire				new_best,
	input		wire				wrap,
	output	logic	[11:0]	rgb
	);

	localparam	[2:0]	M_TITLE = 3'd0, M_READY = 3'd1, M_PLAY = 3'd2, M_OOPS = 3'd3, M_OVER = 3'd4;
	localparam	[1:0]	D_R = 2'd0, D_D = 2'd1, D_L = 2'd2, D_U = 2'd3;
	localparam	[11:0]	INK = 12'h212;				// outlines and shadows

	// ---------------------------------------------------------------- colours (4 bits per channel)
	function automatic [11:0] half(input [11:0] c);
		half = (c >> 1) & 12'h777;
	endfunction
	function automatic [11:0] three_q(input [11:0] c);			// 3/4
		three_q = ((c >> 1) & 12'h777) + ((c >> 2) & 12'h333);
	endfunction
	function automatic [11:0] lite(input [11:0] c);				// half way to white
		lite = ((c >> 1) & 12'h777) + 12'h888;
	endfunction
	function automatic [11:0] rainbow(input [2:0] i);
		case (i)
		3'd0:		rainbow = 12'hF44;
		3'd1:		rainbow = 12'hF93;
		3'd2:		rainbow = 12'hFD3;
		3'd3:		rainbow = 12'h6EB;
		3'd4:		rainbow = 12'h4CF;
		3'd5:		rainbow = 12'h69F;
		3'd6:		rainbow = 12'hB7F;
		default:	rainbow = 12'hF8D;
		endcase
	endfunction

	// ---------------------------------------------------------------- shapes inside a 12 x 12 cell
	// (2p - 11)^2: four times the squared distance from the cell's middle (5.5) along one axis
	function automatic [6:0] sq(input [3:0] p);
		case (p)
		4'd0, 4'd11:	sq = 7'd121;
		4'd1, 4'd10:	sq = 7'd81;
		4'd2, 4'd9:		sq = 7'd49;
		4'd3, 4'd8:		sq = 7'd25;
		4'd4, 4'd7:		sq = 7'd9;
		4'd5, 4'd6:		sq = 7'd1;
		default:			sq = 7'd127;
		endcase
	endfunction
	// the half of the cell toward d, as a bar 8 pixels wide (6 inside the outline)
	function automatic bar(input [1:0] d, input [3:0] px, input [3:0] py, input inner);
		logic	[3:0]	a, c;		// along d, across it
		a = d[0] ? py : px;
		c = d[0] ? px : py;
		bar = (d[1] ? (a <= 4'd5) : (a >= 4'd6)) && (inner ? (c >= 4'd3 && c <= 4'd8) : (c >= 4'd2 && c <= 4'd9));
	endfunction
	function automatic [8:0] x12(input [4:0] c);					// a cell's left edge in the field
		x12 = {1'b0, c, 3'b000} + {2'b00, c, 2'b00};
	endfunction
	function automatic [7:0] y12(input [3:0] c);
		y12 = {1'b0, c, 3'b000} + {2'b00, c, 2'b00};
	endfunction
	// the hedge: one round bush, 8 x 8, two bits per pixel (pixel u at bits [2u+1:2u]), the shade
	function automatic [1:0] bush(input [2:0] r, input [2:0] u);
		logic	[15:0]	w;
		case (r)
		3'd0:		w = 16'h0550;
		3'd1:		w = 16'h16A4;
		3'd2:		w = 16'h5AF9;
		3'd3:		w = 16'h5AB9;
		3'd4:		w = 16'h56A9;
		3'd5:		w = 16'h15A5;
		3'd6:		w = 16'h0554;
		default:	w = 16'h0150;
		endcase
		bush = w[{u, 1'b0} +: 2];
	endfunction
	function automatic heart_full(input [1:0] i, input [1:0] n, input [2:0] m, input blink);
		heart_full = (i < n) || (m == M_OOPS && i == n && !blink);	// the heart just lost blinks
	endfunction

	// ---------------------------------------------------------------- where the beam is
	wire				visible = pxl_x < 32'd640 && pxl_y < 32'd480;
	wire	[8:0]		lx = pxl_x[9:1];
	wire	[7:0]		ly = pxl_y[8:1];
	wire				in_hud = ly < 8'd32;
	wire				in_field = lx >= 9'd16 && lx < 9'd304 && ly >= 8'd40 && ly < 8'd232;

	// the cell and the pixel in it: n / 3 = (n * 43) >> 7, exact for n < 128
	wire	[8:0]		fx = lx - 9'd16;
	wire	[7:0]		fy = ly - 8'd40;
	wire	[13:0]	qx = {7'd0, fx[8:2]} * 14'd43;
	wire	[12:0]	qy = {7'd0, fy[7:2]} * 13'd43;
	wire	[4:0]		cx = qx[11:7];
	wire	[3:0]		cy = qy[10:7];
	wire	[6:0]		rx3 = fx[8:2] - {1'b0, cx, 1'b0} - {2'b00, cx};
	wire	[5:0]		ry3 = fy[7:2] - {1'b0, cy, 1'b0} - {2'b00, cy};
	wire	[3:0]		px = {rx3[1:0], fx[1:0]};
	wire	[3:0]		py = {ry3[1:0], fy[1:0]};

	// the grid word of the cell under the NEXT scan pixel (the RAM answers one clock later)
	wire	[9:0]		nxs = pxl_x[9:0] + 10'd1;
	wire	[8:0]		nfx = nxs[9:1] - 9'd16;
	wire	[13:0]	nqx = {7'd0, nfx[8:2]} * 14'd43;
	assign draw_addr = {cy, nqx[11:7]};

	// ---------------------------------------------------------------- the body: {body, out, in, seq}
	wire				b_on = draw_q[7];
	wire	[1:0]		b_out = draw_q[6:5], b_in = draw_q[4:3];
	wire	[2:0]		b_seq = draw_q[2:0];
	wire	[7:0]		d2 = {1'b0, sq(px)} + {1'b0, sq(py)};
	wire				b_o = d2 <= 8'd121 || bar(b_out, px, py, 1'b0) || bar(b_in, px, py, 1'b0);	// with the outline
	wire				b_i = d2 <= 8'd81 || bar(b_out, px, py, 1'b1) || bar(b_in, px, py, 1'b1);	// inside it
	wire				shine = (px == 4'd3 && (py == 4'd3 || py == 4'd4)) || (px == 4'd4 && py == 4'd3);
	wire				shade = d2 <= 8'd81 && ({1'b0, px} + {1'b0, py}) >= 5'd16;

	// the tail: a smaller bead, sliding toward the head as the snake moves; its "in" is stale, only its cell drawn
	wire				is_tail = cx == tx && cy == ty;
	wire	[3:0]		toff = tail_mv ? off : 4'd0;
	logic	[3:0]		tl_a, tl_c;		// along the tail's way, across it
	always_comb begin
		case (b_out)
		D_R:		begin tl_a = px;				tl_c = py;	end
		D_D:		begin tl_a = py;				tl_c = px;	end
		D_L:		begin tl_a = 4'd11 - px;	tl_c = py;	end
		default:	begin tl_a = 4'd11 - py;	tl_c = px;	end
		endcase
	end
	wire	[3:0]		tl_g = tl_a - toff;
	wire	[7:0]		tl_d2 = {1'b0, sq(tl_g)} + {1'b0, sq(tl_c)};
	wire				tl_fwd = tl_a >= toff;
	wire				tl_bar = {1'b0, tl_a} >= {1'b0, toff} + 5'd6;
	wire				tl_o = tl_fwd && (tl_d2 <= 8'd81 || (tl_bar && tl_c >= 4'd2 && tl_c <= 4'd9));
	wire				tl_i = tl_fwd && (tl_d2 <= 8'd49 || (tl_bar && tl_c >= 4'd3 && tl_c <= 4'd8));

	// the grass: a checkerboard, a daisy or a tuft here and there (a hash of the cell)
	wire	[7:0]		gh = {3'd0, cx} * 8'd5 + {4'd0, cy} * 8'd11 + {5'd0, cx[2:0]} * {5'd0, cy[2:0]};
	wire	[3:0]		dpx = gh[4] ? 4'd7 : 4'd3;
	wire	[3:0]		dpy = gh[5] ? 4'd4 : 4'd7;
	wire	[3:0]		ddx = px - dpx, ddy = py - dpy;		// -7..8
	wire				daisy = gh[3:0] == 4'd3;
	wire				tuft = gh[3:0] == 4'd10 || gh[3:0] == 4'd13;
	wire				dz_c = ddx == 4'd0 && ddy == 4'd0;
	wire				dz_p = (ddy == 4'd0 && (ddx == 4'd1 || ddx == 4'd15)) || (ddx == 4'd0 && (ddy == 4'd1 || ddy == 4'd15));
	wire				tf_p = (ddx == 4'd0 && (ddy == 4'd0 || ddy == 4'd15 || ddy == 4'd14))
							|| (ddy == 4'd15 && (ddx == 4'd15 || ddx == 4'd1))
							|| (ddy == 4'd14 && (ddx == 4'd14 || ddx == 4'd2));
	logic	[11:0]	grass;
	always_comb begin
		grass = (cx[0] ^ cy[0]) ? 12'h7C4 : 12'h8D5;
		if (daisy && dz_c)		grass = 12'hFC2;
		else if (daisy && dz_p)	grass = 12'hFFF;
		else if (tuft && tf_p)	grass = 12'h5A3;
	end

	// the field: the body over the grass
	wire				grey = mode == M_OVER || (mode == M_OOPS && st_t[3]);
	wire	[11:0]	fill = grey ? 12'hAAA : rainbow(b_seq);
	logic	[11:0]	field;
	always_comb begin
		field = grass;
		if (b_on) begin
			if (is_tail) begin
				if (tl_i)			field = fill;
				else if (tl_o)		field = INK;
			end else if (b_i) begin
				if (shine)			field = lite(fill);
				else if (shade)	field = three_q(fill);
				else					field = fill;
			end else if (b_o)		field = INK;
		end
	end

	// ---------------------------------------------------------------- around the field
	// the hedge: rows of bushes, every other row shifted by half a bush
	wire	[8:0]		hg_x = lx + (ly[3] ? 9'd4 : 9'd0);
	logic	[11:0]	hedge;
	always_comb begin
		case (bush(ly[2:0], hg_x[2:0]))
		2'd0:		hedge = 12'h162;
		2'd1:		hedge = 12'h283;
		2'd2:		hedge = 12'h4A4;
		default:	hedge = 12'h7C5;
		endcase
	end
	// the flowerbed (wrap): a flower in every 8 x 8 square of soil, the petals' colour from the square's place
	wire	[2:0]		fb_u = lx[2:0], fb_v = ly[2:0];
	wire	[1:0]		fb_k = lx[4:3] ^ {ly[3], ly[4]};
	logic	[11:0]	bed;
	always_comb begin
		bed = 12'h863;
		if ((fb_u == 3'd1 && fb_v == 3'd6) || (fb_u == 3'd6 && fb_v == 3'd1)) bed = 12'h541;
		if (fb_u == 3'd4 && fb_v == 3'd3) bed = 12'hFE3;
		else if ((fb_v == 3'd3 && (fb_u == 3'd3 || fb_u == 3'd5)) || (fb_u == 3'd4 && (fb_v == 3'd2 || fb_v == 3'd4)))
			case (fb_k)
			2'd0:		bed = 12'hF44;
			2'd1:		bed = 12'hF8D;
			2'd2:		bed = 12'hB7F;
			default:	bed = 12'hFFF;
			endcase
		else if ((fb_u == 3'd4 && fb_v == 3'd5) || (fb_v == 3'd6 && (fb_u == 3'd3 || fb_u == 3'd5))) bed = 12'h3A2;
	end
	// the sky behind the score bar, lighter toward the bottom
	logic	[11:0]	sky;
	always_comb begin
		case (ly[4:3])
		2'd0:		sky = 12'h5AF;
		2'd1:		sky = 12'h6BF;
		2'd2:		sky = 12'h7CF;
		default:	sky = 12'h9DF;
		endcase
	end

	// ---------------------------------------------------------------- the head: 16 x 16, 2 pixels up-left of its cell, plus how far it went
	wire	[10:0]	fxs = {2'b00, lx} - 11'd16;			// field coordinates, negative left of / above the field
	wire	[10:0]	fys = {3'b000, ly} - 11'd40;
	wire	[10:0]	h_bx = {2'b00, x12(hx)} - 11'd2 + ((dir == D_R) ? {7'd0, off} : 11'd0) - ((dir == D_L) ? {7'd0, off} : 11'd0);
	wire	[10:0]	h_by = {3'b000, y12(hy)} - 11'd2 + ((dir == D_D) ? {7'd0, off} : 11'd0) - ((dir == D_U) ? {7'd0, off} : 11'd0);
	wire	[10:0]	h_dx = fxs - h_bx;
	wire	[10:0]	h_dy = fys - h_by;
	// through the edges (wrap), along its way only: the part past the edge comes in at the other one (and is not
	// drawn past the edge). Across its way the head is drawn as without wrap: the sprite is 2 pixels bigger than its
	// cell all round, and wrapping that margin too would draw a dash at the far edge while the head runs along an edge.
	wire				wr_x = wrap && !dir[0];			// going right or left
	wire				wr_y = wrap && dir[0];			// going down or up
	wire	[10:0]	h_wx = h_dx[10] ? h_dx + 11'd288 : (h_dx >= 11'd288) ? h_dx - 11'd288 : h_dx;
	wire	[10:0]	h_wy = h_dy[10] ? h_dy + 11'd192 : (h_dy >= 11'd192) ? h_dy - 11'd192 : h_dy;
	wire	[10:0]	h_u = wr_x ? h_wx : h_dx;
	wire	[10:0]	h_v = wr_y ? h_wy : h_dy;
	wire				h_box = h_u < 11'd16 && h_v < 11'd16
						&& (!wr_x || (lx >= 9'd16 && lx < 9'd304)) && (!wr_y || (ly >= 8'd40 && ly < 8'd232));
	// the art looks right: turn it (down and up swap rows and columns, left mirrors)
	logic	[3:0]		h_c, h_r;
	always_comb begin
		case (dir)
		D_R:		begin h_c = h_u[3:0];			h_r = h_v[3:0];	end
		D_D:		begin h_c = h_v[3:0];			h_r = h_u[3:0];	end
		D_L:		begin h_c = 4'd15 - h_u[3:0];	h_r = h_v[3:0];	end
		default:	begin h_c = 4'd15 - h_v[3:0];	h_r = h_u[3:0];	end
		endcase
	end
	// 12 the head, 13 blinking (8 frames in 128), 14 dizzy after a crash; the tongue (colour 2) flicks out
	wire	[3:0]		h_slot = (mode == M_OOPS || mode == M_OVER) ? 4'd14 : (anim[6:3] == 4'hF) ? 4'd13 : 4'd12;
	wire	[63:0]	h_bits;
	snake_sprite_rom rom_h(.slot(h_slot), .row(h_r), .bits(h_bits));
	wire	[3:0]		h_idx = h_bits[{h_c, 2'b00} +: 4];
	wire				h_px = h_box && h_idx != 4'd0 && (h_idx != 4'd2 || anim[4:3] == 2'b11);
	wire	[11:0]	h_rgb;
	snake_palette pal_h(.idx(h_idx), .rgb(h_rgb));

	// ---------------------------------------------------------------- the fruit (bobbing), the star (blinking before it goes)
	wire	[8:0]		f_l = x12(f_x) + 9'd14;
	wire	[7:0]		f_tp = y12(f_y) + 8'd38 - {7'd0, anim[4]};
	wire	[8:0]		f_u = lx - f_l;
	wire	[7:0]		f_v = ly - f_tp;
	wire				f_box = f_on && f_u < 9'd16 && f_v < 8'd16;
	wire	[63:0]	f_bits;
	snake_sprite_rom rom_f(.slot({1'b0, f_kind}), .row(f_v[3:0]), .bits(f_bits));
	wire	[3:0]		f_idx = f_bits[{f_u[3:0], 2'b00} +: 4];
	wire				f_px = f_box && f_idx != 4'd0;
	wire	[11:0]	f_rgb;
	snake_palette pal_f(.idx(f_idx), .rgb(f_rgb));

	wire	[8:0]		s_l = x12(s_x) + 9'd14;
	wire	[7:0]		s_tp = y12(s_y) + 8'd38;
	wire	[8:0]		s_u = lx - s_l;
	wire	[7:0]		s_v = ly - s_tp;
	wire				s_box = s_on && !(s_t < 9'd90 && s_t[3]) && s_u < 9'd16 && s_v < 8'd16;
	// the score bar's pictures share the star's ROM (never on the same line): the sun (2x), three hearts
	wire	[8:0]		sun_u = lx - 9'd4;
	wire	[8:0]		ht_u0 = lx - 9'd252, ht_u1 = lx - 9'd270, ht_u2 = lx - 9'd288;
	wire	[7:0]		ht_v = ly - 8'd8;
	logic				i_in;
	logic	[3:0]		i_slot, i_row, i_col;
	always_comb begin
		i_in = s_box; i_slot = 4'd8; i_row = s_v[3:0]; i_col = s_u[3:0];
		if (in_hud) begin
			i_in = 1'b0; i_row = ht_v[3:0];
			if (sun_u < 9'd32) begin
				i_in = 1'b1; i_slot = 4'd11; i_row = ly[4:1]; i_col = sun_u[4:1];
			end else if (ht_v < 8'd16 && ht_u0 < 9'd16) begin
				i_in = 1'b1; i_col = ht_u0[3:0]; i_slot = heart_full(2'd0, lives, mode, st_t[3]) ? 4'd9 : 4'd10;
			end else if (ht_v < 8'd16 && ht_u1 < 9'd16) begin
				i_in = 1'b1; i_col = ht_u1[3:0]; i_slot = heart_full(2'd1, lives, mode, st_t[3]) ? 4'd9 : 4'd10;
			end else if (ht_v < 8'd16 && ht_u2 < 9'd16) begin
				i_in = 1'b1; i_col = ht_u2[3:0]; i_slot = heart_full(2'd2, lives, mode, st_t[3]) ? 4'd9 : 4'd10;
			end
		end
	end
	wire	[63:0]	i_bits;
	snake_sprite_rom rom_i(.slot(i_slot), .row(i_row), .bits(i_bits));
	wire	[3:0]		i_idx = i_bits[{i_col, 2'b00} +: 4];
	wire				i_px = i_in && i_idx != 4'd0;
	wire	[11:0]	i_rgb;
	snake_palette pal_i(.idx(i_idx), .rgb(i_rgb));

	// ---------------------------------------------------------------- the letters, and their shadows (the letters seen up-left)
	wire				txt_on, shd_on;
	wire	[2:0]		txt_cls, shd_cls;
	wire	[3:0]		txt_ci, shd_ci;
	snake_text txt(.x(lx), .y(ly), .mode(mode), .st_t(st_t), .pause_show(pause_show), .anim(anim),
		.lvl_t(lvl_t), .level(level), .score(score), .best(best), .new_best(new_best),
		.pop_t(pop_t), .pop_x(pop_x), .pop_y(pop_y), .pop_v(pop_v), .on(txt_on), .cls(txt_cls), .ci(txt_ci));
	// the big letters (title, OOPS, GAME OVER) cast a longer shadow; in play these rows hold only the small points
	wire	[1:0]		sh_k = (mode != M_PLAY && ly >= 8'd58 && ly < 8'd106) ? 2'd2 : 2'd1;
	snake_text shd(.x(lx - {7'd0, sh_k}), .y(ly - {6'd0, sh_k}), .mode(mode), .st_t(st_t), .pause_show(pause_show),
		.anim(anim), .lvl_t(lvl_t), .level(level), .score(score), .best(best), .new_best(new_best),
		.pop_t(pop_t), .pop_x(pop_x), .pop_y(pop_y), .pop_v(pop_v), .on(shd_on), .cls(shd_cls), .ci(shd_ci));
	logic	[11:0]	txt_rgb;
	always_comb begin
		case (txt_cls)
		3'd0:		txt_rgb = 12'hFFF;
		3'd1:		txt_rgb = 12'hFE3;
		3'd2:		txt_rgb = rainbow(txt_ci[2:0] + anim[6:4]);
		3'd3:		txt_rgb = 12'hF44;
		3'd4:		txt_rgb = 12'h6E4;
		default:	txt_rgb = 12'hF93;
		endcase
	end

	// "LEVEL n!" sits on a dimmed ribbon, so its letters read even over the rainbow snake
	wire				lvl_rib = (mode == M_PLAY) && !pause_show && (lvl_t != 7'd0)
						&& lx >= 9'd92 && lx < 9'd228 && ly >= 8'd108 && ly < 8'd132;

	// ---------------------------------------------------------------- all together, front to back
	logic	[11:0]	c;
	always_comb begin
		if (h_px)						c = h_rgb;
		else if (i_px && !in_hud)	c = i_rgb;			// the star
		else if (f_px)					c = f_rgb;
		else if (in_field)			c = field;
		else if (in_hud)				c = i_px ? i_rgb : sky;
		else								c = wrap ? bed : hedge;
		if (!in_hud) begin			// dim under the letters: paused, "LEVEL n!", the title, game over
			if (pause_show || mode == M_OVER || lvl_rib)	c = half(c);
			else if (mode == M_TITLE)			c = three_q(c);
		end
		if (!visible)			rgb = 12'h000;
		else if (txt_on)		rgb = txt_rgb;
		else if (shd_on)		rgb = INK;
		else						rgb = c;
	end
endmodule

`default_nettype wire
