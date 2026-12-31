#!/usr/bin/env bash
# Real turbo R contexts (cpuswap_ctl `indep`), 2026-10-31.  Uses the bench ../run.sh built
# (../obj/vl/Vtb): run that first.
#   rtl/cpu/cpuswap/sim/indep/run.sh          env: OUT=<dir>
# The program is the CPU switch of Wonder Boy in Monster World (mkprog.py), five round trips:
#   +indep   ZRZ x5  each CPU goes on where it stopped
#   copy     ZZZ x5  the negative control, and what the board did: the R800 inherits the
#                    Z80's OTIR and writes the Z80 value right back
set -u
here=$(cd "$(dirname "$0")" && pwd); tb=$here/../obj/vl/Vtb; out=${OUT:-$here/../out/indep}; mkdir -p "$out"
[ -x "$tb" ] || { echo "run ../run.sh first (no $tb)"; exit 2; }
( cd "$out" && python3 "$here/mkprog.py" > mkprog.log ) || { echo "RESULT FAIL: mkprog.py"; exit 1; }
cpus() { "$tb" +prog="$out/indeptest.hex" +mode=3 +intper=0 "$@" > "$out/log" 2>&1; awk '$1=="O" && $2=="01"{printf "%s", ($3=="52")?"R":"Z"}' "$out/log"; }
a=$(cpus +indep); b=$(cpus)
echo "contexts: $a (want ZRZZRZZRZZRZZRZ)"; echo "copy:     $b (want ZZZZZZZZZZZZZZZ)"
[ "$a" = ZRZZRZZRZZRZZRZ ] && [ "$b" = ZZZZZZZZZZZZZZZ ] && echo "RESULT PASS" || { echo "RESULT FAIL"; exit 1; }
