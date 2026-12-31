#!/usr/bin/env bash
#  The clock (rtl/peripheral/rtc.vhd): date carry in 12 and 24 hour mode, the CR bit in
#  every block, block 1 read-back.  See sim/tb_rtc.vhd.
#      sim/run_rtc.sh
#  PASS needs the bench clean AND all three mutants (the code before 2026-12-31) to fail:
#    noon   the date also moves from 11 AM to 12 PM in 12 hour mode
#    cr     CR (register 15) works from block 1 only
#    rb     12/24 and alarm registers do not read back
set -u
cd "$(dirname "$0")/.."; R=$PWD; . tools/env.sh
OUT=${OUT:-$SCRATCH/rtc}; rm -rf "$OUT"; mkdir -p "$OUT"
GHDL=${GHDL:-ghdl}; F="--std=08 -frelaxed -fsynopsys"
run() {  # run <name> <sed script>
   mkdir -p "$OUT/$1"; sed -e "$2" rtl/peripheral/rtc.vhd > "$OUT/$1/rtc.vhd"
   [ "$1" = cur ] || ! cmp -s "$OUT/$1/rtc.vhd" rtl/peripheral/rtc.vhd || { echo "RESULT FAIL: mutant $1 identical to source"; exit 1; }
   ( cd "$OUT/$1" && $GHDL -a $F rtc.vhd "$R/sim/tb_rtc.vhd" && $GHDL -e $F tb_rtc && $GHDL -r $F tb_rtc --ieee-asserts=disable ) > "$OUT/$1.log" 2>&1
   grep -oE "RESULT (PASS|FAIL.*)" "$OUT/$1.log" || echo "RESULT FAIL (did not run)"
}
c=$(run cur ''); echo "current: $c"; grep -oE "BAD .*" "$OUT/cur.log"
ok=1; [ "$c" = "RESULT PASS" ] || ok=0
mutant() { local r; r=$(run "$1" "$2"); echo "mutant $1: $r (must FAIL)"; [[ $r == RESULT\ FAIL\ \(*bad\) ]] || ok=0; }
mutant noon "s/<=  w_1224hour and reg_hou_h(5);/<=  w_1224hour;/"
mutant cr   "s/if( w_wrt = '1' and adr(0) = '1' and w_adr_dec(15) = '1' )then/if( w_wrt = '1' and adr(0) = '1' and w_bank_dec(1) = '1' and w_adr_dec(15) = '1' )then/"
mutant rb   "s/\"1111000\" & reg_1224  /\"11111111\"           /; s/and w_alm_mask)/or \"1111\")/"
[ $ok = 1 ] && echo "GATE PASS" || { echo "GATE FAIL"; exit 1; }
