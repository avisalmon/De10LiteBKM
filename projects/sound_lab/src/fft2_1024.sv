// Two FFTs in lock step: 1024 points each, real input, radix-2 decimation in time, in place, 18-bit fixed point
//
// The mic analyzer's FFT: the speaker's samples go into A, the microphone's into B, one pair per in_valid (any
// pace). After the 1024th pair it computes both at once (one control, one twiddle ROM, two butterfly datapaths),
// then out_valid gives bins 0..511 of both in natural order (out_k = 0..511; the inputs are real, so bins 512..1023
// mirror these). Every stage halves its results, so the output is DFT(x) / 1024. With |x| <= 131056 nothing
// overflows (the model checks every butterfly). Cost: two RAMs (1024 x 36), one twiddle ROM (512 x 36),
// 8 multipliers of 18 x 18, one butterfly pair every 5 clocks: 5,120 = 25,600 clocks (512 us at 50 MHz).
// The model is assets/analyzer_model.py (fft1024); sim/tb_fft2_1024.sv checks every output bit against it.
// It grew from src/fft_r2.sv (256 points, 16 bits, one datapath): the same states, wider numbers, a second RAM.
// ***********************************************

module fft2_1024 #(
	parameter TWIDDLE_FILE = "assets/twiddle1024.hex"	// W(k) = cos - j sin (2 pi k / 1024), k = 0..511: {c, s}, Q17
)(
	input							clk,						// the system clock
	input							rst,						// 1: forget everything, wait for sample 0
	input							in_valid,				// one clock: in_a and in_b are the next pair
	input	signed [17:0]		in_a,						// channel A sample, |x| <= 131056
	input	signed [17:0]		in_b,						// channel B sample, |x| <= 131056
	output reg					out_valid = 0,			// one clock: bin out_k of both channels
	output reg	[8:0]			out_k = 0,				// the bin, 0..511
	output reg signed [17:0]	out_a_re = 0,			// channel A, bin out_k: real part (DFT / 1024)
	output reg signed [17:0]	out_a_im = 0,			// channel A, bin out_k: imaginary part
	output reg signed [17:0]	out_b_re = 0,			// channel B, bin out_k: real part
	output reg signed [17:0]	out_b_im = 0,			// channel B, bin out_k: imaginary part
	output						busy						// 1 from the first sample until the last bin is out
	);

// ---- memories: one data RAM per channel (two ports each), the twiddle ROM
reg	[35:0]	ram_a [0:1023];
reg	[35:0]	ram_b [0:1023];
reg	[35:0]	tw [0:511];
initial $readmemh(TWIDDLE_FILE, tw);

reg	[9:0]		addr_t, addr_d;				// the butterfly's top and bottom addresses (port 1, port 2)
reg	[35:0]	d_at, d_ad, d_bt, d_bd;		// data to write: A top, A bottom, B top, B bottom
reg	[35:0]	q_at, q_ad, q_bt, q_bd;		// data read
reg				we_t = 0, we_d = 0;
reg	[8:0]		tw_addr = 0;
reg	[35:0]	w_q;
always @(posedge clk) begin
	if (we_t) ram_a[addr_t] <= d_at;
	q_at <= ram_a[addr_t];
end
always @(posedge clk) begin
	if (we_d) ram_a[addr_d] <= d_ad;
	q_ad <= ram_a[addr_d];
end
always @(posedge clk) begin
	if (we_t) ram_b[addr_t] <= d_bt;
	q_bt <= ram_b[addr_t];
end
always @(posedge clk) begin
	if (we_d) ram_b[addr_d] <= d_bd;
	q_bd <= ram_b[addr_d];
end
always @(posedge clk) w_q <= tw[tw_addr];

// ---- control
localparam IDLE = 0, LOAD = 1, READ = 2, WAIT = 3, MULT = 4, ADD = 5, WRITE = 6, UNLOAD = 7, UNLOAD2 = 8, UNLOAD3 = 9;
reg	[3:0]		st = IDLE;
reg	[9:0]		cnt = 0;			// samples loaded / bins sent
reg	[3:0]		stage = 0;		// 0..9: span = 2^stage
reg	[8:0]		bf = 0;			// butterfly 0..511 within the stage
assign busy = (st != IDLE) && (st != LOAD || cnt != 0);

function automatic [9:0] rev10(input [9:0] v);
	rev10 = {v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7], v[8], v[9]};
endfunction

// butterfly addresses: j = bf mod span, group = bf / span, top = group * 2 * span + j, bottom = top + span
wire	[9:0]		span = 10'd1 << stage;
wire	[9:0]		j = {1'b0, bf} & (span - 1'b1);
wire	[9:0]		top = (({1'b0, bf} >> stage) << (stage + 1'b1)) | j;
wire	[9:0]		bot = top | span;
wire	[9:0]		k_full = j << (4'd9 - stage);			// twiddle index j * 1024 / (2 * span): below 512
wire	[8:0]		k = k_full[8:0];

// ---- the two datapaths: t = W * b = (c - js)(br + j bi): re = c br + s bi, im = c bi - s br, rounded, Q17
reg signed [17:0]	ar_a, ai_a, ar_b, ai_b;						// the top values
reg signed [35:0]	m1_a, m2_a, m3_a, m4_a, m1_b, m2_b, m3_b, m4_b;
wire signed [36:0]	pr_a = m1_a + m2_a + 37'sd65536, pi_a = m3_a - m4_a + 37'sd65536;
wire signed [36:0]	pr_b = m1_b + m2_b + 37'sd65536, pi_b = m3_b - m4_b + 37'sd65536;
wire signed [19:0]	tr_a = pr_a[36:17], ti_a = pi_a[36:17], tr_b = pr_b[36:17], ti_b = pi_b[36:17];
wire signed [20:0]	sr_a = ar_a + tr_a, si_a = ai_a + ti_a, dr_a = ar_a - tr_a, di_a = ai_a - ti_a;
wire signed [20:0]	sr_b = ar_b + tr_b, si_b = ai_b + ti_b, dr_b = ar_b - tr_b, di_b = ai_b - ti_b;
function automatic [17:0] half(input signed [20:0] v);			// (v + 1) / 2, rounded down: it fits 18 bits
	reg signed [20:0] t;
	begin
		t = (v + 21'sd1) >>> 1;
		half = t[17:0];
	end
endfunction

always @(posedge clk) begin
	we_t <= 0;
	we_d <= 0;
	out_valid <= 0;
	case (st)
		IDLE, LOAD: if (in_valid) begin					// samples go in at bit-reversed addresses
			addr_t <= rev10(cnt);
			d_at <= {in_a, 18'd0};
			d_bt <= {in_b, 18'd0};
			we_t <= 1;
			cnt <= cnt + 1'b1;
			st <= (cnt == 1023) ? READ : LOAD;
			stage <= 0;
			bf <= 0;
		end
		READ: begin
			addr_t <= top;
			addr_d <= bot;
			tw_addr <= k;
			st <= WAIT;
		end
		WAIT: st <= MULT;										// RAM and ROM answer one clock after the address
		MULT: begin
			{ar_a, ai_a} <= q_at;
			{ar_b, ai_b} <= q_bt;
			m1_a <= $signed(w_q[35:18]) * $signed(q_ad[35:18]);		// c br
			m2_a <= $signed(w_q[17:0])  * $signed(q_ad[17:0]);		// s bi
			m3_a <= $signed(w_q[35:18]) * $signed(q_ad[17:0]);		// c bi
			m4_a <= $signed(w_q[17:0])  * $signed(q_ad[35:18]);		// s br
			m1_b <= $signed(w_q[35:18]) * $signed(q_bd[35:18]);
			m2_b <= $signed(w_q[17:0])  * $signed(q_bd[17:0]);
			m3_b <= $signed(w_q[35:18]) * $signed(q_bd[17:0]);
			m4_b <= $signed(w_q[17:0])  * $signed(q_bd[35:18]);
			st <= ADD;
		end
		ADD: begin
			d_at <= {half(sr_a), half(si_a)};
			d_ad <= {half(dr_a), half(di_a)};
			d_bt <= {half(sr_b), half(si_b)};
			d_bd <= {half(dr_b), half(di_b)};
			we_t <= 1;
			we_d <= 1;
			st <= WRITE;
		end
		WRITE: begin
			bf <= bf + 1'b1;
			if (bf == 511) begin
				stage <= stage + 1'b1;
				if (stage == 9) begin
					st <= UNLOAD;
					cnt <= 0;
				end
				else
					st <= READ;
			end
			else
				st <= READ;
		end
		UNLOAD: begin											// read bins 0..511 out in natural order, through port 1
			addr_t <= cnt;
			st <= UNLOAD2;
		end
		UNLOAD2: st <= UNLOAD3;							// the RAM answers one clock after the address
		UNLOAD3: begin
			out_valid <= 1;
			out_k <= cnt[8:0];
			{out_a_re, out_a_im} <= q_at;
			{out_b_re, out_b_im} <= q_bt;
			cnt <= (cnt == 511) ? 10'd0 : cnt + 1'b1;			// back to 0 for the next load
			st <= (cnt == 511) ? IDLE : UNLOAD;
		end
		default: st <= IDLE;
	endcase
	if (rst) begin
		st <= IDLE;
		cnt <= 0;
		we_t <= 0;
		we_d <= 0;
		out_valid <= 0;
	end
end

endmodule
