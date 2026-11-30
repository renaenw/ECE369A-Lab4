`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// ECE369 - Computer Architecture
// Karyna Kuzhelnykova 100% (original module)
//
// Module - ID_EX_Reg.v
// Description - ID/EX pipeline register. Branch signals are not carried
//               (branches and jumps are resolved in ID).
//
// Lab 6 - Hazard Detection:
// Added Stall input to insert a bubble into the EX stage when
// a register dependency is detected.
//
// Lab 7 - Renae Weiss - Data Forwarding:
// Added RsIn and RsOut to pass the first source register
// number into the EX stage for forwarding.
//////////////////////////////////////////////////////////////////////////////////

module ID_EX(
    input Clk, Reset, Stall,

    // control signals from the Controller
    input RegWriteIn, MemtoRegIn, MemReadIn, MemWriteIn,
          ALUSrcIn, ShiftSrcIn, ZeroExtIn, LinkIn,
    input [1:0] MemSizeIn, RegDstIn,
    input [3:0] ALUControlIn,

    // data
    input [31:0] PCResultIn, PCPlus4In,
                 ReadData1In, ReadData2In, ImmediateIn,
    input [4:0] RsIn, RtIn, RdIn,

    output reg RegWriteOut, MemtoRegOut, MemReadOut,
               MemWriteOut, ALUSrcOut, ShiftSrcOut,
               ZeroExtOut, LinkOut,
    output reg [1:0] MemSizeOut, RegDstOut,
    output reg [3:0] ALUControlOut,
    output reg [31:0] PCResultOut, PCPlus4Out,
                      ReadData1Out, ReadData2Out, ImmediateOut,
    output reg [4:0] RsOut, RtOut, RdOut
);

    always @(posedge Clk) begin
        if (Reset || Stall)
            {RegWriteOut, MemtoRegOut, MemReadOut,
             MemWriteOut, ALUSrcOut, ShiftSrcOut,
             ZeroExtOut, LinkOut, MemSizeOut, RegDstOut,
             ALUControlOut, PCResultOut, PCPlus4Out,
             ReadData1Out, ReadData2Out, ImmediateOut,
             RsOut, RtOut, RdOut} <= 0;
        else
            {RegWriteOut, MemtoRegOut, MemReadOut,
             MemWriteOut, ALUSrcOut, ShiftSrcOut,
             ZeroExtOut, LinkOut, MemSizeOut, RegDstOut,
             ALUControlOut, PCResultOut, PCPlus4Out,
             ReadData1Out, ReadData2Out, ImmediateOut,
             RsOut, RtOut, RdOut}
             <=
            {RegWriteIn, MemtoRegIn, MemReadIn,
             MemWriteIn, ALUSrcIn, ShiftSrcIn,
             ZeroExtIn, LinkIn, MemSizeIn, RegDstIn,
             ALUControlIn, PCResultIn, PCPlus4In,
             ReadData1In, ReadData2In, ImmediateIn,
             RsIn, RtIn, RdIn};
    end

endmodule
