#!/usr/bin/env bash
#  sim/turbor_pcm/run.sh -- the A4h/A5h PCM in its three configurations; MUT=1 = the
#  cartridge mode ignored (pcm_cart unused), which must FAIL.
set -u
cd "$(dirname "$0")"; R=../..; O=${OUT:-/tmp/turbor_pcm.$$}; mkdir -p "$O"
export PATH=/home/linuxbrew/.linuxbrew/bin:$PATH
build() { verilator --binary --timing -Wno-fatal -Wno-WIDTH -Wno-UNUSED -Wno-PINCONNECTEMPTY --top-module tb -Mdir "$O/$1" -o tb "$2" $R/rtl/peripheral/turbor/pcm_play.sv tb.sv > "$O/$1.log" 2>&1 || { echo "BUILD FAIL $1"; grep -m3 %Error "$O/$1.log"; exit 1; }; }
build cur $R/rtl/peripheral/turbor/turbor.sv
sed 's/^wire pcm_on = en | pcm_cart;/wire pcm_on = en;/; s/^assign pcm_dac = (pcm_cart \& ~en \& ~pcm_st\[1\]) ? 8.h80 : dac_r;/assign pcm_dac = dac_r;/' $R/rtl/peripheral/turbor/turbor.sv > "$O/turbor_mut.sv"
cmp -s "$O/turbor_mut.sv" $R/rtl/peripheral/turbor/turbor.sv && { echo "mutant: no change"; exit 1; }
build mut "$O/turbor_mut.sv"
c=$("$O/cur/tb" | tee "$O/cur.txt" | grep RESULT); m=$("$O/mut/tb" | tee "$O/mut.txt" | grep RESULT)
echo "current: $c"; grep BAD "$O/cur.txt"; echo "mutant:  $m (must FAIL)"
[[ $c == "RESULT PASS" && $m == RESULT\ FAIL* ]] && echo "GATE PASS" || echo "GATE FAIL"
