// Stand-ins for the parts of the top that a simulator cannot run (Altera IP: the PLL, the ADC behind the game
// pad, the JTAG UART) or need not (the LCD / VGA chain, the debug link's screen capture): just enough behaviour
// for sim/tb_top.sv. The module names and ports are those of lib/rtl.
`timescale 1ns/1ps

// c1 = the 50 MHz input, c0 = half of it. c2 (100 MHz, for the LCD) is not needed here.
module pll25 (
	input			areset,
	input			inclk0,
	output reg	c0 = 0,
	output		c1,
	output		c2,
	output reg	locked = 0
	);
assign c1 = inclk0;
assign c2 = inclk0;
reg	[3:0]	n = 0;
always @(posedge inclk0) begin
	c0 = !c0;
	if (n != 4'd15) n <= n + 1'b1;
	else locked <= 1;
end
endmodule

// the buttons and the joystick: the testbench sets them (dut.pad.A = 1 ...)
module gamepad (
	input					clk,
	output	[11:0]	a0,
	output	[11:0]	a1,
	output	[11:0]	a2,
	output	[11:0]	a3,
	output	[11:0]	a4,
	output	[11:0]	wheel,
	output reg			A = 0,
	output reg			B = 0,
	output reg			Select = 0,
	output reg			Start = 0,
	output reg			Right = 0,
	output reg			Left = 0,
	output reg			Up = 0,
	output reg			Down = 0
	);
assign {a0, a1, a2, a3, a4, wheel} = 72'd0;
endmodule

// no picture: the pixel stays at (0, 0), so the two screens' logic rests. vsync is low for 8 clocks in every
// 4096: the screens take their numbers then.
module Screens_dispaly (
	input					clk_25,
	input					clk_100,
	input		[3:0]		Red_level,
	input		[3:0]		Green_level,
	input		[3:0]		Blue_level,
	output	[31:0]	pxl_x,
	output	[31:0]	pxl_y,
	output	[3:0]		Red,
	output	[3:0]		Green,
	output	[3:0]		Blue,
	output				h_sync,
	output reg			v_sync = 1,
	output	[7:0]		lcd_db,
	output				lcd_reset,
	output				lcd_wr,
	output				lcd_d_c,
	output				lcd_rd
	);
assign pxl_x = 32'd0;
assign pxl_y = 32'd0;
assign {Red, Green, Blue} = {Red_level, Green_level, Blue_level};
assign h_sync = 1'b1;
assign {lcd_db, lcd_reset, lcd_wr, lcd_d_c, lcd_rd} = 12'd0;
reg	[11:0]	n = 0;
always @(posedge clk_25) begin
	n <= n + 1'b1;
	v_sync <= (n >= 12'd8);
end
endmodule

// the link to the PC: every byte is taken; the testbench reads tx_* and sets rx_* (a letter: rx_valid for one clock)
module jtag_uart (
	input					clk,
	input					resetN,
	input		[7:0]		tx_data,
	input					tx_valid,
	output				tx_ready,
	output reg	[7:0]	rx_data = 0,
	output reg			rx_valid = 0
	);
assign tx_ready = 1'b1;
endmodule

// the screen capture and the debug text: silent
module debug_link #(
	parameter STEP = 4,
	parameter PHASED = 0
)(
	input					clk,
	input					resetN,
	input		[31:0]	pxl_x,
	input		[31:0]	pxl_y,
	input		[11:0]	rgb,
	input		[7:0]		buttons,
	input		[1:0]		key_pressed,
	input		[9:0]		SW,
	input		[11:0]	wheel,
	input		[15:0]	frame,
	output	[7:0]		tx_data,
	output				tx_valid,
	input					tx_ready,
	input		[7:0]		rx_data,
	input					rx_valid,
	output				beep
	);
assign tx_data = 8'd0;
assign tx_valid = 1'b0;
assign beep = 1'b0;
endmodule
