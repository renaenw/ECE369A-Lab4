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

    output reg [1:0] ForwardA,
    output reg [1:0] ForwardB
);

    always @(*) begin

        // Default: use original register values
        ForwardA = 2'b00;
        ForwardB = 2'b00;

        // Forwarding for first operand (rs)
        if (MEM_RegWrite &&
            MEM_WriteRegister != 5'd0 &&
            MEM_WriteRegister == EX_Rs) begin

            if (!MEM_MemRead)
                ForwardA = 2'b10;

        end
        else if (WB_RegWrite &&
                 WB_WriteRegister != 5'd0 &&
                 WB_WriteRegister == EX_Rs)
            ForwardA = 2'b01;

        // Forwarding for second operand (rt)
        if (MEM_RegWrite &&
            MEM_WriteRegister != 5'd0 &&
            MEM_WriteRegister == EX_Rt) begin

            if (!MEM_MemRead)
                ForwardB = 2'b10;

        end
        else if (WB_RegWrite &&
                 WB_WriteRegister != 5'd0 &&
                 WB_WriteRegister == EX_Rt)
            ForwardB = 2'b01;

    end

endmodule
