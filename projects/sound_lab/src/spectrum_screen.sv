// Sound Lab's screen: the live spectrum as 128 bars, with the mode and the note's frequency above it
//
// 640 x 480, text in 8x8 glyphs drawn x2 (40 columns x 30 rows). Each bar is 4 pixels wide (3 lit, 1 gap), from
// x = 64: bar k is the frequency k * 47.7 Hz, so 1 kHz is 84 pixels. The height is 3.5 pixels per step of the
// log scale (8 steps = 6 dB): a grid line every 56 pixels is 12 dB. The bar memory answers one clock after its
// address, so the address is asked for the pixel to the right of the one being drawn.
// The mode and the frequency are latched during vsync: a number never changes half way down the picture.
// ***********************************************

module spectrum_screen (
	input					clk,			// 25 MHz, the pixel clock
	input					vsync,
	input		[31:0]	pxl_x,
	input		[31:0]	pxl_y,
	input		[2:0]		mode,			// SW[2:0]
	input		[15:0]	hz_bcd,		// the note's frequency, four decimal digits
	output	[6:0]		bar_addr,	// to the bar memory
	input		[6:0]		bar_q,		// the height of that bar, one clock later
	output	[3:0]		Red,
	output	[3:0]		Green,
	output	[3:0]		Blue
	);

localparam [11:0] BG = 12'h012, GRID = 12'h235, AXIS = 12'h68A, TEXT = 12'hFFF, TITLE = 12'hFC0, VALUE = 12'h8EF;
localparam [9:0] X0 = 10'd64, X1 = 10'd576;				// the bars' box, left and right
localparam [8:0] Y0 = 9'd120, Y1 = 9'd440;				// and top and bottom

function automatic [319:0] text_line(input [4:0] r);
	case (r)
		5'd1:    text_line = "  SOUND LAB    MODE 0 SINE      0440 HZ ";
		5'd3:    text_line = "  LIVE SPECTRUM OF THE SPEAKER'S SOUND  ";
		5'd28:   text_line = "    0   1K    2K   3K   4K   5K   6K HZ ";
		default: text_line = {40{8'h20}};
	endcase
endfunction

reg	[2:0]		MODE = 0;
reg	[15:0]	HZ = 0;
always @(posedge clk) if (!vsync) begin
	MODE <= mode;
	HZ <= hz_bcd;
end

wire	[9:0]		x = pxl_x[9:0];
wire	[8:0]		y = pxl_y[8:0];
wire	[5:0]		col = x[9:4];
wire	[4:0]		row = y[8:4];
wire	[319:0]	line = text_line(row);

wire	[39:0]	mode_name = (MODE == 3'd0) ? "SINE " : (MODE == 3'd1) ? "PIANO" : "-----";

reg	[7:0]		ch;
reg				is_value;
always @(*) begin
	ch = (col < 40) ? line[(39 - col)*8 +: 8] : 8'h20;
	is_value = 0;
	if (row == 5'd1) begin
		if (col == 6'd20) begin ch = 8'h30 + MODE; is_value = 1; end
		if (col >= 6'd22 && col <= 6'd26) begin ch = mode_name[(26 - col)*8 +: 8]; is_value = 1; end
		if (col >= 6'd32 && col <= 6'd35) begin ch = 8'h30 + HZ[(35 - col)*4 +: 4]; is_value = 1; end
	end
end

wire	[7:0]		bits;
font8x8 font(.ch(ch), .row(y[3:1]), .bits(bits));

// ---- the bars
wire	[9:0]		ahead = x + 10'd1 - X0;
assign bar_addr = ahead[8:2];

wire				in_box = (x >= X0) && (x < X1) && (y >= Y0) && (y < Y1);
wire	[8:0]		up = Y1 - y;										// pixels above the base line
wire	[9:0]		tall = {2'd0, bar_q, 1'b0} + {3'd0, bar_q} + {4'd0, bar_q[6:1]};	// 3.5 pixels per step
wire	[8:0]		height = (tall > 10'd320) ? 9'd320 : tall[8:0];
wire				bar = in_box && (x[1:0] != 2'b11) && (up <= height);

wire				h_grid = in_box && (up == 56 || up == 112 || up == 168 || up == 224 || up == 280);
wire				v_grid = (y >= Y0) && (y < Y1 + 6) &&
							(x == 148 || x == 232 || x == 316 || x == 400 || x == 483 || x == 567);
wire				frame = ((y == Y1) && (x >= X0) && (x < X1)) || ((x == X0 - 1) && (y >= Y0) && (y <= Y1));

reg	[11:0]	rgb;
always @(*) begin
	rgb = BG;
	if (h_grid || v_grid) rgb = GRID;
	if (frame) rgb = AXIS;
	if (bar) rgb = (up > 9'd252) ? 12'hF43 : (up > 9'd168) ? 12'hFD2 : 12'h3E6;	// top 12 dB red, then yellow, green
	if (bits[x[3:1]]) rgb = (row == 5'd1 && !is_value) ? TITLE : is_value ? VALUE : TEXT;
end

assign Red   = rgb[11:8];
assign Green = rgb[7:4];
assign Blue  = rgb[3:0];

endmodule
