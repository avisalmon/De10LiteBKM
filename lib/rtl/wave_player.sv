// Wave player: plays a recorded sound from block memory (M9K) at any speed, with a volume control
//
// The memory holds LEN signed 16-bit samples, filled from FILE ($readmemh: one sample per line, in hex) when the
// FPGA is configured. `start` plays it from the beginning; it stops by itself at the end (playing = 0, silence).
// On every `tick` (one per output sample) the position moves by `rate`, a number with 16 fraction bits:
//   rate = 65536  one stored sample per tick: the recording at the speed it has when stored at the tick rate
//   rate = 32768  half speed: a recording stored at half the tick rate plays at its own pitch
//   rate * 2      an octave higher (and half as long), like a tape played faster; a semitone is * 1.0595
// Between two stored samples the output is on the straight line from one to the other (linear interpolation),
// so slow playback does not sound like steps. volume: 0 = silent .. 4095 = full scale.
// `sample` is ready 9 clocks after `tick`. FILE is found from the Quartus project folder ("assets/x.hex"); a
// testbench passes its own path. Size: 2^ADDR_W samples of 16 bits = 2^ADDR_W / 512 M9K blocks (15 -> 64).
// ***********************************************

module wave_player #(
	parameter ADDR_W = 15,
	parameter LEN = 1 << ADDR_W,				// samples in the file
	parameter FILE = "assets/wave.hex"
)(
	input								clk,
	input								tick,			// one pulse per output sample
	input								start,		// one pulse: play from the beginning
	input				[17:0]		rate,			// position step per tick, 16 fraction bits
	input				[11:0]		volume,		// 0 = silent .. 4095 = full scale
	output reg						playing = 0,
	output reg signed	[15:0]	sample = 0
	);

reg signed	[15:0]	mem [0:(1 << ADDR_W) - 1];
initial $readmemh(FILE, mem);

reg			[ADDR_W-1:0]	addr = 0;
reg signed	[15:0]			q = 0;
always @(posedge clk) q <= mem[addr];

reg			[ADDR_W+15:0]	pos = 0;				// position: sample number . 16 fraction bits
wire			[ADDR_W-1:0]	idx = pos[ADDR_W+15:16];
wire			[ADDR_W+16:0]	nxt = pos + rate;

reg			[3:0]				st = 0;
reg signed	[15:0]			a = 0, b = 0;
reg signed	[16:0]			diff = 0;
reg signed	[33:0]			slope = 0;
reg signed	[17:0]			mix = 0;
reg signed	[30:0]			scaled = 0;

always @(posedge clk) begin
	case (st)
		4'd0: if (tick) begin
				if (!playing)
					sample <= 0;
				else begin
					addr <= idx;
					st <= 4'd1;
				end
			end
		4'd1: begin addr <= idx + 1'b1; st <= 4'd2; end
		4'd2: begin a <= q; st <= 4'd3; end						// mem[idx]
		4'd3: begin b <= q; st <= 4'd4; end						// mem[idx + 1]
		4'd4: begin diff <= b - a; st <= 4'd5; end
		4'd5: begin slope <= diff * $signed({1'b0, pos[15:0]}); st <= 4'd6; end
		4'd6: begin mix <= a + $signed(slope[33:16]); st <= 4'd7; end
		4'd7: begin scaled <= mix * $signed({1'b0, volume}); st <= 4'd8; end
		default: begin
				sample <= scaled[27:12];
				st <= 4'd0;
				if (nxt[ADDR_W+16:16] >= LEN - 1) begin		// the next step needs a sample past the end
					playing <= 0;
					pos <= 0;
				end
				else
					pos <= nxt[ADDR_W+15:0];
			end
	endcase
	if (start) begin
		pos <= 0;
		playing <= 1;
	end
end

endmodule
