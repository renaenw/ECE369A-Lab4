`timescale 1ns / 1ps

////////////////////////////////////////////////////////////////////////////////
// ECE369 - Computer Architecture
// Karyna Kuzhelnykova 33.3%
// Thomas Shing 33.3%
// Renae Weiss 33.3%
//
// Module - SadMemory.v
// Description - Lab 8 competition (Thomas Shing): data memory split into 16
//               banks + a pipelined 4x4 SAD unit, for two custom instructions:
//
//   sadm $zero, offset(rs)   SAD of the 4x4 frame block whose top-left pixel is
//                            at address rs+offset (frame is 64 words wide),
//                            against the 4x4 window held in the SAD unit.
//                            If SAD < current minimum (strict, same as the
//                            Lab 3 vbsme), the minimum is updated and the
//                            block's (row, col) is written to ($v0, $v1).
//                            opcode 110000, I-type, no rt write.
//
//   lwin $k, offset(rs)      k = 0..15:  window[k] = Mem[rs+offset]
//                            k = 16:     frame base = rs+offset (address, not
//                                        data), current minimum = max value.
//                            opcode 111000, I-type, the rt field is k.
//
// Why 16 banks: a 4x4 block needs 16 words in one cycle. Word w (byte address
// / 4) is stored in bank {w[7:6], w[1:0]} at index {w[12:8], w[5:2]}. With a
// 64-word frame row, the 16 words of any 4x4 block (w + 64a + b, a,b = 0..3)
// always land in 16 different banks, so every bank is read once per sadm.
// Normal lw/lh/lb/sw/sh/sb still see one flat 8K-word memory.
//
// Pipeline (no stalls added):
//   EX : per-bank read index and window pixel select are computed from the
//        EX address (AddressEX = rs + offset, its own adder in Datapath, so it
//        does not wait for the ALU) and registered at the EX/MEM clock edge
//   MEM: 16 bank reads, 16 |frame - window|, two adder levels (4 partial sums)
//   WB : last two adder levels, compare with the minimum, update minimum and
//        write ($v0, $v1) through the register file's coordinate port
//
// Bank init files: Tests/data_memory_b00.mem .. data_memory_b15.mem, made from
// Tests/data_memory.mem with Tests/make_banks.tcl (run it in the Vivado Tcl
// console). Add all 16 to the project as design and simulation sources.
//
// Pixels must be unsigned and below 2^PIX_W (make_banks.tcl checks this).
// MinSAD is all ones (no minimum yet) until the first sadm.
////////////////////////////////////////////////////////////////////////////////

module SadMemory #(parameter PIX_W = 16) (
    input Clk, Reset,
    input [31:0] AddressEX,     // EX stage address rs + offset (of the instruction entering MEM)
    input [31:0] Address,       // MEM stage address (EX/MEM ALUResult)
    input [31:0] WriteData,
    input MemWrite, MemRead,
    input [1:0] MemSize,        // 00 word, 01 half, 10 byte, 11 custom (sadm / lwin)
    input [4:0] Index,          // rt field (EX/MEM WriteRegister): lwin index
    output reg [31:0] ReadData,
    output CoordWrite,          // WB: new minimum found, write ($v0, $v1)
    output [31:0] CoordX,       // row of the new minimum block -> $v0
    output [31:0] CoordY,       // col of the new minimum block -> $v1
    output [31:0] MinSAD        // current minimum SAD (for the testbench / display)
);

    localparam SUM_W = PIX_W + 4;

    //--------------------------------------------------------------------------
    // EX stage: per-bank read index and window select
    //--------------------------------------------------------------------------
    wire [12:0] wEX   = AddressEX[14:2];    // word address
    wire [1:0]  loEX  = wEX[1:0];
    wire [10:0] hiEX0 = wEX[12:2];
    wire [10:0] hiEX1 = wEX[12:2] + 11'd1;

    wire [8:0] RIdxN [0:15];                // read index of each bank for this address
    wire [3:0] WSelN [0:15];                // window pixel paired with each bank
    reg  [8:0] RIdx  [0:15];                // registered at the EX/MEM edge (used in MEM)
    reg  [3:0] WSel  [0:15];

    genvar g;
    generate
        for (g = 0; g < 16; g = g + 1) begin : idx
            // bank g holds words with {w[7:6], w[1:0]} = {g[3:2], g[1:0]}
            wire [1:0] kl = g % 4;
            wire [1:0] kh = g / 4;
            // column offset b of this bank inside the block, and the carry it makes
            wire        c1 = (kl < loEX);
            wire [10:0] v  = c1 ? hiEX1 : hiEX0;    // (w + b) >> 2
            // row offset a of this bank inside the block, and the carry it makes
            wire        c2 = (kh < v[5:4]);
            wire [4:0]  up = v[10:6] + {4'd0, c2};
            wire [1:0]  b  = kl - loEX;
            wire [1:0]  a  = kh - v[5:4];
            assign RIdxN[g] = {up, v[3:0]};
            assign WSelN[g] = {a, b};
        end
    endgenerate

    integer e;
    always @(posedge Clk) begin
        for (e = 0; e < 16; e = e + 1) begin
            RIdx[e] <= RIdxN[e];
            WSel[e] <= WSelN[e];
        end
    end

    //--------------------------------------------------------------------------
    // MEM stage: banks
    //--------------------------------------------------------------------------
    wire [12:0] w      = Address[14:2];
    wire [3:0]  Bank   = {w[7:6], w[1:0]};       // bank of a normal load/store
    wire [8:0]  BIdx   = {w[12:8], w[5:2]};      // index of a normal load/store
    wire [1:0]  ByteOffset = Address[1:0];
    wire        Custom = (MemSize == 2'b11);

    wire [31:0] BankData [0:15];
    wire [31:0] OldWord = BankData[Bank];        // RIdx[Bank] == BIdx for normal accesses
    reg  [31:0] NewWord;

    // stores: read-modify-write of the whole word (keeps the banks plain RAMs)
    always @(*) begin
        NewWord = OldWord;
        case (MemSize)
            2'b00: NewWord = WriteData;
            2'b01: if (ByteOffset[1]) NewWord[31:16] = WriteData[15:0];
                   else               NewWord[15:0]  = WriteData[15:0];
            2'b10: case (ByteOffset)
                       2'b00: NewWord[7:0]   = WriteData[7:0];
                       2'b01: NewWord[15:8]  = WriteData[7:0];
                       2'b10: NewWord[23:16] = WriteData[7:0];
                       2'b11: NewWord[31:24] = WriteData[7:0];
                   endcase
            default: ;
        endcase
    end

    wire StoreEn = MemWrite & ~Custom;

    DataBank #(.INIT_FILE("data_memory_b00.mem")) bank00(.Clk(Clk), .WE(StoreEn && Bank == 4'd0),  .WAddr(BIdx), .WData(NewWord), .RAddr(RIdx[0]),  .RData(BankData[0]));
    DataBank #(.INIT_FILE("data_memory_b01.mem")) bank01(.Clk(Clk), .WE(StoreEn && Bank == 4'd1),  .WAddr(BIdx), .WData(NewWord), .RAddr(RIdx[1]),  .RData(BankData[1]));
    DataBank #(.INIT_FILE("data_memory_b02.mem")) bank02(.Clk(Clk), .WE(StoreEn && Bank == 4'd2),  .WAddr(BIdx), .WData(NewWord), .RAddr(RIdx[2]),  .RData(BankData[2]));
    DataBank #(.INIT_FILE("data_memory_b03.mem")) bank03(.Clk(Clk), .WE(StoreEn && Bank == 4'd3),  .WAddr(BIdx), .WData(NewWord), .RAddr(RIdx[3]),  .RData(BankData[3]));
    DataBank #(.INIT_FILE("data_memory_b04.mem")) bank04(.Clk(Clk), .WE(StoreEn && Bank == 4'd4),  .WAddr(BIdx), .WData(NewWord), .RAddr(RIdx[4]),  .RData(BankData[4]));
    DataBank #(.INIT_FILE("data_memory_b05.mem")) bank05(.Clk(Clk), .WE(StoreEn && Bank == 4'd5),  .WAddr(BIdx), .WData(NewWord), .RAddr(RIdx[5]),  .RData(BankData[5]));
    DataBank #(.INIT_FILE("data_memory_b06.mem")) bank06(.Clk(Clk), .WE(StoreEn && Bank == 4'd6),  .WAddr(BIdx), .WData(NewWord), .RAddr(RIdx[6]),  .RData(BankData[6]));
    DataBank #(.INIT_FILE("data_memory_b07.mem")) bank07(.Clk(Clk), .WE(StoreEn && Bank == 4'd7),  .WAddr(BIdx), .WData(NewWord), .RAddr(RIdx[7]),  .RData(BankData[7]));
    DataBank #(.INIT_FILE("data_memory_b08.mem")) bank08(.Clk(Clk), .WE(StoreEn && Bank == 4'd8),  .WAddr(BIdx), .WData(NewWord), .RAddr(RIdx[8]),  .RData(BankData[8]));
    DataBank #(.INIT_FILE("data_memory_b09.mem")) bank09(.Clk(Clk), .WE(StoreEn && Bank == 4'd9),  .WAddr(BIdx), .WData(NewWord), .RAddr(RIdx[9]),  .RData(BankData[9]));
    DataBank #(.INIT_FILE("data_memory_b10.mem")) bank10(.Clk(Clk), .WE(StoreEn && Bank == 4'd10), .WAddr(BIdx), .WData(NewWord), .RAddr(RIdx[10]), .RData(BankData[10]));
    DataBank #(.INIT_FILE("data_memory_b11.mem")) bank11(.Clk(Clk), .WE(StoreEn && Bank == 4'd11), .WAddr(BIdx), .WData(NewWord), .RAddr(RIdx[11]), .RData(BankData[11]));
    DataBank #(.INIT_FILE("data_memory_b12.mem")) bank12(.Clk(Clk), .WE(StoreEn && Bank == 4'd12), .WAddr(BIdx), .WData(NewWord), .RAddr(RIdx[12]), .RData(BankData[12]));
    DataBank #(.INIT_FILE("data_memory_b13.mem")) bank13(.Clk(Clk), .WE(StoreEn && Bank == 4'd13), .WAddr(BIdx), .WData(NewWord), .RAddr(RIdx[13]), .RData(BankData[13]));
    DataBank #(.INIT_FILE("data_memory_b14.mem")) bank14(.Clk(Clk), .WE(StoreEn && Bank == 4'd14), .WAddr(BIdx), .WData(NewWord), .RAddr(RIdx[14]), .RData(BankData[14]));
    DataBank #(.INIT_FILE("data_memory_b15.mem")) bank15(.Clk(Clk), .WE(StoreEn && Bank == 4'd15), .WAddr(BIdx), .WData(NewWord), .RAddr(RIdx[15]), .RData(BankData[15]));

    // normal loads (same results as the old DataMemory)
    reg [7:0]  SelectedByte;
    reg [15:0] SelectedHalf;
    always @(*) begin
        case (ByteOffset)
            2'b00: SelectedByte = OldWord[7:0];
            2'b01: SelectedByte = OldWord[15:8];
            2'b10: SelectedByte = OldWord[23:16];
            default: SelectedByte = OldWord[31:24];
        endcase
        SelectedHalf = ByteOffset[1] ? OldWord[31:16] : OldWord[15:0];

        ReadData = 32'd0;
        if (MemRead) begin
            case (MemSize)
                2'b00: ReadData = OldWord;
                2'b01: ReadData = {{16{SelectedHalf[15]}}, SelectedHalf};
                2'b10: ReadData = {{24{SelectedByte[7]}}, SelectedByte};
                default: ReadData = 32'd0;      // sadm / lwin write no register
            endcase
        end
    end

    //--------------------------------------------------------------------------
    // SAD unit state, written by lwin
    //--------------------------------------------------------------------------
    reg [16*PIX_W-1:0] Window;              // window pixel k = Window[k*PIX_W +: PIX_W]
    reg [14:0]      FrameBase;
    reg [SUM_W-1:0] Min;

    wire IsSad  = MemRead & ~MemWrite & Custom;
    wire IsLwin = MemRead &  MemWrite & Custom;
    wire Config = IsLwin & Index[4];

    initial begin
        Window = {16*PIX_W{1'b0}};
        FrameBase = 15'd0;
        Min = {SUM_W{1'b1}};
    end

    always @(posedge Clk) begin
        if (IsLwin && !Index[4])
            Window[Index[3:0]*PIX_W +: PIX_W] <= OldWord[PIX_W-1:0];
        if (Config)
            FrameBase <= Address[14:0];
    end

    //--------------------------------------------------------------------------
    // MEM stage: |frame - window| and the first two adder levels
    //--------------------------------------------------------------------------
    wire [PIX_W-1:0] Diff [0:15];
    generate
        for (g = 0; g < 16; g = g + 1) begin : ad
            wire [PIX_W-1:0] f = BankData[g][PIX_W-1:0];
            wire [PIX_W-1:0] q = Window[WSel[g]*PIX_W +: PIX_W];
            assign Diff[g] = (f > q) ? (f - q) : (q - f);
        end
    endgenerate

    wire [PIX_W+1:0] Part [0:3];
    generate
        for (g = 0; g < 4; g = g + 1) begin : pt
            assign Part[g] = ({1'b0, Diff[4*g]}   + {1'b0, Diff[4*g+1]})
                           + ({1'b0, Diff[4*g+2]} + {1'b0, Diff[4*g+3]});
        end
    endgenerate

    // block (row, col) from the address: frame rows are 64 words = 256 bytes
    wire [14:0] Offset = Address[14:0] - FrameBase;

    //--------------------------------------------------------------------------
    // MEM/WB registers of the SAD unit
    //--------------------------------------------------------------------------
    reg             WB_Sad;
    reg [PIX_W+1:0] WB_Part [0:3];
    reg [5:0]       WB_Row, WB_Col;

    integer p;
    always @(posedge Clk) begin
        if (Reset)
            WB_Sad <= 1'b0;
        else
            WB_Sad <= IsSad;
        for (p = 0; p < 4; p = p + 1)
            WB_Part[p] <= Part[p];
        WB_Row <= Offset[13:8];
        WB_Col <= Offset[7:2];
    end

    //--------------------------------------------------------------------------
    // WB stage: final sum, compare, update
    //--------------------------------------------------------------------------
    wire [SUM_W-1:0] Sum = ({2'b0, WB_Part[0]} + {2'b0, WB_Part[1]})
                         + ({2'b0, WB_Part[2]} + {2'b0, WB_Part[3]});
    wire Better = WB_Sad && (Sum < Min);

    always @(posedge Clk) begin
        if (Reset || Config)            // lwin $16 is later in program order than
            Min <= {SUM_W{1'b1}};       // a sadm in WB, so it wins
        else if (Better)
            Min <= Sum;
    end

    assign CoordWrite = Better;
    assign CoordX     = {26'd0, WB_Row};
    assign CoordY     = {26'd0, WB_Col};
    assign MinSAD     = {{(32-SUM_W){1'b0}}, Min};

endmodule


////////////////////////////////////////////////////////////////////////////////
// One 512-word bank: synchronous write, asynchronous read (distributed RAM).
////////////////////////////////////////////////////////////////////////////////
module DataBank #(parameter INIT_FILE = "") (
    input Clk,
    input WE,
    input [8:0] WAddr,
    input [31:0] WData,
    input [8:0] RAddr,
    output [31:0] RData
);

    // distributed RAM: asynchronous read, so a load right after a store to the
    // same word sees the new value (block RAM would return the old one)
    (* ram_style = "distributed" *) reg [31:0] mem [0:511];

    integer i;
    initial begin
        for (i = 0; i < 512; i = i + 1)
            mem[i] = 32'd0;
        if (INIT_FILE != "")
            $readmemh(INIT_FILE, mem);
    end

    always @(posedge Clk)
        if (WE)
            mem[WAddr] <= WData;

    assign RData = mem[RAddr];

endmodule
