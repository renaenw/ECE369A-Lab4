`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// ECE369 - Computer Architecture
// Thomas Shing 100%
//
// Module - Lab5Top.v
// Description - FPGA top module (Nexys A7). Lab 8 competition: no clock
//               divider, the datapath and the display both run on the board
//               clock (period set by create_clock in the .xdc). Shows the
//               vbsme result on the eight 7-segment digits with
//               Two4DigitDisplay:
//                 left 4 digits  (NumberB) = $v0[15:0] = X (row)
//                 right 4 digits (NumberA) = $v1[15:0] = Y (col)
//               Values are shown in hex.
//
// Port names match Two4DigitDisplay.xdc from Lab 1 (Clk, Reset, out7,
// en_out), so that constraint file can be reused as is.
//
// Needs in the project: Two4DigitDisplay.v, SevenSegment.v and the
// datapath (ClkDiv.v is not used).
//
// INPUTS:-
// Clk: 100 MHz board clock (pin E3).
// Reset: center push button (pin N17).
//
// OUTPUTS:-
// out7: 7-segment cathodes a..g.
// en_out: 8 digit anodes (active low).
////////////////////////////////////////////////////////////////////////////////

module Lab5Top(Clk, Reset, out7, en_out);

    input Clk, Reset;
    output [6:0] out7;
    output [7:0] en_out;

    (* DONT_TOUCH = "TRUE" *) wire [31:0] PC, WriteData;
    (* DONT_TOUCH = "TRUE" *) wire [31:0] V0, V1;
    (* DONT_TOUCH = "TRUE" *) wire [31:0] MinSAD;   // Lab 8: current minimum SAD

    // Automatic reset during startup
    reg [3:0] PowerOnCount = 4'd0;
    wire PowerOnReset = ~&PowerOnCount;

    always @(posedge Clk) begin
        if (PowerOnReset)
            PowerOnCount <= PowerOnCount + 4'd1;
    end

    wire DatapathReset = Reset | PowerOnReset;

    // Competition: use the board clock directly
    (* DONT_TOUCH = "TRUE" *)
    Datapath datapath(
        .Clk(Clk),
        .Reset(DatapathReset),
        .PC(PC),
        .WriteData(WriteData),
        .V0(V0),
        .V1(V1),
        .MinSAD(MinSAD)
    );

    Two4DigitDisplay display(
        .Clk(Clk),
        .NumberA(V1[15:0]),
        .NumberB(V0[15:0]),
        .out7(out7),
        .en_out(en_out)
    );

endmodule