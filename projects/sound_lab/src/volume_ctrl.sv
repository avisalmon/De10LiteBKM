// The volume: three switches, eight levels in 6 dB steps, changed smoothly
//
// level 0 = off, 7 = full scale; each step down halves the height of the wave (6 dB), which the ear hears as
// one even step: 0, 64, 128, 256, 512, 1024, 2048, 4095. The output does not jump to a new level: on every
// `tick` it moves at most 16 toward it (full range in 5 ms), so flipping a switch does not click.
// (The first version read the shield's wheel; switches work on a board without the shield.)
// ***********************************************

module volume_ctrl (
	input						clk,					// the design's clock
	input						tick,					// one pulse per audio sample
	input			[2:0]		level,				// the switches: 0 = off .. 7 = full
	output reg				on = 0,				// 0 when the level is 0 and the volume has reached 0
	output reg	[11:0]	volume = 0			// for the sound sources: 0 = silent .. 4095
	);

reg	[2:0]		l1 = 0, l2 = 0;				// the switches through two registers
wire	[11:0]	target = (l2 == 3'd0) ? 12'd0 : (l2 == 3'd7) ? 12'd4095 : (12'd32 << l2);
wire	[11:0]	up = target - volume, down = volume - target;

always @(posedge clk) begin
	l1 <= level;
	l2 <= l1;
	if (tick) begin
		if (volume < target) volume <= volume + ((up > 12'd16) ? 12'd16 : up);
		if (volume > target) volume <= volume - ((down > 12'd16) ? 12'd16 : down);
	end
	on <= (l2 != 3'd0) || (volume != 12'd0);
end

endmodule
