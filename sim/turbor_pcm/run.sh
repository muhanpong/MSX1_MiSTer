#!/usr/bin/env bash
#  sim/turbor_pcm/run.sh -- the turbo R's A4h/A5h PCM, features on and off, each with an
#  unbuffered and a buffered (A5h bit 0) write.  Two mutants must FAIL:
#    mut   the PCM takes writes with the features off too
#    mutb  A5h bit 0 the other way round (the Y8960 Cartridge's meaning)
#  The cartridge's own PCM: sim/y8960/run.sh.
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
mutant mut 's/^wire p_pcm  = io /wire p_pcm  = ~iorq_n \& m1_n /; s/if (wr & p_pcm/if (iowr_stb \& p_pcm/'
mutant mutb 's/if (pcm_st\[0\]) pend/if (~pcm_st[0]) pend/; s/if (pcm_st\[0\] & ~din\[0\])/if (~pcm_st[0] \& din[0])/'
c=$("$O/cur/tb" | tee "$O/cur.txt" | grep RESULT)
m=$("$O/mut/tb" | tee "$O/mut.txt" | grep RESULT)
b=$("$O/mutb/tb" | tee "$O/mutb.txt" | grep RESULT)
echo "current: $c"; grep BAD "$O/cur.txt"
echo "mut:     $m (must FAIL)"
echo "mutb:    $b (must FAIL)"; grep BAD "$O/mutb.txt"
[[ $c == "RESULT PASS" && $m == RESULT\ FAIL* && $b == RESULT\ FAIL* ]] && echo "GATE PASS" || echo "GATE FAIL"
