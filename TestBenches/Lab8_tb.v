`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// ECE369 - Computer Architecture
// Karyna Kuzhelnykova 33.3%
// Thomas Shing 33.3%
// Renae Weiss 33.3%
//
// Module - Lab8_tb.v
// Description - Lab 8 competition testbench. Runs vbsme (Tests/vbsme.s ->
//               instruction_memory.mem, data_memory.mem -> data_memory_bXX.mem)
//               on the pipelined datapath and reports what the TAs check:
//
//   - PC and WriteData of the instruction in WB (Datapath ports, also in the
//     waveform)
//   - every new minimum: (X, Y) = ($v0, $v1) and the minimum SAD (MinSAD port),
//     i.e. the flow of coordinates as the spiral search goes over the frame
//   - the end: the first cycle "exit: j exit" reaches WB, with
//       end time, simulation clock period = 2 * HALF_PERIOD,
//       cycles = end time / simulation clock period  (competition formula)
//   - optional check of the final answer (EXP_X, EXP_Y, EXP_SAD; -1 = skip)
//
// Only uses Datapath ports, so it works for behavioral, post-synthesis and
// post-implementation simulation. Use "run all".
////////////////////////////////////////////////////////////////////////////////

module Lab8_tb();

    parameter HALF_PERIOD = 5;            // ns: #5 Clk = ~Clk -> 10 ns simulation clock period
    parameter END_PC      = 32'd1172;     // address of "exit: j exit" in vbsme.s
    parameter MAX_CYCLES  = 1000000;
    parameter EXP_X       = 27;           // expected final $v0 (row), -1 = do not check
    parameter EXP_Y       = 34;           // expected final $v1 (col)
    parameter EXP_SAD     = 14;           // expected minimum SAD

    reg Clk, Reset;
    wire [31:0] PC, WriteData, V0, V1, MinSAD;

    Datapath uut(
        .Clk(Clk),
        .Reset(Reset),
        .PC(PC),
        .WriteData(WriteData),
        .V0(V0),
        .V1(V1),
        .MinSAD(MinSAD)
    );

    initial Clk = 1'b0;
    always #(HALF_PERIOD) Clk = ~Clk;

    integer Cycles, Updates, Errors;
    reg [31:0] LastX, LastY, LastSAD;

    initial begin
        Cycles = 0;
        Updates = 0;
        Errors = 0;
        LastX = 32'hFFFFFFFF;
        LastY = 32'hFFFFFFFF;
        LastSAD = 32'hFFFFFFFF;

        // hold reset just past the 100 ns global reset (GSR) of the
        // post-implementation netlist (10 cycles at HALF_PERIOD = 5), release
        // it between clock edges; reset time counts in the cycle total
        Reset = 1'b1;
        #(20 * HALF_PERIOD + HALF_PERIOD / 2);
        Reset = 1'b0;
    end

    // outputs change after the rising edge, so sample on the falling edge
    always @(negedge Clk) begin
        if (!Reset) begin
            Cycles = Cycles + 1;

            if (^{PC, V0, V1} === 1'bx) begin
                Errors = Errors + 1;
                $display("FAIL cycle %0d: X on PC=%h V0=%h V1=%h", Cycles, PC, V0, V1);
            end

            // flow of (X, Y): printed every time $v0/$v1 or the minimum SAD change
            if (V0 !== LastX || V1 !== LastY || MinSAD !== LastSAD) begin
                $display("cycle %6d  PC %5d  (X, Y) = (%0d, %0d)  min SAD = %0d",
                         Cycles, PC, V0, V1, MinSAD);
                LastX = V0;
                LastY = V1;
                LastSAD = MinSAD;
                Updates = Updates + 1;
            end

            if (PC == END_PC || Cycles >= MAX_CYCLES) begin
                $display("--------------------------------------------------");
                if (PC == END_PC) begin
                    $display("Reached exit (PC = %0d) at end time %0d ns", END_PC, $time);
                    $display("Simulation clock period: %0d ns", 2 * HALF_PERIOD);
                    $display("Cycles (end time / clock period): %0d", $time / (2 * HALF_PERIOD));
                    $display("Final (X, Y) = (%0d, %0d), minimum SAD = %0d", V0, V1, MinSAD);
                end
                else begin
                    Errors = Errors + 1;
                    $display("FAIL: exit not reached in %0d cycles", MAX_CYCLES);
                end
                if (EXP_X >= 0 && V0 !== EXP_X) begin
                    Errors = Errors + 1;
                    $display("FAIL: X = %0d, expected %0d", V0, EXP_X);
                end
                if (EXP_Y >= 0 && V1 !== EXP_Y) begin
                    Errors = Errors + 1;
                    $display("FAIL: Y = %0d, expected %0d", V1, EXP_Y);
                end
                if (EXP_SAD >= 0 && MinSAD !== EXP_SAD) begin
                    Errors = Errors + 1;
                    $display("FAIL: minimum SAD = %0d, expected %0d", MinSAD, EXP_SAD);
                end
                if (Errors == 0)
                    $display("PASS%s", (EXP_X >= 0) ? ": final answer matches" : " (answer not compared)");
                else
                    $display("%0d ERROR(S)", Errors);
                $finish;
            end
        end
    end

endmodule
