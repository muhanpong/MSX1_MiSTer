#!/usr/bin/env bash
#  sys/ascal.vhd against an older one, pixel by pixel (see tb.sv).  About 3 min on 4 cores.
#      sim/ascal/run.sh [case]...       env: OLD=<commit with the old file> OUT=<dir>
#  Written for upstream's 50825d25 / 811fc6e5 (MiSTer-devel/MSX_MiSTer, 2026-12-28): "the
#  picture is the same and comes three HDMI clocks later".  neg480 flips one input bit of one
#  pixel for the new one and must differ.
set -eu
cd "$(dirname "$0")/../.."; R=$PWD; . tools/env.sh
OLD=${OLD:-fd9f9ed3}; OUT=${OUT:-$SCRATCH/ascal}; mkdir -p "$OUT/old" "$OUT/new"
git show "$OLD:sys/ascal.vhd" > "$OUT/old/ascal.vhd"; cp sys/ascal.vhd "$OUT/new/"
F="--std=08 -frelaxed -fsynopsys"
for v in old new; do
   ( cd "$OUT/$v"; sed "s/asc_XX/asc_$v/" "$R/sim/ascal/wrap.vhd" > wrap.vhd
     ghdl -a $F ascal.vhd wrap.vhd && ghdl synth $F --latches --out=verilog asc_$v > asc_$v.v ) 2> "$OUT/$v/ghdl.log" \
     || { echo "RESULT FAIL: ghdl $v"; grep -m3 error "$OUT/$v/ghdl.log"; exit 1; }
done
verilator --binary --timing -O3 -Wno-fatal -Wno-lint -Wno-style -Wno-MULTIDRIVEN -Wno-TIMESCALEMOD -Wno-WIDTH \
   -Wno-UNOPTFLAT -Wno-LATCH -Wno-BLKANDNBLK -j 4 --top-module tb -Mdir "$OUT/obj" -o tb \
   sim/ascal/tb.sv "$OUT/old/asc_old.v" "$OUT/new/asc_new.v" > "$OUT/build.log" 2>&1 || { echo "RESULT FAIL: build"; exit 1; }
A480="+W=640 +H=480 +HFP=16 +HS=96 +HBP=48 +VFP=10 +VS=2 +VBP=33 +OP=39.7"
A1080="+W=1920 +H=1080 +HFP=88 +HS=44 +HBP=148 +VFP=4 +VS=5 +VBP=36 +OP=6.734"
#  mode: bit 3 = triple buffer, 0 nearest, 1 bilinear, 3 bicubic, 4 polyphase (what sys_top.v uses: 8, 12, 0, 4)
declare -A C=(
   [neg480]="$A480 +IW=320 +IH=240 +mode=8 +frames=4 +neg=1"  [near480]="$A480 +IW=320 +IH=240 +mode=8 +frames=5"
   [low480]="$A480 +IW=568 +IH=480 +mode=4 +frames=5"         [down480]="$A480 +IW=1000 +IH=600 +mode=9 +frames=5"
   [poly720]="+mode=12 +frames=4"                             [crop720]="+mode=8 +frames=4 +crop=160 +IW=1136 +IH=480"
   [bil720]="+mode=9 +frames=4"                               [bic720]="+mode=11 +frames=4"
   [move720]="+mode=12 +frames=6 +mv=1"
   [near1080]="$A1080 +mode=8 +frames=4"                      [poly1080]="$A1080 +mode=12 +frames=4 +crop=240" )
one() { "$OUT/obj/tb" ${C[$1]} > "$OUT/$1.txt" 2>&1; echo "$1: $(grep '^frame' "$OUT/$1.txt" | tail -1)"; }
[ $# -gt 0 ] || set -- neg480 near480 low480 down480 poly720 crop720 bil720 bic720 move720 near1080 poly1080
for c in "$@"; do while [ "$(jobs -rp | wc -l)" -ge 3 ]; do wait -n; done; one "$c" & done; wait
ok=1
for c in "$@"; do
   #  frames 2.. must match; the picture starts in frame 2 or 3 (a large input takes longer), from then
   #  on no frame may be black, and two frames with a picture are the least that counts
   s=$(awk '/^frame ([2-9]|[1-9][0-9]):/ { if ($0 !~ /differ 0,.*sync errors 0$/) d++; if ($0 !~ /not black 0,/) n++; else if (n) b++ }
            END { print d ? "differ" : b ? "black" : (n < 2) ? "short" : "same" }' "$OUT/$c.txt")
   w=same; [ "$c" = neg480 ] && w=differ; [ "$s" = $w ] || { echo "$c: $s, want $w"; ok=0; }
done
[ $ok = 1 ] && echo "GATE PASS" || { echo "GATE FAIL"; exit 1; }
