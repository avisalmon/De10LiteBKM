// The mic analyzer's screen against the model's picture (assets/analyzer_model.py, render), pixel by pixel.
// Make the cases first: python projects/sound_lab/assets/analyzer_model.py expect
// sim/screen_cases.hex: a count, then per case the model picture's hash, a word {mode, hold, the scalars} and 256
// words {the bar memory's word, the response memory's word}. The cases are moments of the core's two runs (a
// noise window, a sweep in a room with an echo, hold, no microphone, clipping, ALL with an echo, ALL on hold, the
// tone at 12.2 kHz, a tone with no harmonic on the screen, the loopback test) and three made-up ones: everything
// at its largest, at its smallest, nothing measured yet.
// The picture is scanned as the board does: x runs one pixel a clock, the two memories answer a clock late.
// hash = hash * 31 + pixel + 1 over the 640 x 480 pixels. A picture that differs is written to
// logs/analyzer_screen_bad.ppm:  python projects/sound_lab/assets/analyzer_model.py compare <case> <that file>
// sim-sources: ../src/analyzer_screen.sv lib/rtl/font8x8.sv lib/rtl/bin2bcd.sv
`timescale 1ns/1ps

module tb_analyzer_screen;

localparam NC = 14;									// cases in the file

reg		clk = 0;
always #20 clk = !clk;

reg				vsync = 1, mode_all = 0, hold = 0, loop = 0;
reg	[31:0]	pxl_x = 0, pxl_y = 0;
reg	[46:0]	sc = 0;
wire	[7:0]		bar_addr, resp_addr;
reg	[15:0]	bar_q = 0;
reg	[11:0]	resp_q = 0;
wire	[3:0]		r, g, b;
analyzer_screen dut(.clk(clk), .vsync(vsync), .pxl_x(pxl_x), .pxl_y(pxl_y), .mode_all(mode_all), .hold(hold),
	.loop(loop),
	.sc_have(sc[46]), .sc_quiet(sc[45]), .sc_k(sc[44:37]), .sc_nomic(sc[36]), .sc_clip(sc[35]), .sc_gain(sc[34:27]),
	.sc_thd(sc[26:17]), .sc_sinad(sc[16:9]), .sc_flat(sc[8:2]), .sc_grade(sc[1:0]),
	.bar_addr(bar_addr), .bar_q(bar_q), .resp_addr(resp_addr), .resp_q(resp_q), .Red(r), .Green(g), .Blue(b));

// the two memories, as ram_dp reads them
reg	[15:0]	bars [0:255];
reg	[11:0]	resp [0:255];
always @(posedge clk) begin
	bar_q <= bars[bar_addr];
	resp_q <= resp[resp_addr];
end

reg	[51:0]	cv [0:NC * 258];
reg	[31:0]	hash;
integer	c, j, base, errors = 0, wrote = 0;

task scan(input write);
	integer f, px, py;
	begin
		hash = 0;
		f = 0;
		if (write) begin
			f = $fopen("../logs/analyzer_screen_bad.ppm", "w");
			$fwrite(f, "P3\n640 480\n15\n");
		end
		for (py = 0; py < 480; py = py + 1)
			for (px = 0; px < 656; px = px + 1) begin		// 16 pixels of blanking: the memories' address runs ahead
				@(posedge clk);
				pxl_x <= px;
				pxl_y <= py;
				@(negedge clk);
				if (px < 640) begin
					hash = hash * 32'd31 + {20'd0, r, g, b} + 32'd1;
					if (write) $fwrite(f, "%0d %0d %0d\n", r, g, b);
				end
			end
		if (write) $fclose(f);
	end
endtask

initial begin
	$readmemh("screen_cases.hex", cv);
	if (cv[0] != NC) begin
		$display("FAIL: no cases, or not %0d: run analyzer_model.py expect", NC);
		$finish;
	end
	for (c = 0; c < NC; c = c + 1) begin
		base = 1 + c * 258;
		loop = cv[base + 1][49];
		mode_all = cv[base + 1][48];
		hold = cv[base + 1][47];
		sc = cv[base + 1][46:0];
		for (j = 0; j < 256; j = j + 1) begin
			bars[j] = cv[base + 2 + j][27:12];
			resp[j] = cv[base + 2 + j][11:0];
		end
		vsync = 0;												// between two pictures: the numbers are taken
		repeat (4) @(posedge clk);
		vsync = 1;
		repeat (8) @(posedge clk);
		scan(0);
		if (hash === cv[base][31:0]) $display("case %0d: hash %h, equal to the model's", c, hash);
		else begin
			errors = errors + 1;
			$display("FAIL: case %0d: hash %h, the model's %h", c, hash, cv[base][31:0]);
			if (!wrote) begin
				wrote = 1;
				scan(1);
				$display("  written: logs/analyzer_screen_bad.ppm (analyzer_model.py compare %0d <file>)", c);
			end
		end
	end
	if (errors == 0) $display("PASS");
	else $display("FAIL: %0d of %0d pictures differ", errors, NC);
	$finish;
end

endmodule
