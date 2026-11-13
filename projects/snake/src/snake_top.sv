// Snake on the DE10-Lite with the LCD / game-pad shield
//
// Play: the joystick turns the snake, Start (or A, B, KEY0) starts and resumes, Select (or KEY1) pauses.
// Eat the fruits (rarer fruits are worth more), catch the star before it goes (100 points), don't bite yourself.
// Every 5 fruits: the next level, faster. Three hearts.
// Switches, read all the time: SW0 up = no walls (the snake goes through the edges, the hedge becomes a flowerbed);
// SW1 up = slow. The presets ignore them, so the board and the simulation draw the same frames.
// Sound on the shield's buzzer; the shield's status LED lights while the star is out.
// 7-segment: the score. LEDs: LEDR2..0 one per heart; LEDR7 fast-forward, LEDR8 paused, LEDR9 autopilot.
// Over USB (scripts/de10.py send): l r u d turn, s start, p pause, a autopilot, m mute,
// 0..9 run a preset (a reset, then a fast-forward to a known moment, then a pause); '?' status and 'F' screen
// capture come from lib debug_link (scripts/de10.py screen).
// ***********************************************
`default_nettype none

module snake_top (
	input		wire				MAX10_CLK1_50,
	input		wire	[1:0]		KEY,
	input		wire	[9:0]		SW,
	output	logic	[9:0]		LEDR,
	output	logic	[7:0]		HEX0,
	output	logic	[7:0]		HEX1,
	output	logic	[7:0]		HEX2,
	output	logic	[7:0]		HEX3,
	output	logic	[7:0]		HEX4,
	output	logic	[7:0]		HEX5,
	output	logic	[3:0]		VGA_R,
	output	logic	[3:0]		VGA_G,
	output	logic	[3:0]		VGA_B,
	output	logic				VGA_HS,
	output	logic				VGA_VS,
	output	logic	[15:0]	ARDUINO_IO
	);

wire				clk_25, clk_50, clk_100, locked;
wire	[31:0]	pxl_x, pxl_y;
wire	[11:0]	rgb;
wire	[7:0]		lcd_db;
wire				lcd_reset, lcd_wr, lcd_d_c, lcd_rd;

pll25 pll(.areset(1'b0), .inclk0(MAX10_CLK1_50), .c0(clk_25), .c1(clk_50), .c2(clk_100), .locked(locked));

Screens_dispaly screens(
	.clk_25(clk_25), .clk_100(clk_100), .Red_level(rgb[11:8]), .Green_level(rgb[7:4]), .Blue_level(rgb[3:0]),
	.pxl_x(pxl_x), .pxl_y(pxl_y),
	.Red(VGA_R), .Green(VGA_G), .Blue(VGA_B), .h_sync(VGA_HS), .v_sync(VGA_VS),
	.lcd_db(lcd_db), .lcd_reset(lcd_reset), .lcd_wr(lcd_wr), .lcd_d_c(lcd_d_c), .lcd_rd(lcd_rd));

// ---- reset: the game starts (and clears its grid) only once the PLL is locked
logic	[1:0]		rst_s;
always @(posedge clk_25 or negedge locked)
	if (!locked) rst_s <= 2'b00;
	else         rst_s <= {rst_s[0], 1'b1};
wire				rst_n = rst_s[1];

// ---- game pad (50 MHz, the ADC needs it), debounced, then into the 25 MHz game domain
wire	[11:0]	a0, a1, a2, a3, a4, wheel;
wire				A, B, Select, Start, Right, Left, Up, Down;
gamepad pad(.clk(clk_50), .a0(a0), .a1(a1), .a2(a2), .a3(a3), .a4(a4), .wheel(wheel),
	.A(A), .B(B), .Select(Select), .Start(Start), .Right(Right), .Left(Left), .Up(Up), .Down(Down));
wire	[7:0]		btn50;
debounce #(.N(8), .STEADY(250_000)) deb(.clk(clk_50), .in({Left, Right, Up, Down, Start, Select, B, A}), .out(btn50));
logic	[7:0]		btn_m, btn;			// {Left, Right, Up, Down, Start, Select, B, A}
logic	[1:0]		key_m, key_s;
logic	[9:0]		sw_m, sw_s;			// the switches move at any time: two flip-flops, like the keys
always @(posedge clk_25) begin
	btn_m <= btn50; btn <= btn_m;
	key_m <= ~KEY;  key_s <= key_m;
	sw_m  <= SW; sw_s <= sw_m;
end

// ---- frame tick: the start of vertical sync, inside the blanking time
logic				vs_d;
always @(posedge clk_25) vs_d <= VGA_VS;
wire				tick = vs_d && !VGA_VS;
logic	[15:0]	frame_n, seed_n;
always @(posedge clk_25) begin
	if (tick) frame_n <= frame_n + 16'd1;
	seed_n <= seed_n + 16'd1;			// free running: when the player presses Start is the random seed
end

// ---- commands over USB: l r u d s p a m, 0..9; each "press" is held for a few frames so the game sees it
wire	[7:0]		rx_data;
wire				rx_valid;
logic	[3:0]		u_dir;				// {u, l, d, r}: the joystick direction still held
logic	[2:0]		u_dir_t;				// frames still held
logic	[1:0]		u_start;
logic				u_pause, u_ap, u_preset, muted;
logic	[3:0]		u_num;
always @(posedge clk_25) begin
	u_pause <= 1'b0; u_ap <= 1'b0; u_preset <= 1'b0;
	if (tick) begin
		if (u_dir_t != 3'd0) u_dir_t <= u_dir_t - 3'd1;
		else u_dir <= 4'd0;
		if (u_start != 2'd0) u_start <= u_start - 2'd1;
	end
	if (rx_valid)
		case (rx_data)
			"r": begin u_dir <= 4'b0001; u_dir_t <= 3'd4; end
			"d": begin u_dir <= 4'b0010; u_dir_t <= 3'd4; end
			"l": begin u_dir <= 4'b0100; u_dir_t <= 3'd4; end
			"u": begin u_dir <= 4'b1000; u_dir_t <= 3'd4; end
			"s": u_start <= 2'd2;
			"p": u_pause <= 1'b1;
			"a": u_ap <= 1'b1;
			"m": muted <= ~muted;
			"0", "1", "2", "3", "4", "5", "6", "7", "8", "9": begin u_preset <= 1'b1; u_num <= rx_data[3:0]; end
			default: ;
		endcase
end
initial begin
	u_dir = 4'd0; u_dir_t = 3'd0; u_start = 2'd0; u_pause = 1'b0; u_ap = 1'b0; u_preset = 1'b0; muted = 1'b0;
	u_num = 4'd0; frame_n = 16'd0; seed_n = 16'd0;
end

// ---- the game
wire	[8:0]		draw_addr;
wire	[7:0]		draw_q;
wire	[2:0]		mode;
wire	[9:0]		st_t;
wire				paused, pause_show, tail_mv, f_on, s_on, new_best, wrap, ffwd, ap;
wire	[7:0]		anim;
wire	[4:0]		hx, tx, f_x, s_x, pop_x;
wire	[3:0]		hy, ty, f_y, s_y, pop_y, pop_v, off, level;
wire	[1:0]		dir, lives;
wire	[2:0]		f_kind;
wire	[8:0]		s_t;
wire	[5:0]		pop_t;
wire	[6:0]		lvl_t;
wire	[23:0]	score, best;
wire				snd_eat, snd_star, snd_level, snd_go, snd_oops, snd_over;

snake_logic game(.clk(clk_25), .rst_n(rst_n), .tick(tick),
	.in_r(btn[6] | u_dir[0]), .in_d(btn[4] | u_dir[1]), .in_l(btn[7] | u_dir[2]), .in_u(btn[5] | u_dir[3]),
	.in_start(btn[3] | btn[1] | btn[0] | key_s[0] | (u_start != 2'd0)), .in_pause(btn[2] | key_s[1]),
	.pause_tgl(u_pause), .ap_tgl(u_ap), .sw_wrap(sw_s[0]), .sw_slow(sw_s[1]),
	.preset_go(u_preset), .preset_num(u_num), .seed(seed_n),
	.draw_addr(draw_addr), .draw_q(draw_q),
	.mode(mode), .st_t(st_t), .paused(paused), .pause_show(pause_show), .anim(anim),
	.hx(hx), .tx(tx), .hy(hy), .ty(ty), .dir(dir), .t_out(), .off(off), .t_seq(), .tail_mv(tail_mv),
	.f_on(f_on), .s_on(s_on), .f_x(f_x), .s_x(s_x), .f_y(f_y), .s_y(s_y), .f_kind(f_kind), .s_t(s_t),
	.pop_t(pop_t), .pop_x(pop_x), .pop_y(pop_y), .pop_v(pop_v), .lvl_t(lvl_t), .level(level), .lives(lives),
	.score(score), .best(best), .new_best(new_best), .wrap(wrap), .slow(), .ffwd(ffwd), .ap(ap), .busy(),
	.len(), .n_fruit(),
	.snd_eat(snd_eat), .snd_star(snd_star), .snd_level(snd_level), .snd_go(snd_go), .snd_oops(snd_oops),
	.snd_over(snd_over));

snake_draw draw(.pxl_x(pxl_x), .pxl_y(pxl_y), .draw_addr(draw_addr), .draw_q(draw_q),
	.mode(mode), .st_t(st_t), .pause_show(pause_show), .anim(anim),
	.hx(hx), .tx(tx), .hy(hy), .ty(ty), .dir(dir), .off(off), .tail_mv(tail_mv),
	.f_on(f_on), .s_on(s_on), .f_x(f_x), .s_x(s_x), .f_y(f_y), .s_y(s_y), .f_kind(f_kind), .s_t(s_t),
	.pop_t(pop_t), .pop_x(pop_x), .pop_y(pop_y), .pop_v(pop_v), .lvl_t(lvl_t), .level(level), .lives(lives),
	.score(score), .best(best), .new_best(new_best), .wrap(wrap), .rgb(rgb));

// ---- sound, LEDs, 7-segment
wire				buzz;
snake_sound sound(.clk(clk_25), .tick(tick), .mute(muted | ffwd | paused),
	.snd_eat(snd_eat), .snd_star(snd_star), .snd_level(snd_level), .snd_go(snd_go), .snd_oops(snd_oops),
	.snd_over(snd_over), .buzz(buzz));
assign ARDUINO_IO = {2'b00, s_on, buzz, lcd_rd, lcd_d_c, lcd_wr, lcd_reset, lcd_db};

assign LEDR = {ap, paused, ffwd, 4'b0000, lives == 2'd3, lives >= 2'd2, lives != 2'd0};	// one LED per heart

wire	[7:0]		seg [0:5];
genvar gi;
generate
	for (gi = 0; gi < 6; gi = gi + 1) begin : digits
		wire	[7:0]	s;
		seven_segment dec(.in_hex(score[4*gi +: 4]), .out_to_ss(s));
		assign seg[gi] = (gi > 0 && score[23:4*gi] == 0) ? 8'hFF : s;		// blank leading zeros
	end
endgenerate
assign {HEX5, HEX4, HEX3, HEX2, HEX1, HEX0} = {seg[5], seg[4], seg[3], seg[2], seg[1], seg[0]};

// ---- USB: the debug link (status '?', screen 'F') on the JTAG UART; our letters are read from the same stream
wire	[7:0]		tx_data;
wire				tx_valid, tx_ready;
debug_link #(.STEP(2)) debug(
	.clk(clk_25), .resetN(1'b1), .pxl_x(pxl_x), .pxl_y(pxl_y), .rgb({VGA_R, VGA_G, VGA_B}),
	.buttons(btn), .key_pressed(key_s), .SW(sw_s), .wheel(wheel), .frame(frame_n),
	.tx_data(tx_data), .tx_valid(tx_valid), .tx_ready(tx_ready), .rx_data(rx_data), .rx_valid(rx_valid), .beep());
jtag_uart uart(.clk(clk_25), .resetN(1'b1), .tx_data(tx_data), .tx_valid(tx_valid), .tx_ready(tx_ready),
	.rx_data(rx_data), .rx_valid(rx_valid));

endmodule

`default_nettype wire
