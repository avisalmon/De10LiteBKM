// The mic analyzer's core against the bit-exact model (assets/analyzer_model.py, class Analyzer), number by number.
// Make the vectors first: python projects/sound_lab/assets/analyzer_model.py expect
// sim/core_stim.hex: a count, then one word per pair of samples: {L, R, H, M events before it, the tone the model
// plays (quiet, k), the speaker's sample s, the microphone's m}. The run (model: core_case) is SCAN over tones
// 3..9 with 2 quiet windows: sweeps (one in a room with an echo), steps in W1 and late in W0, hold in a tone and in
// the quiet, no microphone, clipping, then ALL (with an echo too) with hold, and back. sim/core_expect.hex: a count,
// then per analysis the scalars and 256 words {valid, fresh, grade, value, the two bars and the class, the screen's
// response word}.
// A second, short run (-D HI; model: core_case_hi, core_hi_*.hex): tones 49..131 in a noisy room, where the
// harmonics 5 k, 4 k, 3 k, 2 k leave the screen one after the other (then THD is "none"), walked with steps that
// come while the analysis of the last window still runs:
//   python scripts/sim.py projects/sound_lab/sim/tb_mic_analyzer.sv -D HI
// Checked: before every pair the core plays the tone the model plays; after every `done` all the scalars and every
// word of the three memories equal the model's, and the label (tag) is the one of the window's first pair. A pair every 32 clocks (the board: every 1024): the
// analysis (the FFT, the stream of bins, two passes: 27,675 clocks) then ends late in the next window, and steps
// and holds arrive while it runs.
// sim-sources: ../src/mic_analyzer.sv ../src/fft2_1024.sv lib/rtl/ram_dp.sv
`timescale 1ns/1ps

module tb_mic_analyzer;

`ifdef HI
localparam NP = 22561, NA = 11, KF = 49, KL = 131, QS = 1;		// pairs and analyses in the files; the tones
`define STIM "core_hi_stim.hex"
`define EXPECT "core_hi_expect.hex"
`else
localparam NP = 85446, NA = 39, KF = 3, KL = 9, QS = 2;
`define STIM "core_stim.hex"
`define EXPECT "core_expect.hex"
`endif

reg		clk = 0;
always #10 clk = !clk;

reg					rst = 1, mode_all = 0, ev_left = 0, ev_right = 0, ev_hold = 0, pair_valid = 0;
reg signed [15:0]	s = 0;
reg signed [23:0]	m = 0;
wire	[7:0]		tone_k;
wire				tone_quiet, hold, measuring, done;
wire	[15:0]	bar_q_nc;
wire	[11:0]	resp_q_nc;
mic_analyzer #(.K_FIRST(KF), .K_LAST(KL), .QUIET_STEPS(QS), .TWIDDLE_FILE("../assets/twiddle1024.hex"),
	.HANN_FILE("../assets/hann1024.bin"), .LOG_FILE("../assets/log_lut.hex"), .EXP_FILE("../assets/exp_lut.hex"))
	dut(.clk(clk), .rst(rst), .mode_all(mode_all), .ev_left(ev_left), .ev_right(ev_right), .ev_hold(ev_hold),
	.pair_valid(pair_valid), .s(s), .m(m), .tag(i[9:0]), .sc_tag(), .tone_k(tone_k), .tone_quiet(tone_quiet), .hold(hold),
	.measuring(measuring), .lvl_spk(), .lvl_mic(), .sc_have(), .sc_quiet(), .sc_k(), .sc_nomic(), .sc_clip(),
	.sc_gain(), .sc_thd(), .sc_sinad(), .sc_flat(), .sc_grade(), .done(done),
	.scr_clk(clk), .bar_addr(8'd0), .bar_q(bar_q_nc), .resp_addr(8'd0), .resp_q(resp_q_nc));

reg	[55:0]	stim [0:NP];
reg	[47:0]	expv [0:NA * 257];
reg	[55:0]	row;
reg	[46:0]	sc;
reg	[44:0]	bw;
integer	i, j, t, na = 0, errors = 0, checks = 0, base, e0, clk_cnt = 0, t_end = 0, longest = 0;

always @(posedge clk) clk_cnt = clk_cnt + 1;

task check(input ok, input [239:0] what);
	begin
		checks = checks + 1;
		if (!ok) begin
			errors = errors + 1;
			if (errors < 12) $display("FAIL: %0s (pair %0d, analysis %0d, t=%0t)", what, i, na, $time);
		end
	end
endtask

// the end of a measured window: the analysis starts here (not in ALL on hold: the numbers stay)
reg	[9:0]		tag_first = 0, tag_exp = 0;
always @(posedge clk) if (pair_valid && measuring) begin
	if (dut.n == 10'd0) tag_first = i[9:0];
	if (dut.n == 10'd1023) begin
		t_end = clk_cnt;
		if (!(mode_all && hold)) tag_exp = tag_first;
	end
end

// an analysis is over: everything it wrote against the model
always @(posedge clk) if (done) begin
	if (na >= NA) check(0, "more analyses than the model has");
	else begin
		base = 1 + na * 257;
		e0 = errors;
		sc = {dut.sc_have, dut.sc_quiet, dut.sc_k, dut.sc_nomic, dut.sc_clip, dut.sc_gain, dut.sc_thd, dut.sc_sinad,
			dut.sc_flat, dut.sc_grade};
		check(sc === expv[base][46:0], "the scalars");
		check(dut.sc_tag === tag_exp, "the label of the window's first pair");
		if (sc !== expv[base][46:0]) $display("  scalars %h, model %h", sc, expv[base][46:0]);
		for (j = 0; j < 256; j = j + 1) begin
			bw = {dut.valid[j], dut.fresh[j], dut.valid[j] ? dut.raw[j] : 15'd0, dut.bar_ram.mem[j], dut.resp_ram.mem[j]};
			check(bw === expv[base + 1 + j][44:0], "a bin's word");
			if (bw !== expv[base + 1 + j][44:0] && errors < 12)
				$display("  bin %0d: %h, model %h (valid fresh raw 15 | bars 16 | screen 12)", j, bw, expv[base + 1 + j][44:0]);
		end
		if (clk_cnt - t_end > longest) longest = clk_cnt - t_end;
		$display("analysis %0d: %0s k %0d%0s%0s%0s gain %0d dB thd %0d sinad %0d dB flat %0d grade %0d, %0d clocks: %0s",
			na, dut.a_mode ? "ALL" : "SCAN", dut.sc_k, dut.sc_quiet ? " quiet" : "", dut.sc_nomic ? " nomic" : "",
			dut.sc_clip ? " clip" : "", $signed(dut.sc_gain), dut.sc_thd, $signed(dut.sc_sinad), dut.sc_flat,
			dut.sc_grade, clk_cnt - t_end, (errors == e0) ? "equal" : "WRONG");
	end
	na = na + 1;
end

initial begin
	$readmemh(`STIM, stim);
	$readmemh(`EXPECT, expv);
	if (stim[0] != NP || expv[0] != NA) begin
		$display("FAIL: no vectors, or not %0d pairs and %0d analyses: run analyzer_model.py expect", NP, NA);
		$finish;
	end
	i = 0;
	repeat (4) @(posedge clk);
	rst <= 0;
	repeat (300) @(posedge clk);								// the screen's memories are cleared
	for (i = 1; i <= NP; i = i + 1) begin
		row = stim[i];
		if (row[52]) begin ev_left <= 1; @(posedge clk); ev_left <= 0; end
		if (row[51]) begin ev_right <= 1; @(posedge clk); ev_right <= 0; end
		if (row[50]) begin ev_hold <= 1; @(posedge clk); ev_hold <= 0; end
		if (row[49]) begin
			mode_all <= !mode_all;
			tag_exp = 0;
		end
		repeat (4) @(posedge clk);
		check(tone_k === row[47:40] && tone_quiet === row[48], "the tone played");
		s <= row[39:24];
		m <= row[23:0];
		pair_valid <= 1;
		@(posedge clk);
		pair_valid <= 0;
		repeat (27) @(posedge clk);
	end
	i = NP;
	for (t = 0; t < 60000 && na < NA; t = t + 1) @(posedge clk);
	repeat (10) @(posedge clk);
	$display("%0d checks, %0d analyses, the longest took %0d clocks from the window's last pair", checks, na, longest);
	if (errors == 0 && na == NA && checks == NP + NA * 258) $display("PASS");
	else $display("FAIL: %0d errors in %0d checks, %0d analyses of %0d", errors, checks, na, NA);
	$finish;
end

endmodule
