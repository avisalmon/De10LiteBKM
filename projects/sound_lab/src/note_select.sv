// The note: buttons step it up and down by semitones, and it comes out as a phase step for sine_gen
//
// 37 notes, A3 (220 Hz) .. A6 (1760 Hz); it starts on A4 (440 Hz), note 12. `up` and `down` are debounced
// levels: a press moves one semitone; held for HOLD clocks it repeats every REPEAT clocks. It stops at both ends,
// and both buttons together do nothing.
// step = f * 2^32 / 48,828.125 (the sample rate of i2s_tx, DIV = 8, 50 MHz), f = 220 * 2^(note / 12);
// ratio = 32768 * f / 440: the speed for wave_player to play a recording of A4 at this note (32768 = as stored
// at half the output rate). `stroke` pulses on every press and repeat: the moment to strike the note.
// hz_bcd = the frequency rounded to 1 Hz, four decimal digits. sim/tb_sound_lab.sv checks every row.
// ***********************************************

// `rst` puts the note on START. Do not count on the register's power-up value for that: on the board it came up
// as 0 (A3), although simulation starts it on START. The table is kept in logic (as a block-memory ROM, Quartus
// uses `note` itself as the memory's address register, which always starts at 0).
(* altera_attribute = "-name AUTO_ROM_RECOGNITION OFF" *)
module note_select #(
	parameter START = 12,					// the note at power-up: A4
	parameter HOLD = 20_000_000,			// 0.4 s at 50 MHz
	parameter REPEAT = 6_250_000			// 8 steps per second
)(
	input						clk,					// 50 MHz (HOLD and REPEAT are counted in it)
	input						rst,					// 1: back to the note START
	input						up,					// debounced level: a semitone up
	input						down,					// debounced level: a semitone down
	output reg	[5:0]		note = START,		// 0 = A3 .. 36 = A6
	output reg				stroke = 0,			// one clock: a press or a repeat (also at the ends)
	output reg	[31:0]	step = 0,			// the note's phase step, for sine_gen
	output reg	[17:0]	ratio = 0,			// the note's pitch against A4: 32768 = A4, 65536 = A5
	output reg	[15:0]	hz_bcd = 0			// the frequency in Hz, four decimal digits
	);

reg	[1:0]		held = 0;						// the buttons one clock ago
reg	[24:0]	timer = 0;
reg				repeating = 0;

wire				one = up ^ down;				// exactly one button
wire				fresh = one && ({up, down} != held);
wire				again = one && !fresh && (timer == (repeating ? REPEAT - 1 : HOLD - 1));

always @(posedge clk) begin
	held <= {up, down};
	stroke <= fresh || again;
	if (!one || fresh) begin
		timer <= 0;
		repeating <= 0;
	end
	else if (again) begin
		timer <= 0;
		repeating <= 1;
	end
	else
		timer <= timer + 1'b1;

	if (fresh || again) begin
		if (up && note != 6'd36) note <= note + 1'b1;
		if (down && note != 6'd0) note <= note - 1'b1;
	end

	if (rst) note <= START[5:0];

	case (note)
		6'd0: begin step <= 32'd19351405; ratio <= 18'd16384; hz_bcd <= 16'h0220; end	// A3  220.00 Hz
		6'd1: begin step <= 32'd20502099; ratio <= 18'd17358; hz_bcd <= 16'h0233; end	// A#3  233.08 Hz
		6'd2: begin step <= 32'd21721217; ratio <= 18'd18390; hz_bcd <= 16'h0247; end	// B3  246.94 Hz
		6'd3: begin step <= 32'd23012828; ratio <= 18'd19484; hz_bcd <= 16'h0262; end	// C4  261.63 Hz
		6'd4: begin step <= 32'd24381242; ratio <= 18'd20643; hz_bcd <= 16'h0277; end	// C#4  277.18 Hz
		6'd5: begin step <= 32'd25831026; ratio <= 18'd21870; hz_bcd <= 16'h0294; end	// D4  293.66 Hz
		6'd6: begin step <= 32'd27367019; ratio <= 18'd23170; hz_bcd <= 16'h0311; end	// D#4  311.13 Hz
		6'd7: begin step <= 32'd28994347; ratio <= 18'd24548; hz_bcd <= 16'h0330; end	// E4  329.63 Hz
		6'd8: begin step <= 32'd30718440; ratio <= 18'd26008; hz_bcd <= 16'h0349; end	// F4  349.23 Hz
		6'd9: begin step <= 32'd32545054; ratio <= 18'd27554; hz_bcd <= 16'h0370; end	// F#4  369.99 Hz
		6'd10: begin step <= 32'd34480283; ratio <= 18'd29193; hz_bcd <= 16'h0392; end	// G4  392.00 Hz
		6'd11: begin step <= 32'd36530588; ratio <= 18'd30929; hz_bcd <= 16'h0415; end	// G#4  415.30 Hz
		6'd12: begin step <= 32'd38702809; ratio <= 18'd32768; hz_bcd <= 16'h0440; end	// A4  440.00 Hz
		6'd13: begin step <= 32'd41004198; ratio <= 18'd34716; hz_bcd <= 16'h0466; end	// A#4  466.16 Hz
		6'd14: begin step <= 32'd43442435; ratio <= 18'd36781; hz_bcd <= 16'h0494; end	// B4  493.88 Hz
		6'd15: begin step <= 32'd46025656; ratio <= 18'd38968; hz_bcd <= 16'h0523; end	// C5  523.25 Hz
		6'd16: begin step <= 32'd48762484; ratio <= 18'd41285; hz_bcd <= 16'h0554; end	// C#5  554.37 Hz
		6'd17: begin step <= 32'd51662052; ratio <= 18'd43740; hz_bcd <= 16'h0587; end	// D5  587.33 Hz
		6'd18: begin step <= 32'd54734038; ratio <= 18'd46341; hz_bcd <= 16'h0622; end	// D#5  622.25 Hz
		6'd19: begin step <= 32'd57988693; ratio <= 18'd49097; hz_bcd <= 16'h0659; end	// E5  659.26 Hz
		6'd20: begin step <= 32'd61436880; ratio <= 18'd52016; hz_bcd <= 16'h0698; end	// F5  698.46 Hz
		6'd21: begin step <= 32'd65090107; ratio <= 18'd55109; hz_bcd <= 16'h0740; end	// F#5  739.99 Hz
		6'd22: begin step <= 32'd68960566; ratio <= 18'd58386; hz_bcd <= 16'h0784; end	// G5  783.99 Hz
		6'd23: begin step <= 32'd73061175; ratio <= 18'd61858; hz_bcd <= 16'h0831; end	// G#5  830.61 Hz
		6'd24: begin step <= 32'd77405619; ratio <= 18'd65536; hz_bcd <= 16'h0880; end	// A5  880.00 Hz
		6'd25: begin step <= 32'd82008396; ratio <= 18'd69433; hz_bcd <= 16'h0932; end	// A#5  932.33 Hz
		6'd26: begin step <= 32'd86884869; ratio <= 18'd73562; hz_bcd <= 16'h0988; end	// B5  987.77 Hz
		6'd27: begin step <= 32'd92051312; ratio <= 18'd77936; hz_bcd <= 16'h1047; end	// C6  1046.50 Hz
		6'd28: begin step <= 32'd97524968; ratio <= 18'd82570; hz_bcd <= 16'h1109; end	// C#6  1108.73 Hz
		6'd29: begin step <= 32'd103324105; ratio <= 18'd87480; hz_bcd <= 16'h1175; end	// D6  1174.66 Hz
		6'd30: begin step <= 32'd109468076; ratio <= 18'd92682; hz_bcd <= 16'h1245; end	// D#6  1244.51 Hz
		6'd31: begin step <= 32'd115977386; ratio <= 18'd98193; hz_bcd <= 16'h1319; end	// E6  1318.51 Hz
		6'd32: begin step <= 32'd122873760; ratio <= 18'd104032; hz_bcd <= 16'h1397; end	// F6  1396.91 Hz
		6'd33: begin step <= 32'd130180214; ratio <= 18'd110218; hz_bcd <= 16'h1480; end	// F#6  1479.98 Hz
		6'd34: begin step <= 32'd137921133; ratio <= 18'd116772; hz_bcd <= 16'h1568; end	// G6  1567.98 Hz
		6'd35: begin step <= 32'd146122350; ratio <= 18'd123715; hz_bcd <= 16'h1661; end	// G#6  1661.22 Hz
		6'd36: begin step <= 32'd154811237; ratio <= 18'd131072; hz_bcd <= 16'h1760; end	// A6  1760.00 Hz
		default: begin step <= 32'd38702809; ratio <= 18'd32768; hz_bcd <= 16'h0440; end
	endcase
end

endmodule
