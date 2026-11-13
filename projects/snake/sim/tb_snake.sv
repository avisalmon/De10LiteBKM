// Snake logic + screen + sound together, no FPGA. A monitor checks the rules after every game step: the body is one
// chain of cells from the tail to the head in the grid memory (each cell pointing to the next, the colours in order,
// exactly len cells, nothing else in the memory), the fruit and the star are on free cells, and the score, the hearts,
// the level and the best score change only the way the rules say; nothing makes a sound at the title, nothing moves
// while paused, the buzzer is quiet while muted.
// The test plays: power-up -> the title (the self-playing demo, silent) -> Start -> READY (the head turns on the spot;
// GO! is a 1046 Hz beep) -> play (two turns queued, a third and a U-turn refused, two fruits eaten by a testbench
// that steers with the joystick, pause and resume three ways) -> a bite into its own body -> a new snake chasing its
// own tail round a 2 x 2 square -> the autopilot to level 3 and a star (a turn queued just before it is dropped) ->
// crashes until game over (a new best) -> Start ignored for a second, then a new game -> no walls (SW0; along an edge
// nothing of the head shows at the far one; nothing new appears within 2 steps of the head across the edge either) ->
// slow (SW1) -> a star nobody eats (the testbench steers round it) goes after exactly 360 frames -> three crashes,
// back to the title -> the presets the board is compared with. Frames are written as PPM (320 x 240, like
// de10.py screen).
//   python scripts/sim.py projects/snake/sim/tb_snake.sv            (from the repo root; all 10 presets)
//   python scripts/sim.py projects/snake/sim/tb_snake.sv -D QUICK   (presets 0..2 only)
// sim-sources: lib/rtl/font8x8.sv lib/rtl/ram_tdp.sv ../src/snake_sprites.sv ../src/snake_text.sv ../src/snake_draw.sv ../src/snake_sound.sv ../src/snake_logic.sv
`timescale 1ns/1ns
`default_nettype none

module tb_snake;

logic clk = 0;
always #20 clk = ~clk;

logic rst_n = 0, tick = 0, in_r = 0, in_d = 0, in_l = 0, in_u = 0, in_start = 0, in_pause = 0;
logic pause_tgl = 0, ap_tgl = 0, sw_wrap = 0, sw_slow = 0, preset_go = 0;
logic [3:0] preset_num = 0;
logic [15:0] seed = 16'h1234;
logic [31:0] pxl_x = 0, pxl_y = 0;

wire [8:0] draw_addr, s_t, len;
wire [7:0] draw_q, anim, n_fruit;
wire [2:0] mode, t_seq, f_kind;
wire [9:0] st_t;
wire paused, pause_show, tail_mv, f_on, s_on, new_best, wrap, slow, ffwd, ap, busy;
wire [4:0] hx, tx, f_x, s_x, pop_x;
wire [3:0] hy, ty, f_y, s_y, pop_y, pop_v, off, level;
wire [1:0] dir, t_out, lives;
wire [5:0] pop_t;
wire [6:0] lvl_t;
wire [23:0] score, best;
wire snd_eat, snd_star, snd_level, snd_go, snd_oops, snd_over, buzz;
wire [11:0] rgb;
wire mute = ffwd | paused;			// as on the board (without the USB 'm')

snake_logic game(.clk(clk), .rst_n(rst_n), .tick(tick), .in_r(in_r), .in_d(in_d), .in_l(in_l), .in_u(in_u),
	.in_start(in_start), .in_pause(in_pause), .pause_tgl(pause_tgl), .ap_tgl(ap_tgl), .sw_wrap(sw_wrap),
	.sw_slow(sw_slow), .preset_go(preset_go), .preset_num(preset_num), .seed(seed),
	.draw_addr(draw_addr), .draw_q(draw_q),
	.mode(mode), .st_t(st_t), .paused(paused), .pause_show(pause_show), .anim(anim),
	.hx(hx), .tx(tx), .hy(hy), .ty(ty), .dir(dir), .t_out(t_out), .off(off), .t_seq(t_seq), .tail_mv(tail_mv),
	.f_on(f_on), .s_on(s_on), .f_x(f_x), .s_x(s_x), .f_y(f_y), .s_y(s_y), .f_kind(f_kind), .s_t(s_t),
	.pop_t(pop_t), .pop_x(pop_x), .pop_y(pop_y), .pop_v(pop_v), .lvl_t(lvl_t), .level(level), .lives(lives),
	.score(score), .best(best), .new_best(new_best), .wrap(wrap), .slow(slow), .ffwd(ffwd), .ap(ap), .busy(busy),
	.len(len), .n_fruit(n_fruit),
	.snd_eat(snd_eat), .snd_star(snd_star), .snd_level(snd_level), .snd_go(snd_go), .snd_oops(snd_oops),
	.snd_over(snd_over));

snake_draw draw(.pxl_x(pxl_x), .pxl_y(pxl_y), .draw_addr(draw_addr), .draw_q(draw_q),
	.mode(mode), .st_t(st_t), .pause_show(pause_show), .anim(anim),
	.hx(hx), .tx(tx), .hy(hy), .ty(ty), .dir(dir), .off(off), .tail_mv(tail_mv),
	.f_on(f_on), .s_on(s_on), .f_x(f_x), .s_x(s_x), .f_y(f_y), .s_y(s_y), .f_kind(f_kind), .s_t(s_t),
	.pop_t(pop_t), .pop_x(pop_x), .pop_y(pop_y), .pop_v(pop_v), .lvl_t(lvl_t), .level(level), .lives(lives),
	.score(score), .best(best), .new_best(new_best), .wrap(wrap), .rgb(rgb));

snake_sound sound(.clk(clk), .tick(tick), .mute(mute),
	.snd_eat(snd_eat), .snd_star(snd_star), .snd_level(snd_level), .snd_go(snd_go), .snd_oops(snd_oops),
	.snd_over(snd_over), .buzz(buzz));

localparam [2:0] M_TITLE = 3'd0, M_READY = 3'd1, M_PLAY = 3'd2, M_OOPS = 3'd3, M_OVER = 3'd4;
localparam [4:0] U_FRAME = 5'd1, U_MV = 5'd5;

// ---------------------------------------------------------------- helpers
integer errors = 0;
task automatic check(input cond, input [8*100-1:0] what);
	if (cond !== 1'b1) begin errors = errors + 1; $display("FAIL: %0s", what); end
	else $display("ok:   %0s", what);
endtask

// one game step: a tick, then wait until the logic is idle again. The tick is seen one clock later (tick_p) and the
// frame starts the clock after, so busy rises two clocks after the tick; the head's last write lands one clock after
// busy falls, and the monitor checks the state the clock after that.
integer steps_run = 0;
task automatic step();
	integer n;
	begin
		@(negedge clk) tick = 1;
		@(negedge clk) tick = 0;
		@(negedge clk);
		n = 0;
		while (busy && n < 40000) begin @(negedge clk); n = n + 1; end
		if (busy) begin $display("FAIL: a step never ended (state %0d)", game.ms); $finish; end
		repeat (2) @(negedge clk);
		steps_run = steps_run + 1;
		#1;
	end
endtask

task automatic steps(input integer k);
	repeat (k) step();
endtask

task automatic wait_idle();				// after an input that starts work without a tick (Start: a new field)
	begin
		while (busy !== 1'b0) @(negedge clk);
		repeat (2) @(negedge clk);
		#1;
	end
endtask

task automatic press(input [3:0] b);		// {u, l, d, r} held for 4 clocks
	begin
		@(negedge clk) {in_u, in_l, in_d, in_r} = b;
		repeat (4) @(negedge clk);
		{in_u, in_l, in_d, in_r} = 4'b0000;
		repeat (4) @(negedge clk);
		#1;
	end
endtask

task automatic press_dir(input integer d);	// 0 right, 1 down, 2 left, 3 up
	press(4'b0001 << d);
endtask

task automatic press_start();
	begin
		@(negedge clk) in_start = 1;
		repeat (4) @(negedge clk);
		in_start = 0;
		repeat (4) @(negedge clk);
		#1;
	end
endtask

task automatic press_pause();				// Select
	begin
		@(negedge clk) in_pause = 1;
		repeat (4) @(negedge clk);
		in_pause = 0;
		repeat (4) @(negedge clk);
		#1;
	end
endtask

task automatic pulse_p();					// USB 'p'
	begin
		@(negedge clk) pause_tgl = 1;
		@(negedge clk) pause_tgl = 0;
		repeat (3) @(negedge clk);
		#1;
	end
endtask

task automatic pulse_a();					// USB 'a'
	begin
		@(negedge clk) ap_tgl = 1;
		@(negedge clk) ap_tgl = 0;
		repeat (3) @(negedge clk);
		#1;
	end
endtask

// render the screen as the board shows it (every 2nd scan pixel) into a PPM; no pixel may be unknown (X)
task automatic render(input [8*32-1:0] name);
	integer f, x, y, n_x, fx, fy;
	begin
		f = $fopen(name, "w");
		$fwrite(f, "P3\n320 240\n15\n");
		n_x = 0; fx = 0; fy = 0;
		for (y = 0; y < 480; y = y + 2) begin
			pxl_y = y;
			pxl_x = 32'hFFFFFFFF;				// next pixel = 0, so the grid word is ready for x = 0
			for (x = 0; x < 640; x = x + 1) begin
				@(negedge clk) pxl_x = x;
				#1 if (x[0] == 0) begin
					$fwrite(f, "%0d %0d %0d\n", rgb[11:8], rgb[7:4], rgb[3:0]);
					if ((^rgb) === 1'bx) begin
						if (n_x == 0) begin fx = x / 2; fy = y / 2; end
						n_x = n_x + 1;
					end
				end
			end
		end
		$fclose(f);
		pxl_x = 0; pxl_y = 0;
		$display("wrote %0s", name);
		if (n_x != 0) $display("      %0d unknown pixels, the first at (%0d,%0d)", n_x, fx, fy);
		check(n_x == 0, "the picture has no unknown (X) pixels");
	end
endtask

// how many pixels of a part of the picture (art coordinates, both ends included) the head's sprite box covers
task automatic head_px(input integer x0, input integer x1, input integer y0, input integer y1, output integer n);
	integer x, y;
	begin
		n = 0;
		for (y = y0; y <= y1; y = y + 1)
			for (x = x0; x <= x1; x = x + 1) begin
				pxl_x = 2 * x; pxl_y = 2 * y;
				#1 if (draw.h_box === 1'b1) n = n + 1;
			end
		pxl_x = 0; pxl_y = 0;
	end
endtask

function automatic integer bcd2int(input [23:0] b);
	integer i;
	begin
		bcd2int = 0;
		for (i = 5; i >= 0; i = i - 1) bcd2int = bcd2int * 10 + b[4*i +: 4];
	end
endfunction

function automatic integer iabs(input integer v);
	iabs = (v < 0) ? -v : v;
endfunction

// the steps from one cell to another when the edges are open (no walls: the field wraps round)
function automatic integer wdist(input integer x0, input integer y0, input integer x1, input integer y1);
	integer dx, dy;
	begin
		dx = iabs(x0 - x1); dy = iabs(y0 - y1);
		if (dx > 12) dx = 24 - dx;
		if (dy > 8) dy = 16 - dy;
		wdist = dx + dy;
	end
endfunction

// the field, without walls wrapping (the testbench's own moves)
function automatic integer nx_of(input integer x, input integer d);
	nx_of = (d == 0) ? x + 1 : (d == 2) ? x - 1 : x;
endfunction
function automatic integer ny_of(input integer y, input integer d);
	ny_of = (d == 1) ? y + 1 : (d == 3) ? y - 1 : y;
endfunction
function automatic logic on_field(input integer x, input integer y);
	on_field = x >= 0 && x < 24 && y >= 0 && y < 16;
endfunction
function automatic logic body_at(input integer x, input integer y);
	logic [7:0] w;
	begin
		w = game.grid.mem[y * 32 + x];
		body_at = w[7];
	end
endfunction

task automatic show(input [8*24-1:0] tag);
	$display("      %0s: mode %0d st_t %0d head (%0d,%0d) dir %0d next (%0d,%0d) qn %0d len %0d tail (%0d,%0d) fruit %0d (%0d,%0d) k%0d star %0d (%0d,%0d) score %h hearts %0d level %0d fruits %0d",
		tag, mode, st_t, hx, hy, dir, game.n_x, game.n_y, game.qn, len, tx, ty, f_on, f_x, f_y, f_kind, s_on, s_x,
		s_y, score, lives, level, n_fruit);
endtask

function automatic integer spd_of(input [3:0] l);	// phase per frame at a level (256 = one cell)
	case (l)
	4'd0, 4'd1: spd_of = 18;	4'd2: spd_of = 21;	4'd3: spd_of = 24;	4'd4: spd_of = 27;	4'd5: spd_of = 30;
	4'd6: spd_of = 33;			4'd7: spd_of = 36;	4'd8: spd_of = 40;	default: spd_of = 44;
	endcase
endfunction

function automatic logic bcd_ok(input [23:0] b);
	integer i;
	begin
		bcd_ok = 1'b1;
		for (i = 0; i < 6; i = i + 1) if (b[4*i +: 4] > 4'd9) bcd_ok = 1'b0;
	end
endfunction

// ---------------------------------------------------------------- the rule monitor
integer n_eat = 0, n_star = 0, n_level = 0, n_go = 0, n_oops = 0, n_over = 0, n_star_on = 0, n_star_gone = 0;
integer n_frames = 0, n_moves = 0, n_buzz = 0, mon_steps = 0, cur_len = 0, longest = 0, sc = 0, star_f0 = 0;
time buzz_t = 0, buzz_dt = 0;
logic busy_d = 0, chk_pend = 0, buzz_d = 0, mute_d = 0, s_on_d = 0;
logic [4:0] ms_d = 0;
logic [23:0] score_d = 0, best_d = 0;
logic [1:0] lives_d = 0;
logic [3:0] level_d = 0;

task automatic mon_fail(input [8*100-1:0] what);
	begin
		errors = errors + 1;
		$display("FAIL: %0s (at %0t ns, step %0d)", what, $time, steps_run);
		show("now");
		if (errors > 40) begin $display("FAIL: %0d checks failed, stopping", errors); $finish; end
	end
endtask

// after every step: the body is one chain of len cells from the tail to the head, nothing else is in the grid, the
// fruit and the star lie on free cells, the level follows the fruits eaten
task automatic check_state();
	integer i, k, x, y, nb, outside, lv;
	logic [7:0] w, pw;
	logic ok;
	begin
		if ((^{mode, st_t, paused, anim, hx, hy, tx, ty, dir, t_out, t_seq, tail_mv, f_on, s_on, f_x, f_y, s_x, s_y,
				f_kind, s_t, level, lives, score, best, len, n_fruit, game.qn, game.n_x, game.n_y, game.h_in, game.seq,
				game.phase}) === 1'bx)
			mon_fail("the game state has unknown (X) bits");
		else begin
			if (hx >= 24 || tx >= 24) mon_fail("the head or the tail is outside the field");
			if (dir == game.h_in) mon_fail("the head points back into its own neck");
			w = game.grid.mem[hy * 32 + hx];
			if (!w[7] || w[6:5] != dir || w[4:3] != game.h_in || w[2:0] != game.seq)
				mon_fail("the head's cell does not hold the head (out, in, colour)");
			w = game.grid.mem[ty * 32 + tx];
			if (w[6:5] != t_out || w[2:0] != t_seq) mon_fail("the tail registers do not match the tail's cell");
			// walk from the tail along each cell's 'out', len cells (the body may have gone through an edge)
			x = tx; y = ty; ok = 1'b1; pw = 8'd0;
			for (k = 1; k <= len && ok; k = k + 1) begin
				w = game.grid.mem[y * 32 + x];
				if (!w[7]) begin mon_fail("the body chain runs into an empty cell"); ok = 1'b0; end
				else if (k >= 2 && (w[2:0] != pw[2:0] + 3'd1 || w[4:3] != (pw[6:5] ^ 2'd2))) begin
					mon_fail("the body chain is broken (colour order or direction)"); ok = 1'b0;
				end else if ((x == hx && y == hy) != (k == len)) begin
					mon_fail("the head is not at the end of the body chain"); ok = 1'b0;
				end
				pw = w;
				case (w[6:5])
				2'd0:		x = (x == 23) ? 0 : x + 1;
				2'd1:		y = (y == 15) ? 0 : y + 1;
				2'd2:		x = (x == 0) ? 23 : x - 1;
				default:	y = (y == 0) ? 15 : y - 1;
				endcase
			end
			nb = 0; outside = 0;
			for (i = 0; i < 512; i = i + 1) begin
				w = game.grid.mem[i];
				if (w[7]) nb = nb + 1;
				if (i % 32 >= 24 && w != 8'd0) outside = outside + 1;
			end
			if (nb != len) mon_fail("the grid holds a different number of body cells than len");
			if (outside != 0) mon_fail("a cell outside the field is not empty");
			if (!f_on) mon_fail("no fruit on the field");
			else if (f_x >= 24 || body_at(f_x, f_y)) mon_fail("the fruit is outside the field or on the body");
			if (s_on && (s_x >= 24 || body_at(s_x, s_y) || (s_x == f_x && s_y == f_y)))
				mon_fail("the star is outside the field, on the body or on the fruit");
			lv = 1 + n_fruit / 5;
			if (lv > 9) lv = 9;
			if (mode != M_TITLE && level != lv) mon_fail("the level does not follow the fruits eaten (5 a level)");
			if (!bcd_ok(score) || !bcd_ok(best)) mon_fail("the score is not decimal digits");
			if (mode > M_OVER) mon_fail("an unknown mode");
		end
	end
endtask

// every clock: compare with the clock before
always @(negedge clk) begin
	if (rst_n !== 1'b1) begin
		chk_pend = 0; cur_len = 0;
	end else begin
		// a step ended at the negedge before: check now (the head's last write has landed)
		if (chk_pend) begin
			chk_pend = 0;
			mon_steps = mon_steps + 1;
			if (cur_len > longest) longest = cur_len;
			check_state();
		end
		if (busy && !busy_d) cur_len = 0;
		if (busy) cur_len = cur_len + 1;
		if (busy_d && !busy) chk_pend = 1;
		if (game.ms == U_FRAME) begin
			n_frames = n_frames + 1;
			if (paused) mon_fail("a game frame ran while paused");
		end
		if (game.ms == U_MV) n_moves = n_moves + 1;
		// points come only with a fruit or the star; a new game starts at 0
		if (snd_eat || snd_star) begin
			sc = bcd2int(score_d) + 10 * pop_v;
			if (sc > 999999) sc = 999999;
			if (bcd2int(score) != sc) mon_fail("a fruit or the star added the wrong points");
		end else if (score != score_d && !(score == 24'h0 && st_t == 10'd0 && (mode == M_READY || mode == M_TITLE)))
			mon_fail("the score changed without a fruit or a new game");
		// a heart goes only with a crash; a new game (or the title) gives 3 (a preset may start with fewer)
		if (snd_oops) begin
			if (lives != lives_d - 2'd1) mon_fail("a crash did not take exactly one heart");
		end else if (lives != lives_d && !(st_t == 10'd0 && (mode == M_READY || mode == M_TITLE)))
			mon_fail("the hearts changed without a crash or a new game");
		// a level only with its sound, one at a time
		if (snd_level) begin
			if (level != level_d + 4'd1) mon_fail("the level went up by other than one");
		end else if (level != level_d && !(level == 4'd1 && st_t == 10'd0 && (mode == M_READY || mode == M_TITLE)))
			mon_fail("the level changed without its sound or a new game");
		// the best score changes only at game over, and only up
		if (snd_over) begin
			if (best != ((score > best_d) ? score : best_d)) mon_fail("game over did not keep the higher score as best");
			if (score > best_d && !new_best) mon_fail("a new best score is not marked");
		end else if (best != best_d && best != 24'h0)
			mon_fail("the best score changed outside game over");
		if (mode == M_TITLE && (snd_eat | snd_star | snd_level | snd_go | snd_oops | snd_over))
			mon_fail("a sound at the title (the demo must be silent)");
		if (s_on && !s_on_d) begin
			n_star_on = n_star_on + 1; star_f0 = n_frames;
			if (s_t != 9'd360) mon_fail("the star did not start with 360 frames");
		end
		// the star goes in a frame's first clock only when its time is up (eaten or a new field: other states)
		if (!s_on && s_on_d && ms_d == U_FRAME) begin
			n_star_gone = n_star_gone + 1;
			if (n_frames - star_f0 != 360) mon_fail("the star did not stay exactly 360 frames");
		end
		n_eat = n_eat + snd_eat; n_star = n_star + snd_star; n_level = n_level + snd_level;
		n_go = n_go + snd_go; n_oops = n_oops + snd_oops; n_over = n_over + snd_over;
		if (buzz !== buzz_d) begin n_buzz = n_buzz + 1; buzz_dt = $time - buzz_t; buzz_t = $time; end
		if (mute_d === 1'b1 && buzz === 1'b1) mon_fail("the buzzer sounds while muted (paused or a preset running)");
	end
	busy_d = busy; score_d = score; best_d = best; lives_d = lives; level_d = level; s_on_d = s_on; ms_d = game.ms;
	buzz_d = buzz; mute_d = mute;
end

// ---------------------------------------------------------------- the testbench's own player
// It decides once a move, right after it: where the head goes after the next cell (straight on or a turn), never
// into the wall or the body, never into a dead end, toward the star or else the fruit (straight on wins a tie).
// With shun_star it leaves the star alone: the star's cell counts as a wall, and it goes for the fruit.
logic shun_star = 0;
function automatic logic free_at(input integer x, input integer y);
	free_at = on_field(x, y) && !body_at(x, y) && !(shun_star && s_on && x == s_x && y == s_y);
endfunction

function automatic integer pilot();
	integer i, d, cx, cy, k, ex, ey, fr, dd, best_dd, gx, gy;
	begin
		pilot = -1; best_dd = 1000;
		gx = (s_on && !shun_star) ? s_x : f_x; gy = (s_on && !shun_star) ? s_y : f_y;
		for (i = 0; i < 3; i = i + 1) begin
			d = (i == 0) ? dir : (i == 1) ? (dir + 1) % 4 : (dir + 3) % 4;
			cx = nx_of(game.n_x, d); cy = ny_of(game.n_y, d);
			if (free_at(cx, cy)) begin
				fr = 0;
				for (k = 0; k < 4; k = k + 1) begin
					ex = nx_of(cx, k); ey = ny_of(cy, k);
					if (free_at(ex, ey) && !(ex == game.n_x && ey == game.n_y)) fr = fr + 1;
				end
				dd = iabs(cx - gx) + iabs(cy - gy);
				if (fr > 0 && dd < best_dd) begin best_dd = dd; pilot = d; end
			end
		end
	end
endfunction

integer m_seen = -1;
task automatic steer();
	integer d;
	begin
		if (n_moves != m_seen && game.qn == 0 && mode == M_PLAY && !paused && !ap) begin
			m_seen = n_moves;
			d = pilot();
			if (d >= 0 && d != dir) press_dir(d);
		end
	end
endtask

task automatic pstep();					// a step, then the player's decision if the snake moved
	begin step(); steer(); end
endtask

task automatic step_move();				// steps until the snake has moved one cell
	integer m0, k;
	begin
		m0 = n_moves; k = 0;
		while (n_moves == m0 && k < 200) begin step(); k = k + 1; end
		if (n_moves == m0) begin errors = errors + 1; $display("FAIL: the snake does not move"); end
	end
endtask

// ---------------------------------------------------------------- the script
integer t, k, i, p, n_presets, m0, an0, ph0, st0, d0, bs, ax, ay, bx, by, h_x, h_y, nx0, ny0, b0, e0, oo0, px_a, px_b;
integer g0, sn0;
logic bite_ok, ok_all;
logic [23:0] sc0, b1;
logic [3:0] lv0;
logic [7:0] nf0;
integer turns [0:7];
integer hxs [0:3], hys [0:3];

initial begin
	// 1. power-up: the title and its self-playing snake, silent
	repeat (5) @(negedge clk);
	rst_n = 1;
	wait_idle();
	check(mode == M_TITLE && hx == 7 && hy == 8 && dir == 0 && len == 4 && f_on && score == 0 && lives == 3 &&
		level == 1 && !paused, "power-up: the title, a snake of 4 at (7,8), a fruit, score 0, 3 hearts, level 1");
	show("title");
	m0 = n_moves; b0 = n_buzz;
	steps(300);
	$display("      the demo: %0d moves in 300 frames", n_moves - m0);
	check(n_moves - m0 >= 30 && n_moves - m0 <= 36, "the title's demo snake moves (30/256 of a cell a frame)");
	check(n_eat + n_star + n_level + n_go + n_oops + n_over == 0 && n_buzz == b0, "the title is silent");

	// 2. Start: READY, the head turns on the spot (never back into its neck), GO! beeps at 1046 Hz, then play
	press_start();
	wait_idle();
	check(mode == M_READY && st_t == 0 && hx == 7 && hy == 8 && dir == 0 && len == 4 && score == 0 && lives == 3 &&
		f_on, "Start: READY, a new snake of 4 at (7,8) going right, a fruit");
	press_dir(3);
	check(dir == 3 && game.n_x == 7 && game.n_y == 7 && game.grid.mem[263] == 8'hF3, "READY: up turns the head up");
	press_dir(0);
	check(dir == 0 && game.n_x == 8 && game.n_y == 8 && game.grid.mem[263] == 8'h93, "READY: right turns it back");
	press_dir(2);
	check(dir == 0 && game.n_x == 8 && game.n_y == 8, "READY: left (into its neck) is refused");
	steps(80);
	check(n_go == 0 && mode == M_READY, "no GO! in the first 80 READY frames");
	step();
	check(n_go == 1, "GO! at READY frame 81");
	step();
	b0 = n_buzz;
	repeat (40000) @(negedge clk);
	#1;
	$display("      GO!: %0d buzzer edges in 40000 clocks, %0d ns apart", n_buzz - b0, buzz_dt);
	check(n_buzz - b0 == 3 && buzz_dt == 477840, "GO! beeps at 1046 Hz (C6: an edge every 11946 clocks)");
	steps(38);
	check(mode == M_PLAY && st_t == 0 && game.phase == 0, "after 120 READY frames: play");

	// 3. play: two turns wait in a queue; a third, and a U-turn, are refused
	press_dir(3); press_dir(2);
	check(game.qn == 2 && game.q0 == 3 && game.q1 == 2, "playing: up, then left, wait in the queue");
	press_dir(1);
	check(game.qn == 2, "playing: a third turn is refused (the queue holds two)");
	m0 = n_moves; t = 0;
	while (n_moves == m0 && t < 100) begin step(); t = t + 1; end
	check(t == 15 && hx == 8 && hy == 8 && dir == 3 && game.qn == 1,
		"the first move after 15 frames (level 1: 18/256 of a cell a frame), then up");
	m0 = n_moves; t = 0;
	while (n_moves == m0 && t < 100) begin step(); t = t + 1; end
	check(t == 14 && hx == 8 && hy == 7 && dir == 2 && game.qn == 0, "the next move 14 frames later, then left");
	step_move();
	check(hx == 7 && hy == 7 && dir == 2, "and on to the left");
	press_dir(0);
	check(game.qn == 0, "playing: a U-turn (right while going left) is refused");

	// 4. the testbench plays: it steers to two fruits
	steer();
	t = 0;
	while (!(n_fruit >= 2 && tail_mv) && t < 3000) begin pstep(); t = t + 1; end
	show("2 fruits");
	check(n_fruit == 2 && n_eat == 2 && len == 6 && lives == 3 && mode == M_PLAY,
		"two fruits eaten: the snake is 6 cells long");
	check(bcd2int(score) >= 20 && bcd2int(score) <= 100, "two fruits: 10 to 50 points each");

	// 5. pause: Select stops everything; the joystick is ignored; 'p' and Start resume
	press_pause();
	check(paused && pause_show, "Select pauses the game");
	an0 = anim; ph0 = game.phase; st0 = st_t; h_x = hx; h_y = hy; t = n_frames;
	steps(30);
	check(anim == an0 && game.phase == ph0 && st_t == st0 && hx == h_x && hy == h_y && n_frames == t,
		"paused: 30 frame ticks change nothing");
	d0 = dir;
	press_dir((dir + 1) % 4);
	check(game.qn == 0 && dir == d0, "paused: the joystick is ignored");
	pulse_p();
	check(!paused && !pause_show, "USB 'p' resumes");
	pstep();
	check(anim == (an0 + 1) % 256, "resumed: the frames run again");
	pulse_p();
	check(paused && pause_show, "USB 'p' pauses");
	press_start();
	check(!paused && !pause_show, "Start resumes");
	press_start();
	pstep();
	check(!paused && mode == M_PLAY, "Start while playing does nothing");

	// 6. the bite: a turn, a U-turn, and the head runs into its own body: OOPS, a heart less
	bite_ok = 0; k = 0;
	while (!bite_ok && k < 60) begin
		step_move(); k = k + 1;
		if (mode == M_PLAY && game.qn == 0) begin
			h_x = hx; h_y = hy; nx0 = game.n_x; ny0 = game.n_y; d0 = dir;
			for (i = 1; i <= 3 && !bite_ok; i = i + 2) begin
				bs = (d0 + i) % 4;
				ax = nx_of(nx0, bs); ay = ny_of(ny0, bs); bx = nx_of(h_x, bs); by = ny_of(h_y, bs);
				if (on_field(ax, ay) && on_field(bx, by) && !body_at(ax, ay) && !body_at(bx, by)) bite_ok = 1;
			end
			if (!bite_ok) steer();
		end
	end
	check(bite_ok, "the bite: a place with room for it");
	press_dir(bs); press_dir((d0 + 2) % 4);
	check(game.qn == 2, "the bite: a turn and a U-turn wait in the queue");
	step_move();
	check(hx == nx0 && hy == ny0 && dir == bs, "the bite, move 1: the turn");
	step_move();
	check(hx == ax && hy == ay && dir == (d0 + 2) % 4, "the bite, move 2: the U-turn, alongside its own body");
	press_dir((bs + 2) % 4);
	step_move();
	check(mode == M_OOPS && hx == bx && hy == by && game.n_x == h_x && game.n_y == h_y && body_at(h_x, h_y),
		"the bite, move 3: the head stops in front of its own body: OOPS");
	check(lives == 2 && n_oops == 1, "the bite costs one heart");
	sc0 = score; lv0 = level; nf0 = n_fruit;
	steps(99);
	check(mode == M_OOPS, "OOPS shows for 100 frames");
	step();
	check(mode == M_READY && st_t == 0 && hx == 7 && hy == 8 && len == 4 && score == sc0 && level == lv0 &&
		n_fruit == nf0, "after OOPS: READY, a new snake; the score and the level stay");

	// 7. the new snake chases its own tail round a 2 x 2 square: going into the tail's cell is allowed
	steps(120);
	check(mode == M_PLAY, "READY again for 120 frames, then play");
	turns[0] = 1; turns[1] = 2; turns[2] = 3; turns[3] = 0; turns[4] = 1; turns[5] = 2; turns[6] = 3; turns[7] = 0;
	hxs[0] = 8; hxs[1] = 8; hxs[2] = 7; hxs[3] = 7;
	hys[0] = 8; hys[1] = 9; hys[2] = 9; hys[3] = 8;
	press_dir(turns[0]); press_dir(turns[1]);
	k = 2; ok_all = 1;
	for (i = 0; i < 8; i = i + 1) begin
		step_move();
		if (hx != hxs[i % 4] || hy != hys[i % 4] || mode != M_PLAY) ok_all = 0;
		while (game.qn < 2 && k < 8) begin press_dir(turns[k]); k = k + 1; end
	end
	check(ok_all && lives == 2 && n_oops == 1, "the snake goes twice round its own tail, no crash");

	// 8. the autopilot ('a') plays: fruits, levels, a star. A turn the player queued just before is dropped: kept, it
	// would fire when the autopilot hands back, against a direction it was never meant for (into the neck: a crash)
	press_dir((dir + 1) % 4);
	check(game.qn == 1, "a turn waits in the queue");
	pulse_a();
	check(ap, "USB 'a': the autopilot plays");
	t = 0;
	while (!(n_fruit >= 10 && n_star >= 1) && mode != M_OVER && t < 30000) begin step(); t = t + 1; end
	show("autopilot");
	$display("      the autopilot: %0d frames, %0d fruits, %0d stars eaten (%0d shown), %0d crashes",
		t, n_fruit, n_star, n_star_on, n_oops - 1);
	check(n_fruit >= 10 && n_star >= 1 && mode != M_OVER, "the autopilot eats 10 fruits and a star");
	check(level >= 3 && n_level == level - 1, "a level every 5 fruits, each with its sound");
	check(game.qn == 0, "the autopilot dropped the turn that was waiting");

	// 9. the autopilot off: the snake runs straight on until the hearts are gone: GAME OVER, a new best
	pulse_a();
	check(!ap, "'a' again: the autopilot is off");
	t = 0;
	while (mode != M_OVER && t < 20000) begin step(); t = t + 1; end
	show("game over");
	check(mode == M_OVER && n_over == 1 && lives == 0, "the last heart lost: GAME OVER");
	check(score != 0 && best == score && new_best, "GAME OVER: the score is the new best");

	// 10. GAME OVER: Start is ignored for 60 frames (a button still held from playing), then starts a new game
	press_start();
	check(mode == M_OVER, "GAME OVER: Start is ignored at first");
	t = 0;
	while (st_t < 60 && t < 100) begin step(); t = t + 1; end
	b1 = best;
	press_start();
	wait_idle();
	check(mode == M_READY && score == 0 && lives == 3 && level == 1 && n_fruit == 0 && best == b1 && !new_best,
		"then Start: a new game; the best score stays");

	// 11. SW0: no walls, the snake comes out on the other side. The head's sprite is 2 pixels bigger than its cell all
	// round; it goes through an edge only along its way, so running along an edge shows nothing of it at the far one.
	sw_wrap = 1; oo0 = n_oops;
	steps(120);
	check(mode == M_PLAY && wrap, "SW0 up: no walls");
	t = 0;
	while (hx != 23 && t < 2000) begin step(); t = t + 1; end
	head_px(16, 17, 40, 231, px_a); head_px(304, 319, 32, 239, px_b);
	check(hx == 23 && hy == 8 && dir == 0 && px_a == 32 && px_b == 0,
		"no walls: the head at the right edge peeks in at the left one; nothing is drawn past the edge");
	// the spawn rule 'not within 2 steps of the head', tried on every cell: the steps through the open edge count
	k = 0;
	for (ax = 0; ax < 24; ax = ax + 1)
		for (ay = 0; ay < 16; ay = ay + 1) begin
			force game.sp_x = ax; force game.sp_y = ay;
			#1;
			if (game.near_head !== (wdist(ax, ay, hx, hy) <= 2)) k = k + 1;
		end
	release game.sp_x; release game.sp_y;
	check(k == 0, "no walls: a new fruit or star keeps 2 steps from the head, across the edge too");
	press_dir(1);
	t = 0;
	while (hx != 0 && t < 2000) begin step(); t = t + 1; end
	check(hx == 0 && hy == 8 && mode == M_PLAY && n_oops == oo0,
		"no walls: the head leaves at the right edge and comes in at the left");
	t = 0;
	while (hy != 11 && t < 2000) begin step(); t = t + 1; end
	head_px(302, 303, 40, 231, px_a); head_px(14, 15, 40, 231, px_b);
	check(hx == 0 && dir == 1 && px_a == 0 && px_b == 32,
		"no walls, down the left edge: nothing of the head at the right edge (it overhangs as with walls)");
	t = 0;
	while (hy != 14 && t < 2000) begin step(); t = t + 1; end
	press_dir(0);
	t = 0;
	while (!(hx == 3 && hy == 15) && t < 2000) begin step(); t = t + 1; end
	head_px(16, 303, 40, 41, px_a); head_px(16, 303, 232, 233, px_b);
	check(dir == 0 && px_a == 0 && px_b == 32 && mode == M_PLAY && n_oops == oo0,
		"no walls, along the bottom edge: nothing of the head at the top edge");
	sw_wrap = 0;

	// 12. SW1: slow, 12/256 of a cell a frame
	sw_slow = 1; ok_all = 1;
	for (i = 0; i < 3; i = i + 1) begin ph0 = game.phase; step(); if (((game.phase - ph0) & 255) != 12) ok_all = 0; end
	check(ok_all && slow && mode == M_PLAY, "SW1 up: slow, 12/256 of a cell a frame");
	sw_slow = 0; ok_all = 1;
	for (i = 0; i < 3; i = i + 1) begin
		ph0 = game.phase; step();
		if (((game.phase - ph0) & 255) != spd_of(level)) ok_all = 0;
	end
	check(ok_all && !slow && !wrap && mode == M_PLAY, "SW1 down: the level's speed again; SW0 down: walls again");

	// 13. a star nobody eats: the testbench eats fruits until a star comes, then steers round it. The star goes after
	// exactly 360 frames (t counts them here; the rule monitor checks every star that runs out)
	shun_star = 1; g0 = n_star_gone; sn0 = n_star; oo0 = n_oops;
	steer();
	t = 0;
	while (!s_on && mode == M_PLAY && t < 6000) begin pstep(); t = t + 1; end
	check(s_on && s_t == 360 && mode == M_PLAY, "a star comes after fruits: 360 frames on its clock");
	t = 0;
	while (s_on && mode == M_PLAY && t < 400) begin pstep(); t = t + 1; end
	show("star gone");
	check(!s_on && s_t == 0 && t == 360 && n_star_gone == g0 + 1 && n_star == sn0 && n_oops == oo0 &&
		mode == M_PLAY, "a star nobody eats goes after exactly 360 frames");
	shun_star = 0;

	// 14. into the walls until GAME OVER; 600 frames later the title, its demo snake playing again
	t = 0;
	while (mode != M_OVER && t < 20000) begin step(); t = t + 1; end
	check(mode == M_OVER && n_over == 2 && lives == 0, "three crashes: GAME OVER again");
	steps(599);
	check(mode == M_OVER, "GAME OVER shows for 600 frames");
	step();
	check(mode == M_TITLE && lives == 3 && level == 1 && len == 4 && hx == 7 && hy == 8, "then the title");
	m0 = n_moves; e0 = n_eat + n_star + n_level + n_go + n_oops + n_over;
	steps(60);
	check(n_moves > m0 && n_eat + n_star + n_level + n_go + n_oops + n_over == e0,
		"the title's demo snake plays again, silently");

	// 15. the presets the board is compared with: each runs at full speed to its scene, then pauses
`ifdef QUICK
	n_presets = 3;
`else
	n_presets = 10;
`endif
	for (p = 0; p < n_presets; p = p + 1) begin
		@(negedge clk) begin preset_num = p; preset_go = 1; end
		@(negedge clk) preset_go = 0;
		t = 0;
		while (!(paused && !busy && !ffwd) && t < 50000000) begin @(negedge clk); t = t + 1; end
		repeat (2) @(negedge clk);
		#1;
		case (p)
		0:			check(mode == M_TITLE && game.pr_left == 0, "preset 0: the title, frozen after 150 frames");
		1:			check(mode == M_READY && st_t == 30, "preset 1: READY");
		2:			check(mode == M_PLAY && n_fruit >= 2 && pop_t == 30, "preset 2: playing, points rising");
		3:			check(s_on && s_t == 320, "preset 3: a star");
		4:			check(level == 2 && lvl_t == 60, "preset 4: LEVEL 2!");
		5:			check(mode == M_PLAY && len >= 20, "preset 5: a long snake");
		6:			check(mode == M_OOPS && st_t == 20 && hx == 23 && hy == 8, "preset 6: OOPS at the right wall");
		7:			check(mode == M_OVER && st_t == 70 && new_best && best == score, "preset 7: GAME OVER, a new best");
		8:			check(mode == M_PLAY && wrap && hx == 1 && game.phase[7], "preset 8: no walls, through the edge");
		default:	check(mode == M_PLAY && pause_show, "preset 9: PAUSED");
		endcase
		if (p >= 1 && p <= 8) check(game.pr_left != 0, "the preset reached its scene before its time ran out");
		check(paused && !ap && !ffwd, "the preset's scene is frozen, the autopilot off");
		render({"preset_", 8'h30 + p[7:0], ".ppm"});
		show("preset");
	end

	// 16. the timing budget and the totals
	// the tick is the start of vertical sync: 35 lines of 800 clocks are left before the first visible line
	check(longest < 28000, "every game step ends before the picture starts (35 lines x 800 clocks)");
	$display("      longest step %0d clocks; %0d game steps, %0d frames, %0d moves; %0d fruits, %0d stars eaten, %0d ran out",
		longest, mon_steps, n_frames, n_moves, n_eat, n_star, n_star_gone);
	if (errors == 0) $display("PASS (%0d game steps)", mon_steps);
	else $display("FAIL: %0d checks failed", errors);
	$finish;
end

endmodule

`default_nettype wire
