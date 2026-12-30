// Unit test of lib/rtl/i2s_tx.sv: an I2S receiver that works the way the amplifier does (samples DIN on the
// rising edge of BCLK, the MSB one BCLK after LRC changes) must get back every sample, on both channels.
// Also checked: the BCLK period, 64 BCLKs per frame, LRC and DIN move only while BCLK is low, one tick per
// sample, and enable = 0 shuts the amplifier down and a restart is clean.
// sim-sources: lib/rtl/i2s_tx.sv
`timescale 1ns/1ps

module tb_i2s_tx;

localparam DIV = 8;
localparam N = 40;

reg					clk = 0;
reg					enable = 0;
reg	signed [15:0]	sample = 0;
wire					sample_tick, i2s_lrc, i2s_bclk, i2s_din, i2s_sd;

i2s_tx #(.DIV(DIV)) dut (.*);

always #10 clk = !clk;

integer errors = 0;
integer checks = 0;

task check(input ok, input [319:0] what);
	begin
		checks = checks + 1;
		if (!ok) begin
			errors = errors + 1;
			$display("FAIL: %0s (t=%0t)", what, $time);
		end
	end
endtask

// the samples sent, in the order the transmitter took them
reg	[15:0]	sent [0:255];
integer			n_sent = 0;
integer			seed = 7;

function [15:0] pattern(input integer i);
	case (i)
		0: pattern = 16'h8001;
		1: pattern = 16'h7FFF;
		2: pattern = 16'h0000;
		3: pattern = 16'hFFFF;
		4: pattern = 16'hA5C3;
		5: pattern = 16'h0001;
		6: pattern = 16'h8000;
		default: pattern = $random(seed);
	endcase
endfunction

initial sample = pattern(0);

always @(posedge clk)
	if (sample_tick) begin
		sent[n_sent] = sample;
		n_sent = n_sent + 1;
		sample <= pattern(n_sent);
	end

// the receiver
reg	[31:0]	sh = 0;
reg				lrc_q = 1;
reg				started = 0;
integer			n_left = 0, n_right = 0;
reg	[31:0]	w;

always @(posedge i2s_bclk) begin
	if (i2s_lrc !== lrc_q) begin				// this bit is the last one of the channel that just ended
		w = {sh[30:0], i2s_din};
		if (started) begin
			if (lrc_q == 0) begin
				check(w[31:16] === sent[n_left], "left channel word");
				n_left = n_left + 1;
			end
			else begin
				check(w[31:16] === sent[n_right], "right channel word");
				n_right = n_right + 1;
			end
			check(w[15:0] === 16'd0, "zeros after the 16 data bits");
		end
		started = 1;
		sh = 0;
		lrc_q = i2s_lrc;
	end
	else
		sh = {sh[30:0], i2s_din};
end

// timing: clocks between BCLK rising edges, BCLKs between LRC falling edges, edges only while BCLK is low
integer	clk_cnt = 0, last_rise = -1, bclk_cnt = 0, last_frame = -1;
reg		bclk_d = 0, lrc_d = 1, din_d = 0;

always @(posedge clk) begin
	clk_cnt = clk_cnt + 1;
	if (i2s_bclk && !bclk_d) begin
		if (last_rise >= 0) check(clk_cnt - last_rise == 2 * DIV, "BCLK period is 2*DIV clocks");
		last_rise = clk_cnt;
		bclk_cnt = bclk_cnt + 1;
	end
	if (!enable) begin
		last_rise = -1;
		last_frame = -1;
	end
	if (i2s_lrc != lrc_d) begin
		check(!i2s_bclk && (bclk_d || !enable), "LRC moves on the falling edge of BCLK");
		if (!i2s_lrc && enable) begin
			if (last_frame >= 0) check(bclk_cnt - last_frame == 64, "64 BCLKs per frame");
			last_frame = bclk_cnt;
		end
	end
	if (i2s_din != din_d)
		check(!i2s_bclk && (bclk_d || !enable), "DIN moves on the falling edge of BCLK");
	bclk_d = i2s_bclk;
	lrc_d = i2s_lrc;
	din_d = i2s_din;
end

integer k;

initial begin
	repeat (20) @(posedge clk);
	check(i2s_sd === 0 && i2s_bclk === 0 && i2s_lrc === 1, "idle while disabled");
	enable = 1;
	wait (n_right == N);
	check(i2s_sd === 1, "SD high while enabled");
	check(n_sent == N + 1 || n_sent == N + 2, "one tick per sample");

	// shut down in the middle of a frame, then start again: the receiver must stay in step
	repeat (300) @(posedge clk);
	enable = 0;
	repeat (4) @(posedge clk);
	check(i2s_sd === 0, "SD low when disabled");
	k = bclk_cnt;
	repeat (200) @(posedge clk);
	check(bclk_cnt == k && i2s_bclk === 0 && i2s_lrc === 1, "clocks stop when disabled");
	started = 0; lrc_q = 1; sh = 0;
	n_left = n_sent; n_right = n_sent;
	enable = 1;
	wait (n_right == n_sent - 1 && n_right >= N + 12);
	repeat (10) @(posedge clk);

	$display("%0d checks, %0d samples received on each channel", checks, n_right);
	if (errors == 0 && checks > 400) $display("PASS");
	else $display("FAIL: %0d errors in %0d checks", errors, checks);
	$finish;
end

initial begin
	#50_000_000;
	$display("FAIL: timeout");
	$finish;
end

endmodule
