// snake_logic.sv - Snake: the game rules, the grid memory and the self-playing autopilot.
//
// The field is 24 x 16 cells. The grid RAM (ram_tdp, 512 x 8, address {y, x}) holds one word per cell,
// {body, out, in, seq}: out points to the next cell toward the head, in to the one toward the tail (0 right, 1 down,
// 2 left, 3 up), seq is the move number (mod 8) when the head entered the cell: the body's rainbow colour.
// The fruit and the star are registers, not cells.
// A micro-sequencer runs one game step per frame (tick): the timers, the mode, and the head's phase (256 = one cell).
// When the phase overflows, a move: the tail steps forward (unless the snake is growing), the head enters the next
// cell and eats, a new fruit (or the star) is put on a free random cell, the next direction is chosen (the player's
// queued turn or the autopilot) and the cell in front is checked: a wall or the body is a crash.
// The screen reads the grid through the RAM's second port.
// Presets (USB '0'..'9') reset everything, run a fixed scene fast, then pause, so the board and the simulation show
// the same picture.
`default_nettype none

module snake_logic (
	input		wire				clk,			// 25 MHz
	input		wire				rst_n,
	input		wire				tick,			// one pulse per frame
	input		wire				in_r, in_d, in_l, in_u,	// levels, active high
	input		wire				in_start,	// level: Start, A, B, KEY0, USB 's'
	input		wire				in_pause,	// level: Select, KEY1
	input		wire				pause_tgl,	// pulse: USB 'p'
	input		wire				ap_tgl,		// pulse: USB 'a', the autopilot on / off
	input		wire				sw_wrap,		// SW0: no walls, the snake goes through the edges
	input		wire				sw_slow,		// SW1: slow
	input		wire				preset_go,	// pulse: full reset, then run preset preset_num fast and pause
	input		wire	[3:0]		preset_num,
	input		wire	[15:0]	seed,			// a free-running count, mixed into the random numbers at a player's start
	// the screen's read port (one clock latency)
	input		wire	[8:0]		draw_addr,	// {y, x}
	output	wire	[7:0]		draw_q,
	// for the screen
	output	logic	[2:0]		mode,			// 0 title, 1 ready, 2 play, 3 oops, 4 game over
	output	logic	[9:0]		st_t,			// frames in this mode
	output	logic				paused, pause_show,
	output	logic	[7:0]		anim,			// frame count, frozen while paused
	output	logic	[4:0]		hx, tx,		// the head's and the tail's cells
	output	logic	[3:0]		hy, ty,
	output	logic	[1:0]		dir,			// where the head is going
	output	logic	[1:0]		t_out,		// where the tail is going
	output	wire	[3:0]		off,			// how far the head (and a moving tail) has gone, art pixels 0..11
	output	logic	[2:0]		t_seq,		// the tail cell's colour
	output	logic				tail_mv,		// the tail moves in this step (the snake is not growing)
	output	logic				f_on, s_on,	// the fruit, the star
	output	logic	[4:0]		f_x, s_x,
	output	logic	[3:0]		f_y, s_y,
	output	logic	[2:0]		f_kind,
	output	logic	[8:0]		s_t,			// frames the star has left
	output	logic	[5:0]		pop_t,		// the points popup: frames left, cell, value / 10 (10 = the star's 100)
	output	logic	[4:0]		pop_x,
	output	logic	[3:0]		pop_y,
	output	logic	[3:0]		pop_v,
	output	logic	[6:0]		lvl_t,		// frames "LEVEL n!" has left
	output	logic	[3:0]		level,
	output	logic	[1:0]		lives,
	output	logic	[23:0]	score, best,	// BCD
	output	logic				new_best,
	output	logic				wrap, slow,	// what the game uses (the switches, or the preset's)
	output	logic				ffwd, ap,
	output	wire				busy,
	output	logic	[8:0]		len,
	output	logic	[7:0]		n_fruit,		// fruits eaten in this game
	// sound: one-clock pulses
	output	logic				snd_eat, snd_star, snd_level, snd_go, snd_oops, snd_over
	);

	// ---------------------------------------------------------------- constants
	localparam	[2:0]	M_TITLE = 3'd0, M_READY = 3'd1, M_PLAY = 3'd2, M_OOPS = 3'd3, M_OVER = 3'd4;
	localparam	[1:0]	D_R = 2'd0, D_D = 2'd1, D_L = 2'd2, D_U = 2'd3;
	localparam	[4:0]
		U_IDLE = 5'd0,  U_FRAME = 5'd1,  U_W = 5'd2,     U_CLR = 5'd3,   U_SNK = 5'd4,
		U_MV = 5'd5,    U_MV_T = 5'd6,   U_MV_TQ = 5'd7, U_MV_H = 5'd8,  U_MV_SP = 5'd9,
		U_SPN = 5'd10,  U_SPC = 5'd11,   U_SCN = 5'd12,  U_SCC = 5'd13,  U_DIR = 5'd14,
		U_AP = 5'd15,   U_AP_C = 5'd16,  U_AP_N = 5'd17, U_AP_M = 5'd18, U_AP_SEL = 5'd19,
		U_CK = 5'd20,   U_CK_Q = 5'd21,  U_HW = 5'd22;
	localparam	[9:0]	READY_T = 10'd120, GO_T = 10'd80, OOPS_T = 10'd100, OVER_T = 10'd600, OVER_ARM = 10'd60;
	localparam	[8:0]	STAR_T = 9'd360;		// frames the star stays
	localparam	[5:0]	POP_T = 6'd40;			// frames a "+10" rises
	localparam	[6:0]	LVL_T = 7'd90;			// frames "LEVEL n!" shows
	localparam	[7:0]	SPD_DEMO = 8'd30, SPD_SLOW = 8'd12;	// phase per frame (256 = one cell)

	// ---------------------------------------------------------------- functions
	function automatic [7:0] lvl_speed(input [3:0] l);
		case (l)
		4'd0, 4'd1: lvl_speed = 8'd18;	4'd2: lvl_speed = 8'd21;	4'd3: lvl_speed = 8'd24;
		4'd4: lvl_speed = 8'd27;			4'd5: lvl_speed = 8'd30;	4'd6: lvl_speed = 8'd33;
		4'd7: lvl_speed = 8'd36;			4'd8: lvl_speed = 8'd40;	default: lvl_speed = 8'd44;
		endcase
	endfunction

	// 0 apple, 1 banana, 2 cherries, 3 orange, 4 strawberry, 5 grapes, 6 pear, 7 watermelon: rarer is worth more
	function automatic [2:0] fruit_pick(input [3:0] r);
		case (r)
		4'd0, 4'd1, 4'd2:	fruit_pick = 3'd0;
		4'd3, 4'd4, 4'd5:	fruit_pick = 3'd1;
		4'd6, 4'd7:			fruit_pick = 3'd2;
		4'd8, 4'd9:			fruit_pick = 3'd3;
		4'd10, 4'd11:		fruit_pick = 3'd4;
		4'd12, 4'd13:		fruit_pick = 3'd5;
		4'd14:				fruit_pick = 3'd6;
		default:				fruit_pick = 3'd7;
		endcase
	endfunction

	function automatic [3:0] fruit_pts(input [2:0] k);	// points / 10
		case (k)
		3'd0, 3'd1:	fruit_pts = 4'd1;
		3'd2, 3'd3:	fruit_pts = 4'd2;
		3'd4, 3'd5:	fruit_pts = 4'd3;
		3'd6:			fruit_pts = 4'd4;
		default:		fruit_pts = 4'd5;
		endcase
	endfunction

	function automatic [23:0] bcd_add(input [23:0] a, input [23:0] b);	// six BCD digits, stops at 999999
		logic	[4:0]	s;
		logic			c;
		c = 1'b0;
		bcd_add = 24'h0;
		for (int i = 0; i < 6; i++) begin
			s = {1'b0, a[4*i +: 4]} + {1'b0, b[4*i +: 4]} + {4'd0, c};
			if (s > 5'd9) begin s = s - 5'd10; c = 1'b1; end
			else c = 1'b0;
			bcd_add[4*i +: 4] = s[3:0];
		end
		if (c) bcd_add = 24'h999999;
	endfunction

	function automatic [15:0] xs16(input [15:0] x);		// xorshift (7, 9, 8): all 65535 non-zero values
		logic	[15:0]	t;
		t = x ^ (x << 7);
		t = t ^ (t >> 9);
		xs16 = t ^ (t << 8);
	endfunction

	// one cell from (x, y) toward d: {inside, y, x}; with wr the edges wrap around
	function automatic [9:0] step(input [4:0] x, input [3:0] y, input [1:0] d, input wr);
		logic			ok;
		logic	[4:0]	nx;
		logic	[3:0]	ny;
		ok = 1'b1; nx = x; ny = y;
		case (d)
		2'd0:	if (x == 5'd23) begin nx = 5'd0;  ok = wr; end else nx = x + 5'd1;
		2'd1:	if (y == 4'd15) begin ny = 4'd0;  ok = wr; end else ny = y + 4'd1;
		2'd2:	if (x == 5'd0)  begin nx = 5'd23; ok = wr; end else nx = x - 5'd1;
		default:	if (y == 4'd0)  begin ny = 4'd15; ok = wr; end else ny = y - 4'd1;
		endcase
		step = {ok, ny, nx};
	endfunction

	function automatic [5:0] mdist(input [4:0] ax, input [3:0] ay, input [4:0] bx, input [3:0] by, input wr);
		logic	[4:0]	dx, dy;
		dx = (ax > bx) ? ax - bx : bx - ax;
		dy = (ay > by) ? {1'b0, ay - by} : {1'b0, by - ay};
		if (wr && dx > 5'd12) dx = 5'd24 - dx;
		if (wr && dy > 5'd8)  dy = 5'd16 - dy;
		mdist = {1'b0, dx} + {1'b0, dy};
	endfunction

	// the autopilot's candidates: 0 straight on, 1 and 2 the two turns (their order picked at random)
	function automatic [1:0] cand_dir(input [1:0] i, input [1:0] d, input flip);
		case (i)
		2'd0:		cand_dir = d;
		2'd1:		cand_dir = flip ? d + 2'd1 : d + 2'd3;
		default:	cand_dir = flip ? d + 2'd3 : d + 2'd1;
		endcase
	endfunction

	function automatic [13:0] preset_steps(input [3:0] n);	// the longest a preset may run, in frames
		case (n)
		4'd0:		preset_steps = 14'd150;
		4'd9:		preset_steps = 14'd200;
		4'd5:		preset_steps = 14'd12000;
		default:	preset_steps = 14'd6000;
		endcase
	endfunction

	// ---------------------------------------------------------------- registers
	logic	[4:0]		ms, ret, sp_ret;		// micro-state, where a read returns, where a spawn returns
	logic	[9:0]		cc;
	logic	[7:0]		phase;
	logic	[2:0]		seq;
	logic	[1:0]		h_in;						// the head cell's in (toward the neck)
	logic	[1:0]		d_new, q0, q1, qn;		// the chosen direction; the queue of turns
	logic	[4:0]		n_x;						// the next cell (checked)
	logic	[3:0]		n_y;
	logic	[2:0]		lvl_cnt;
	logic	[1:0]		star_cnt;
	logic				star_due, tried_f, crash;
	logic	[15:0]	rng;
	logic	[3:0]		din_d, dpend;
	logic				start_d, pause_d, st_pend, pa_pend, tick_p;
	logic				pre_mode, pre_wrap, pr_pending;
	logic	[3:0]		pr_num;
	logic	[13:0]	pr_left;
	logic				sp_star;
	logic	[6:0]		sp_try;
	logic	[4:0]		sp_x, ap_cx, ap_nx;
	logic	[3:0]		sp_y, ap_cy, ap_ny;
	logic	[1:0]		ap_i, ap_k;
	logic				ap_flip;
	logic	[2:0]		ap_safe;
	logic	[8:0]		ap_free;					// 3 x 3 bits
	logic	[17:0]	ap_dist;					// 3 x 6 bits
	logic	[8:0]		a_addr;
	logic	[7:0]		a_d;
	logic				a_we;
	wire	[7:0]		a_q;

	// ---------------------------------------------------------------- the grid
	ram_tdp #(.WIDTH(8), .AW(9)) grid (
		.clk_a(clk), .addr_a(a_addr), .d_a(a_d), .we_a(a_we), .q_a(a_q),
		.clk_b(clk), .addr_b(draw_addr), .d_b(8'd0), .we_b(1'b0), .q_b(draw_q)
		);

	// ---------------------------------------------------------------- helpers
	wire				demo  = (mode == M_TITLE);
	wire	[3:0]		din   = {in_u, in_l, in_d, in_r};			// one bit per direction
	wire	[3:0]		dpend_n = dpend | (din & ~din_d);
	wire	[1:0]		dsel  = dpend[0] ? D_R : dpend[1] ? D_D : dpend[2] ? D_L : D_U;
	wire	[1:0]		qref  = (qn == 2'd0) ? dir : (qn == 2'd1) ? q0 : q1;
	wire	[9:0]		rdy_n = step(hx, hy, dsel, wrap);
	wire	[7:0]		spd   = demo ? SPD_DEMO : slow ? SPD_SLOW : lvl_speed(level);
	wire	[8:0]		ph_sum = {1'b0, phase} + {1'b0, spd};
	wire	[9:0]		ph3   = {2'b00, phase} + {1'b0, phase, 1'b0};
	assign			off   = ph3[9:6];									// phase * 12 / 256
	wire	[6:0]		r3    = {2'b00, rng[4:0]} + {1'b0, rng[4:0], 1'b0};
	wire	[4:0]		rnd_x = r3[6:2];										// 0..23
	wire	[3:0]		rnd_y = rng[8:5];
	// the spawn rules for the cell (sp_x, sp_y); near the head counts the steps the snake takes, so across a
	// wrapping edge too
	wire				near_head = mdist(sp_x, sp_y, hx, hy, wrap) <= 6'd2;
	wire				is_head = (sp_x == hx) && (sp_y == hy);
	wire				o_on  = sp_star ? f_on : s_on;					// the other item
	wire	[4:0]		o_x   = sp_star ? f_x : s_x;
	wire	[3:0]		o_y   = sp_star ? f_y : s_y;
	wire	[4:0]		sdx_o = (sp_x > o_x) ? sp_x - o_x : o_x - sp_x;
	wire	[3:0]		sdy_o = (sp_y > o_y) ? sp_y - o_y : o_y - sp_y;
	wire				near_other = o_on && (sdx_o <= 5'd1) && (sdy_o <= 4'd1);	// their pictures would overlap
	wire				on_other = o_on && (sdx_o == 5'd0) && (sdy_o == 4'd0);
	// the autopilot
	wire	[1:0]		ap_d  = cand_dir(ap_i, dir, ap_flip);
	wire	[9:0]		ap_c  = step(hx, hy, ap_d, wrap);
	wire	[9:0]		ap_n  = step(ap_cx, ap_cy, ap_k, wrap);
	wire	[4:0]		tgt_x = s_on ? s_x : f_x;
	wire	[3:0]		tgt_y = s_on ? s_y : f_y;
	wire	[5:0]		ap_dst = (s_on || f_on) ? mdist(ap_cx, ap_cy, tgt_x, tgt_y, wrap) : 6'd0;
	wire	[6:0]		ak0 = {ap_free[2:0] == 3'd0, ap_dist[5:0]};		// lower is better: no dead end, then near
	wire	[6:0]		ak1 = {ap_free[5:3] == 3'd0, ap_dist[11:6]};
	wire	[6:0]		ak2 = {ap_free[8:6] == 3'd0, ap_dist[17:12]};
	logic	[1:0]		ap_best;
	logic				ap_any;
	logic	[6:0]		ap_kb;
	always_comb begin
		ap_best = 2'd0; ap_any = ap_safe[0]; ap_kb = ak0;
		if (ap_safe[1] && (!ap_any || ak1 < ap_kb)) begin ap_best = 2'd1; ap_any = 1'b1; ap_kb = ak1; end
		if (ap_safe[2] && (!ap_any || ak2 < ap_kb)) begin ap_best = 2'd2; ap_any = 1'b1; ap_kb = ak2; end
	end
	// the move
	wire	[9:0]		ck_n  = step(hx, hy, d_new, wrap);
	wire	[9:0]		t_nxt = step(tx, ty, t_out, 1'b1);				// the body may have wrapped: the tail follows
	wire				eat_f = f_on && (n_x == f_x) && (n_y == f_y);
	wire				eat_s = s_on && (n_x == s_x) && (n_y == s_y);
	// the preset's last frame
	logic				pr_hit;
	always_comb begin
		case (pr_num)
		4'd1:		pr_hit = (mode == M_READY) && (st_t == 10'd30);
		4'd2:		pr_hit = (mode == M_PLAY) && (n_fruit >= 8'd2) && (pop_t == 6'd30);
		4'd3:		pr_hit = s_on && (s_t == 9'd320);
		4'd4:		pr_hit = (level == 4'd2) && (lvl_t == 7'd60);
		4'd5:		pr_hit = (mode == M_PLAY) && (len >= 9'd20);
		4'd6:		pr_hit = (mode == M_OOPS) && (st_t == 10'd20);
		4'd7:		pr_hit = (mode == M_OVER) && (st_t == 10'd70);
		4'd8:		pr_hit = (mode == M_PLAY) && (hx == 5'd1) && phase[7];
		default:	pr_hit = 1'b0;
		endcase
	end
	assign busy = (ms != U_IDLE);

	// ---------------------------------------------------------------- tasks (called from the one always block)
	task automatic full_reset(input pend, input [3:0] num);
		ms <= U_CLR; ret <= U_IDLE; sp_ret <= U_IDLE; cc <= 10'd0;
		mode <= M_TITLE; st_t <= 10'd0; paused <= 1'b0; pause_show <= 1'b0; anim <= 8'd0;
		ffwd <= 1'b0; ap <= 1'b0; pr_pending <= pend; pr_num <= num; pr_left <= 14'd0;
		pre_mode <= pend; pre_wrap <= pend && (num == 4'd8);
		rng <= 16'hACE1;
		hx <= 5'd7; hy <= 4'd8; dir <= D_R; h_in <= D_L; tx <= 5'd4; ty <= 4'd8; t_out <= D_R; t_seq <= 3'd0;
		tail_mv <= 1'b1; seq <= 3'd3; phase <= 8'd0; len <= 9'd4; n_x <= 5'd8; n_y <= 4'd8;
		d_new <= D_R; q0 <= D_R; q1 <= D_R; qn <= 2'd0;
		f_on <= 1'b0; f_x <= 5'd0; f_y <= 4'd0; f_kind <= 3'd0;
		s_on <= 1'b0; s_x <= 5'd0; s_y <= 4'd0; s_t <= 9'd0;
		pop_t <= 6'd0; pop_x <= 5'd0; pop_y <= 4'd0; pop_v <= 4'd0; lvl_t <= 7'd0;
		level <= 4'd1; lives <= 2'd3; lvl_cnt <= 3'd0; star_cnt <= 2'd0; star_due <= 1'b0; n_fruit <= 8'd0;
		score <= 24'h0; best <= 24'h0; new_best <= 1'b0; tried_f <= 1'b0; crash <= 1'b0;
		din_d <= 4'hF; dpend <= 4'd0; start_d <= 1'b1; pause_d <= 1'b1; st_pend <= 1'b0; pa_pend <= 1'b0;
		tick_p <= 1'b0;
		sp_star <= 1'b0; sp_try <= 7'd0; sp_x <= 5'd0; sp_y <= 4'd0;
		ap_i <= 2'd0; ap_k <= 2'd0; ap_flip <= 1'b0; ap_safe <= 3'd0; ap_free <= 9'd0; ap_dist <= 18'd0;
		ap_cx <= 5'd0; ap_cy <= 4'd0; ap_nx <= 5'd0; ap_ny <= 4'd0;
		a_addr <= 9'd0; a_d <= 8'd0;
	endtask

	task automatic new_game(input user);	// score, level, lives; then a cleared field and a new snake
		score <= 24'h0; level <= 4'd1; lives <= 2'd3; lvl_cnt <= 3'd0; star_cnt <= 2'd0; n_fruit <= 8'd0;
		new_best <= 1'b0; lvl_t <= 7'd0; mode <= M_READY; st_t <= 10'd0;
		if (user) begin
			pre_mode <= 1'b0;
			rng <= ((rng ^ seed) == 16'd0) ? 16'hACE1 : (rng ^ seed);
		end
		cc <= 10'd0; ms <= U_CLR;
	endtask

	task automatic spawn(input star, input [4:0] r);	// put the fruit (or the star) on a free cell, then go to r
		sp_star <= star; sp_try <= 7'd0; sp_ret <= r; ms <= U_SPN;
	endtask

	task automatic place(input [4:0] x, input [3:0] y);
		if (sp_star) begin s_on <= 1'b1; s_x <= x; s_y <= y; s_t <= STAR_T; end
		else begin f_on <= 1'b1; f_x <= x; f_y <= y; f_kind <= fruit_pick(rng[15:12]); end
		ms <= sp_ret;
	endtask

	task automatic ap_next();		// the autopilot's next candidate, or its choice
		if (ap_i == 2'd2) ms <= U_AP_SEL;
		else begin ap_i <= ap_i + 2'd1; ms <= U_AP; end
	endtask

	// ---------------------------------------------------------------- the micro-sequencer
	always @(posedge clk) begin
		a_we <= 1'b0;
		snd_eat <= 1'b0; snd_star <= 1'b0; snd_level <= 1'b0; snd_go <= 1'b0; snd_oops <= 1'b0; snd_over <= 1'b0;
		wrap <= pre_mode ? pre_wrap : sw_wrap;
		slow <= pre_mode ? 1'b0 : sw_slow;
		if (!rst_n) full_reset(1'b0, 4'd0);
		else if (preset_go) full_reset(1'b1, preset_num);
		else begin
			// the inputs: their edges wait in flags until the sequencer is idle
			din_d <= din; start_d <= in_start; pause_d <= in_pause;
			dpend <= ffwd ? 4'd0 : dpend_n;
			if (in_start && !start_d && !ffwd) st_pend <= 1'b1;
			if (((in_pause && !pause_d) || pause_tgl) && !ffwd) pa_pend <= 1'b1;
			if (ap_tgl && !ffwd) ap <= ~ap;
			if (tick) tick_p <= 1'b1;
			case (ms)
			// ------------------------------------------------ between frames: the player's inputs
			U_IDLE: begin
				if (pr_pending) begin		// a preset: its game starts (preset 0 keeps the title)
					pr_pending <= 1'b0; ffwd <= 1'b1; pr_left <= preset_steps(pr_num);
					ap <= (pr_num == 4'd2) || (pr_num == 4'd3) || (pr_num == 4'd4) || (pr_num == 4'd5) ||
						  (pr_num == 4'd7) || (pr_num == 4'd9);
					if (pr_num != 4'd0) new_game(1'b0);
					if (pr_num == 4'd7) lives <= 2'd1;
				end else if (ffwd && (pr_left == 14'd0 || pr_hit)) begin	// the preset's scene: freeze it
					ffwd <= 1'b0; paused <= 1'b1; pause_show <= (pr_num == 4'd9); ap <= 1'b0; tick_p <= 1'b0;
				end else if (ffwd || (tick_p && !paused)) begin
					tick_p <= 1'b0; ms <= U_FRAME;
				end else begin
					if (paused) tick_p <= 1'b0;
					if (st_pend) begin
						st_pend <= 1'b0;
						if (paused) begin paused <= 1'b0; pause_show <= 1'b0; end
						else if (mode == M_TITLE || (mode == M_OVER && st_t >= OVER_ARM)) new_game(1'b1);
					end else if (pa_pend) begin
						pa_pend <= 1'b0;
						if (mode == M_READY || mode == M_PLAY) begin paused <= ~paused; pause_show <= ~paused; end
					end else if (dpend != 4'd0) begin
						dpend <= dpend_n & ~(4'b0001 << dsel);
						if (!paused && !ap) begin
							if (mode == M_READY) begin		// before the start: turn the head on the spot
								if (dsel != h_in && rdy_n[9]) begin
									dir <= dsel; n_x <= rdy_n[4:0]; n_y <= rdy_n[8:5];
									a_addr <= {hy, hx}; a_d <= {1'b1, dsel, h_in, seq}; a_we <= 1'b1;
								end
							end else if (mode == M_PLAY && qn != 2'd2 && dsel[0] != qref[0]) begin	// a turn
								if (qn == 2'd0) q0 <= dsel; else q1 <= dsel;
								qn <= qn + 2'd1;
							end
						end
					end
				end
			end

			// ------------------------------------------------ one frame of the game
			U_FRAME: begin
				ms <= U_IDLE;
				anim <= anim + 8'd1;
				rng <= xs16(rng);
				if (ffwd) pr_left <= pr_left - 14'd1;
				if (st_t != 10'h3FF) st_t <= st_t + 10'd1;
				if (pop_t != 6'd0) pop_t <= pop_t - 6'd1;
				if (lvl_t != 7'd0) lvl_t <= lvl_t - 7'd1;
				if (s_on) begin						// STAR_T frames, then it goes
					s_t <= s_t - 9'd1;
					if (s_t == 9'd1) s_on <= 1'b0;
				end
				if (ffwd && pr_num == 4'd7 && n_fruit >= 8'd3) ap <= 1'b0;	// preset 7: let it crash
				case (mode)
				M_TITLE, M_PLAY: begin
					phase <= ph_sum[7:0];
					if (ph_sum[8]) begin tried_f <= 1'b0; crash <= 1'b0; ms <= U_MV; end
				end
				M_READY: begin
					if (st_t == GO_T) snd_go <= 1'b1;
					if (st_t == READY_T - 10'd1) begin mode <= M_PLAY; st_t <= 10'd0; end
				end
				M_OOPS: if (st_t == OOPS_T - 10'd1) begin
					st_t <= 10'd0;
					if (lives == 2'd0) begin
						mode <= M_OVER; snd_over <= 1'b1;
						if (score > best) begin best <= score; new_best <= 1'b1; end
					end else begin
						mode <= M_READY; cc <= 10'd0; ms <= U_CLR;		// a new snake
					end
				end
				default: if (st_t == OVER_T - 10'd1) begin		// game over: back to the title
					mode <= M_TITLE; st_t <= 10'd0; lives <= 2'd3; level <= 4'd1; cc <= 10'd0; ms <= U_CLR;
				end
				endcase
			end

			// ------------------------------------------------ a read: the address was set, a_q is valid in ret
			U_W: ms <= ret;

			// ------------------------------------------------ a new field: clear all cells, then the snake
			U_CLR: begin
				a_addr <= cc[8:0]; a_d <= 8'd0; a_we <= 1'b1;
				if (cc == 10'd511) begin cc <= 10'd0; ms <= U_SNK; end
				else cc <= cc + 10'd1;
			end
			U_SNK: begin		// four cells (4..7, 8), head on the right, going right
				a_addr <= {4'd8, 5'd4 + cc[4:0]}; a_d <= {1'b1, D_R, D_L, cc[2:0]}; a_we <= 1'b1;
				if (cc == 10'd3) begin
					cc <= 10'd0;
					hx <= 5'd7; hy <= 4'd8; dir <= D_R; h_in <= D_L; tx <= 5'd4; ty <= 4'd8; t_out <= D_R;
					t_seq <= 3'd0; seq <= 3'd3; tail_mv <= 1'b1; len <= 9'd4; phase <= 8'd0;
					qn <= 2'd0; n_x <= 5'd8; n_y <= 4'd8; d_new <= D_R;
					f_on <= 1'b0; s_on <= 1'b0; star_due <= 1'b0; pop_t <= 6'd0;
					spawn(1'b0, U_IDLE);
				end else cc <= cc + 10'd1;
			end

			// ------------------------------------------------ the move: the tail first
			U_MV: begin
				if (tail_mv) begin
					a_addr <= {ty, tx}; a_d <= 8'd0; a_we <= 1'b1;
					tx <= t_nxt[4:0]; ty <= t_nxt[8:5];
					ms <= U_MV_T;
				end else ms <= U_MV_H;
			end
			U_MV_T: begin a_addr <= {ty, tx}; ret <= U_MV_TQ; ms <= U_W; end
			U_MV_TQ: begin t_out <= a_q[6:5]; t_seq <= a_q[2:0]; ms <= U_MV_H; end
			// the head enters the next cell, and eats
			U_MV_H: begin
				hx <= n_x; hy <= n_y; seq <= seq + 3'd1; h_in <= dir ^ 2'd2;
				a_addr <= {n_y, n_x}; a_d <= {1'b1, dir, dir ^ 2'd2, seq + 3'd1}; a_we <= 1'b1;
				if (!tail_mv) len <= len + 9'd1;			// the tail stayed: one cell longer
				tail_mv <= !eat_f;							// a fruit: the tail waits one move

				if (eat_f) begin
					f_on <= 1'b0;
					if (!demo) begin
						score <= bcd_add(score, {16'h0000, fruit_pts(f_kind), 4'h0});
						pop_t <= POP_T; pop_x <= n_x; pop_y <= n_y; pop_v <= fruit_pts(f_kind);
						snd_eat <= 1'b1;
						if (n_fruit != 8'hFF) n_fruit <= n_fruit + 8'd1;
						if (lvl_cnt == 3'd4) begin			// every 5 fruits: faster
							lvl_cnt <= 3'd0;
							if (level != 4'd9) begin level <= level + 4'd1; lvl_t <= LVL_T; snd_level <= 1'b1; end
						end else lvl_cnt <= lvl_cnt + 3'd1;
						star_cnt <= star_cnt + 2'd1;			// every 4 fruits: a star
						if (star_cnt == 2'd3 && !s_on) star_due <= 1'b1;
					end
				end else if (eat_s) begin
					s_on <= 1'b0;
					score <= bcd_add(score, 24'h000100);
					pop_t <= POP_T; pop_x <= n_x; pop_y <= n_y; pop_v <= 4'd10;
					snd_star <= 1'b1;
				end
				ms <= U_MV_SP;
			end
			U_MV_SP: begin			// a new fruit, the star, then the next direction
				if (!f_on && !tried_f) begin tried_f <= 1'b1; spawn(1'b0, U_MV_SP); end
				else if (star_due) begin star_due <= 1'b0; spawn(1'b1, U_MV_SP); end
				else ms <= U_DIR;
			end

			// ------------------------------------------------ put an item on a free cell
			U_SPN: begin			// up to 64 random cells away from the head and the other item
				if (sp_try == 7'd64) begin cc <= 10'd0; ms <= U_SCN; end
				else begin
					rng <= xs16(rng); sp_try <= sp_try + 7'd1;
					sp_x <= rnd_x; sp_y <= rnd_y;
					a_addr <= {rnd_y, rnd_x}; ret <= U_SPC; ms <= U_W;
				end
			end
			U_SPC: begin
				if (!a_q[7] && !near_head && !near_other) place(sp_x, sp_y);
				else ms <= U_SPN;
			end
			U_SCN: begin			// a crowded field: the first free cell
				if (cc[9]) ms <= sp_ret;
				else if (cc[4:0] >= 5'd24) cc <= cc + 10'd8;
				else begin
					sp_x <= cc[4:0]; sp_y <= cc[8:5];
					a_addr <= cc[8:0]; ret <= U_SCC; ms <= U_W;
					cc <= cc + 10'd1;
				end
			end
			U_SCC: begin
				if (!a_q[7] && !is_head && !on_other) place(sp_x, sp_y);
				else ms <= U_SCN;
			end

			// ------------------------------------------------ the next direction
			U_DIR: begin
				if (ap || demo) begin		// the autopilot steers: turns the player queued before it are dropped
					ap_i <= 2'd0; ap_safe <= 3'd0; ap_flip <= rng[9]; qn <= 2'd0; ms <= U_AP;
				end else begin
					if (qn != 2'd0) begin d_new <= q0; q0 <= q1; qn <= qn - 2'd1; end
					else d_new <= dir;
					ms <= U_CK;
				end
			end
			// the autopilot: of the safe cells (straight on, the turns), the one that is not a dead end and is
			// nearest to the star or the fruit
			U_AP: begin
				ap_cx <= ap_c[4:0]; ap_cy <= ap_c[8:5];
				if (!ap_c[9]) ap_next();
				else begin a_addr <= ap_c[8:0]; ret <= U_AP_C; ms <= U_W; end
			end
			U_AP_C: begin
				if (!a_q[7] || (ap_cx == tx && ap_cy == ty && tail_mv)) begin
					ap_safe[ap_i] <= 1'b1;
					ap_dist[6*ap_i +: 6] <= ap_dst;
					ap_free[3*ap_i +: 3] <= 3'd0;
					ap_k <= 2'd0; ms <= U_AP_N;
				end else ap_next();
			end
			U_AP_N: begin			// its neighbour ap_k
				ap_nx <= ap_n[4:0]; ap_ny <= ap_n[8:5];
				if (ap_n[9]) begin a_addr <= ap_n[8:0]; ret <= U_AP_M; ms <= U_W; end
				else if (ap_k == 2'd3) ap_next();
				else ap_k <= ap_k + 2'd1;
			end
			U_AP_M: begin
				if (!a_q[7] || (ap_nx == tx && ap_ny == ty)) ap_free[3*ap_i +: 3] <= ap_free[3*ap_i +: 3] + 3'd1;
				if (ap_k == 2'd3) ap_next();
				else begin ap_k <= ap_k + 2'd1; ms <= U_AP_N; end
			end
			U_AP_SEL: begin
				d_new <= ap_any ? cand_dir(ap_best, dir, ap_flip) : dir;	// trapped: straight on
				ms <= U_CK;
			end

			// ------------------------------------------------ the cell in front: a wall or the body is a crash
			U_CK: begin
				n_x <= ck_n[4:0]; n_y <= ck_n[8:5];
				if (!ck_n[9]) begin crash <= 1'b1; ms <= U_HW; end
				else begin a_addr <= ck_n[8:0]; ret <= U_CK_Q; ms <= U_W; end
			end
			U_CK_Q: begin
				if (a_q[7] && !(n_x == tx && n_y == ty && tail_mv)) crash <= 1'b1;
				ms <= U_HW;
			end
			U_HW: begin				// the head cell points to where it goes
				a_addr <= {hy, hx}; a_d <= {1'b1, d_new, h_in, seq}; a_we <= 1'b1;
				dir <= d_new; ms <= U_IDLE;
				if (crash) begin
					if (demo) begin cc <= 10'd0; ms <= U_CLR; end		// the title's snake starts again
					else begin
						lives <= lives - 2'd1; mode <= M_OOPS; st_t <= 10'd0; phase <= 8'd0; snd_oops <= 1'b1;
					end
				end
			end
			default: ms <= U_IDLE;
			endcase
		end
	end
endmodule

`default_nettype wire
