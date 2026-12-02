`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// ECE369A - Lab 7 Competition
// Renae Weiss - Forwarding Unit
//
// Detects register dependencies and selects forwarded values
// from the MEM or WB stage to reduce pipeline stalls.
////////////////////////////////////////////////////////////////////////////////

module ForwardingUnit(
    input [4:0] EX_Rs,
    input [4:0] EX_Rt,

    input MEM_RegWrite,
    input MEM_MemRead,
    input [4:0] MEM_WriteRegister,

    input WB_RegWrite,
    input [4:0] WB_WriteRegister,

    output [1:0] ForwardA,
    output [1:0] ForwardB
);

    wire MEM_MatchA =
        MEM_RegWrite &&
        MEM_WriteRegister != 5'd0 &&
        MEM_WriteRegister == EX_Rs;

    wire MEM_MatchB =
        MEM_RegWrite &&
        MEM_WriteRegister != 5'd0 &&
        MEM_WriteRegister == EX_Rt;

    assign ForwardA[1] = MEM_MatchA && !MEM_MemRead;
    assign ForwardB[1] = MEM_MatchB && !MEM_MemRead;

    assign ForwardA[0] =
        !MEM_MatchA &&
        WB_RegWrite &&
        WB_WriteRegister != 5'd0 &&
        WB_WriteRegister == EX_Rs;

    assign ForwardB[0] =
        !MEM_MatchB &&
        WB_RegWrite &&
        WB_WriteRegister != 5'd0 &&
        WB_WriteRegister == EX_Rt;

endmodule