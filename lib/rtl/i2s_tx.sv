// I2S transmitter for a digital-input speaker amplifier (MAX98357A breakout: LRC, BCLK, DIN, SD)
//
// Give it signed 16-bit samples; it sends each one on both channels (left and right), so the amplifier plays it
// whatever channel its SD pin selects. `sample_tick` pulses for one clock when `sample` was just taken: put the
// next sample on the input any time before the next pulse (one pulse per audio sample).
// Standard I2S: LRC low = left; LRC and DIN change on the falling edge of BCLK, the amplifier samples on the
// rising edge; the MSB comes one BCLK after LRC changes; 32 BCLKs per channel (16 data bits, then zeros).
// No master clock is needed: the MAX98357A locks to BCLK.
//
// BCLK = clk / (2 * DIV), sample rate = BCLK / 64.
//   DIV = 8 at 50 MHz -> BCLK 3.125 MHz, 48,828 samples per second (the default)
//   DIV = 4 at 25 MHz -> the same
// enable = 0 pulls SD low (the amplifier shuts down, silent, microamps) and stops the clocks.
// Wiring on the DE10-Lite's 40-pin header (3.3 V, never 5 V on a GPIO pin):
//   pin 29 3.3 V -> Vin, pin 30 GND -> GND, pin 31 GPIO[26] -> LRC, pin 32 GPIO[27] -> BCLK,
//   pin 33 GPIO[28] -> DIN, pin 34 GPIO[29] -> SD; GAIN stays unconnected (9 dB).
// ***********************************************

module i2s_tx #(
	parameter DIV = 8
)(
	input						clk,					// BCLK = clk / (2 * DIV)
	input						enable,				// 0: amplifier shut down, clocks stopped
	input	signed	[15:0]	sample,				// the next audio sample
	output reg				sample_tick = 0,	// one clock: sample was taken, give the next
	output reg				i2s_lrc = 1,		// to the amplifier's LRC: low = left channel
	output reg				i2s_bclk = 0,		// to BCLK: the bit clock
	output reg				i2s_din = 0,		// to DIN: the bits, MSB first
	output reg				i2s_sd = 0			// to SD: high = play, low = shut down
	);

localparam DW = (DIV > 1) ? $clog2(DIV) : 1;

reg	[DW-1:0]	div = 0;
reg	[5:0]		bitn = 6'd63;			// position in the 64-BCLK frame, counted on falling edges
reg	[15:0]	hold = 0;

wire	[5:0]		nxt = bitn + 6'd1;
wire	[4:0]		pos = nxt[4:0];		// position in the channel: 0 = the bit before the MSB
wire	[15:0]	word = (nxt == 6'd0) ? sample : hold;

always @(posedge clk) begin
	sample_tick <= 0;
	i2s_sd <= enable;
	if (!enable) begin
		div <= 0;
		bitn <= 6'd63;
		i2s_bclk <= 0;
		i2s_lrc <= 1;
		i2s_din <= 0;
	end
	else if (div != DIV - 1)
		div <= div + 1'b1;
	else begin
		div <= 0;
		i2s_bclk <= !i2s_bclk;
		if (i2s_bclk) begin				// falling edge: LRC and DIN move here
			bitn <= nxt;
			i2s_lrc <= nxt[5];
			i2s_din <= (pos >= 5'd1 && pos <= 5'd16) ? word[5'd16 - pos] : 1'b0;
			if (nxt == 6'd0) begin
				hold <= sample;
				sample_tick <= 1;
			end
		end
	end
end

endmodule
