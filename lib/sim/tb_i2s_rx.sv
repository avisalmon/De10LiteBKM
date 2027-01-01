// Unit test of lib/rtl/i2s_rx.sv. lib/rtl/i2s_tx.sv makes the clocks; a model of an INMP441 microphone answers.
// The model is an I2S slave with L/R to GND: it moves SD after the falling edge of its SCK, sends the MSB one SCK
// after WS goes low, then 24 bits, then lets the line float (the pull-up makes it 1).
// The cable and the microphone delay SD by D ns after BCLK falls. Checked for each case: every word, in order;
// a new word every 1024 clocks; the eye scan (one digit per phase p, p clocks = 20p ns after BCLK falls):
//   D = 10, 110, 230 ns: the words are right. The eye's digits are non-zero exactly where 20p < D (the line
//     still has the previous bit) and 0 from there on.
//   D = 250 ns: SD now changes after the read (READ_AT = 12 clocks = 240 ns). Every word arrives one bit
//     late, {1, w[23:1]}, and the eye shows it: 0 up to phase 12, non-zero after.
//   No microphone: the pull-up makes every word -1, and the eye is all 0.
// sim-sources: lib/rtl/i2s_tx.sv lib/rtl/i2s_rx.sv
`timescale 1ns/1ps

module tb_i2s_rx;

reg		clk = 0;
always #10 clk = !clk;

wire	tick_nc, lrc, bclk, din_nc, sd_amp_nc;
i2s_tx #(.DIV(8)) tx(.clk(clk), .enable(1'b1), .sample(16'sd0), .sample_tick(tick_nc), .i2s_lrc(lrc),
	.i2s_bclk(bclk), .i2s_din(din_nc), .i2s_sd(sd_amp_nc));

wire					sd_pin;
pullup(sd_pin);
wire signed [23:0]	m;
wire					m_valid, eye_done;
wire	[63:0]		eye;
i2s_rx #(.DIV(8), .READ_AT(12)) rx(.clk(clk), .bclk(bclk), .lrc(lrc), .sd(sd_pin), .sample(m),
	.sample_valid(m_valid), .eye(eye), .eye_done(eye_done));

integer errors = 0;
integer checks = 0;

task check(input ok, input [319:0] what);
	begin
		checks = checks + 1;
		if (!ok) begin
			errors = errors + 1;
			if (errors < 20) $display("FAIL: %0s (t=%0t)", what, $time);
		end
	end
endtask

// ---- the microphone
integer	d1 = 5, d2 = 5;					// ns: BCLK and WS to the microphone, its SD back to the FPGA
reg		mic_on = 1;
reg		sck_m = 0, ws_m = 1, ws_r = 1, ws_cur = 1;
reg		sd_val = 1'bz;
assign	sd_pin = sd_val;
reg	[23:0]	word = 0;
reg	[23:0]	sent [0:255];
integer	n_sent = 0;
integer	bitc = 99;
integer	seed = 11;

always @(bclk) sck_m <= #(d1) bclk;
always @(lrc) ws_m <= #(d1) lrc;
always @(posedge sck_m) ws_r <= ws_m;
always @(negedge sck_m) begin
	if (ws_r != ws_cur) begin					// WS changed at the last rising edge: a new channel starts
		ws_cur = ws_r;
		bitc = 0;
		if (!ws_cur) begin
			word = $random(seed);
			sent[n_sent % 256] = word;
			n_sent = n_sent + 1;
		end
	end
	if (!ws_cur && bitc < 24 && mic_on) sd_val <= #(d2) word[23 - bitc];
	else sd_val <= #(d2) 1'bz;
	bitc = bitc + 1;
end

// ---- the words received
integer	n_got = 0, clk_cnt = 0, last_valid = -1;
reg		check_words = 0;
integer	expect_kind = 0;					// 0: the word sent, 1: one bit late, 2: all ones
reg	[23:0]	want;

always @(posedge clk) begin
	clk_cnt = clk_cnt + 1;
	if (m_valid) begin
		if (last_valid >= 0) check(clk_cnt - last_valid == 1024, "a word every 1024 clocks");
		last_valid = clk_cnt;
		check(n_sent - n_got == 1, "one word received per word sent");
		if (check_words) begin
			want = sent[n_got % 256];
			if (expect_kind == 1) want = {1'b1, want[23:1]};
			if (expect_kind == 2) want = 24'hFFFFFF;
			check(m === want, "the word received");
		end
		n_got = n_got + 1;
	end
end

task wait_eye;
	begin
		@(posedge clk);
		while (!eye_done) @(posedge clk);
	end
endtask

// one case: D ns, the microphone on or off, what the words must be
task run_case(input integer d, input integer on, input integer kind);
	integer p, dig, e0, w0;
	begin
		d1 = d / 2;
		d2 = d - d / 2;
		mic_on = on;
		expect_kind = kind;
		check_words = 0;
		wait_eye;									// this result mixed the setting before
		e0 = errors;
		w0 = n_got;
		check_words = 1;
		wait_eye;
		check_words = 0;
		check(n_got - w0 > 160, "words checked over a whole eye result");
		$write("D = %3d ns, microphone %0s: eye ", d, on ? "on " : "off");
		for (p = 0; p < 16; p = p + 1) begin
			dig = eye[4*p +: 4];
			$write("%h", dig[3:0]);
			if (!on)
				check(dig == 0, "eye: steady with no microphone");
			else if (kind == 1)
				check((p <= 12) ? dig == 0 : dig >= 4, "eye: late bits show after the read");
			else
				check((20 * p < d) ? dig >= 4 : dig == 0, "eye: the previous bit until D, then steady");
		end
		$display("  %0d words, %0s", n_got - w0, (errors == e0) ? "as expected" : "WRONG");
	end
endtask

initial begin
	run_case(10, 1, 0);
	run_case(110, 1, 0);
	run_case(230, 1, 0);
	run_case(250, 1, 1);
	run_case(10, 0, 2);
	$display("%0d checks", checks);
	if (errors == 0 && checks > 1500) $display("PASS");
	else $display("FAIL: %0d errors in %0d checks", errors, checks);
	$finish;
end

initial begin
	#100_000_000;
	$display("FAIL: timeout");
	$finish;
end

endmodule
