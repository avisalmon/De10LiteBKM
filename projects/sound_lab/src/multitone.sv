// The multitone: 127 tones at once, the mic analyzer's sound in the ALL mode
//
// 1024 samples from a file in block memory (assets/multitone.hex), one per tick, round and round. One turn is
// exactly one FFT window of the analyzer, so each tone has a whole number of cycles in it: the 127 odd bins
// 3..255 (143 Hz .. 12.2 kHz, 95.4 Hz apart), all the same size, and nothing between them (the worst other bin
// is 94 dB down). The even bins stay free: whatever the microphone hears there is noise and distortion.
// The tones' phases were chosen once by a script (assets/analyzer_model.py make --multitone) so that 127 sines
// do not pile up: the peak is 0.98 of full scale and 1.38 times the RMS (one sine alone: 1.41).
// sample = file * volume / 4096, ready 4 clocks after tick, as sine_gen's. idx is the place in the file of the
// sample being made: the analyzer's report line carries it, so the PC can redo a window's arithmetic exactly.
// ***********************************************

module multitone #(
	parameter FILE = "assets/multitone.hex"		// 1024 samples, 16 bits signed, in hex
)(
	input							clk,					// any clock; the pipeline is 4 clocks long
	input							tick,					// one pulse per sample: the next one
	input				[11:0]	volume,				// 0 = silent .. 4095 = full scale
	output reg signed	[15:0]	sample = 0,		// the sound, valid 4 clocks after tick
	output			[9:0]		idx					// the place in the file, 0..1023
	);

reg	[15:0]	rom [0:1023];
initial $readmemh(FILE, rom);

reg			[9:0]		n = 0;
reg signed	[15:0]	q = 0, scaled = 0;
reg signed	[28:0]	prod = 0;
assign idx = n;

always @(posedge clk) begin
	if (tick) n <= n + 1'b1;
	q <= rom[n];										// the ROM (1 clock)
	prod <= q * $signed({1'b0, volume});
	scaled <= prod[27:12];
	sample <= scaled;
end

endmodule
