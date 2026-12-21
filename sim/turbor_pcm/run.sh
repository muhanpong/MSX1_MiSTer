#!/usr/bin/env bash
#  sim/turbor_pcm/run.sh -- the A4h/A5h PCM in its three configurations, each with an
#  unbuffered and a buffered (A5h bit 0) write.  Two mutants must FAIL:
#    mut   the cartridge mode ignored (pcm_cart unused)
#    mutb  A5h bit 0 read as the turbo R's in the cartridge mode too (the file before
#          2026-12-21: there 0 = double buffer, 1 = single buffer)
set -u
cd "$(dirname "$0")"; R=../..; . "$R/tools/env.sh"
O=${OUT:-$SCRATCH/turbor_pcm.$$}; mkdir -p "$O"
build() { verilator --binary --timing -Wno-fatal -Wno-WIDTH -Wno-UNUSED -Wno-PINCONNECTEMPTY --top-module tb -Mdir "$O/$1" -o tb "$2" $R/rtl/peripheral/turbor/pcm_play.sv tb.sv > "$O/$1.log" 2>&1 || { echo "BUILD FAIL $1"; grep -m3 %Error "$O/$1.log"; exit 1; }; }
mutant() {  # mutant <name> <sed script>
   sed "$2" $R/rtl/peripheral/turbor/turbor.sv > "$O/turbor_$1.sv"
   cmp -s "$O/turbor_$1.sv" $R/rtl/peripheral/turbor/turbor.sv && { echo "mutant $1: no change"; exit 1; }
   build "$1" "$O/turbor_$1.sv"
}
build cur $R/rtl/peripheral/turbor/turbor.sv
mutant mut 's/^wire pcm_on = en | pcm_cart;/wire pcm_on = en;/; s/^assign pcm_dac = (pcm_cart \& ~en \& ~pcm_st\[1\]) ? 8.h80 : dac_r;/assign pcm_dac = dac_r;/'
mutant mutb 's/^wire        cart_pcm = pcm_cart \& ~en;/wire        cart_pcm = 1'"'"'b0;/'
c=$("$O/cur/tb" | tee "$O/cur.txt" | grep RESULT)
m=$("$O/mut/tb" | tee "$O/mut.txt" | grep RESULT)
b=$("$O/mutb/tb" | tee "$O/mutb.txt" | grep RESULT)
echo "current: $c"; grep BAD "$O/cur.txt"
echo "mut:     $m (must FAIL)"
echo "mutb:    $b (must FAIL)"; grep BAD "$O/mutb.txt"
[[ $c == "RESULT PASS" && $m == RESULT\ FAIL* && $b == RESULT\ FAIL* ]] && echo "GATE PASS" || echo "GATE FAIL"
