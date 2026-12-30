// Live spectrum: the sound's samples -> 256-point FFT -> 128 bar heights on a log scale, about 47 times a second
//
// 1. Every 4 samples are averaged into one (12.2 kHz): a bar is then 47.7 Hz wide and the 128 bars reach 6.1 kHz,
//    where the notes and their harmonics are. The average also removes most of what would fold back from above.
// 2. Each of 256 such samples is multiplied by a Hann window (a tone between two bars then stays a narrow peak
//    instead of smearing over all of them) and fed to fft_r2 as it arrives.
// 3. For each result k = 0..127: size = max + 3/8 min of |re|, |im| (within 7 % of the true length), then its
//    log2 with 3 fraction bits: 8 steps = 6 dB. The floor (16 steps: rounding noise) is taken off.
// 4. A bar jumps up at once and falls two steps (1.5 dB) per spectrum, so peaks are easy to read.
// The heights go to a small dual-clock RAM that the screen reads (bar_addr, bar_d, bar_we). A full-scale sine
// gives 2^13 after the FFT's 1/256 and the window's 1/2: height 104 - 16 = 88.
// ***********************************************

module spectrum #(
	parameter TWIDDLE_FILE = "assets/twiddle.hex",
	parameter HANN_FILE = "assets/hann.hex"
)(
	input							clk,
	input							rst,					// 1 until the clock is steady: start from sample 0
	input							tick,					// one pulse per audio sample
	input signed	[15:0]	sample,				// the sound, as it goes to the speaker
	output reg		[6:0]		bar_addr = 0,		// the bar: 0 = 0 Hz .. 127 = 6.06 kHz
	output reg		[6:0]		bar_d = 0,			// its height, 0..119 (8 = 6 dB)
	output reg					bar_we = 0,
	output reg					done = 0,			// one clock: a whole spectrum was written
	output reg		[15:0]	dbg_in = 0,			// for the report line: the largest sample into the last FFT
	output reg		[15:0]	dbg_out = 0			// and the largest result out of it (bars 0..127)
	);

// ---- 4 samples -> 1, the window, into the FFT
reg			[15:0]	hann [0:255];
initial $readmemh(HANN_FILE, hann);

reg			[7:0]		n = 0;						// sample number in the frame
reg			[15:0]	hann_q = 0;
always @(posedge clk) hann_q <= hann[n];

reg			[1:0]		dec = 0;
reg signed	[17:0]	acc = 0;
reg signed	[15:0]	avg = 0;
reg			[1:0]		ph = 0;
reg						collecting = 1;
reg signed	[32:0]	prod = 0;
reg						in_valid = 0;
reg signed	[15:0]	in_re = 0;

wire						out_valid, busy_nc;
wire			[7:0]		out_k;
wire signed	[15:0]	out_re, out_im;

wire signed	[17:0]	sum = acc + sample;
wire signed	[17:0]	mean = sum >>> 2;
wire			[15:0]	in_abs = in_re[15] ? (~in_re + 1'b1) : in_re;
reg			[15:0]	pk_in = 0, pk_out = 0;
reg			[16:0]	stalled = 0;				// clocks since the FFT got its last sample
reg						restart = 0;

always @(posedge clk) begin
	in_valid <= 0;
	done <= 0;
	restart <= 0;
	if (in_valid && in_abs > pk_in) pk_in <= in_abs;
	if (tick) begin
		dec <= dec + 1'b1;
		if (dec == 2'd3) begin
			avg <= mean[15:0];
			acc <= 0;
			ph <= 2'd1;
		end
		else
			acc <= sum;
	end
	if (ph == 2'd1) begin
		prod <= avg * $signed({1'b0, hann_q});		// Q15 window
		ph <= 2'd2;
	end
	if (ph == 2'd2) begin
		ph <= 2'd0;
		if (collecting) begin							// samples that arrive while the FFT computes are skipped
			in_valid <= 1;
			in_re <= prod[30:15];
			n <= n + 1'b1;
			if (n == 8'd255) collecting <= 0;
		end
	end
	if (out_valid && out_k == 8'd255) begin
		collecting <= 1;
		done <= 1;
		dbg_in <= pk_in;
		pk_in <= 0;
	end
	// the FFT answers within 7,000 clocks; if it has not after 65,536 (it is out of step), start both again
	stalled <= collecting ? 17'd0 : stalled + 1'b1;
	if (stalled[16]) begin
		restart <= 1;
		collecting <= 1;
		n <= 0;
	end
	if (rst) begin
		dec <= 0;
		acc <= 0;
		ph <= 0;
		n <= 0;
		collecting <= 1;
		stalled <= 0;
	end
end

fft_r2 #(.TWIDDLE_FILE(TWIDDLE_FILE)) fft(.clk(clk), .rst(rst || restart), .in_valid(in_valid), .in_re(in_re), .in_im(16'sd0),
	.out_valid(out_valid), .out_k(out_k), .out_re(out_re), .out_im(out_im), .busy(busy_nc));

// ---- results -> size -> log -> bar with a slow fall
wire	[15:0]	ar = out_re[15] ? (~out_re + 1'b1) : out_re;
wire	[15:0]	ai = out_im[15] ? (~out_im + 1'b1) : out_im;
wire	[15:0]	mx = (ar > ai) ? ar : ai;
wire	[15:0]	mn = (ar > ai) ? ai : ar;

function automatic [7:0] log8(input [16:0] m);		// 8 * log2(m): the top bit's place, then the next 3 bits
	integer i;
	reg [16:0] sh;
	begin
		log8 = 0;
		for (i = 0; i < 17; i = i + 1)
			if (m[i]) begin
				sh = m << (16 - i);
				log8 = {i[4:0], sh[15:13]};
			end
	end
endfunction

reg	[6:0]		hold [0:127];							// the bars as last written, to let them fall
reg	[6:0]		hold_q = 0;
integer			hi;
initial for (hi = 0; hi < 128; hi = hi + 1) hold[hi] = 0;

reg	[16:0]	mag = 0;
reg	[7:0]		lg = 0;
reg	[7:0]		k0 = 0, k1 = 0;
reg				v0 = 0, v1 = 0;
wire	[7:0]		lift = (lg > 8'd16) ? lg - 8'd16 : 8'd0;
wire	[6:0]		fall = (hold_q > 7'd1) ? hold_q - 7'd2 : 7'd0;
wire	[6:0]		next = (lift[6:0] >= fall) ? lift[6:0] : fall;

always @(posedge clk) begin
	// clock 0: the result arrives
	v0 <= out_valid && !out_k[7];
	k0 <= out_k;
	mag <= mx + mn[15:2] + mn[15:3];
	// clock 1
	v1 <= v0;
	k1 <= k0;
	lg <= log8(mag);
	hold_q <= hold[k0[6:0]];
	// clock 2
	bar_we <= v1;
	bar_addr <= k1[6:0];
	bar_d <= next;
	if (v1) hold[k1[6:0]] <= next;
	// for the report line
	if (v0 && mag[15:0] > pk_out) pk_out <= mag[15:0];
	if (done) begin
		dbg_out <= pk_out;
		pk_out <= 0;
	end
end

endmodule
