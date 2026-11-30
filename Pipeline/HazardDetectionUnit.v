`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// ECE369A - Lab 6 / Lab 7 Competition
// Person A - Hazard Detection Unit
//
// Lab 6:
// Detects register dependencies and stalls the pipeline.
//
// Lab 7:
// Updated hazard detection to work with data forwarding.
// Retains necessary load-use, branch, jump register,
// and write-back dependency stalls.
////////////////////////////////////////////////////////////////////////////////

module HazardDetectionUnit(
    input [31:0] ID_Instruction,

    input EX_RegWrite,
    input EX_MemRead,
    input [4:0] EX_WriteRegister,

    input MEM_RegWrite,
    input MEM_MemRead,
    input [4:0] MEM_WriteRegister,

    input WB_RegWrite,
    input [4:0] WB_WriteRegister,

    output reg Stall
);

    wire [5:0] opcode = ID_Instruction[31:26];
    wire [5:0] funct  = ID_Instruction[5:0];

    wire [4:0] rs = ID_Instruction[25:21];
    wire [4:0] rt = ID_Instruction[20:16];

    reg uses_rs;
    reg uses_rt;
    reg uses_ID_operands;

    // Determine which source registers the instruction uses
    always @(*) begin
        uses_rs = 1'b0;
        uses_rt = 1'b0;
        uses_ID_operands = 1'b0;

        case (opcode)

            6'b000000: begin
                // R-type operations
                case (funct)

                    6'b000000,
                    6'b000010,
                    6'b000011:
                        uses_rt = 1'b1; // shifts

                    6'b001000: begin
                        // jr resolves in ID
                        uses_rs = 1'b1;
                        uses_ID_operands = 1'b1;
                    end

                    default: begin
                        uses_rs = 1'b1;
                        uses_rt = 1'b1;
                    end

                endcase
            end

            6'b000010, 6'b000011: begin
                // j and jal do not use source registers
            end

            6'b000100, 6'b000101: begin
                // beq and bne
                uses_rs = 1'b1;
                uses_rt = 1'b1;
                uses_ID_operands = 1'b1;
            end

            6'b000001,
            6'b000110,
            6'b000111: begin
                // bltz, bgez, blez, bgtz
                uses_rs = 1'b1;
                uses_ID_operands = 1'b1;
            end

            6'b011100: begin
                // mul
                uses_rs = 1'b1;
                uses_rt = 1'b1;
            end

            6'b101011,
            6'b101000,
            6'b101001: begin
                // sw, sb, sh
                uses_rs = 1'b1;
                uses_rt = 1'b1;
            end

            default:
                // Immediate arithmetic and loads
                uses_rs = 1'b1;

        endcase
    end

    // Detect dependencies in each pipeline stage
    wire EX_Hazard =
        EX_RegWrite && EX_WriteRegister != 5'd0 &&
        ((uses_rs && EX_WriteRegister == rs) ||
         (uses_rt && EX_WriteRegister == rt));

    wire MEM_Hazard =
        MEM_RegWrite && MEM_WriteRegister != 5'd0 &&
        ((uses_rs && MEM_WriteRegister == rs) ||
         (uses_rt && MEM_WriteRegister == rt));

    wire WB_Hazard =
        WB_RegWrite && WB_WriteRegister != 5'd0 &&
        ((uses_rs && WB_WriteRegister == rs) ||
         (uses_rt && WB_WriteRegister == rt));

    // Stall only when forwarding cannot safely resolve
    // the register dependency
    always @(*) begin
        Stall = 1'b0;

        if (uses_ID_operands) begin

            // Branches and jr require operands in ID
            if ((EX_Hazard && EX_MemRead) ||
                (MEM_Hazard && MEM_MemRead) ||
                WB_Hazard)
                Stall = 1'b1;

        end
        else begin

            // Load-use hazard requires a pipeline bubble
            if (EX_MemRead && EX_Hazard)
                Stall = 1'b1;

            // Preserve WB dependency stall for register timing
            if (WB_Hazard)
                Stall = 1'b1;

        end
    end

endmodule