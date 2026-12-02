# ECE369A Lab 8 competition - split data_memory.mem into the 16 bank files
# used by Components/SadMemory.v (data_memory_b00.mem .. data_memory_b15.mem).
#
# Run it from the Vivado Tcl console (or any tclsh) after replacing
# Tests/data_memory.mem with the competition data:
#     cd C:/Users/ual-laptop/Documents/GitHub/ECE369A-Lab4/Tests
#     source make_banks.tcl
# Optional: set in_file / out_dir before sourcing to use other paths.
#
# Accepted input formats: one hex word per line (MipsHelper / $readmemh,
# "//" comments and "@addr" lines allowed) or "memory[i] <= 32'hXXXX;" lines.
#
# Word w (= byte address / 4) goes to bank {w[7:6], w[1:0]}, index {w[12:8], w[5:2]}.
# The script also prints the largest value, which must be below 2^PIX_W
# (PIX_W = 16 in SadMemory.v) for the SAD unit.

if {![info exists in_file]} { set in_file "data_memory.mem" }
if {![info exists out_dir]} { set out_dir [file dirname [file normalize $in_file]] }

set f [open $in_file r]
set text [read $f]
close $f

array set word {}
set addr 0
set maxaddr -1
foreach line [split $text "\n"] {
    set line [string trim $line]
    if {[regexp {memory\[(\d+)\]\s*<=\s*32'h([0-9a-fA-F]+)} $line -> i v]} {
        set word($i) [expr {"0x$v"}]
        if {$i > $maxaddr} { set maxaddr $i }
        continue
    }
    regsub {//.*$} $line "" line
    set line [string trim $line]
    if {$line eq ""} { continue }
    if {[regexp {^@([0-9a-fA-F]+)$} $line -> a]} { set addr [expr {"0x$a"}]; continue }
    foreach tok [split $line] {
        if {$tok eq ""} { continue }
        if {![regexp {^[0-9a-fA-F_]+$} $tok]} { error "bad token '$tok' in $in_file" }
        set word($addr) [expr {"0x[string map {_ {}} $tok]"}]
        if {$addr > $maxaddr} { set maxaddr $addr }
        incr addr
    }
}
if {$maxaddr >= 8192} { error "data does not fit in 8K words (last word $maxaddr)" }

for {set b 0} {$b < 16} {incr b} {
    for {set i 0} {$i < 512} {incr i} { set bank($b,$i) 0 }
}
set maxval 0
foreach w [array names word] {
    set v $word($w)
    if {$w >= 4 && $v > $maxval} { set maxval $v }
    set b [expr {((($w >> 6) & 3) << 2) | ($w & 3)}]
    set i [expr {(($w >> 8) << 4) | (($w >> 2) & 15)}]
    set bank($b,$i) $v
}
for {set b 0} {$b < 16} {incr b} {
    set name [file join $out_dir [format "data_memory_b%02d.mem" $b]]
    set f [open $name w]
    for {set i 0} {$i < 512} {incr i} { puts $f [format "%08x" $bank($b,$i)] }
    close $f
}
puts "make_banks: [expr {$maxaddr + 1}] words from $in_file -> 16 bank files in $out_dir"
puts "make_banks: asize = $word(0), $word(1), $word(2), $word(3); largest data value = $maxval"
if {$maxval >= 65536} { puts "make_banks: WARNING values >= 65536: set PIX_W = 32 in SadMemory.v" }
if {$word(1) != 64 || $word(2) != 4 || $word(3) != 4} { puts "make_banks: WARNING the SAD unit expects a 64-wide frame and a 4x4 window" }
