// snake_sound.sv - Snake's sounds on the shield's buzzer: one square wave whose half-period, in 25 MHz clocks, is
// chosen once per frame: half = 25e6 / (2 * f). Short, bright jingles for a children's game.
// Effects, highest priority first: game over (four falling notes, the last one wobbling: "wah wah wah waaah"),
// the crash (a falling slide), the next level (C E G C - C), the star (C E G C, an octave up), a fruit (a quick
// "bip-bop" up), GO! (one beep).
// ***********************************************
`default_nettype none

module snake_sound (
	input		wire				clk,			// 25 MHz
	input		wire				tick,			// frame
	input		wire				mute,
	input		wire				snd_eat, snd_star, snd_level, snd_go, snd_oops, snd_over,	// one-clock pulses
	output	logic				buzz
	);

	// half-periods (25 MHz clocks) of the notes
	localparam	[16:0]	N_C5 = 17'd23889, N_E5 = 17'd18961, N_G5 = 17'd15944, N_C6 = 17'd11945,
								N_E6 = 17'd9480,  N_G6 = 17'd7972,  N_C7 = 17'd5972,
								N_G4 = 17'd31888, N_FS4 = 17'd33784, N_F4 = 17'd35817, N_E4 = 17'd37879;

	logic	[6:0]		over_t;
	logic	[5:0]		oops_t, lvl_t;
	logic	[4:0]		star_t, go_t;
	logic	[3:0]		eat_t;
	logic	[2:0]		fr;
	logic	[16:0]	half, cnt;

	wire	[5:0]		slide = 6'd45 - oops_t;									// 0..44 frames into the crash
	wire	[16:0]	oops_half = 17'd6000 + {slide, 9'd0} + {slide, 6'd0} + {slide, 4'd0} + {slide, 3'd0};	// + 600 a frame
	wire				over_gap = over_t == 7'd97 || over_t == 7'd98 || over_t == 7'd73 || over_t == 7'd74 ||
								  over_t == 7'd49 || over_t == 7'd50;			// a breath between the notes

	always @(posedge clk) begin
		if (snd_over)  over_t <= 7'd120;
		if (snd_oops)  oops_t <= 6'd45;
		if (snd_level) lvl_t  <= 6'd36;
		if (snd_star)  star_t <= 5'd24;
		if (snd_eat)   eat_t  <= 4'd8;
		if (snd_go)    go_t   <= 5'd20;
		if (tick) begin
			fr <= fr + 3'd1;
			if (over_t != 7'd0) over_t <= over_t - 7'd1;
			if (oops_t != 6'd0) oops_t <= oops_t - 6'd1;
			if (lvl_t  != 6'd0) lvl_t  <= lvl_t  - 6'd1;
			if (star_t != 5'd0) star_t <= star_t - 5'd1;
			if (eat_t  != 4'd0) eat_t  <= eat_t  - 4'd1;
			if (go_t   != 5'd0) go_t   <= go_t   - 5'd1;
			// the sound for the coming frame
			if (over_t != 7'd0)
				half <= over_gap ? 17'd0 : (over_t > 7'd96) ? N_G4 : (over_t > 7'd72) ? N_FS4 :
						  (over_t > 7'd48) ? N_F4 : (fr[2] ? N_E4 + 17'd1000 : N_E4);
			else if (oops_t != 6'd0)	half <= oops_half;
			else if (lvl_t != 6'd0)
				half <= (lvl_t > 6'd31) ? N_C5 : (lvl_t > 6'd26) ? N_E5 : (lvl_t > 6'd21) ? N_G5 :
						  (lvl_t > 6'd17) ? N_C6 : (lvl_t > 6'd15) ? 17'd0 : N_C6;
			else if (star_t != 5'd0)
				half <= (star_t > 5'd18) ? N_C6 : (star_t > 5'd12) ? N_E6 : (star_t > 5'd6) ? N_G6 : N_C7;
			else if (eat_t != 4'd0)		half <= (eat_t > 4'd4) ? N_G5 : N_C6;
			else if (go_t != 5'd0)		half <= N_C6;
			else								half <= 17'd0;
		end
		// the square wave
		if (half == 17'd0 || mute) begin cnt <= 17'd0; buzz <= 1'b0; end
		else if (cnt >= half) begin cnt <= 17'd0; buzz <= ~buzz; end
		else cnt <= cnt + 17'd1;
	end

	initial begin
		over_t = 7'd0; oops_t = 6'd0; lvl_t = 6'd0; star_t = 5'd0; eat_t = 4'd0; go_t = 5'd0; fr = 3'd0;
		half = 17'd0; cnt = 17'd0; buzz = 1'b0;
	end

endmodule

`default_nettype wire
