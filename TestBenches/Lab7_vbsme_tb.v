`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// ECE369 - Computer Architecture
// Karyna Kuzhelnykova 33.3%
// Thomas Shing 33.3%
// Renae Weiss 33.3%
//
// Module - Lab7_vbsme_tb.v
// Description - Testbench for Lab 7: runs vbsme (Tests/vbsme.s, loaded as
//               instruction_memory.mem and data_memory.mem) on the pipelined
//               datapath and measures the cycle count for the competition.
//
//   Uses only the ports of Datapath (Clk, Reset, PC, WriteData, V0, V1), so it
//   runs in behavioral, post-synthesis and post-implementation simulation
//   (set Datapath as the top for those).
//
//   1) Prints (X, Y) = ($v0, $v1) every time it changes (what the FPGA shows).
//   2) After each of the 5 test cases returns from vbsme, checks (X, Y)
//      against the answer in vbsme.s.
//   3) Stops when the program reaches "end_program: j end_program" and prints
//      the end time and the cycle count:
//         cycles = end time / simulation clock period
//      (simulation clock period = 2 * HALF_PERIOD = 10 ns here)
//
//   PC is the PC of the instruction in WB, so "end" is the first cycle the
//   end_program jump reaches WB: every instruction of the program is done.
//
//   With a different program (e.g. the competition test case), set CHECK = 0
//   and END_PC to the address of its exit loop: (X, Y) changes, the final
//   answer and the cycle count are still printed.
////////////////////////////////////////////////////////////////////////////////

module Lab7_vbsme_tb();

    parameter CHECK       = 1;          // 1: check the 5 test case answers
    parameter HALF_PERIOD = 5;          // ns, clock delay: #5 Clk = ~Clk
    parameter END_PC      = 32'd116;    // address of "end_program: j end_program"
    parameter MAX_CYCLES  = 10000000;   // give up if the program never ends

    reg Clk, Reset;
    wire [31:0] PC, WriteData, V0, V1;

    Datapath uut(
        .Clk(Clk),
        .Reset(Reset),
        .PC(PC),
        .WriteData(WriteData),
        .V0(V0),
        .V1(V1)
    );

    // a test case is finished when the instruction after its "jal vbsme"
    // (and the delay slot) reaches WB
    reg [31:0] DonePC [0:4];
    reg [31:0] ExpX [0:4];
    reg [31:0] ExpY [0:4];
    initial begin
        DonePC[0] = 32'd28;   ExpX[0] = 32'd3;   ExpY[0] = 32'd2;    // test 1: 16x16 frame,  8x4 window
        DonePC[1] = 32'd48;   ExpX[1] = 32'd16;  ExpY[1] = 32'd0;    // test 2: 32x32 frame, 8x16 window
        DonePC[2] = 32'd68;   ExpX[2] = 32'd12;  ExpY[2] = 32'd0;    // test 3: 16x16 frame,  4x8 window
        DonePC[3] = 32'd88;   ExpX[3] = 32'd8;   ExpY[3] = 32'd3;    // test 4: 16x16 frame,  8x8 window
        DonePC[4] = 32'd108;  ExpX[4] = 32'd5;   ExpY[4] = 32'd16;   // test 5: 32x32 frame,  4x4 window
    end

    integer Cycles, Test, Errors, i;
    reg [31:0] LastX, LastY;

    initial Clk = 1'b0;
    always #(HALF_PERIOD) Clk = ~Clk;

    initial begin
        Cycles = 0;
        Test = 0;
        Errors = 0;
        LastX = 32'hFFFFFFFF;
        LastY = 32'hFFFFFFFF;

        // hold reset for 3 cycles (longer than the 100 ns global reset of the
        // post-implementation netlist), release it between clock edges
        Reset = 1'b1;
        #(6 * HALF_PERIOD + HALF_PERIOD / 2);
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

            // 1) display trace
            if (V0 !== LastX || V1 !== LastY) begin
                $display("cycle %8d  (X, Y) = (%0d, %0d)", Cycles, $signed(V0), $signed(V1));
                LastX = V0;
                LastY = V1;
            end

            // 2) answer of each test case
            if (CHECK && Test < 5 && PC == DonePC[Test]) begin
                if (V0 === ExpX[Test] && V1 === ExpY[Test])
                    $display("PASS test %0d: (X, Y) = (%0d, %0d)  [cycle %0d]",
                             Test + 1, V0, V1, Cycles);
                else begin
                    Errors = Errors + 1;
                    $display("FAIL test %0d: (X, Y) = (%0d, %0d), expected (%0d, %0d)  [cycle %0d]",
                             Test + 1, $signed(V0), $signed(V1), ExpX[Test], ExpY[Test], Cycles);
                end
                Test = Test + 1;
            end

            // 3) end of the program
            if (PC == END_PC || Cycles >= MAX_CYCLES) begin
                $display("--------------------------------------------------");
                if (PC == END_PC) begin
                    $display("Reached end_program (PC = %0d) at end time %0d ns", END_PC, $time);
                    $display("Simulation clock period: %0d ns", 2 * HALF_PERIOD);
                    $display("Cycles (end time / clock period): %0d", $time / (2 * HALF_PERIOD));
                    $display("Cycles after reset: %0d", Cycles);
                    $display("Final (X, Y) = (%0d, %0d)", $signed(V0), $signed(V1));
                end
                else begin
                    Errors = Errors + 1;
                    $display("FAIL: end_program not reached in %0d cycles", MAX_CYCLES);
                end
                if (!CHECK)
                    $display("CHECK = 0: answers not compared");
                else if (Errors == 0 && Test == 5)
                    $display("ALL CHECKS PASSED");
                else begin
                    if (Test < 5)
                        $display("FAIL: only %0d of 5 test cases finished", Test);
                    $display("%0d ERROR(S)", Errors + (Test < 5));
                end
                $finish;
            end
        end
    end

endmodule
