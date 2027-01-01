// I2S receiver for a digital microphone (INMP441 breakout: SCK, WS, SD, L/R) on the clocks of i2s_tx
//
// The microphone is an I2S slave: it takes its bit clock and word select from us. So this module takes the
// transmitter's own BCLK and LRC (same clock `clk`) and reads only SD, the microphone's data pin. Wire the same
// BCLK and LRC to the microphone's SCK and WS. L/R to GND puts the microphone on the left channel (LRC low).
// The microphone sends 24 bits, two's complement, MSB first, the MSB one BCLK after LRC changes. It moves SD after
// the falling edge of BCLK and lets the line float in the other channel. Give the pin a weak pull-up: with no
// microphone every word then reads -1 (all ones).
// SD comes from outside the FPGA: two registers bring it into `clk`. A bit is read READ_AT clocks after BCLK
// falls (one BCLK is 2*DIV clocks). The eye scan says whether that is safe:
//   phase p is the SD pin as it was p clocks after BCLK fell (p = 0 .. 2*DIV-1). Every phase of every data bit
//   is compared with the bit read at READ_AT. After 2^EYE_LOG2 data bits each phase gets one hex digit: the
//   16ths of the bits it saw differently, rounded up. 0 = always the same (the line is steady there).
//   Read it like this: the digits before READ_AT show the round-trip delay (FPGA pin, cable, microphone and
//   back: the line still has the previous bit); the digits from READ_AT on must be 0. A non-zero digit after
//   READ_AT means the bit changes after it was read: every word arrives one bit late.
// ***********************************************

module i2s_rx #(
	parameter DIV = 8,				// the transmitter's DIV: one BCLK is 2*DIV clocks
	parameter READ_AT = 12,			// a bit is read this many clocks after BCLK falls (1 .. 2*DIV-1)
	parameter BITS = 24,				// bits in the microphone's word
	parameter RIGHT = 0,				// 0: read the left channel (LRC low; the INMP441 with L/R to GND), 1: the right
	parameter EYE_LOG2 = 12			// the eye scan scores 2^EYE_LOG2 data bits per result (12: 4096 bits, 3.5 ms)
)(
	input								clk,					// the transmitter's clock
	input								bclk,					// the transmitter's BCLK (also to the microphone's SCK)
	input								lrc,					// the transmitter's LRC (also to the microphone's WS)
	input								sd,					// the microphone's SD pin (asynchronous)
	output reg	signed [BITS-1:0]	sample = 0,		// the last word received
	output reg						sample_valid = 0,	// one clock: a new word, once per frame (128*DIV clocks)
	output reg	[8*DIV-1:0]		eye = 0,				// one hex digit per phase, phase p in bits 4p+3 .. 4p
	output reg						eye_done = 0		// one clock: eye was just updated
	);

localparam P = 2 * DIV;						// phases per BCLK
localparam PW = (P > 1) ? $clog2(P) : 1;
localparam E = EYE_LOG2;

reg	[1:0]		sd_s = 2'b11;				// the two registers that bring SD into clk
reg				bclk_d = 0;
reg	[PW-1:0]	ph = 0;						// clocks since BCLK fell: phase ph sees sd_s[1] = SD at that phase
reg	[5:0]		slot = 0;					// BCLKs since LRC changed: 0 = the bit before the MSB
reg				lrc_q = 1;					// the channel of this slot: 0 = left
reg	[BITS-2:0]	sh = 0;						// the bits of the word so far
reg	[P-1:0]		smp = 0;					// SD at every phase of this slot
reg				was_mine = 0;				// the slot that is ending carried a bit of the word
reg	[E-1:0]		n_bits = 0;					// data bits scored in this eye result
reg	[E:0]		cnt [0:P-1];				// per phase: bits seen differently (up to 2^E)
reg	[E:0]		c;

wire			fall = bclk_d && !bclk;
wire			mine = (lrc_q == (RIGHT != 0)) && slot >= 6'd1 && slot <= BITS;
wire			bit_now = sd_s[1];

// 16ths of 2^E, rounded up, at most 15
localparam [E+1:0] ROUND_UP = {6'd0, {(E - 4){1'b1}}};		// 2^(E-4) - 1
function automatic [3:0] digit(input [E:0] n);
	reg	[E+1:0]	r;
	begin
		r = ({1'b0, n} + ROUND_UP) >> (E - 4);
		digit = (r > 15) ? 4'd15 : r[3:0];
	end
endfunction

integer i;
initial for (i = 0; i < P; i = i + 1) cnt[i] = 0;

always @(posedge clk) begin
	sd_s <= {sd_s[0], sd};
	bclk_d <= bclk;
	sample_valid <= 0;
	eye_done <= 0;
	ph <= fall ? {PW{1'b0}} : ph + 1'b1;
	if (fall) begin
		slot <= (lrc != lrc_q) ? 6'd0 : slot + 1'b1;
		lrc_q <= lrc;
	end
	smp[ph] <= bit_now;
	if (ph == READ_AT) begin
		was_mine <= mine;
		if (mine) begin
			sh <= {sh[BITS-3:0], bit_now};
			if (slot == BITS) begin
				sample <= {sh, bit_now};
				sample_valid <= 1;
			end
		end
	end
	// the first clock of a slot: smp still holds every phase of the slot before
	if (ph == 0 && was_mine) begin
		was_mine <= 0;
		n_bits <= n_bits + 1'b1;
		for (i = 0; i < P; i = i + 1) begin
			c = cnt[i] + (smp[i] != smp[READ_AT]);
			if (&n_bits) begin
				cnt[i] <= 0;
				eye[4*i +: 4] <= digit(c);
			end
			else
				cnt[i] <= c;
		end
		if (&n_bits) eye_done <= 1;
	end
end

endmodule
