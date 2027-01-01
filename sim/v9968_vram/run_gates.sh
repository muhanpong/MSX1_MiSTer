#!/usr/bin/env bash
#  Every V9968 VRAM gate in one run; PASS only if all pass.  Run it after any change under
#  rtl/video/v9968, v9968_link.sv or sdram_tdm.sv, before a seed sweep.
#    sim/v9968_vram/run_gates.sh   OUT=<dir>
#  run.sh MS=20   exactly one release slot (RELEASE_PH 4 and 5) serves CPU + display traffic
#  run_edge.sh    the clock crossing keeps the 7.76 ns that MSX1.sdc allows, the old hand-over must fail
#  run_irq.sh     FH survives to the S#1 read (ASO 224), mutant must fail
#  run_mix.sh     CPU 98h writes during a command land once (SUPER CAT), mutant must fail
#  run_fhoff.sh   FH reads 0 in the VBLANK handler while IE1 is off (Knightmare 224 v2), mutant must fail
#  run_fhpoll.sh  FH comes with IE1 off when S#1 is polled (screen split without interrupts), mutant must fail
#  run_spmask.sh  R#25 MSK hides sprites at X 0-7 (WBML V9968 dashboard), mutant must fail
#  run_bank.sh    the 4 MB VRAM banks (R#28) end to end, both board maps, control must fail
#  Each gate is the board's failing condition in the bench, with its own negative control.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
O=${OUT:-${SCRATCH:-${TMPDIR:-/tmp}}/v9968_gates.$$}; mkdir -p "$O"
fail=0
for g in "run.sh MS=20" run_edge.sh run_irq.sh run_mix.sh run_fhoff.sh run_fhpoll.sh run_spmask.sh run_bank.sh; do
    s=${g%% *}; n=${s%.sh}
    env OUT="$O/$n" ${g#$s} bash "$HERE/$s" > "$O/$n.txt" 2>&1
    r=$(grep -E '^RESULT' "$O/$n.txt" | tail -1)
    echo "$n: ${r:-RESULT missing}"
    echo "$r" | grep -q '^RESULT PASS' || fail=1
done
[ $fail -eq 0 ] && echo "GATES PASS" || echo "GATES FAIL (see $O)"
