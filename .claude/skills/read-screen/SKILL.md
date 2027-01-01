---
name: read-screen
description: >
  Read the DE10-Lite's screen picture (LCD/VGA) back to the PC over the USB-Blaster cable, and test graphics
  automatically: capture, render the expected frame in simulation, compare pixel by pixel. Also the USB text link
  (JTAG UART) for logs and commands. Verified: 0 of 76,800 pixels differ; every pixel (640x480) in 16 parts:
  0 of 307,200. Worked example: examples/05_screen_readback.
  TRIGGER: "screenshot", "read the screen", "capture the screen", "what is on the screen", "check the display",
  "test the graphics", "screen test", "JTAG UART", "talk to the board", "USB serial", "log from the FPGA", "printf".
---

# Read the screen (and talk over USB)

Proven on the board: `examples/05_screen_readback`.

## Add it to a screen design (lib display chain)

```verilog
debug_link #(.STEP(2)) debug(.clk(clk_25), .resetN(1'b1), .pxl_x(pxl_x), .pxl_y(pxl_y), .rgb({VGA_R, VGA_G, VGA_B}),
  .buttons(8'h00), .key_pressed(2'b00), .SW(10'h000), .wheel(12'h000), .frame(16'h0000),
  .tx_data(tx_data), .tx_valid(tx_valid), .tx_ready(tx_ready), .rx_data(rx_data), .rx_valid(rx_valid), .beep());
jtag_uart uart(.clk(clk_25), .resetN(1'b1), .tx_data(tx_data), .tx_valid(tx_valid), .tx_ready(tx_ready),
  .rx_data(rx_data), .rx_valid(rx_valid));
```
`--lib display debug`. STEP 2 = 320x240 (56 % of M9K; every dot of 2x/4x text), STEP 4 = 160x120 (14 %).
Other text senders share the link through `tx_mux` (whole lines) and `byte_cdc` (other clock).

## Every pixel with the small buffer: PHASED

STEP 4 keeps one pixel of every 4 x 4: a design that draws 2-pixel things (a bar per 2 pixels, x2 text) can lose
all of them (gotcha 63: not one of Sound Lab's 127 tones was on the grid). `debug_link #(.STEP(4), .PHASED(1))`
adds the letter `G`: the grid moves to the next of its 16 places and a frame is grabbed; `F` starts at the first
place again. `python scripts/de10.py screen out.png --full` sends F and 15 G and puts the 16 frames together:
640 x 480, every pixel, about 12 s, with the same 30 M9K. In Python: `de10.screen_full(png)` returns the rows.

* The picture must stand still for the 16 frames. Give the design a letter that freezes what it shows (Sound Lab:
  `Z` stops the analyzer's samples; its "hold" keeps measuring, and the first capture of a held tone was smeared).
* Compare with a model's picture at full size, by program: `projects/sound_lab/sim/board_check.py` (0 of 307,200
  pixels differ, twice). Leave out by a mask what the model cannot know (a history the board built up), and say so.
* With `PHASED = 0` the block is what it always was (no `G`). Unit test: `lib/sim/tb_debug_link.sv`.

## Use it

* `python scripts/de10.py screen out.png` (~6 s; `--full` above). `python scripts/de10.py send "?"` = status line.
* Your own commands: watch `rx_valid`/`rx_data` in the top (debug_link reacts only to ? F B, and G with PHASED).
* Log lines: `line_printer` (`--lib print`), then `python scripts/de10.py log 10`. 126 characters at most: its count
  is 7 bits, and a 127-character line repeats forever (gotcha 26).

## Test graphics automatically

1. Testbench renders the expected frame at even pixels (example: `sim/tb_frame.sv`, parameters via `-D`).
2. Board: send commands, `de10.screen(png)`.
3. `python scripts/screen_check.py capture.png expected.png --diff diff.png` -> "0 of 76800 pixels differ".
Template: `examples/05_screen_readback/test_screen.py`.
When something else can change the picture between your command and the capture (a person at the shield, a timer),
read a status line before and after the capture and try again when they differ (`projects/fft_lab/sim/board_check.py`).

## Notes

* 17.1 has no juart-terminal; scripts fall back to nios2-terminal (Windows pipes give \r\r\n: parsers drop empty lines).
* Pillow scales a PPM (maxval 15) to 0..255 by itself; frame dumps (hex) need x17.
* Read values on screen are latched once per frame (vsync) or digits tear.
* `vga_controller`'s counters stay at column 639 and row 479 while the picture is blanked: logic that acts on
  "this column" must also ask whether the column just changed (gotcha 63).
* After the last letter of a session wait about a second before closing the terminal, or the letter can be lost
  (gotcha 67). Numbers come from the report line; small digits in a capture are easy to misread.
* The LCD panel is 800 x 480: the 640 x 480 picture fills the middle and the 80-column strips at each side are never
  written, so they show white on the real LCD (`de10.py cam`). The capture shows only the picture.
